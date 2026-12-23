//! OSCraft — Storage Engine: Live Disk Probing Tests
//!
//! Checks physical/virtual device filtering and sfdisk dump parsing with gap
//! calculation.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const probe = @import("probe.zig");
const disk = @import("disk.zig");

test "unit: filter physical vs virtual block devices" {
    const testing = std.testing;

    try testing.expect(probe.isPhysicalDisk("sda"));
    try testing.expect(probe.isPhysicalDisk("sdb"));
    try testing.expect(probe.isPhysicalDisk("nvme0n1"));
    try testing.expect(probe.isPhysicalDisk("vda"));

    try testing.expect(!probe.isPhysicalDisk("loop0"));
    try testing.expect(!probe.isPhysicalDisk("ram0"));
    try testing.expect(!probe.isPhysicalDisk("zram0"));
    try testing.expect(!probe.isPhysicalDisk("dm-0"));
    try testing.expect(!probe.isPhysicalDisk("sr0"));
}

test "unit: parse sfdisk dump format and calculate real gaps" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const mock_sfdisk_dump =
        \\label: gpt
        \\label-id: 11111111-2222-3333-4444-555555555555
        \\device: /dev/sda
        \\unit: sectors
        \\first-lba: 34
        \\last-lba: 209715166
        \\sector-size: 512
        \\
        \\/dev/sda1 : start=        2048, size=     1048576, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B
        \\/dev/sda2 : start=     1050624, size=    10485760, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4
        \\/dev/sda3 : start=   100000000, size=    50000000, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4
    ;

    var parsed_disk = try probe.parseSfdiskDump(allocator, mock_sfdisk_dump);
    defer probe.freeDisk(&parsed_disk);

    try testing.expectEqualStrings("/dev/sda", parsed_disk.name);
    try testing.expectEqual(@as(usize, 3), parsed_disk.partitions.items.len);

    try testing.expectEqual(@as(u64, 2048), parsed_disk.partitions.items[0].start_sector);
    try testing.expectEqual(@as(u64, 1048576), parsed_disk.partitions.items[0].size_sectors);

    // Calculate unallocated gaps from the parsed disk
    try parsed_disk.calculateGaps();
    const gaps = parsed_disk.gaps.items;

    // Gap between partition 2 and partition 3, and gap after partition 3 up to disk end
    try testing.expect(gaps.len >= 2);
    try testing.expect(gaps[0].start_sector > parsed_disk.partitions.items[1].endSector());
    try testing.expect(gaps[0].end_sector < parsed_disk.partitions.items[2].start_sector);
    try testing.expect(gaps[0].sizeGiB() > 40.0); // ~42 GiB gap
}

test "unit: parse lsblk pairs and enrich disk metadata" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const lsblk_output =
        "NAME=\"sda\" PTTYPE=\"gpt\" FSTYPE=\"\" LABEL=\"\" MOUNTPOINT=\"\"\n" ++
        "NAME=\"sda1\" PTTYPE=\"\" FSTYPE=\"vfat\" LABEL=\"EFI System\" MOUNTPOINT=\"/boot/efi\"\n" ++
        "NAME=\"sda2\" PTTYPE=\"\" FSTYPE=\"btrfs\" LABEL=\"OS Craft Root\" MOUNTPOINT=\"/\"\n" ++
        "NAME=\"sdb1\" PTTYPE=\"\" FSTYPE=\"ext4\" LABEL=\"data\\x20disk\" MOUNTPOINT=\"\"\n";

    const metas = try probe.parseLsblkPairs(allocator, lsblk_output);
    defer probe.freeBlockMetadataSlice(allocator, metas);

    try testing.expectEqual(@as(usize, 4), metas.len);
    try testing.expectEqual(disk.PartitionTableType.GPT, metas[0].table_type.?);
    try testing.expect(metas[0].fstype == null);
    try testing.expectEqualStrings("vfat", metas[1].fstype.?);
    try testing.expectEqualStrings("EFI System", metas[1].label.?);
    try testing.expectEqualStrings("/boot/efi", metas[1].mountpoint.?);
    try testing.expectEqualStrings("OS Craft Root", metas[2].label.?);
    try testing.expectEqualStrings("data disk", metas[3].label.?);
    try testing.expect(metas[3].mountpoint == null);

    const disk_node = try allocator.dupe(u8, "/dev/sda");
    const p1_node = try allocator.dupe(u8, "/dev/sda1");
    const p2_node = try allocator.dupe(u8, "/dev/sda2");

    var d = disk.Disk{
        .allocator = allocator,
        .name = disk_node,
        .node = disk_node,
        .model = "Test Disk",
        .sector_size = 512,
        .size_sectors = 1000,
        .size_bytes = 1000 * 512,
        .table_type = .RAW,
        .partitions = .empty,
        .gaps = .empty,
    };
    defer probe.freeDisk(&d);

    try d.partitions.append(allocator, .{
        .name = "sda1",
        .node = p1_node,
        .part_num = 1,
        .start_sector = 2048,
        .size_sectors = 2048,
        .size_bytes = 2048 * 512,
    });
    try d.partitions.append(allocator, .{
        .name = "sda2",
        .node = p2_node,
        .part_num = 2,
        .start_sector = 4096,
        .size_sectors = 4096,
        .size_bytes = 4096 * 512,
    });

    try probe.applyMetadata(&d, metas);

    try testing.expectEqual(disk.PartitionTableType.GPT, d.table_type);
    try testing.expectEqualStrings("vfat", d.partitions.items[0].fstype.?);
    try testing.expectEqualStrings("EFI System", d.partitions.items[0].label.?);
    try testing.expectEqualStrings("/boot/efi", d.partitions.items[0].mountpoint.?);
    try testing.expectEqualStrings("btrfs", d.partitions.items[1].fstype.?);
    try testing.expectEqualStrings("/", d.partitions.items[1].mountpoint.?);
}

test "unit: parse sfdisk dump preserves table type, real part numbers, and 4Kn sector size" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const mbr_dump =
        \\label: dos
        \\device: /dev/nvme0n1
        \\unit: sectors
        \\sector-size: 4096
        \\last-lba: 524287
        \\
        \\/dev/nvme0n1p1 : start=      256, size=   65536, type=83
        \\/dev/nvme0n1p4 : start=   131072, size=  131072, type=83
    ;

    var parsed = try probe.parseSfdiskDump(allocator, mbr_dump);
    defer probe.freeDisk(&parsed);

    try testing.expectEqual(disk.PartitionTableType.MBR, parsed.table_type);
    try testing.expectEqual(@as(u64, 4096), parsed.sector_size);
    try testing.expectEqual(@as(u64, 256), parsed.alignmentSectors());
    try testing.expectEqual(@as(usize, 2), parsed.partitions.items.len);
    try testing.expectEqual(@as(u32, 1), parsed.partitions.items[0].part_num);
    try testing.expectEqual(@as(u32, 4), parsed.partitions.items[1].part_num);
    try testing.expectEqual(@as(u64, 65536 * 4096), parsed.partitions.items[0].size_bytes);
}
