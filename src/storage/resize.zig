//! OSCraft — Storage Engine: Online ext4/XFS Resize & Blocker Detection
//!
//! Plans online filesystem growth (`resize2fs` for ext4, `xfs_growfs` for XFS)
//! and detects processes holding open files inside a target mountpoint by
//! walking `/proc/<pid>/fd` symlinks. All parsers and argument builders are
//! pure and unit-testable.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");

const Io = std.Io;

pub const OnlineFs = enum {
    ext4,
    xfs,

    pub fn parse(raw: []const u8) ?OnlineFs {
        if (std.mem.eql(u8, raw, "ext4")) return .ext4;
        if (std.mem.eql(u8, raw, "xfs")) return .xfs;
        return null;
    }

    pub fn name(self: OnlineFs) []const u8 {
        return switch (self) {
            .ext4 => "ext4",
            .xfs => "xfs",
        };
    }
};

pub const Blocker = struct {
    pid: u32,
    command: []const u8,
};

/// Returns true when `path` is `mount_point` itself or a descendant of it.
pub fn isPathWithinMount(path: []const u8, mount_point: []const u8) bool {
    if (path.len == 0 or mount_point.len == 0) return false;
    if (std.mem.eql(u8, mount_point, "/")) return path[0] == '/';
    const trimmed_mp = std.mem.trimEnd(u8, mount_point, "/");
    const trimmed_path = std.mem.trimEnd(u8, path, "/");
    if (std.mem.eql(u8, trimmed_path, trimmed_mp)) return true;
    if (!std.mem.startsWith(u8, trimmed_path, trimmed_mp)) return false;
    return trimmed_path.len > trimmed_mp.len and trimmed_path[trimmed_mp.len] == '/';
}

/// Input record for pure blocker collection (one open file path for a PID).
pub const OpenPathRecord = struct {
    pid: u32,
    path: []const u8,
    command: []const u8,
};

/// Filters open-path records to blockers inside `mount_point`, deduplicating by PID.
/// Returned blockers own their `command` strings; free with `freeBlockers`.
pub fn collectBlockersFromOpenPaths(
    allocator: std.mem.Allocator,
    records: []const OpenPathRecord,
    mount_point: []const u8,
) ![]Blocker {
    var blockers: std.ArrayList(Blocker) = .empty;
    errdefer {
        for (blockers.items) |b| allocator.free(b.command);
        blockers.deinit(allocator);
    }

    for (records) |rec| {
        if (!isPathWithinMount(rec.path, mount_point)) continue;

        var already_present = false;
        for (blockers.items) |existing| {
            if (existing.pid == rec.pid) {
                already_present = true;
                break;
            }
        }
        if (already_present) continue;

        const command = try allocator.dupe(u8, rec.command);
        errdefer allocator.free(command);
        try blockers.append(allocator, .{ .pid = rec.pid, .command = command });
    }

    std.mem.sort(Blocker, blockers.items, {}, struct {
        fn lessThan(_: void, a: Blocker, b: Blocker) bool {
            return a.pid < b.pid;
        }
    }.lessThan);

    return blockers.toOwnedSlice(allocator);
}

pub fn freeBlockers(allocator: std.mem.Allocator, blockers: []Blocker) void {
    for (blockers) |b| allocator.free(b.command);
    allocator.free(blockers);
}

/// Builds the online grow command:
/// - ext4: `resize2fs <device>`
/// - xfs:  `xfs_growfs <mountpoint>`
pub fn buildGrowArgs(
    allocator: std.mem.Allocator,
    fs: OnlineFs,
    device_path: []const u8,
    mount_point: []const u8,
) ![]const []const u8 {
    return switch (fs) {
        .ext4 => blk: {
            if (device_path.len == 0) return error.MissingDevicePath;
            break :blk allocator.dupe([]const u8, &.{ "resize2fs", device_path });
        },
        .xfs => blk: {
            if (mount_point.len == 0) return error.MissingMountPoint;
            break :blk allocator.dupe([]const u8, &.{ "xfs_growfs", mount_point });
        },
    };
}

fn readProcText(allocator: std.mem.Allocator, io: Io, path: []const u8, max: usize) ?[]u8 {
    var file = Io.Dir.openFileAbsolute(io, path, .{}) catch return null;
    defer file.close(io);

    var buf: [4096]u8 = undefined;
    const cap = @min(buf.len, max);
    const n = file.readPositionalAll(io, buf[0..cap], 0) catch return null;
    return allocator.dupe(u8, buf[0..n]) catch null;
}

fn readProcessCommand(allocator: std.mem.Allocator, io: Io, pid_str: []const u8) []const u8 {
    const comm_path = std.fmt.allocPrint(allocator, "/proc/{s}/comm", .{pid_str}) catch return "unknown";
    defer allocator.free(comm_path);
    if (readProcText(allocator, io, comm_path, 256)) |raw| {
        defer allocator.free(raw);
        const trimmed = std.mem.trim(u8, raw, " \r\n\t");
        if (trimmed.len > 0) {
            return allocator.dupe(u8, trimmed) catch "unknown";
        }
    }

    const cmdline_path = std.fmt.allocPrint(allocator, "/proc/{s}/cmdline", .{pid_str}) catch return "unknown";
    defer allocator.free(cmdline_path);
    if (readProcText(allocator, io, cmdline_path, 512)) |raw| {
        defer allocator.free(raw);
        if (raw.len > 0) {
            for (raw) |*c| {
                if (c.* == 0) c.* = ' ';
            }
            const trimmed = std.mem.trim(u8, raw, " \r\n\t");
            if (trimmed.len > 0) {
                return allocator.dupe(u8, trimmed) catch "unknown";
            }
        }
    }
    return "unknown";
}

/// Live process/handle scan: walks `/proc/<pid>/fd` and reports processes with
/// open files inside `mount_point` (or directly on a device path).
pub fn findMountBlockers(
    allocator: std.mem.Allocator,
    io: Io,
    mount_point: []const u8,
) ![]Blocker {
    var proc_dir = Io.Dir.openDirAbsolute(io, "/proc", .{ .iterate = true }) catch |err| {
        if (err == error.FileNotFound or err == error.AccessDenied) return allocator.alloc(Blocker, 0);
        return err;
    };
    defer proc_dir.close(io);

    const self_pid = std.os.linux.getpid();
    var records: std.ArrayList(OpenPathRecord) = .empty;
    defer {
        for (records.items) |rec| allocator.free(rec.command);
        records.deinit(allocator);
    }
    var owned_paths: std.ArrayList([]u8) = .empty;
    defer {
        for (owned_paths.items) |p| allocator.free(p);
        owned_paths.deinit(allocator);
    }

    var iter = proc_dir.iterate();
    while (iter.next(io) catch null) |entry| {
        if (entry.kind != .directory) continue;
        if (entry.name.len == 0) continue;
        var all_digits = true;
        for (entry.name) |c| {
            if (!std.ascii.isDigit(c)) {
                all_digits = false;
                break;
            }
        }
        if (!all_digits) continue;

        const pid = std.fmt.parseInt(u32, entry.name, 10) catch continue;
        if (@as(std.os.linux.pid_t, @intCast(pid)) == self_pid) continue;

        const fd_dir_path = std.fmt.allocPrint(allocator, "/proc/{s}/fd", .{entry.name}) catch continue;
        defer allocator.free(fd_dir_path);
        var fd_dir = Io.Dir.openDirAbsolute(io, fd_dir_path, .{ .iterate = true }) catch continue;
        defer fd_dir.close(io);

        var command_acquired = false;
        var command: []const u8 = "unknown";

        var fd_iter = fd_dir.iterate();
        while (fd_iter.next(io) catch null) |fd_entry| {
            if (fd_entry.kind != .sym_link and fd_entry.kind != .unknown) {
                // /proc fd links are reported as sym_link, but fall back to readlink anyway.
            }
            const link_path = std.fmt.allocPrint(allocator, "{s}/{s}", .{ fd_dir_path, fd_entry.name }) catch continue;
            defer allocator.free(link_path);

            var link_buf: [4096]u8 = undefined;
            const n = Io.Dir.readLinkAbsolute(io, link_path, &link_buf) catch continue;
            const target = link_buf[0..n];
            if (!isPathWithinMount(target, mount_point)) continue;

            const owned_path = allocator.dupe(u8, target) catch continue;
            try owned_paths.append(allocator, owned_path);

            if (!command_acquired) {
                command = readProcessCommand(allocator, io, entry.name);
                command_acquired = true;
            }
            try records.append(allocator, .{
                .pid = pid,
                .path = owned_path,
                .command = command,
            });
            break; // one open handle per PID is enough to report the blocker
        }
        if (!command_acquired) {
            // No blocker detected for this process; nothing to release.
        }
    }

    return collectBlockersFromOpenPaths(allocator, records.items, mount_point);
}
