//! OSCraft — CLI kexec Stage Command Tests
//!
//! Checks kexec-stage flags/arguments and verifies runKexecStage records load
//! and optional jump invocations in dry-run mode.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const kexec_stage_cmd = @import("kexec_stage.zig");
const kexec = @import("../boot/kexec.zig");
const exec = @import("../system/exec.zig");

test "unit: kexec-stage command registration and arguments" {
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

    const cmd = try kexec_stage_cmd.register(init_options);
    defer cmd.deinit();

    try testing.expectEqualStrings("kexec-stage", cmd.cmd_options.name);
    try testing.expect(cmd.flags_by_name.contains("cmdline"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
    try testing.expect(cmd.flags_by_name.contains("execute"));
    try testing.expect(cmd.flags_by_name.contains("unload"));
    try testing.expectEqual(@as(usize, 2), cmd.positional_args.items.len);
    try testing.expectEqualStrings("kernel", cmd.positional_args.items[0].name);
    try testing.expectEqualStrings("initrd", cmd.positional_args.items[1].name);
}

test "unit: kexec-stage runKexecStage records load and optional jump in dry-run mode" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const plan = kexec.KexecStagePlan{
        .kernel_path = "/boot/vmlinuz-linux",
        .initrd_path = "/boot/initramfs-linux.img",
        .cmdline = "toram quiet",
    };

    {
        var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
        defer executor.deinit();

        var out_buf: [512]u8 = undefined;
        var writer = std.Io.Writer.fixed(&out_buf);

        try kexec_stage_cmd.runKexecStage(allocator, &executor, plan, false, &writer);
        try testing.expectEqual(@as(usize, 1), executor.history.items.len);
        try testing.expectEqualStrings("kexec", executor.history.items[0].args[0]);
        try testing.expectEqualStrings("-l", executor.history.items[0].args[1]);
    }

    {
        var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
        defer executor.deinit();

        var out_buf: [512]u8 = undefined;
        var writer = std.Io.Writer.fixed(&out_buf);

        try kexec_stage_cmd.runKexecStage(allocator, &executor, plan, true, &writer);
        try testing.expectEqual(@as(usize, 2), executor.history.items.len);
        try testing.expectEqualStrings("-l", executor.history.items[0].args[1]);
        try testing.expectEqualStrings("-e", executor.history.items[1].args[1]);
    }
}

test "unit: kexec-stage runKexecUnload records kexec -u in dry-run mode" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();

    var out_buf: [256]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);

    try kexec_stage_cmd.runKexecUnload(allocator, &executor, &writer);
    try testing.expectEqual(@as(usize, 1), executor.history.items.len);
    try testing.expectEqualStrings("kexec", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("-u", executor.history.items[0].args[1]);
}
