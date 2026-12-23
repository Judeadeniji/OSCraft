//! OSCraft — System Safety Tests
//!
//! Checks `/proc/mounts` parsing, protected mountpoint classification/errors,
//! and GPT backup filename and dd argument generation.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const safety = @import("safety.zig");
const exec = @import("exec.zig");

test "unit: parse /proc/mounts content and detect mountpoints" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const mock_mounts =
        \\sysfs /sys sysfs rw,nosuid,nodev,noexec,relatime 0 0
        \\proc /proc proc rw,nosuid,nodev,noexec,relatime 0 0
        \\/dev/nvme0n1p2 / btrfs rw,relatime,ssd 0 0
        \\/dev/nvme0n1p1 /boot/efi vfat rw,relatime,fmask=0077 0 0
        \\/dev/nvme0n1p3 none swap sw 0 0
        \\/dev/sda1 /mnt/data ext4 rw,relatime 0 0
    ;

    const entries = try safety.parseProcMounts(allocator, mock_mounts);
    defer allocator.free(entries);

    try testing.expect(entries.len >= 6);

    // Verify root is protected
    try testing.expectError(
        error.ProtectedRootPartition,
        safety.assertNotProtected(entries, "/dev/nvme0n1p2"),
    );

    // Verify ESP is protected
    try testing.expectError(
        error.ProtectedEspPartition,
        safety.assertNotProtected(entries, "/dev/nvme0n1p1"),
    );

    // Verify swap is protected
    try testing.expectError(
        error.ProtectedSwapDevice,
        safety.assertNotProtected(entries, "/dev/nvme0n1p3"),
    );

    // Verify non-system data partition is not flagged as protected
    try safety.assertNotProtected(entries, "/dev/sda1");

    // Verify completely unmounted device is safe
    try safety.assertNotProtected(entries, "/dev/sda3");
}

test "unit: gpt backup plan creates proper filename and dd arguments" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const plan = safety.GptBackupPlan{
        .disk_device = "/dev/nvme0n1",
        .backup_directory = "/var/lib/oscraft/backups",
    };

    const filename = try plan.formatFilename(allocator, 1731384000);
    defer allocator.free(filename);

    try testing.expectEqualStrings("gpt_backup_nvme0n1_1731384000.bin", filename);

    const args = try plan.buildBackupArgs(allocator, "/tmp/backup.bin");
    defer {
        allocator.free(args[1]);
        allocator.free(args[2]);
        allocator.free(args);
    }

    try testing.expectEqual(@as(usize, 5), args.len);
    try testing.expectEqualStrings("dd", args[0]);
    try testing.expectEqualStrings("if=/dev/nvme0n1", args[1]);
    try testing.expectEqualStrings("of=/tmp/backup.bin", args[2]);
    try testing.expectEqualStrings("bs=512", args[3]);
    try testing.expectEqualStrings("count=34", args[4]);

    const target = try plan.targetPath(allocator, 1731384000);
    defer allocator.free(target);
    try testing.expectEqualStrings("/var/lib/oscraft/backups/gpt_backup_nvme0n1_1731384000.bin", target);

    const mkdir_args = try plan.buildMkdirArgs(allocator);
    defer {
        allocator.free(mkdir_args[2]);
        allocator.free(mkdir_args);
    }
    try testing.expectEqualStrings("mkdir", mkdir_args[0]);
    try testing.expectEqualStrings("-p", mkdir_args[1]);
    try testing.expectEqualStrings("/var/lib/oscraft/backups", mkdir_args[2]);
}

test "unit: derive whole-disk device from partition paths" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const cases = [_]struct { input: []const u8, expected: []const u8 }{
        .{ .input = "/dev/sda2", .expected = "/dev/sda" },
        .{ .input = "/dev/vda1", .expected = "/dev/vda" },
        .{ .input = "/dev/nvme0n1p2", .expected = "/dev/nvme0n1" },
        .{ .input = "/dev/nvme0n1", .expected = "/dev/nvme0n1" },
        .{ .input = "/dev/mmcblk0p1", .expected = "/dev/mmcblk0" },
        .{ .input = "/dev/mmcblk0", .expected = "/dev/mmcblk0" },
        .{ .input = "/dev/loop0p1", .expected = "/dev/loop0" },
        .{ .input = "/dev/loop0", .expected = "/dev/loop0" },
        .{ .input = "/dev/sda", .expected = "/dev/sda" },
    };

    for (cases) |case| {
        const derived = try safety.diskDeviceForPartition(allocator, case.input);
        defer allocator.free(derived);
        try testing.expectEqualStrings(case.expected, derived);
    }
}

test "unit: allow-root permits root but still blocks boot, ESP, and swap" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const content =
        \\/dev/sda2 / ext4 rw 0 0
        \\/dev/sda1 /boot ext4 rw 0 0
        \\/dev/sdb1 /boot/efi vfat rw 0 0
        \\/dev/sdc1 [SWAP] swap sw 0 0
    ;
    const entries = try safety.parseProcMounts(allocator, content);
    defer allocator.free(entries);

    try testing.expectError(
        error.ProtectedRootPartition,
        safety.assertNotProtectedAllowRoot(entries, "/dev/sda2", false),
    );
    try safety.assertNotProtectedAllowRoot(entries, "/dev/sda2", true);
    try testing.expectError(
        error.ProtectedBootPartition,
        safety.assertNotProtectedAllowRoot(entries, "/dev/sda1", true),
    );
    try testing.expectError(
        error.ProtectedEspPartition,
        safety.assertNotProtectedAllowRoot(entries, "/dev/sdb1", true),
    );
    try testing.expectError(
        error.ProtectedSwapDevice,
        safety.assertNotProtectedAllowRoot(entries, "/dev/sdc1", true),
    );
}

test "unit: dispatchGptBackup records mkdir and dd in dry-run" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buf);

    try safety.dispatchGptBackup(allocator, &executor, "/dev/sda", 1731384000, &writer);
    try testing.expectEqual(@as(usize, 2), executor.history.items.len);
    try testing.expectEqualStrings("mkdir", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("dd", executor.history.items[1].args[0]);
    try testing.expectEqualStrings("if=/dev/sda", executor.history.items[1].args[1]);
    try testing.expect(std.mem.indexOf(u8, std.Io.Writer.buffered(&writer), "gpt_backup_sda_1731384000.bin") != null);
}
