//! OSCraft — System Safety & Partition Guardrails
//!
//! Safety guardrails for destructive operations: classifies `/proc/mounts`
//! entries to block root, boot, ESP, and swap targets, and plans GPT header
//! backups with timestamped filenames and `dd` argument vectors.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("../storage/disk.zig");
const exec = @import("exec.zig");

const Io = std.Io;

pub const ProtectedKind = enum {
    root,
    boot,
    esp,
    swap,

    const mount_map = std.StaticStringMap(ProtectedKind).initComptime(.{
        .{ "/", .root },
        .{ "/boot", .boot },
        .{ "/boot/efi", .esp },
        .{ "/efi", .esp },
        .{ "[SWAP]", .swap },
    });

    pub fn classify(entry: MountEntry) ?ProtectedKind {
        if (mount_map.get(entry.mount_point)) |kind| return kind;
        if (disk.FilesystemType.fromString(entry.fs_type) == .swap) return .swap;
        return null;
    }
};

pub const MountEntry = struct {
    device: []const u8,
    mount_point: []const u8,
    fs_type: []const u8,
};

pub const SafetyError = error{
    ProtectedRootPartition,
    ProtectedBootPartition,
    ProtectedEspPartition,
    ProtectedSwapDevice,
};

/// Validates whether a device path is currently critical to system operation.
/// Returns a specific SafetyError if the device is mounted as a protected path.
pub fn assertNotProtected(mounts: []const MountEntry, target_device: []const u8) SafetyError!void {
    for (mounts) |entry| {
        if (!std.mem.eql(u8, entry.device, target_device)) continue;
        if (ProtectedKind.classify(entry)) |kind| {
            return switch (kind) {
                .root => error.ProtectedRootPartition,
                .boot => error.ProtectedBootPartition,
                .esp => error.ProtectedEspPartition,
                .swap => error.ProtectedSwapDevice,
            };
        }
    }
}

/// Loads `/proc/mounts` plus active swap devices from `/proc/swaps` into an
/// owned buffer and parsed mount entries. Entries borrow from `raw`.
pub const MountTable = struct {
    raw: []u8,
    entries: []MountEntry,

    pub fn deinit(self: *MountTable, allocator: std.mem.Allocator) void {
        allocator.free(self.entries);
        allocator.free(self.raw);
    }
};

fn readFileLimited(allocator: std.mem.Allocator, io: Io, path: []const u8, limit: usize) ![]u8 {
    var file = try Io.Dir.openFileAbsolute(io, path, .{});
    defer file.close(io);
    var buf: [4096]u8 = undefined;
    var reader = Io.File.Reader.init(file, io, &buf);
    return reader.interface.allocRemaining(allocator, .limited(limit));
}

/// Reads the live mount table, including swap devices represented as
/// `<device> [SWAP] swap` entries so swap targets are protected.
pub fn loadMountTable(allocator: std.mem.Allocator, io: Io) !MountTable {
    const mounts_content = try readFileLimited(allocator, io, "/proc/mounts", 4 * 1024 * 1024);
    defer allocator.free(mounts_content);

    var combined: std.ArrayList(u8) = .empty;
    errdefer combined.deinit(allocator);
    try combined.appendSlice(allocator, mounts_content);
    if (combined.items.len > 0 and combined.items[combined.items.len - 1] != '\n') {
        try combined.append(allocator, '\n');
    }

    if (readFileLimited(allocator, io, "/proc/swaps", 1024 * 1024)) |swaps| {
        defer allocator.free(swaps);
        var lines = std.mem.splitScalar(u8, swaps, '\n');
        _ = lines.next(); // header
        while (lines.next()) |line| {
            var tokens = std.mem.tokenizeAny(u8, line, " \t\r");
            const device = tokens.next() orelse continue;
            try combined.appendSlice(allocator, device);
            try combined.appendSlice(allocator, " [SWAP] swap 0 0\n");
        }
    } else |_| {}

    const raw = try combined.toOwnedSlice(allocator);
    errdefer allocator.free(raw);
    const entries = try parseProcMounts(allocator, raw);
    return .{ .raw = raw, .entries = entries };
}

/// Allows root (`/`) to be targeted when the caller explicitly opted in, while
/// still refusing boot, ESP, and swap targets.
pub fn assertNotProtectedAllowRoot(
    mounts: []const MountEntry,
    target_device: []const u8,
    allow_root: bool,
) SafetyError!void {
    assertNotProtected(mounts, target_device) catch |err| {
        if (allow_root and err == error.ProtectedRootPartition) return;
        return err;
    };
}

/// Returns the canonical mount entry for a block device, if mounted.
pub fn findMountByDevice(mounts: []const MountEntry, device: []const u8) ?MountEntry {
    for (mounts) |entry| {
        if (std.mem.eql(u8, entry.device, device)) return entry;
    }
    return null;
}

/// Returns the mount entry for a mountpoint, if present.
pub fn findMountByMountPoint(mounts: []const MountEntry, mount_point: []const u8) ?MountEntry {
    for (mounts) |entry| {
        if (std.mem.eql(u8, entry.mount_point, mount_point)) return entry;
    }
    return null;
}

fn allTrailingDigits(name: []const u8, start: usize) bool {
    if (start >= name.len) return false;
    for (name[start..]) |c| {
        if (!std.ascii.isDigit(c)) return false;
    }
    return true;
}

/// Derives the whole-disk block device for a partition path:
/// `/dev/sda2` -> `/dev/sda`, `/dev/nvme0n1p2` -> `/dev/nvme0n1`,
/// `/dev/mmcblk0p1` -> `/dev/mmcblk0`, `/dev/loop0p1` -> `/dev/loop0`.
/// Whole-disk paths (`/dev/sda`, `/dev/nvme0n1`, `/dev/loop0`) are returned as-is.
pub fn diskDeviceForPartition(allocator: std.mem.Allocator, device_path: []const u8) ![]const u8 {
    if (!std.mem.startsWith(u8, device_path, "/dev/")) return allocator.dupe(u8, device_path);
    const name = device_path["/dev/".len..];
    if (name.len == 0) return error.InvalidDevicePath;

    // `p<N>` partition separator: nvme0n1p2, mmcblk0p1, loop0p1.
    if (std.mem.lastIndexOfScalar(u8, name, 'p')) |p_idx| {
        if (p_idx > 0 and std.ascii.isDigit(name[p_idx - 1]) and allTrailingDigits(name, p_idx + 1)) {
            return std.fmt.allocPrint(allocator, "/dev/{s}", .{name[0..p_idx]});
        }
    }

    // Whole-disk devices whose names end in digits: nvme0n1, mmcblk0, loop0,
    // md0, dm-0, ram0, sr0, zram0.
    if (std.mem.startsWith(u8, name, "nvme") or
        std.mem.startsWith(u8, name, "mmcblk") or
        std.mem.startsWith(u8, name, "loop") or
        std.mem.startsWith(u8, name, "md") or
        std.mem.startsWith(u8, name, "dm-") or
        std.mem.startsWith(u8, name, "ram") or
        std.mem.startsWith(u8, name, "sr") or
        std.mem.startsWith(u8, name, "zram"))
    {
        return allocator.dupe(u8, device_path);
    }

    // Classic partition names: sda2, vda1, hda3, xvda2.
    var end = name.len;
    while (end > 0 and std.ascii.isDigit(name[end - 1])) : (end -= 1) {}
    if (end == name.len) return allocator.dupe(u8, device_path);
    if (end == 0) return error.InvalidDevicePath;
    return std.fmt.allocPrint(allocator, "/dev/{s}", .{name[0..end]});
}

/// Parses standard Linux /proc/mounts format into a structured slice of MountEntry.
pub fn parseProcMounts(allocator: std.mem.Allocator, content: []const u8) ![]MountEntry {
    var entries = std.ArrayList(MountEntry).empty;
    errdefer entries.deinit(allocator);

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        const trimmed = std.mem.trim(u8, line, " \r\t");
        if (trimmed.len == 0 or trimmed[0] == '#') continue;

        var tokens = std.mem.tokenizeScalar(u8, trimmed, ' ');
        const dev = tokens.next() orelse continue;
        const mp = tokens.next() orelse continue;
        const fst = tokens.next() orelse continue;

        try entries.append(allocator, .{
            .device = dev,
            .mount_point = mp,
            .fs_type = fst,
        });
    }

    return entries.toOwnedSlice(allocator);
}

/// GPT Header & Partition Table Backup Manager
pub const GptBackupPlan = struct {
    disk_device: []const u8,
    backup_directory: []const u8 = "/var/lib/oscraft/backups",

    /// Formats a clean, deterministic filename for the GPT backup.
    pub fn formatFilename(self: GptBackupPlan, allocator: std.mem.Allocator, timestamp: i64) ![]const u8 {
        // Extract disk basename, e.g. /dev/sda -> sda
        var basename = self.disk_device;
        if (std.mem.lastIndexOfScalar(u8, self.disk_device, '/')) |idx| {
            basename = self.disk_device[idx + 1 ..];
        }

        return std.fmt.allocPrint(allocator, "gpt_backup_{s}_{d}.bin", .{ basename, timestamp });
    }

    /// Builds the dd command arguments to back up primary GPT (LBA 0-33 = 17,408 bytes).
    pub fn buildBackupArgs(
        self: GptBackupPlan,
        allocator: std.mem.Allocator,
        target_path: []const u8,
    ) ![]const []const u8 {
        const if_arg = try std.fmt.allocPrint(allocator, "if={s}", .{self.disk_device});
        errdefer allocator.free(if_arg);

        const of_arg = try std.fmt.allocPrint(allocator, "of={s}", .{target_path});
        errdefer allocator.free(of_arg);

        const args = try allocator.alloc([]const u8, 5);
        args[0] = "dd";
        args[1] = if_arg;
        args[2] = of_arg;
        args[3] = "bs=512";
        args[4] = "count=34";

        return args;
    }

    /// Builds the `mkdir -p <backup_directory>` argument vector.
    pub fn buildMkdirArgs(self: GptBackupPlan, allocator: std.mem.Allocator) ![]const []const u8 {
        const dir = try allocator.dupe(u8, self.backup_directory);
        errdefer allocator.free(dir);

        const args = try allocator.alloc([]const u8, 3);
        args[0] = "mkdir";
        args[1] = "-p";
        args[2] = dir;
        return args;
    }

    /// Builds the full path of the GPT backup file for `timestamp`.
    pub fn targetPath(self: GptBackupPlan, allocator: std.mem.Allocator, timestamp: i64) ![]const u8 {
        const filename = try self.formatFilename(allocator, timestamp);
        defer allocator.free(filename);
        return std.fs.path.join(allocator, &.{ self.backup_directory, filename });
    }
};

/// Returns current Unix time in seconds using the provided I/O implementation.
pub fn nowUnixSeconds(io: Io) i64 {
    return @intCast(@divTrunc(Io.Timestamp.now(io, .real).nanoseconds, std.time.ns_per_s));
}

/// Dispatches a GPT header backup via `mkdir -p` + `dd`. In dry-run mode the
/// two commands are recorded in executor history without running anything.
pub fn dispatchGptBackup(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    disk_device: []const u8,
    timestamp: i64,
    writer: *Io.Writer,
) !void {
    const plan = GptBackupPlan{ .disk_device = disk_device };
    const target_path = try plan.targetPath(allocator, timestamp);
    defer allocator.free(target_path);

    const mkdir_args = try plan.buildMkdirArgs(allocator);
    defer {
        allocator.free(mkdir_args[2]);
        allocator.free(mkdir_args);
    }
    const backup_args = try plan.buildBackupArgs(allocator, target_path);
    defer {
        allocator.free(backup_args[1]);
        allocator.free(backup_args[2]);
        allocator.free(backup_args);
    }

    if (executor.mode == .dry_run) {
        try writer.print("  [DRY-RUN] GPT backup of {s} -> {s}\n", .{ disk_device, target_path });
    } else {
        try writer.print("Backing up GPT headers of {s} to {s}...\n", .{ disk_device, target_path });
    }

    try executor.dispatch(mkdir_args);
    try executor.dispatch(backup_args);
}
