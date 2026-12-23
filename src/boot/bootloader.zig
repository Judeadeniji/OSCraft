//! OSCraft — Boot Engine: Bootloader Detection & Regeneration
//!
//! Detects installed bootloaders from ESP directory names (GRUB, systemd-boot,
//! Limine, rEFInd) and builds guarded regeneration command arguments
//! (`update-grub`, `grub-mkconfig`, `bootctl update`, `limine-update`,
//! `refind-install`).
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const exec = @import("../system/exec.zig");

pub const BootloaderKind = enum {
    grub,
    systemd_boot,
    limine,
    refind,

    pub fn parse(raw: []const u8) ?BootloaderKind {
        if (std.ascii.eqlIgnoreCase(raw, "grub")) return .grub;
        if (std.ascii.eqlIgnoreCase(raw, "systemd-boot") or std.ascii.eqlIgnoreCase(raw, "systemd_boot") or std.ascii.eqlIgnoreCase(raw, "bootctl")) return .systemd_boot;
        if (std.ascii.eqlIgnoreCase(raw, "limine")) return .limine;
        if (std.ascii.eqlIgnoreCase(raw, "refind")) return .refind;
        return null;
    }

    pub fn displayName(self: BootloaderKind) []const u8 {
        return switch (self) {
            .grub => "GRUB",
            .systemd_boot => "systemd-boot",
            .limine => "Limine",
            .refind => "rEFInd",
        };
    }
};

fn containsIgnoreCase(haystack: []const u8, needle: []const u8) bool {
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        if (std.ascii.eqlIgnoreCase(haystack[i .. i + needle.len], needle)) return true;
    }
    return false;
}

/// Detects bootloaders from EFI directory/file names or relative ESP paths.
/// Returns deduplicated kinds in stable order (grub, systemd-boot, limine, rEFInd).
pub fn detectFromEspEntries(
    allocator: std.mem.Allocator,
    entries: []const []const u8,
) ![]BootloaderKind {
    var found = [_]bool{ false, false, false, false };

    for (entries) |entry| {
        if (containsIgnoreCase(entry, "grub")) {
            found[@backingInt(BootloaderKind.grub)] = true;
        } else if (containsIgnoreCase(entry, "systemd") or containsIgnoreCase(entry, "bootctl")) {
            found[@backingInt(BootloaderKind.systemd_boot)] = true;
        } else if (containsIgnoreCase(entry, "limine")) {
            found[@backingInt(BootloaderKind.limine)] = true;
        } else if (containsIgnoreCase(entry, "refind")) {
            found[@backingInt(BootloaderKind.refind)] = true;
        }
    }

    var result: std.ArrayList(BootloaderKind) = .empty;
    errdefer result.deinit(allocator);
    inline for (.{ BootloaderKind.grub, BootloaderKind.systemd_boot, BootloaderKind.limine, BootloaderKind.refind }) |kind| {
        if (found[@backingInt(kind)]) try result.append(allocator, kind);
    }
    return result.toOwnedSlice(allocator);
}

pub const RegenerationPlan = struct {
    bootloader: BootloaderKind,
    esp_path: []const u8 = "/boot/efi",
    grub_config_path: ?[]const u8 = null,

    /// Builds the command argument vector for regenerating the bootloader config/binary.
    pub fn buildRegenerateArgs(self: RegenerationPlan, allocator: std.mem.Allocator) ![]const []const u8 {
        switch (self.bootloader) {
            .grub => {
                if (self.grub_config_path) |cfg| {
                    if (cfg.len > 0) {
                        return allocator.dupe([]const u8, &.{ "grub-mkconfig", "-o", cfg });
                    }
                }
                return allocator.dupe([]const u8, &.{"update-grub"});
            },
            .systemd_boot => {
                const esp_flag = try std.fmt.allocPrint(allocator, "--esp-path={s}", .{self.esp_path});
                errdefer allocator.free(esp_flag);
                return allocator.dupe([]const u8, &.{ "bootctl", esp_flag, "update" });
            },
            .limine => return allocator.dupe([]const u8, &.{"limine-update"}),
            .refind => return allocator.dupe([]const u8, &.{"refind-install"}),
        }
    }
};

/// Dispatches bootloader regeneration commands through `executor`, honoring
/// dry-run mode (record only) versus live execution.
pub fn runRegenerate(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    plan: RegenerationPlan,
    writer: *std.Io.Writer,
) !void {
    const args = try plan.buildRegenerateArgs(allocator);
    defer {
        if (plan.bootloader == .systemd_boot) allocator.free(args[1]);
        allocator.free(args);
    }

    if (executor.mode == .dry_run) {
        try writer.print("[DRY-RUN] Regenerate {s}: ", .{plan.bootloader.displayName()});
        for (args, 0..) |arg, i| {
            if (i > 0) try writer.print(" ", .{});
            try writer.print("{s}", .{arg});
        }
        try writer.print("\n", .{});
    } else {
        try writer.print("Regenerating {s} configuration on {s}...\n", .{ plan.bootloader.displayName(), plan.esp_path });
    }
    try executor.dispatch(args);
}
