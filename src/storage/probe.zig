//! OSCraft — Storage Engine: Live Disk Probing & Topology Discovery
//!
//! Reads Linux `/sys/block` without root to enumerate physical disks and their
//! partitions, computes sizes from sysfs attributes, and filters virtual
//! devices. Re-exports sfdisk parsing as a fallback and frees Disk allocations.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("disk.zig");
const sfdisk = @import("sfdisk.zig");

const Io = std.Io;

pub const ProbeError = error{
    InvalidDiskDump,
    MissingSectorSize,
    MissingDeviceField,
    PartitionParseFailed,
    SysfsDiskNotFound,
};

/// Filters block device directory names, returning true for real physical drives.
/// Filters out loopback devices, ramdisks, and virtual device mapper nodes.
pub fn isPhysicalDisk(name: []const u8) bool {
    if (std.mem.startsWith(u8, name, "loop")) return false;
    if (std.mem.startsWith(u8, name, "ram")) return false;
    if (std.mem.startsWith(u8, name, "zram")) return false;
    if (std.mem.startsWith(u8, name, "dm-")) return false;
    if (std.mem.startsWith(u8, name, "sr")) return false; // optical drives
    return true;
}

/// Helper to read a number from a sysfs attribute file.
pub fn readSysfsNumber(io: Io, path: []const u8) ?u64 {
    var file = Io.Dir.openFileAbsolute(io, path, .{}) catch return null;
    defer file.close(io);

    var buf: [64]u8 = undefined;
    const n = file.readPositionalAll(io, &buf, 0) catch return null;
    const str = std.mem.trim(u8, buf[0..n], " \r\n\t");
    return std.fmt.parseInt(u64, str, 10) catch null;
}

/// Helper to read a trimmed string from a sysfs attribute file, allocating the result.
pub fn readSysfsString(allocator: std.mem.Allocator, io: Io, path: []const u8) ?[]const u8 {
    var file = Io.Dir.openFileAbsolute(io, path, .{}) catch return null;
    defer file.close(io);

    var buf: [256]u8 = undefined;
    const n = file.readPositionalAll(io, &buf, 0) catch return null;
    const trimmed = std.mem.trim(u8, buf[0..n], " \r\n\t");
    if (trimmed.len == 0) return null;
    return allocator.dupe(u8, trimmed) catch null;
}

/// Reads Linux kernel /sys/block/<disk_name> directly without requiring root permissions.
/// Populates and returns a Disk struct with its partitions discovered from sysfs.
/// Note: Linux sysfs `size` and `start` attributes are always expressed in 512-byte sectors.
pub fn probeFromSysfs(allocator: std.mem.Allocator, io: Io, disk_name_or_path: []const u8) !disk.Disk {
    var raw_name = disk_name_or_path;
    if (std.mem.startsWith(u8, raw_name, "/dev/")) {
        raw_name = raw_name["/dev/".len..];
    }

    const sys_disk_dir_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}", .{raw_name});
    defer allocator.free(sys_disk_dir_path);

    var disk_dir = Io.Dir.openDirAbsolute(io, sys_disk_dir_path, .{ .iterate = true }) catch |err| {
        if (err == error.FileNotFound) return error.SysfsDiskNotFound;
        return err;
    };
    defer disk_dir.close(io);

    // 1. Read total capacity in 512-byte sysfs sectors
    const size_path = try std.fmt.allocPrint(allocator, "{s}/size", .{sys_disk_dir_path});
    defer allocator.free(size_path);
    const total_sectors = readSysfsNumber(io, size_path) orelse 0;

    // 2. Read device model when available
    const model_path = try std.fmt.allocPrint(allocator, "{s}/device/model", .{sys_disk_dir_path});
    defer allocator.free(model_path);
    const maybe_model = readSysfsString(allocator, io, model_path);
    errdefer if (maybe_model) |m| allocator.free(m);

    // 3. Enumerate child partitions in /sys/block/<disk>/
    var partitions_list = std.ArrayListUnmanaged(disk.Partition).empty;
    errdefer {
        for (partitions_list.items) |p| allocator.free(p.node);
        partitions_list.deinit(allocator);
    }

    var iter = disk_dir.iterate();
    while (try iter.next(io)) |entry| {
        if (entry.kind == .directory and std.mem.startsWith(u8, entry.name, raw_name)) {
            const part_start_path = try std.fmt.allocPrint(allocator, "{s}/{s}/start", .{ sys_disk_dir_path, entry.name });
            defer allocator.free(part_start_path);

            const part_size_path = try std.fmt.allocPrint(allocator, "{s}/{s}/size", .{ sys_disk_dir_path, entry.name });
            defer allocator.free(part_size_path);

            const part_num_path = try std.fmt.allocPrint(allocator, "{s}/{s}/partition", .{ sys_disk_dir_path, entry.name });
            defer allocator.free(part_num_path);

            if (readSysfsNumber(io, part_start_path)) |start_sec| {
                if (readSysfsNumber(io, part_size_path)) |size_sec| {
                    if (size_sec > 0) {
                        const node_str = try std.fmt.allocPrint(allocator, "/dev/{s}", .{entry.name});
                        errdefer allocator.free(node_str);
                        const part_name = node_str["/dev/".len..];

                        const real_part_num: u32 = if (readSysfsNumber(io, part_num_path)) |pn|
                            @intCast(pn)
                        else
                            sfdisk.parsePartitionNumber(entry.name) orelse @as(u32, @intCast(partitions_list.items.len + 1));

                        try partitions_list.append(allocator, .{
                            .name = part_name,
                            .node = node_str,
                            .part_num = real_part_num,
                            .start_sector = start_sec,
                            .size_sectors = size_sec,
                            .size_bytes = size_sec * disk.SectorSize,
                        });
                    }
                }
            }
        }
    }

    const dev_node = try std.fmt.allocPrint(allocator, "/dev/{s}", .{raw_name});

    return disk.Disk{
        .allocator = allocator,
        .name = dev_node,
        .node = dev_node,
        .model = maybe_model orelse "Linux Block Device",
        .owns_model = maybe_model != null,
        .sector_size = disk.SectorSize,
        .size_sectors = total_sectors,
        .size_bytes = total_sectors * disk.SectorSize,
        .table_type = .RAW, // Refined from lsblk metadata when available
        .partitions = partitions_list,
        .gaps = .empty,
    };
}

/// Metadata for a single block device or partition as reported by `lsblk -P`.
pub const BlockMetadata = struct {
    name: []const u8,
    table_type: ?disk.PartitionTableType = null,
    fstype: ?[]const u8 = null,
    label: ?[]const u8 = null,
    mountpoint: ?[]const u8 = null,
};

/// Decodes lsblk's `\xNN` / backslash escapes in a quoted value.
fn unescapeLsblkValue(allocator: std.mem.Allocator, raw: []const u8) ![]const u8 {
    if (std.mem.indexOfScalar(u8, raw, '\\') == null) {
        return allocator.dupe(u8, raw);
    }

    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var i: usize = 0;
    while (i < raw.len) {
        if (raw[i] == '\\' and i + 1 < raw.len) {
            if (raw[i + 1] == 'x' and i + 3 < raw.len) {
                const hi = std.fmt.charToDigit(raw[i + 2], 16) catch null;
                const lo = std.fmt.charToDigit(raw[i + 3], 16) catch null;
                if (hi != null and lo != null) {
                    try out.append(allocator, @as(u8, hi.?) * 16 + lo.?);
                    i += 4;
                    continue;
                }
            }
            try out.append(allocator, raw[i + 1]);
            i += 2;
            continue;
        }
        try out.append(allocator, raw[i]);
        i += 1;
    }
    return out.toOwnedSlice(allocator);
}

fn allocOptionalValue(allocator: std.mem.Allocator, raw: ?[]const u8) !?[]const u8 {
    const value = raw orelse return null;
    if (value.len == 0) return null;
    return try unescapeLsblkValue(allocator, value);
}

fn freeMetadataFields(allocator: std.mem.Allocator, meta: *const BlockMetadata) void {
    allocator.free(meta.name);
    if (meta.fstype) |v| allocator.free(v);
    if (meta.label) |v| allocator.free(v);
    if (meta.mountpoint) |v| allocator.free(v);
}

/// Parses one line from `lsblk -P -o NAME,PTTYPE,FSTYPE,LABEL,MOUNTPOINT`.
fn parseLsblkLine(allocator: std.mem.Allocator, line: []const u8) !?BlockMetadata {
    var raw_name: ?[]const u8 = null;
    var raw_ptype: ?[]const u8 = null;
    var raw_fstype: ?[]const u8 = null;
    var raw_label: ?[]const u8 = null;
    var raw_mountpoint: ?[]const u8 = null;

    var i: usize = 0;
    while (i < line.len) {
        while (i < line.len and (line[i] == ' ' or line[i] == '\t')) : (i += 1) {}
        if (i >= line.len) break;

        const key_start = i;
        while (i < line.len and line[i] != '=') : (i += 1) {}
        if (i >= line.len) break;
        const key = line[key_start..i];
        i += 1; // skip '='

        if (i >= line.len or line[i] != '"') {
            while (i < line.len and line[i] != ' ' and line[i] != '\t') : (i += 1) {}
            continue;
        }
        i += 1; // opening quote

        const val_start = i;
        while (i < line.len and line[i] != '"') {
            if (line[i] == '\\' and i + 1 < line.len) i += 1;
            i += 1;
        }
        const raw_val = line[val_start..i];
        if (i < line.len) i += 1; // closing quote

        if (std.mem.eql(u8, key, "NAME")) {
            raw_name = raw_val;
        } else if (std.mem.eql(u8, key, "PTTYPE")) {
            raw_ptype = raw_val;
        } else if (std.mem.eql(u8, key, "FSTYPE")) {
            raw_fstype = raw_val;
        } else if (std.mem.eql(u8, key, "LABEL")) {
            raw_label = raw_val;
        } else if (std.mem.eql(u8, key, "MOUNTPOINT")) {
            raw_mountpoint = raw_val;
        }
    }

    const name_raw = raw_name orelse return null;
    if (name_raw.len == 0) return null;

    const name = try unescapeLsblkValue(allocator, name_raw);
    errdefer allocator.free(name);

    var meta = BlockMetadata{ .name = name };
    errdefer {
        if (meta.fstype) |v| allocator.free(v);
        if (meta.label) |v| allocator.free(v);
        if (meta.mountpoint) |v| allocator.free(v);
    }

    if (raw_ptype) |pt| {
        if (pt.len > 0) {
            const parsed = disk.PartitionTableType.fromSfdiskLabel(pt);
            if (parsed != .RAW) meta.table_type = parsed;
        }
    }
    meta.fstype = try allocOptionalValue(allocator, raw_fstype);
    meta.label = try allocOptionalValue(allocator, raw_label);
    meta.mountpoint = try allocOptionalValue(allocator, raw_mountpoint);

    return meta;
}

/// Parses `lsblk -P` pair output into owned metadata records.
pub fn parseLsblkPairs(allocator: std.mem.Allocator, output: []const u8) ![]BlockMetadata {
    var list: std.ArrayList(BlockMetadata) = .empty;
    errdefer {
        for (list.items) |*meta| freeMetadataFields(allocator, meta);
        list.deinit(allocator);
    }

    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \r\t");
        if (line.len == 0) continue;
        if (try parseLsblkLine(allocator, line)) |meta| {
            try list.append(allocator, meta);
        }
    }

    return list.toOwnedSlice(allocator);
}

/// Frees a slice returned by `parseLsblkPairs`.
pub fn freeBlockMetadataSlice(allocator: std.mem.Allocator, items: []BlockMetadata) void {
    for (items) |*meta| freeMetadataFields(allocator, meta);
    allocator.free(items);
}

/// Applies parsed lsblk metadata to a probed Disk and its partitions.
pub fn applyMetadata(d: *disk.Disk, metadata: []const BlockMetadata) !void {
    const disk_name = if (std.mem.startsWith(u8, d.name, "/dev/"))
        d.name["/dev/".len..]
    else
        d.name;

    for (metadata) |meta| {
        if (std.mem.eql(u8, meta.name, disk_name)) {
            if (meta.table_type) |tt| d.table_type = tt;
            break;
        }
    }

    for (d.partitions.items) |*part| {
        for (metadata) |meta| {
            if (!std.mem.eql(u8, meta.name, part.name)) continue;

            if (part.fstype == null) {
                if (meta.fstype) |v| {
                    part.fstype = try d.allocator.dupe(u8, v);
                    part.owns_fstype = true;
                }
            }
            if (part.label == null) {
                if (meta.label) |v| {
                    part.label = try d.allocator.dupe(u8, v);
                    part.owns_label = true;
                }
            }
            if (part.mountpoint == null) {
                if (meta.mountpoint) |v| {
                    part.mountpoint = try d.allocator.dupe(u8, v);
                    part.owns_mountpoint = true;
                }
            }
            break;
        }
    }
}

fn runLsblk(allocator: std.mem.Allocator, io: Io, device: ?[]const u8) ?[]const u8 {
    const args: []const []const u8 = if (device) |dev|
        &.{ "lsblk", "-P", "-o", "NAME,PTTYPE,FSTYPE,LABEL,MOUNTPOINT", dev }
    else
        &.{ "lsblk", "-P", "-o", "NAME,PTTYPE,FSTYPE,LABEL,MOUNTPOINT" };

    const res = std.process.run(allocator, io, .{ .argv = args }) catch return null;
    allocator.free(res.stderr);
    if (!res.term.success()) {
        allocator.free(res.stdout);
        return null;
    }
    return res.stdout;
}

/// Probes a disk via sysfs and enriches partition filesystems, labels, mountpoints,
/// and the disk partition-table type from `lsblk`. Falls back to sysfs-only data
/// when `lsblk` is unavailable.
pub fn probeWithMetadata(allocator: std.mem.Allocator, io: Io, disk_name_or_path: []const u8) !disk.Disk {
    var d = try probeFromSysfs(allocator, io, disk_name_or_path);
    errdefer freeDisk(&d);

    const output = runLsblk(allocator, io, d.node) orelse return d;
    defer allocator.free(output);

    const metas = parseLsblkPairs(allocator, output) catch return d;
    defer freeBlockMetadataSlice(allocator, metas);

    try applyMetadata(&d, metas);
    return d;
}

/// Scans /sys/block and probes all physical storage disks present on the host system.
pub fn probeAllDisks(allocator: std.mem.Allocator, io: Io) ![]disk.Disk {
    var sys_block = try Io.Dir.openDirAbsolute(io, "/sys/block", .{ .iterate = true });
    defer sys_block.close(io);

    var disks_list: std.ArrayListUnmanaged(disk.Disk) = .empty;
    errdefer {
        for (disks_list.items) |*d| freeDisk(d);
        disks_list.deinit(allocator);
    }

    var iter = sys_block.iterate();
    while (try iter.next(io)) |entry| {
        if (isPhysicalDisk(entry.name)) {
            const d = probeFromSysfs(allocator, io, entry.name) catch continue;
            try disks_list.append(allocator, d);
        }
    }

    return disks_list.toOwnedSlice(allocator);
}

/// Probes all physical disks and applies lsblk metadata in a single lsblk invocation.
pub fn probeAllDisksWithMetadata(allocator: std.mem.Allocator, io: Io) ![]disk.Disk {
    const disks_list = try probeAllDisks(allocator, io);
    errdefer {
        for (disks_list) |*d| freeDisk(d);
        allocator.free(disks_list);
    }

    const output = runLsblk(allocator, io, null) orelse return disks_list;
    defer allocator.free(output);

    const metas = parseLsblkPairs(allocator, output) catch return disks_list;
    defer freeBlockMetadataSlice(allocator, metas);

    for (disks_list) |*d| {
        try applyMetadata(d, metas);
    }
    return disks_list;
}

pub const parseSfdiskDump = sfdisk.parseSfdiskDump;

/// Frees memory allocated by parseSfdiskDump, probeFromSysfs, or probeWithMetadata for Disk.
pub fn freeDisk(d: *disk.Disk) void {
    d.allocator.free(d.node);
    if (d.owns_model) d.allocator.free(d.model);
    for (d.partitions.items) |p| {
        d.allocator.free(p.node);
        if (p.owns_fstype) if (p.fstype) |v| d.allocator.free(v);
        if (p.owns_label) if (p.label) |v| d.allocator.free(v);
        if (p.owns_mountpoint) if (p.mountpoint) |v| d.allocator.free(v);
    }
    d.deinit();
}
