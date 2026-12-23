//! OSCraft — Storage Engine: Online Resize & Blocker Detection Tests
//!
//! Verifies filesystem type parsing, mount-path containment, blocker
//! deduplication/sorting, and ext4/XFS grow argument generation.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const resize = @import("resize.zig");

test "unit: online filesystem parsing and names" {
    const testing = std.testing;
    try testing.expectEqual(resize.OnlineFs.ext4, resize.OnlineFs.parse("ext4").?);
    try testing.expectEqual(resize.OnlineFs.xfs, resize.OnlineFs.parse("xfs").?);
    try testing.expect(resize.OnlineFs.parse("btrfs") == null);
    try testing.expect(resize.OnlineFs.parse("EXT4") == null);
    try testing.expectEqualStrings("ext4", resize.OnlineFs.ext4.name());
    try testing.expectEqualStrings("xfs", resize.OnlineFs.xfs.name());
}

test "unit: mount path containment handles exact and nested paths" {
    const testing = std.testing;
    try testing.expect(resize.isPathWithinMount("/", "/"));
    try testing.expect(resize.isPathWithinMount("/var/log", "/"));
    try testing.expect(resize.isPathWithinMount("/mnt/data", "/mnt/data"));
    try testing.expect(resize.isPathWithinMount("/mnt/data/file.db", "/mnt/data"));
    try testing.expect(resize.isPathWithinMount("/mnt/data/file.db", "/mnt/data/"));
    try testing.expect(!resize.isPathWithinMount("/mnt/database/file", "/mnt/data"));
    try testing.expect(!resize.isPathWithinMount("/mnt/data2", "/mnt/data"));
    try testing.expect(!resize.isPathWithinMount("", "/mnt/data"));
    try testing.expect(!resize.isPathWithinMount("/mnt/data", ""));
}

test "unit: collect blockers filters, deduplicates, and sorts" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const records = [_]resize.OpenPathRecord{
        .{ .pid = 200, .path = "/mnt/data/b", .command = "postgres" },
        .{ .pid = 50, .path = "/mnt/data/a", .command = "bash" },
        .{ .pid = 200, .path = "/mnt/data/c", .command = "postgres" },
        .{ .pid = 10, .path = "/mnt/data2/x", .command = "unrelated" },
        .{ .pid = 75, .path = "/other", .command = "other" },
    };

    const blockers = try resize.collectBlockersFromOpenPaths(allocator, &records, "/mnt/data");
    defer resize.freeBlockers(allocator, blockers);

    try testing.expectEqual(@as(usize, 2), blockers.len);
    try testing.expectEqual(@as(u32, 50), blockers[0].pid);
    try testing.expectEqualStrings("bash", blockers[0].command);
    try testing.expectEqual(@as(u32, 200), blockers[1].pid);
    try testing.expectEqualStrings("postgres", blockers[1].command);
}

test "unit: buildGrowArgs for ext4 and xfs" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const ext4_args = try resize.buildGrowArgs(allocator, .ext4, "/dev/sda2", "/mnt/data");
    defer allocator.free(ext4_args);
    try testing.expectEqual(@as(usize, 2), ext4_args.len);
    try testing.expectEqualStrings("resize2fs", ext4_args[0]);
    try testing.expectEqualStrings("/dev/sda2", ext4_args[1]);

    const xfs_args = try resize.buildGrowArgs(allocator, .xfs, "/dev/sdb1", "/srv");
    defer allocator.free(xfs_args);
    try testing.expectEqual(@as(usize, 2), xfs_args.len);
    try testing.expectEqualStrings("xfs_growfs", xfs_args[0]);
    try testing.expectEqualStrings("/srv", xfs_args[1]);

    try testing.expectError(error.MissingDevicePath, resize.buildGrowArgs(allocator, .ext4, "", "/mnt"));
    try testing.expectError(error.MissingMountPoint, resize.buildGrowArgs(allocator, .xfs, "/dev/sdb1", ""));
}
