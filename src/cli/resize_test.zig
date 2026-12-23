//! OSCraft — CLI Online Resize Command Tests
//!
//! Verifies command registration, mount-table target validation guardrails,
//! blocker refusal/override, and dry-run GPT backup + resize command
//! dispatch.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const resize_cmd = @import("resize.zig");
const resize = @import("../storage/resize.zig");
const exec = @import("../system/exec.zig");

test "unit: resize command registration and flags" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var out_buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);
    var in_buf: [64]u8 = undefined;
    var reader = std.Io.Reader.fixed(&in_buf);

    const cmd = try resize_cmd.register(.{
        .allocator = allocator,
        .io = testing.io,
        .writer = &writer,
        .reader = &reader,
    });
    defer cmd.deinit();

    try testing.expectEqualStrings("resize", cmd.cmd_options.name);
    try testing.expect(cmd.flags_by_name.contains("device"));
    try testing.expect(cmd.flags_by_name.contains("mount"));
    try testing.expect(cmd.flags_by_name.contains("fstype"));
    try testing.expect(cmd.flags_by_name.contains("allow-root"));
    try testing.expect(cmd.flags_by_name.contains("force"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
}

test "unit: resize target validation enforces mountpoint, fs, and safety" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const mounts =
        \\/dev/sda2 / ext4 rw,relatime 0 0
        \\/dev/sdb1 /mnt/data xfs rw,relatime 0 0
        \\/dev/sdc1 /boot/efi vfat rw,relatime 0 0
    ;

    try testing.expectError(
        error.ProtectedRootPartition,
        resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sda2", "/", null, false),
    );
    try testing.expectEqual(
        resize.OnlineFs.ext4,
        try resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sda2", "/", .ext4, true),
    );
    try testing.expectEqual(
        resize.OnlineFs.xfs,
        try resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sdb1", "/mnt/data", .xfs, false),
    );

    try testing.expectError(
        error.MountPointNotFound,
        resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sda2", "/missing", null, true),
    );
    try testing.expectError(
        error.DeviceMountMismatch,
        resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sda2", "/mnt/data", null, false),
    );
    try testing.expectError(
        error.FilesystemMismatch,
        resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sdb1", "/mnt/data", .ext4, false),
    );
    try testing.expectError(
        error.ProtectedEspPartition,
        resize_cmd.validateResizeTarget(allocator, mounts, "/dev/sdc1", "/boot/efi", null, true),
    );
}

test "unit: runResize dry-run backs up GPT and dispatches resize2fs/xfs_growfs" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [2048]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    try resize_cmd.runResize(
        allocator,
        &executor,
        .ext4,
        "/dev/nvme0n1p2",
        "/",
        &.{},
        false,
        1731384000,
        &writer,
    );

    try testing.expectEqual(@as(usize, 3), executor.history.items.len);
    try testing.expectEqualStrings("mkdir", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("dd", executor.history.items[1].args[0]);
    try testing.expectEqualStrings("if=/dev/nvme0n1", executor.history.items[1].args[1]);
    try testing.expectEqualStrings("resize2fs", executor.history.items[2].args[0]);
    try testing.expectEqualStrings("/dev/nvme0n1p2", executor.history.items[2].args[1]);
    const text = std.Io.Writer.buffered(&writer);
    try testing.expect(std.mem.indexOf(u8, text, "/dev/nvme0n1p2") != null);

    var xfs_executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer xfs_executor.deinit();
    var xfs_buf: [2048]u8 = undefined;
    var xfs_writer = std.Io.Writer.fixed(&xfs_buf);
    try resize_cmd.runResize(
        allocator,
        &xfs_executor,
        .xfs,
        "/dev/sdb1",
        "/srv",
        &.{},
        false,
        1731384001,
        &xfs_writer,
    );
    try testing.expectEqual(@as(usize, 3), xfs_executor.history.items.len);
    try testing.expectEqualStrings("xfs_growfs", xfs_executor.history.items[2].args[0]);
    try testing.expectEqualStrings("/srv", xfs_executor.history.items[2].args[1]);
}

test "unit: runResize refuses blockers unless force is specified" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    const blockers = [_]resize.Blocker{
        .{ .pid = 123, .command = "postgres" },
    };

    var buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buf);
    try testing.expectError(
        error.BlockersDetected,
        resize_cmd.runResize(allocator, &executor, .ext4, "/dev/sda2", "/mnt/data", &blockers, false, 0, &writer),
    );
    try testing.expectEqual(@as(usize, 0), executor.history.items.len);

    var forced_buf: [2048]u8 = undefined;
    var forced_writer = std.Io.Writer.fixed(&forced_buf);
    try resize_cmd.runResize(allocator, &executor, .ext4, "/dev/sda2", "/mnt/data", &blockers, true, 0, &forced_writer);
    try testing.expectEqual(@as(usize, 3), executor.history.items.len);
}
