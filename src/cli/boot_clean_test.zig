//! OSCraft — CLI Boot Clean Command Tests
//!
//! Checks flag/command registration and verifies runOrphanCleanup records the
//! exact `rm -rf` invocations during dry-run execution.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const boot_clean_cmd = @import("boot_clean.zig");
const efi = @import("../boot/efi.zig");
const exec = @import("../system/exec.zig");

test "unit: boot-clean command registration and flags" {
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

    const cmd = try boot_clean_cmd.register(init_options);
    defer cmd.deinit();

    try testing.expectEqualStrings("boot-clean", cmd.cmd_options.name);
    try testing.expect(cmd.flags_by_name.contains("esp"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
    try testing.expect(cmd.flags_by_name.contains("delete-entry"));
    try testing.expect(cmd.flags_by_name.contains("order"));
    try testing.expect(cmd.flags_by_name.contains("force-current"));
}

test "unit: boot-clean runOrphanCleanup records rm commands and skips invalid entries" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    const orphans = [_][]const u8{ "fedora", "../evil", "arch" };
    const summary = try boot_clean_cmd.runOrphanCleanup(allocator, &executor, "/boot/efi", &orphans, &writer);

    try testing.expectEqual(@as(usize, 2), summary.succeeded);
    try testing.expectEqual(@as(usize, 1), summary.failed);
    try testing.expectEqual(@as(usize, 2), executor.history.items.len);
    try testing.expectEqualStrings("rm", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("-rf", executor.history.items[0].args[1]);
    try testing.expectEqualStrings("/boot/efi/EFI/fedora", executor.history.items[0].args[2]);
    try testing.expectEqualStrings("/boot/efi/EFI/arch", executor.history.items[1].args[2]);
}

test "unit: boot-clean runNvramDelete protects current boot entry and dispatches delete in dry-run" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var bm = efi.BootManager.init(allocator);
    defer bm.deinit();
    try bm.parseOutput(
        "BootCurrent: 0001\n" ++
            "BootOrder: 0001,0002\n" ++
            "Boot0001* OSCraft\t\\EFI\\oscraft\\grubx64.efi\n" ++
            "Boot0002* OldOS\t\\EFI\\oldos\\grubx64.efi\n",
    );

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    try testing.expectError(
        error.CannotDeleteCurrentBootEntry,
        boot_clean_cmd.runNvramDelete(allocator, &executor, bm, 0x0001, false, &writer),
    );
    try testing.expectEqual(@as(usize, 0), executor.history.items.len);

    try boot_clean_cmd.runNvramDelete(allocator, &executor, bm, 0x0002, false, &writer);
    try testing.expectEqual(@as(usize, 1), executor.history.items.len);
    try testing.expectEqualStrings("efibootmgr", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("-b", executor.history.items[0].args[1]);
    try testing.expectEqualStrings("0002", executor.history.items[0].args[2]);
    try testing.expectEqualStrings("-B", executor.history.items[0].args[3]);
}

test "unit: boot-clean runNvramReorder dispatches efibootmgr -o in dry-run" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    const order = [_]u16{ 0x0002, 0x0001, 0x2001 };
    try boot_clean_cmd.runNvramReorder(allocator, &executor, &order, &writer);

    try testing.expectEqual(@as(usize, 1), executor.history.items.len);
    try testing.expectEqualStrings("efibootmgr", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("-o", executor.history.items[0].args[1]);
    try testing.expectEqualStrings("0002,0001,2001", executor.history.items[0].args[2]);
    try testing.expect(std.mem.indexOf(u8, std.Io.Writer.buffered(&writer), "[DRY-RUN] efibootmgr -o 0002,0001,2001") != null);
}
