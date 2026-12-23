//! OSCraft — CLI Bootloader Detection & Regeneration Command Module
//!
//! Implements `oscraft boot-regen`: scans the ESP for installed bootloaders
//! (GRUB, systemd-boot, Limine, rEFInd) and dispatches the matching
//! regeneration command (dry-run by default).
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const bootloader = @import("../boot/bootloader.zig");
const boot_probe = @import("../boot/probe.zig");
const exec = @import("../system/exec.zig");

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "boot-regen",
        .description = "Detect installed bootloaders on the ESP and regenerate their configuration",
    }, execute);

    try cmd.addFlag(.{
        .name = "esp",
        .shortcut = "e",
        .description = "Path to EFI System Partition mountpoint",
        .type = .String,
        .default_value = .{ .String = "/boot/efi" },
    });

    try cmd.addFlag(.{
        .name = "kind",
        .shortcut = "k",
        .description = "Bootloader: auto, grub, systemd-boot, limine, refind",
        .type = .String,
        .default_value = .{ .String = "auto" },
    });

    try cmd.addFlag(.{
        .name = "grub-config",
        .description = "Optional GRUB config output path (switches from update-grub to grub-mkconfig -o)",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate bootloader regeneration without invoking commands",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    return cmd;
}

/// Validates user-supplied paths before any filesystem probing or command
/// dispatch. Kept pure so validation can be unit tested.
pub fn validatePaths(esp_path: []const u8, grub_config: []const u8) !void {
    if (!std.fs.path.isAbsolute(esp_path)) return error.EspPathMustBeAbsolute;
    if (grub_config.len > 0 and !std.fs.path.isAbsolute(grub_config)) {
        return error.GrubConfigPathMustBeAbsolute;
    }
}

pub fn execute(ctx: zli.CommandContext) !void {
    const esp_path = ctx.flag("esp", []const u8);
    const kind_raw = ctx.flag("kind", []const u8);
    const grub_config = ctx.flag("grub-config", []const u8);
    const dry_run = ctx.flag("dry-run", bool);

    validatePaths(esp_path, grub_config) catch |err| {
        switch (err) {
            error.EspPathMustBeAbsolute => try ctx.writer.print("Error: ESP path must be absolute: {s}\n", .{esp_path}),
            error.GrubConfigPathMustBeAbsolute => try ctx.writer.print("Error: GRUB config path must be absolute: {s}\n", .{grub_config}),
        }
        return err;
    };

    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
    defer executor.deinit();

    var detected: std.ArrayList(bootloader.BootloaderKind) = .empty;
    defer detected.deinit(ctx.allocator);

    if (std.ascii.eqlIgnoreCase(kind_raw, "auto")) {
        const efi_dir = try std.fmt.allocPrint(ctx.allocator, "{s}/EFI", .{esp_path});
        defer ctx.allocator.free(efi_dir);

        const esp_dirs = boot_probe.scanEspSubdirectories(ctx.allocator, ctx.io, efi_dir) catch |err| {
            try ctx.writer.print("Error scanning ESP directory '{s}': {t}\n", .{ efi_dir, err });
            return err;
        };
        defer {
            for (esp_dirs) |d| ctx.allocator.free(d);
            ctx.allocator.free(esp_dirs);
        }

        const kinds = try bootloader.detectFromEspEntries(ctx.allocator, esp_dirs);
        defer ctx.allocator.free(kinds);
        for (kinds) |kind| try detected.append(ctx.allocator, kind);

        if (detected.items.len == 0) {
            try ctx.writer.print("No supported bootloaders detected under {s}.\n", .{efi_dir});
            return;
        }
    } else {
        const kind = bootloader.BootloaderKind.parse(kind_raw) orelse {
            try ctx.writer.print("Error: Unknown bootloader '{s}' (expected auto, grub, systemd-boot, limine, refind).\n", .{kind_raw});
            return error.InvalidBootloaderKind;
        };
        try detected.append(ctx.allocator, kind);
    }

    try ctx.writer.print("Bootloader regeneration ({s}):\n", .{if (dry_run) "DRY-RUN" else "LIVE"});
    for (detected.items) |kind| {
        const plan = bootloader.RegenerationPlan{
            .bootloader = kind,
            .esp_path = esp_path,
            .grub_config_path = if (grub_config.len > 0) grub_config else null,
        };
        try bootloader.runRegenerate(ctx.allocator, &executor, plan, ctx.writer);
    }
}
