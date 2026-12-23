//! OSCraft — CLI Btrfs Inspection & Management Command Module
//!
//! Provides `oscraft btrfs` for inspecting Btrfs pool topology and allocation
//! profiles (`show`, `usage`), adding/removing member devices (`add`,
//! `remove`), and running or querying balance operations (`balance`),
//! defaulting to dry-run for mutating actions.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const btrfs = @import("../storage/btrfs.zig");
const exec = @import("../system/exec.zig");
const safety = @import("../system/safety.zig");

pub const Action = enum {
    show,
    usage,
    add,
    remove,
    balance,

    const map = std.StaticStringMap(Action).initComptime(.{
        .{ "show", .show },
        .{ "usage", .usage },
        .{ "add", .add },
        .{ "remove", .remove },
        .{ "balance", .balance },
    });

    pub fn parse(raw: []const u8) ?Action {
        return map.get(raw);
    }
};

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "btrfs",
        .description = "Inspect Btrfs pools, remove member devices, and manage balance operations",
    }, execute);

    try cmd.addFlag(.{
        .name = "action",
        .shortcut = "a",
        .description = "Operation: show, usage, add, remove, balance",
        .type = .String,
        .default_value = .{ .String = "show" },
    });

    try cmd.addFlag(.{
        .name = "mount",
        .shortcut = "m",
        .description = "Target Btrfs mountpoint",
        .type = .String,
        .default_value = .{ .String = "/" },
    });

    try cmd.addFlag(.{
        .name = "device",
        .shortcut = "d",
        .description = "Member block device path for --action=add or --action=remove",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "balance-op",
        .shortcut = "b",
        .description = "Balance operation: start, status, pause, resume, cancel",
        .type = .String,
        .default_value = .{ .String = "status" },
    });

    try cmd.addFlag(.{
        .name = "force",
        .shortcut = "f",
        .description = "Force device addition even if a filesystem signature is present",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "allow-root",
        .description = "Allow mutating operations on the protected root filesystem (e.g. balance /)",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate mutating btrfs operations without modifying the pool",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    return cmd;
}

pub fn execute(ctx: zli.CommandContext) !void {
    const action_raw = ctx.flag("action", []const u8);
    const mount_point = ctx.flag("mount", []const u8);
    const device_path = ctx.flag("device", []const u8);
    const balance_raw = ctx.flag("balance-op", []const u8);
    const force = ctx.flag("force", bool);
    const allow_root = ctx.flag("allow-root", bool);
    const dry_run = ctx.flag("dry-run", bool);

    const action = Action.parse(action_raw) orelse {
        try ctx.writer.print("Error: Unknown btrfs action '{s}' (expected: show, usage, add, remove, balance).\n", .{action_raw});
        return error.InvalidBtrfsAction;
    };

    switch (action) {
        .show => {
            const args = [_][]const u8{ "btrfs", "filesystem", "show", mount_point };
            const res = std.process.run(ctx.allocator, ctx.io, .{ .argv = &args }) catch |err| {
                try ctx.writer.print("Error invoking btrfs filesystem show: {t}\n", .{err});
                return;
            };
            defer {
                ctx.allocator.free(res.stdout);
                ctx.allocator.free(res.stderr);
            }
            if (!res.term.success()) {
                try ctx.writer.print("btrfs filesystem show failed for '{s}'.\n", .{mount_point});
                return;
            }
            var fs = btrfs.parseFilesystemShow(ctx.allocator, res.stdout) catch |err| {
                try ctx.writer.print("Failed to parse btrfs filesystem show output: {t}\n", .{err});
                return;
            };
            defer fs.deinit();
            try printFilesystemShow(fs, ctx.writer);
        },
        .usage => {
            const args = [_][]const u8{ "btrfs", "filesystem", "usage", "-b", mount_point };
            const res = std.process.run(ctx.allocator, ctx.io, .{ .argv = &args }) catch |err| {
                try ctx.writer.print("Error invoking btrfs filesystem usage: {t}\n", .{err});
                return;
            };
            defer {
                ctx.allocator.free(res.stdout);
                ctx.allocator.free(res.stderr);
            }
            if (!res.term.success()) {
                try ctx.writer.print("btrfs filesystem usage failed for '{s}'.\n", .{mount_point});
                return;
            }
            const profiles = btrfs.parseFilesystemUsage(res.stdout);
            try printFilesystemUsage(profiles, ctx.writer);
        },
        .add => {
            if (device_path.len == 0) {
                try ctx.writer.print("Error: --device=<path> is required for --action=add.\n", .{});
                return error.MissingDeviceArgument;
            }
            const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
            var mounted_device: ?[]u8 = null;
            defer if (mounted_device) |md| ctx.allocator.free(md);
            if (mode == .live) {
                mounted_device = verifyBtrfsMountSafe(ctx.allocator, ctx.io, mount_point, allow_root) catch |err| {
                    try ctx.writer.print("Safety check blocked device addition: {t}\n", .{err});
                    return;
                };
                verifyDeviceNotProtected(ctx.allocator, ctx.io, device_path, allow_root) catch |err| {
                    try ctx.writer.print("Safety check blocked device addition: {t}\n", .{err});
                    return;
                };
            } else {
                mounted_device = findMountedDevice(ctx.allocator, ctx.io, mount_point);
            }
            var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
            defer executor.deinit();
            try dispatchDiskBackup(ctx.allocator, &executor, device_path, ctx.writer);
            if (mounted_device) |md| {
                try dispatchDiskBackup(ctx.allocator, &executor, md, ctx.writer);
            }
            try runAdd(ctx.allocator, &executor, device_path, mount_point, force, ctx.writer);
        },
        .remove => {
            if (device_path.len == 0) {
                try ctx.writer.print("Error: --device=<path> is required for --action=remove.\n", .{});
                return error.MissingDeviceArgument;
            }
            const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
            var mounted_device: ?[]u8 = null;
            defer if (mounted_device) |md| ctx.allocator.free(md);
            if (mode == .live) {
                mounted_device = verifyBtrfsMountSafe(ctx.allocator, ctx.io, mount_point, allow_root) catch |err| {
                    try ctx.writer.print("Safety check blocked device removal: {t}\n", .{err});
                    return;
                };
                verifyDeviceNotProtected(ctx.allocator, ctx.io, device_path, allow_root) catch |err| {
                    try ctx.writer.print("Safety check blocked device removal: {t}\n", .{err});
                    return;
                };
            } else {
                mounted_device = findMountedDevice(ctx.allocator, ctx.io, mount_point);
            }
            var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
            defer executor.deinit();
            try dispatchDiskBackup(ctx.allocator, &executor, device_path, ctx.writer);
            if (mounted_device) |md| {
                try dispatchDiskBackup(ctx.allocator, &executor, md, ctx.writer);
            }
            try runRemove(ctx.allocator, &executor, device_path, mount_point, ctx.writer);
        },
        .balance => {
            const balance_action = btrfs.BalanceAction.parse(balance_raw) orelse {
                try ctx.writer.print("Error: Invalid --balance-op '{s}' (expected: start, status, pause, resume, cancel).\n", .{balance_raw});
                return error.InvalidBalanceAction;
            };
            const mutating = balance_action.isMutating();
            const mode: exec.ExecutionMode = if (dry_run and mutating) .dry_run else .live;
            var mounted_device: ?[]u8 = null;
            defer if (mounted_device) |md| ctx.allocator.free(md);
            if (mode == .live and mutating) {
                mounted_device = verifyBtrfsMountSafe(ctx.allocator, ctx.io, mount_point, allow_root) catch |err| {
                    try ctx.writer.print("Safety check blocked btrfs balance: {t}\n", .{err});
                    return;
                };
            } else if (mutating) {
                // Best-effort mount lookup so dry-runs still show the GPT backup step.
                mounted_device = findMountedDevice(ctx.allocator, ctx.io, mount_point);
            }
            var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
            defer executor.deinit();
            if (mounted_device) |md| {
                try dispatchDiskBackup(ctx.allocator, &executor, md, ctx.writer);
            }
            try runBalance(ctx.allocator, &executor, balance_action, mount_point, ctx.writer);
        },
    }
}

fn verifyDeviceNotProtected(
    allocator: std.mem.Allocator,
    io: std.Io,
    device_path: []const u8,
    allow_root: bool,
) !void {
    var table = try safety.loadMountTable(allocator, io);
    defer table.deinit(allocator);
    try safety.assertNotProtectedAllowRoot(table.entries, device_path, allow_root);
}

/// Pure mount-table validation shared by live execution and tests. Returns the
/// device backing `mount_point` after verifying it is Btrfs and not a protected
/// target unless `allow_root` is set.
pub fn validateBtrfsMountEntries(
    mounts: []const safety.MountEntry,
    mount_point: []const u8,
    allow_root: bool,
) ![]const u8 {
    const entry = safety.findMountByMountPoint(mounts, mount_point) orelse return error.MountPointNotFound;
    if (std.mem.eql(u8, entry.mount_point, "[SWAP]")) return error.InvalidBtrfsMountPoint;
    if (!std.mem.eql(u8, entry.fs_type, "btrfs")) return error.TargetMountNotBtrfs;

    try safety.assertNotProtectedAllowRoot(mounts, entry.device, allow_root);
    return entry.device;
}

fn verifyBtrfsMountSafe(
    allocator: std.mem.Allocator,
    io: std.Io,
    mount_point: []const u8,
    allow_root: bool,
) ![]u8 {
    var table = try safety.loadMountTable(allocator, io);
    defer table.deinit(allocator);

    const device = try validateBtrfsMountEntries(table.entries, mount_point, allow_root);
    return allocator.dupe(u8, device);
}

fn findMountedDevice(
    allocator: std.mem.Allocator,
    io: std.Io,
    mount_point: []const u8,
) ?[]u8 {
    var table = safety.loadMountTable(allocator, io) catch return null;
    defer table.deinit(allocator);

    const entry = safety.findMountByMountPoint(table.entries, mount_point) orelse return null;
    return allocator.dupe(u8, entry.device) catch null;
}

fn dispatchDiskBackup(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    device_path: []const u8,
    writer: *std.Io.Writer,
) !void {
    const disk_device = safety.diskDeviceForPartition(allocator, device_path) catch return;
    defer allocator.free(disk_device);
    try safety.dispatchGptBackup(allocator, executor, disk_device, safety.nowUnixSeconds(executor.io), writer);
}

/// Prints a structured summary of a parsed `BtrfsFilesystem`.
pub fn printFilesystemShow(fs: btrfs.BtrfsFilesystem, writer: *std.Io.Writer) !void {
    const gib: f64 = 1024.0 * 1024.0 * 1024.0;
    try writer.print("Btrfs Filesystem UUID: {s}\n", .{fs.uuid});
    try writer.print("  Label:         {s}\n", .{fs.label orelse "(none)"});
    try writer.print("  Total Devices: {d}\n", .{fs.total_devices});
    try writer.print("  Total Size:    {d:.2} GiB\n", .{@as(f64, @floatFromInt(fs.totalSizeBytes())) / gib});
    try writer.print("  Total Used:    {d:.2} GiB\n", .{@as(f64, @floatFromInt(fs.totalUsedBytes())) / gib});
    for (fs.devices.items) |dev| {
        try writer.print("    devid {d}: {s} ({d:.2} GiB, used {d:.2} GiB){s}\n", .{
            dev.devid,
            dev.path,
            @as(f64, @floatFromInt(dev.size_bytes)) / gib,
            @as(f64, @floatFromInt(dev.used_bytes)) / gib,
            if (dev.is_missing) " [MISSING]" else "",
        });
    }
}

/// Prints parsed allocation profile usage from `btrfs filesystem usage`.
pub fn printFilesystemUsage(profiles: btrfs.FilesystemProfiles, writer: *std.Io.Writer) !void {
    try printProfileLine("Data", profiles.data, writer);
    try printProfileLine("Metadata", profiles.metadata, writer);
    try printProfileLine("System", profiles.system, writer);
    try printProfileLine("GlobalReserve", profiles.global_reserve, writer);
}

fn printProfileLine(name: []const u8, maybe_usage: ?btrfs.ProfileUsage, writer: *std.Io.Writer) !void {
    const u = maybe_usage orelse return;
    const mib: f64 = 1024.0 * 1024.0;
    try writer.print("  {s} ({s}): {d:.2} MiB / {d:.2} MiB\n", .{
        name,
        @tagName(u.mode),
        @as(f64, @floatFromInt(u.used_bytes)) / mib,
        @as(f64, @floatFromInt(u.total_bytes)) / mib,
    });
}

/// Builds and dispatches `btrfs device add [-f] <device> <mountpoint>`.
pub fn runAdd(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    device_path: []const u8,
    mount_point: []const u8,
    force: bool,
    writer: *std.Io.Writer,
) !void {
    const args = try btrfs.buildDeviceAddArgs(allocator, device_path, mount_point, force);
    defer allocator.free(args);

    if (executor.mode == .dry_run) {
        if (force) {
            try writer.print("[DRY-RUN] btrfs device add -f {s} {s}\n", .{ device_path, mount_point });
        } else {
            try writer.print("[DRY-RUN] btrfs device add {s} {s}\n", .{ device_path, mount_point });
        }
        try writer.print("To execute live, re-run with --dry-run=false\n", .{});
    } else {
        try writer.print("Adding {s} to Btrfs pool at {s}...\n", .{ device_path, mount_point });
    }
    try executor.dispatch(args);
}

/// Builds and dispatches `btrfs device remove <device> <mountpoint>`.
pub fn runRemove(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    device_path: []const u8,
    mount_point: []const u8,
    writer: *std.Io.Writer,
) !void {
    const args = try btrfs.buildDeviceRemoveArgs(allocator, device_path, mount_point);
    defer allocator.free(args);

    if (executor.mode == .dry_run) {
        try writer.print("[DRY-RUN] btrfs device remove {s} {s}\n", .{ device_path, mount_point });
        try writer.print("To execute live, re-run with --dry-run=false\n", .{});
    } else {
        try writer.print("Removing {s} from Btrfs pool at {s}...\n", .{ device_path, mount_point });
    }
    try executor.dispatch(args);
}

/// Builds and dispatches `btrfs balance <action> <mountpoint>`.
pub fn runBalance(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    action: btrfs.BalanceAction,
    mount_point: []const u8,
    writer: *std.Io.Writer,
) !void {
    const args = try btrfs.buildBalanceArgs(allocator, action, mount_point);
    defer allocator.free(args);

    if (executor.mode == .dry_run) {
        try writer.print("[DRY-RUN] btrfs balance {s} {s}\n", .{ action.subcommand(), mount_point });
        try writer.print("To execute live, re-run with --dry-run=false\n", .{});
    } else {
        try writer.print("Running btrfs balance {s} on {s}...\n", .{ action.subcommand(), mount_point });
    }
    try executor.dispatch(args);
}
