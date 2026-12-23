//! OSCraft — CLI Bootloader Regeneration Command Tests
//!
//! Verifies `boot-regen` registration, flag definitions, and defaults.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const boot_regen_cmd = @import("boot_regen.zig");

test "unit: boot-regen command registration and flags" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var out_buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&out_buf);
    var in_buf: [64]u8 = undefined;
    var reader = std.Io.Reader.fixed(&in_buf);

    const cmd = try boot_regen_cmd.register(.{
        .allocator = allocator,
        .io = testing.io,
        .writer = &writer,
        .reader = &reader,
    });
    defer cmd.deinit();

    try testing.expectEqualStrings("boot-regen", cmd.cmd_options.name);
    try testing.expect(cmd.flags_by_name.contains("esp"));
    try testing.expect(cmd.flags_by_name.contains("kind"));
    try testing.expect(cmd.flags_by_name.contains("grub-config"));
    try testing.expect(cmd.flags_by_name.contains("dry-run"));
}

test "unit: boot-regen requires absolute ESP and GRUB config paths" {
    const testing = std.testing;

    try boot_regen_cmd.validatePaths("/boot/efi", "");
    try boot_regen_cmd.validatePaths("/boot/efi", "/boot/grub/grub.cfg");

    try testing.expectError(
        error.EspPathMustBeAbsolute,
        boot_regen_cmd.validatePaths("boot/efi", ""),
    );
    try testing.expectError(
        error.GrubConfigPathMustBeAbsolute,
        boot_regen_cmd.validatePaths("/boot/efi", "grub.cfg"),
    );
}
