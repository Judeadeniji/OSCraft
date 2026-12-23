//! OSCraft — Boot Engine: Bootloader Detection & Regeneration Tests
//!
//! Checks bootloader kind parsing, ESP-entry detection/deduplication,
//! regeneration command construction for GRUB/systemd-boot/Limine/rEFInd,
//! and dry-run command dispatch.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const bootloader = @import("bootloader.zig");
const exec = @import("../system/exec.zig");

test "unit: bootloader kind parsing and display names" {
    const testing = std.testing;
    try testing.expectEqual(bootloader.BootloaderKind.grub, bootloader.BootloaderKind.parse("grub").?);
    try testing.expectEqual(bootloader.BootloaderKind.systemd_boot, bootloader.BootloaderKind.parse("systemd-boot").?);
    try testing.expectEqual(bootloader.BootloaderKind.systemd_boot, bootloader.BootloaderKind.parse("bootctl").?);
    try testing.expectEqual(bootloader.BootloaderKind.limine, bootloader.BootloaderKind.parse("LIMINE").?);
    try testing.expectEqual(bootloader.BootloaderKind.refind, bootloader.BootloaderKind.parse("refind").?);
    try testing.expect(bootloader.BootloaderKind.parse("unknown") == null);
    try testing.expectEqualStrings("GRUB", bootloader.BootloaderKind.grub.displayName());
    try testing.expectEqualStrings("systemd-boot", bootloader.BootloaderKind.systemd_boot.displayName());
}

test "unit: detect bootloaders from ESP directory names" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const entries = [_][]const u8{
        "Microsoft",
        "GRUB",
        "systemd",
        "refind",
        "grub",
        "Limine",
    };
    const kinds = try bootloader.detectFromEspEntries(allocator, &entries);
    defer allocator.free(kinds);

    try testing.expectEqual(@as(usize, 4), kinds.len);
    try testing.expectEqual(bootloader.BootloaderKind.grub, kinds[0]);
    try testing.expectEqual(bootloader.BootloaderKind.systemd_boot, kinds[1]);
    try testing.expectEqual(bootloader.BootloaderKind.limine, kinds[2]);
    try testing.expectEqual(bootloader.BootloaderKind.refind, kinds[3]);

    const none = try bootloader.detectFromEspEntries(allocator, &.{"Microsoft"});
    defer allocator.free(none);
    try testing.expectEqual(@as(usize, 0), none.len);
}

test "unit: regeneration command construction per bootloader" {
    const testing = std.testing;
    const allocator = testing.allocator;

    {
        const plan = bootloader.RegenerationPlan{ .bootloader = .grub };
        const args = try plan.buildRegenerateArgs(allocator);
        defer allocator.free(args);
        try testing.expectEqual(@as(usize, 1), args.len);
        try testing.expectEqualStrings("update-grub", args[0]);
    }
    {
        const plan = bootloader.RegenerationPlan{ .bootloader = .grub, .grub_config_path = "/boot/grub/grub.cfg" };
        const args = try plan.buildRegenerateArgs(allocator);
        defer allocator.free(args);
        try testing.expectEqual(@as(usize, 3), args.len);
        try testing.expectEqualStrings("grub-mkconfig", args[0]);
        try testing.expectEqualStrings("-o", args[1]);
        try testing.expectEqualStrings("/boot/grub/grub.cfg", args[2]);
    }
    {
        const plan = bootloader.RegenerationPlan{ .bootloader = .systemd_boot, .esp_path = "/efi" };
        const args = try plan.buildRegenerateArgs(allocator);
        defer {
            allocator.free(args[1]);
            allocator.free(args);
        }
        try testing.expectEqual(@as(usize, 3), args.len);
        try testing.expectEqualStrings("bootctl", args[0]);
        try testing.expectEqualStrings("--esp-path=/efi", args[1]);
        try testing.expectEqualStrings("update", args[2]);
    }
    {
        const plan = bootloader.RegenerationPlan{ .bootloader = .limine };
        const args = try plan.buildRegenerateArgs(allocator);
        defer allocator.free(args);
        try testing.expectEqualStrings("limine-update", args[0]);
    }
    {
        const plan = bootloader.RegenerationPlan{ .bootloader = .refind };
        const args = try plan.buildRegenerateArgs(allocator);
        defer allocator.free(args);
        try testing.expectEqualStrings("refind-install", args[0]);
    }
}

test "unit: runRegenerate dry-run records commands" {
    const testing = std.testing;
    const allocator = testing.allocator;

    var executor = exec.SystemExecutor.init(allocator, testing.io, .dry_run);
    defer executor.deinit();
    var buf: [1024]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buf);

    try bootloader.runRegenerate(allocator, &executor, .{
        .bootloader = .systemd_boot,
        .esp_path = "/boot/efi",
    }, &writer);
    try bootloader.runRegenerate(allocator, &executor, .{ .bootloader = .refind }, &writer);

    try testing.expectEqual(@as(usize, 2), executor.history.items.len);
    try testing.expectEqualStrings("bootctl", executor.history.items[0].args[0]);
    try testing.expectEqualStrings("refind-install", executor.history.items[1].args[0]);
    const text = std.Io.Writer.buffered(&writer);
    try testing.expect(std.mem.indexOf(u8, text, "[DRY-RUN]") != null);
}
