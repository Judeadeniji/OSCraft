//! OSCraft — CLI Integrated ISO → kexec Command Tests
//!
//! Verifies `iso-kexec` registration, positional ISO argument, flags, and
//! dry-run defaults.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const iso_kexec_cmd = @import("iso_kexec.zig");

test "unit: iso-kexec command registration and flags" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var out_buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);
    var in_buf: [64]u8 = undefined;
    var reader = std.Io.Reader.fixed(&in_buf);

    const cmd = try iso_kexec_cmd.register(.{
        .allocator = allocator,
        .io = testing.io,
        .writer = &writer,
        .reader = &reader,
    });
    defer cmd.deinit();

    try testing.expectEqualStrings("iso-kexec", cmd.cmd_options.name);
    try testing.expectEqual(@as(usize, 1), cmd.positional_args.items.len);
    try testing.expectEqualStrings("iso", cmd.positional_args.items[0].name);
    try testing.expect(cmd.flags_by_name.contains("cmdline"));
    try testing.expect(cmd.flags_by_name.contains("stage-dir"));
    try testing.expect(cmd.flags_by_name.contains("execute"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
}
