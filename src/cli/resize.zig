//! OSCraft — CLI Online Filesystem Resize Command Module
//!
//! Implements `oscraft resize`: validates that a target block device is mounted
//! at the expected mountpoint as ext4/XFS, checks safety guardrails and open
//! process handles, backs up GPT headers, and dispatches `resize2fs` or
//! `xfs_growfs` (dry-run by default).
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const resize = @import("../storage/resize.zig");
const safety = @import("../system/safety.zig");
const exec = @import("../system/exec.zig");

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "resize",
        .description = "Grow ext4 or XFS online from available block-device space",
    }, execute);

    try cmd.addFlag(.{
        .name = "device",
        .shortcut = "d",
        .description = "Mounted block device backing the filesystem (e.g. /dev/sda2)",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "mount",
        .shortcut = "m",
        .description = "Mountpoint of the online filesystem",
        .type = .String,
        .default_value = .{ .String = "/" },
    });

    try cmd.addFlag(.{
        .name = "fstype",
        .shortcut = "f",
        .description = "Filesystem type: auto, ext4, xfs",
        .type = .String,
        .default_value = .{ .String = "auto" },
    });

    try cmd.addFlag(.{
        .name = "allow-root",
        .description = "Allow online growth of the root filesystem mounted at /",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "force",
        .shortcut = "F",
        .description = "Proceed even when processes have open files on the target mount",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate resize operations without modifying filesystems",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    return cmd;
}

pub fn execute(ctx: zli.CommandContext) !void {
    const device_raw = ctx.flag("device", []const u8);
    const mount_point = ctx.flag("mount", []const u8);
    const fstype_raw = ctx.flag("fstype", []const u8);
    const allow_root = ctx.flag("allow-root", bool);
    const force = ctx.flag("force", bool);
    const dry_run = ctx.flag("dry-run", bool);

    if (device_raw.len == 0) {
        try ctx.writer.print("Error: --device=<path> is required (e.g. --device=/dev/sda2).\n", .{});
        return error.MissingDeviceArgument;
    }

    const device_path = if (std.mem.startsWith(u8, device_raw, "/dev/"))
        device_raw
    else
        try std.fmt.allocPrint(ctx.allocator, "/dev/{s}", .{device_raw});
    defer if (!std.mem.startsWith(u8, device_raw, "/dev/")) ctx.allocator.free(device_path);

    var fstype_override: ?resize.OnlineFs = null;
    if (!std.mem.eql(u8, fstype_raw, "auto")) {
        fstype_override = resize.OnlineFs.parse(fstype_raw) orelse {
            try ctx.writer.print("Error: Unsupported filesystem '{s}' (expected auto, ext4, or xfs).\n", .{fstype_raw});
            return error.UnsupportedFilesystem;
        };
    }

    var mounts_table = safety.loadMountTable(ctx.allocator, ctx.io) catch |err| {
        try ctx.writer.print("Error: Unable to read mount table: {t}\n", .{err});
        return err;
    };
    defer mounts_table.deinit(ctx.allocator);

    const fs_kind = validateResizeTargetEntries(
        mounts_table.entries,
        device_path,
        mount_point,
        fstype_override,
        allow_root,
    ) catch |err| {
        try ctx.writer.print("Resize safety/target validation failed: {t}\n", .{err});
        return err;
    };

    const blockers = resize.findMountBlockers(ctx.allocator, ctx.io, mount_point) catch |err| {
        try ctx.writer.print("Warning: blocker scan failed ({t}); treating as unknown.\n", .{err});
        return err;
    };
    defer resize.freeBlockers(ctx.allocator, blockers);

    if (blockers.len > 0) {
        try ctx.writer.print("Detected {d} process(es) with open handles on {s}:\n", .{ blockers.len, mount_point });
        for (blockers) |b| {
            try ctx.writer.print("  PID {d}: {s}\n", .{ b.pid, b.command });
        }
        if (!force) {
            try ctx.writer.print("Error: Refusing online resize while blockers exist. Close them or pass --force.\n", .{});
            return error.BlockersDetected;
        }
        try ctx.writer.print("Warning: --force specified; continuing with blockers present.\n", .{});
    }

    const timestamp = safety.nowUnixSeconds(ctx.io);
    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
    defer executor.deinit();

    try runResize(
        ctx.allocator,
        &executor,
        fs_kind,
        device_path,
        mount_point,
        blockers,
        force,
        timestamp,
        ctx.writer,
    );
}

/// Pure mount-table validation: mountpoint exists, device matches, fs is
/// ext4/xfs, override agrees, and safety guardrails allow the target.
pub fn validateResizeTarget(
    allocator: std.mem.Allocator,
    mounts_content: []const u8,
    device_path: []const u8,
    mount_point: []const u8,
    fstype_override: ?resize.OnlineFs,
    allow_root: bool,
) !resize.OnlineFs {
    const mounts = try safety.parseProcMounts(allocator, mounts_content);
    defer allocator.free(mounts);
    return validateResizeTargetEntries(mounts, device_path, mount_point, fstype_override, allow_root);
}

pub fn validateResizeTargetEntries(
    mounts: []const safety.MountEntry,
    device_path: []const u8,
    mount_point: []const u8,
    fstype_override: ?resize.OnlineFs,
    allow_root: bool,
) !resize.OnlineFs {
    const entry = safety.findMountByMountPoint(mounts, mount_point) orelse return error.MountPointNotFound;
    if (!std.mem.eql(u8, entry.device, device_path)) return error.DeviceMountMismatch;

    try safety.assertNotProtectedAllowRoot(mounts, device_path, allow_root);

    const mounted_fs = resize.OnlineFs.parse(entry.fs_type) orelse return error.UnsupportedFilesystem;
    if (fstype_override) |requested| {
        if (requested != mounted_fs) return error.FilesystemMismatch;
    }

    return mounted_fs;
}

/// Dispatches GPT backup and the online resize command. Refuses blockers unless
/// `force` is set. Kept separate from execute() for deterministic tests.
pub fn runResize(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    fs_kind: resize.OnlineFs,
    device_path: []const u8,
    mount_point: []const u8,
    blockers: []const resize.Blocker,
    force: bool,
    timestamp: i64,
    writer: *std.Io.Writer,
) !void {
    if (blockers.len > 0) {
        for (blockers) |b| {
            try writer.print("  Blocker PID {d}: {s}\n", .{ b.pid, b.command });
        }
        if (!force) return error.BlockersDetected;
    }

    if (safety.diskDeviceForPartition(allocator, device_path)) |disk_device| {
        defer allocator.free(disk_device);
        try safety.dispatchGptBackup(allocator, executor, disk_device, timestamp, writer);
    } else |_| {}

    const args = try resize.buildGrowArgs(allocator, fs_kind, device_path, mount_point);
    defer allocator.free(args);

    if (executor.mode == .dry_run) {
        try writer.print("[DRY-RUN] {s} ({s} at {s})\n", .{ fs_kind.name(), device_path, mount_point });
    } else {
        try writer.print("Growing {s} filesystem on {s} at {s}...\n", .{ fs_kind.name(), device_path, mount_point });
    }
    try executor.dispatch(args);
}
