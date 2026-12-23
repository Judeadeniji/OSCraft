//! OSCraft — Storage Engine: Btrfs Companion Tests
//!
//! Checks human-size parsing, btrfs add/remove argument construction,
//! allocation-mode parsing, and multi-device containment/capacity math.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const btrfs = @import("btrfs.zig");

test "flow: parse human readable size formats" {
    const testing = std.testing;

    // GiB
    const gib = btrfs.parseHumanSize("100.00GiB");
    try testing.expect(gib != null);
    try testing.expectEqual(@as(u64, 100 * 1024 * 1024 * 1024), gib.?);

    // MiB
    const mib = btrfs.parseHumanSize("512MiB");
    try testing.expect(mib != null);
    try testing.expectEqual(@as(u64, 512 * 1024 * 1024), mib.?);

    // KiB
    const kib = btrfs.parseHumanSize("16.00KiB");
    try testing.expect(kib != null);
    try testing.expectEqual(@as(u64, 16 * 1024), kib.?);

    // Bytes
    const b = btrfs.parseHumanSize("4096B");
    try testing.expect(b != null);
    try testing.expectEqual(@as(u64, 4096), b.?);

    // Invalid unit
    const inv = btrfs.parseHumanSize("100Foo");
    try testing.expect(inv == null);

    // Invalid / hazardous numeric inputs
    try testing.expect(btrfs.parseHumanSize("") == null);
    try testing.expect(btrfs.parseHumanSize("GiB") == null);
    try testing.expect(btrfs.parseHumanSize("-10GiB") == null);
    try testing.expect(btrfs.parseHumanSize("NaN") == null);
    try testing.expect(btrfs.parseHumanSize("inf") == null);
    try testing.expect(btrfs.parseHumanSize("999999999TiB") == null);
}

test "flow: build safe btrfs device add command" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const args = try btrfs.buildDeviceAddArgs(allocator, "/dev/nvme0n1p3", "/", true);
    defer allocator.free(args);

    try testing.expectEqual(@as(usize, 6), args.len);
    try testing.expectEqualStrings("btrfs", args[0]);
    try testing.expectEqualStrings("device", args[1]);
    try testing.expectEqualStrings("add", args[2]);
    try testing.expectEqualStrings("-f", args[3]);
    try testing.expectEqualStrings("/dev/nvme0n1p3", args[4]);
    try testing.expectEqualStrings("/", args[5]);
}

test "flow: build safe btrfs device remove command" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const args = try btrfs.buildDeviceRemoveArgs(allocator, "/dev/nvme0n1p3", "/");
    defer allocator.free(args);

    try testing.expectEqual(@as(usize, 5), args.len);
    try testing.expectEqualStrings("btrfs", args[0]);
    try testing.expectEqualStrings("device", args[1]);
    try testing.expectEqualStrings("remove", args[2]);
    try testing.expectEqualStrings("/dev/nvme0n1p3", args[3]);
    try testing.expectEqualStrings("/", args[4]);
}

test "flow: multi-device filesystem containment and total capacity" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var fs = btrfs.BtrfsFilesystem{
        .allocator = allocator,
        .label = "os-root",
        .uuid = "00000000-1111-2222-3333-444444444444",
        .total_devices = 2,
        .devices = .empty,
    };
    defer fs.deinit();

    // Primary device: 100 GB
    try fs.devices.append(allocator, .{
        .devid = 1,
        .path = "/dev/nvme0n1p2",
        .size_bytes = 100 * 1024 * 1024 * 1024,
        .used_bytes = 40 * 1024 * 1024 * 1024,
    });

    // Secondary device: 50 GB
    try fs.devices.append(allocator, .{
        .devid = 2,
        .path = "/dev/nvme0n1p3",
        .size_bytes = 50 * 1024 * 1024 * 1024,
        .used_bytes = 10 * 1024 * 1024 * 1024,
    });

    // Containment verification
    try testing.expect(fs.containsDevice("/dev/nvme0n1p2"));
    try testing.expect(fs.containsDevice("/dev/nvme0n1p3"));
    try testing.expect(!fs.containsDevice("/dev/nvme0n1p4"));

    // Total capacity: 150 GB
    try testing.expectEqual(@as(u64, 150 * 1024 * 1024 * 1024), fs.totalSizeBytes());

    // Total used: 50 GB
    try testing.expectEqual(@as(u64, 50 * 1024 * 1024 * 1024), fs.totalUsedBytes());
}

test "flow: allocation mode parsing" {
    const testing = std.testing;

    try testing.expectEqual(btrfs.AllocationMode.single, btrfs.AllocationMode.parse("single"));
    try testing.expectEqual(btrfs.AllocationMode.dup, btrfs.AllocationMode.parse("DUP"));
    try testing.expectEqual(btrfs.AllocationMode.raid1, btrfs.AllocationMode.parse("RAID1"));
    try testing.expectEqual(btrfs.AllocationMode.unknown, btrfs.AllocationMode.parse("custom_unsupported"));
}

test "flow: parse btrfs filesystem show multi-device output" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const output =
        \\Label: 'os-root'  uuid: 4f9a2c1e-1111-2222-3333-444455556666
        \\    Total devices 2 FS bytes used 48.00GiB
        \\    devid    1 size 100.00GiB used 40.00GiB path /dev/nvme0n1p2
        \\    devid    2 size 50.00GiB used 10.00GiB path /dev/nvme0n1p3
        \\
    ;

    var fs = try btrfs.parseFilesystemShow(allocator, output);
    defer fs.deinit();

    try testing.expectEqualStrings("os-root", fs.label.?);
    try testing.expectEqualStrings("4f9a2c1e-1111-2222-3333-444455556666", fs.uuid);
    try testing.expectEqual(@as(u32, 2), fs.total_devices);
    try testing.expectEqual(@as(usize, 2), fs.devices.items.len);
    try testing.expectEqualStrings("/dev/nvme0n1p2", fs.devices.items[0].path);
    try testing.expectEqual(@as(u64, 100 * 1024 * 1024 * 1024), fs.devices.items[0].size_bytes);
    try testing.expectEqual(@as(u64, 40 * 1024 * 1024 * 1024), fs.devices.items[0].used_bytes);
    try testing.expect(fs.containsDevice("/dev/nvme0n1p3"));
    try testing.expectEqual(@as(u64, 150 * 1024 * 1024 * 1024), fs.totalSizeBytes());
}

test "flow: parse btrfs filesystem show rejects missing header and handles unlabeled/missing devices" {
    const testing = std.testing;
    const allocator = testing.allocator;

    try testing.expectError(
        error.FilesystemNotFound,
        btrfs.parseFilesystemShow(allocator, "no filesystem here\n"),
    );

    const output =
        "Label: none  uuid: 00000000-0000-0000-0000-000000000000\n" ++
        "\tTotal devices 2 FS bytes used 1.00GiB\n" ++
        "\tdevid    1 size 20.00GiB used 1.00GiB path /dev/sda2\n" ++
        "\tdevid    2 size 0.00B used 0.00B path /dev/sdb1 MISSING\n";

    var fs = try btrfs.parseFilesystemShow(allocator, output);
    defer fs.deinit();

    try testing.expect(fs.label == null);
    try testing.expectEqual(@as(usize, 2), fs.devices.items.len);
    try testing.expect(fs.devices.items[1].is_missing);
}

test "flow: parse btrfs filesystem usage profiles" {
    const testing = std.testing;

    const output =
        \\Overall:
        \\    Device size:          107374182400
        \\    Device allocated:           42949672960
        \\    Device unallocated:           64424509440
        \\    Device missing:                  0
        \\    Used:               37580963840
        \\    Free (estimated):           64424509440    (min: 32212254720)
        \\    Data ratio:                   1.00
        \\    Metadata ratio:               2.00
        \\    Global reserve:           536870912    (used: 0)
        \\
        \\Data,single: Size:40000000000, Used:36000000000 (90.00%)
        \\   /dev/nvme0n1p2      40000000000
        \\
        \\Metadata,DUP: Size:2000000000, Used:1000000000 (50.00%)
        \\   /dev/nvme0n1p2      4000000000
        \\
        \\System,DUP: Size:33554432, Used:16384 (0.05%)
        \\   /dev/nvme0n1p2      67108864
        \\
        \\GlobalReserve,single: Size:536870912, Used:0 (0.00%)
        \\   /dev/nvme0n1p2      536870912
        \\
    ;

    const profiles = btrfs.parseFilesystemUsage(output);

    try testing.expect(profiles.data != null);
    try testing.expectEqual(btrfs.AllocationMode.single, profiles.data.?.mode);
    try testing.expectEqual(@as(u64, 40000000000), profiles.data.?.total_bytes);
    try testing.expectEqual(@as(u64, 36000000000), profiles.data.?.used_bytes);

    try testing.expect(profiles.metadata != null);
    try testing.expectEqual(btrfs.AllocationMode.dup, profiles.metadata.?.mode);
    try testing.expectEqual(@as(u64, 2000000000), profiles.metadata.?.total_bytes);
    try testing.expectEqual(@as(u64, 1000000000), profiles.metadata.?.used_bytes);

    try testing.expect(profiles.system != null);
    try testing.expectEqual(@as(u64, 33554432), profiles.system.?.total_bytes);
    try testing.expectEqual(@as(u64, 16384), profiles.system.?.used_bytes);

    try testing.expect(profiles.global_reserve != null);
    try testing.expectEqual(@as(u64, 536870912), profiles.global_reserve.?.total_bytes);
}
