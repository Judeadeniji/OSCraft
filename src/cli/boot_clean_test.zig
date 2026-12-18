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
}

test "unit: boot-clean runOrphanCleanup records rm commands in dry-run mode" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [512]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    const orphans = [_][]const u8{ "fedora", "arch" };
    try boot_clean_cmd.runOrphanCleanup(allocator, &executor, "/boot/efi", &orphans, &writer);

    try testing.expectEqual(@as(usize, 2), executor.history.items.len);
    try testing.expectEqualStrings("rm", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("-rf", executor.history.items[0].args[1]);
    try testing.expectEqualStrings("/boot/efi/EFI/fedora", executor.history.items[0].args[2]);
    try testing.expectEqualStrings("/boot/efi/EFI/arch", executor.history.items[1].args[2]);
}
