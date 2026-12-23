//! OSCraft — Storage Engine: sfdisk Dump Parser
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("disk.zig");

/// Extracts the trailing numeric partition index from a device name (e.g. `sda4` -> 4, `nvme0n1p3` -> 3).
pub fn parsePartitionNumber(part_name: []const u8) ?u32 {
    var end = part_name.len;
    while (end > 0 and std.ascii.isDigit(part_name[end - 1])) : (end -= 1) {}
    if (end == part_name.len) return null;
    return std.fmt.parseInt(u32, part_name[end..], 10) catch null;
}

/// Parses the standard Linux `sfdisk -d` output dump format.
/// Returns a fully populated Disk struct with its partitions parsed.
pub fn parseSfdiskDump(allocator: std.mem.Allocator, dump: []const u8) !disk.Disk {
    var device_name: []const u8 = "";
    errdefer if (device_name.len > 0) allocator.free(device_name);

    var table_type: disk.PartitionTableType = .RAW;
    var total_sectors: u64 = 0;
    var sector_size: u64 = 512;

    var partitions_list = std.ArrayListUnmanaged(disk.Partition).empty;
    errdefer {
        for (partitions_list.items) |p| allocator.free(p.node);
        partitions_list.deinit(allocator);
    }

    var lines = std.mem.splitScalar(u8, dump, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \r\t");
        if (line.len == 0) continue;

        if (std.mem.startsWith(u8, line, "label:")) {
            const val = std.mem.trim(u8, line["label:".len..], " \t");
            table_type = disk.PartitionTableType.fromSfdiskLabel(val);
            continue;
        }

        if (std.mem.startsWith(u8, line, "device:")) {
            const val = std.mem.trim(u8, line["device:".len..], " \t");
            if (device_name.len > 0) allocator.free(device_name);
            device_name = try allocator.dupe(u8, val);
            continue;
        }

        if (std.mem.startsWith(u8, line, "sector-size:")) {
            const val = std.mem.trim(u8, line["sector-size:".len..], " \t");
            const parsed = std.fmt.parseInt(u64, val, 10) catch 512;
            sector_size = if (parsed == 0) 512 else parsed;
            continue;
        }

        if (std.mem.startsWith(u8, line, "last-lba:")) {
            const val = std.mem.trim(u8, line["last-lba:".len..], " \t");
            const last_lba = std.fmt.parseInt(u64, val, 10) catch 0;
            if (last_lba > 0) {
                const entry_sectors = (128 * 128 + sector_size - 1) / sector_size;
                total_sectors = last_lba + 2 + entry_sectors;
            }
            continue;
        }

        if (std.mem.indexOfScalar(u8, line, ':')) |colon_idx| {
            const node = std.mem.trim(u8, line[0..colon_idx], " \t");
            if (node.len == 0 or !std.mem.startsWith(u8, node, "/dev/")) continue;

            const rest = line[colon_idx + 1 ..];
            var part_start: u64 = 0;
            var part_size: u64 = 0;

            var tokens = std.mem.splitScalar(u8, rest, ',');
            while (tokens.next()) |token| {
                const trimmed_token = std.mem.trim(u8, token, " \t");
                if (std.mem.startsWith(u8, trimmed_token, "start=")) {
                    const num_str = std.mem.trim(u8, trimmed_token["start=".len..], " \t");
                    part_start = std.fmt.parseInt(u64, num_str, 10) catch 0;
                } else if (std.mem.startsWith(u8, trimmed_token, "size=")) {
                    const num_str = std.mem.trim(u8, trimmed_token["size=".len..], " \t");
                    part_size = std.fmt.parseInt(u64, num_str, 10) catch 0;
                }
            }

            if (part_size > 0) {
                const node_dupe = try allocator.dupe(u8, node);
                errdefer allocator.free(node_dupe);

                var part_name = node_dupe;
                if (std.mem.lastIndexOfScalar(u8, node_dupe, '/')) |idx| {
                    part_name = node_dupe[idx + 1 ..];
                }

                const part_num = parsePartitionNumber(part_name) orelse @as(u32, @intCast(partitions_list.items.len + 1));

                try partitions_list.append(allocator, .{
                    .name = part_name,
                    .node = node_dupe,
                    .part_num = part_num,
                    .start_sector = part_start,
                    .size_sectors = part_size,
                    .size_bytes = part_size * sector_size,
                });
            }
        }
    }

    if (device_name.len == 0) {
        device_name = try allocator.dupe(u8, "/dev/unknown");
    }

    return disk.Disk{
        .allocator = allocator,
        .name = device_name,
        .node = device_name,
        .model = "Generic Storage Device",
        .sector_size = sector_size,
        .size_sectors = total_sectors,
        .size_bytes = total_sectors * sector_size,
        .table_type = table_type,
        .partitions = partitions_list,
        .gaps = .empty,
    };
}
