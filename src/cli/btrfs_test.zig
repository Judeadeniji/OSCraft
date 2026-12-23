//! OSCraft — CLI Btrfs Command Tests
//!
//! Verifies `oscraft btrfs` registration, flag definitions, action parsing,
//! and dry-run dispatch for device removal and balance operations.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const btrfs_cmd = @import("btrfs.zig");
const btrfs = @import("../storage/btrfs.zig");
const exec = @import("../system/exec.zig");
const safety = @import("../system/safety.zig");

test "unit: btrfs command registration and flags" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var out_buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    var in_buf: [64]u8 = undefined;
    var reader = std.Io.Reader.fixed(&in_buf);

    const init_options = zli.InitOptions{
        .allocator = allocator,
        .io = testing.io,
        .writer = &writer,
        .reader = &reader,
    };

    const cmd = try btrfs_cmd.register(init_options);
    defer cmd.deinit();

    try testing.expectEqualStrings("btrfs", cmd.cmd_options.name);
    try testing.expect(cmd.flags_by_name.contains("action"));
    try testing.expect(cmd.flags_by_name.contains("mount"));
    try testing.expect(cmd.flags_by_name.contains("device"));
    try testing.expect(cmd.flags_by_name.contains("balance-op"));
    try testing.expect(cmd.flags_by_name.contains("force"));
    try testing.expect(cmd.flags_by_name.contains("allow-root"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
}

test "unit: btrfs mount validation protects root unless allow-root" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const content =
        \\/dev/sda2 / btrfs rw 0 0
        \\/dev/sdb1 /mnt/data btrfs rw 0 0
        \\/dev/sdc1 /mnt/ext4 ext4 rw 0 0
    ;
    const mounts = try safety.parseProcMounts(allocator, content);
    defer allocator.free(mounts);

    try testing.expectError(
        error.ProtectedRootPartition,
        btrfs_cmd.validateBtrfsMountEntries(mounts, "/", false),
    );
    try testing.expectEqualStrings(
        "/dev/sda2",
        try btrfs_cmd.validateBtrfsMountEntries(mounts, "/", true),
    );
    try testing.expectEqualStrings(
        "/dev/sdb1",
        try btrfs_cmd.validateBtrfsMountEntries(mounts, "/mnt/data", false),
    );
    try testing.expectError(
        error.TargetMountNotBtrfs,
        btrfs_cmd.validateBtrfsMountEntries(mounts, "/mnt/ext4", false),
    );
    try testing.expectError(
        error.MountPointNotFound,
        btrfs_cmd.validateBtrfsMountEntries(mounts, "/missing", false),
    );
}

test "unit: btrfs Action.parse and dry-run remove and balance dispatch" {
    const testing = std.testing;
    const allocator = testing.allocator;

    try testing.expectEqual(btrfs_cmd.Action.show, btrfs_cmd.Action.parse("show").?);
    try testing.expectEqual(btrfs_cmd.Action.usage, btrfs_cmd.Action.parse("usage").?);
    try testing.expectEqual(btrfs_cmd.Action.add, btrfs_cmd.Action.parse("add").?);
    try testing.expectEqual(btrfs_cmd.Action.remove, btrfs_cmd.Action.parse("remove").?);
    try testing.expectEqual(btrfs_cmd.Action.balance, btrfs_cmd.Action.parse("balance").?);
    try testing.expect(btrfs_cmd.Action.parse("invalid") == null);

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    try btrfs_cmd.runAdd(allocator, &executor, "/dev/nvme0n1p4", "/", true, &writer);
    try btrfs_cmd.runRemove(allocator, &executor, "/dev/nvme0n1p3", "/", &writer);
    try btrfs_cmd.runBalance(allocator, &executor, .start, "/", &writer);

    try testing.expectEqual(@as(usize, 3), executor.history.items.len);
    try testing.expectEqualStrings("device", executor.history.items[0].args[1]);
    try testing.expectEqualStrings("add", executor.history.items[0].args[2]);
    try testing.expectEqualStrings("-f", executor.history.items[0].args[3]);
    try testing.expectEqualStrings("/dev/nvme0n1p4", executor.history.items[0].args[4]);
    try testing.expectEqualStrings("/", executor.history.items[0].args[5]);
    try testing.expectEqualStrings("device", executor.history.items[1].args[1]);
    try testing.expectEqualStrings("remove", executor.history.items[1].args[2]);
    try testing.expectEqualStrings("/dev/nvme0n1p3", executor.history.items[1].args[3]);
    try testing.expectEqualStrings("balance", executor.history.items[2].args[1]);
    try testing.expectEqualStrings("start", executor.history.items[2].args[2]);
    try testing.expectEqualStrings("/", executor.history.items[2].args[3]);
}

test "unit: btrfs show and usage printers render parsed output" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var fs = btrfs.BtrfsFilesystem{
        .allocator = allocator,
        .label = "os-root",
        .uuid = "11111111-2222-3333-4444-555555555555",
        .total_devices = 1,
        .devices = .empty,
    };
    defer fs.deinit();
    try fs.devices.append(allocator, .{
        .devid = 1,
        .path = "/dev/sda2",
        .size_bytes = 10 * 1024 * 1024 * 1024,
        .used_bytes = 2 * 1024 * 1024 * 1024,
    });

    var out_buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    try btrfs_cmd.printFilesystemShow(fs, &writer);
    const show_text = std.Io.Writer.buffered(&writer);
    try testing.expect(std.mem.indexOf(u8, show_text, "11111111-2222-3333-4444-555555555555") != null);
    try testing.expect(std.mem.indexOf(u8, show_text, "os-root") != null);
    try testing.expect(std.mem.indexOf(u8, show_text, "devid 1: /dev/sda2") != null);

    var usage_buf: [512]u8 = undefined;
    var usage_writer = std.Io.Writer.fixed(&usage_buf);
    try btrfs_cmd.printFilesystemUsage(.{
        .data = .{ .mode = .single, .total_bytes = 4096, .used_bytes = 1024 },
    }, &usage_writer);
    try testing.expect(std.mem.indexOf(u8, std.Io.Writer.buffered(&usage_writer), "Data (single)") != null);
}
