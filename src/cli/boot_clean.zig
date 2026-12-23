//! OSCraft — CLI Boot Clean Command Module
//!
//! Implements `oscraft boot-clean`: queries `efibootmgr`, scans the ESP,
//! reports active entries and orphaned EFI directories, and dispatches guarded
//! `rm -rf` cleanup in live mode through SystemExecutor (dry-run by default).
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const efi = @import("../boot/efi.zig");
const boot_probe = @import("../boot/probe.zig");
const exec = @import("../system/exec.zig");

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "boot-clean",
        .description = "Inspect UEFI NVRAM and ESP directories for orphaned boot entries",
    }, execute);

    try cmd.addFlag(.{
        .name = "esp",
        .shortcut = "e",
        .description = "Path to EFI System Partition mountpoint",
        .type = .String,
        .default_value = .{ .String = "/boot/efi" },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate operations without deleting NVRAM entries or EFI files",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    try cmd.addFlag(.{
        .name = "delete-entry",
        .shortcut = "b",
        .description = "Optional 4-digit hex UEFI Boot#### ID to delete via efibootmgr",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "order",
        .shortcut = "o",
        .description = "Optional comma-separated hex boot order to apply (e.g. 0001,0002)",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "force-current",
        .description = "Allow deleting the currently booted UEFI entry (dangerous)",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    return cmd;
}

pub fn execute(ctx: zli.CommandContext) !void {
    const esp_path = ctx.flag("esp", []const u8);
    const dry_run = ctx.flag("dry-run", bool);
    const delete_entry_hex = ctx.flag("delete-entry", []const u8);
    const order_raw = ctx.flag("order", []const u8);
    const force_current = ctx.flag("force-current", bool);

    try ctx.writer.print("Inspecting UEFI NVRAM and ESP directory at '{s}'...\n", .{esp_path});
    if (dry_run) {
        try ctx.writer.print("Execution Mode: DRY-RUN (no files or NVRAM entries will be deleted)\n\n", .{});
    } else {
        try ctx.writer.print("Execution Mode: LIVE (changes will be permanently applied)\n\n", .{});
    }

    // 1. Run efibootmgr to query NVRAM
    const args = [_][]const u8{"efibootmgr"};
    const run_res = std.process.run(ctx.allocator, ctx.io, .{
        .argv = &args,
    }) catch |err| {
        try ctx.writer.print("Error invoking efibootmgr ({t}). Ensure efibootmgr is installed and system supports UEFI.\n", .{err});
        return;
    };
    defer {
        ctx.allocator.free(run_res.stdout);
        ctx.allocator.free(run_res.stderr);
    }

    if (!run_res.term.success()) {
        try ctx.writer.print("efibootmgr returned an error code. Check permissions (requires root for NVRAM access).\n", .{});
        return;
    }

    var bm = efi.BootManager.init(ctx.allocator);
    defer bm.deinit();

    bm.parseOutput(run_res.stdout) catch |err| {
        try ctx.writer.print("Failed to parse efibootmgr output: {t}\n", .{err});
        return;
    };

    try ctx.writer.print("Active Boot Order: ", .{});
    for (bm.boot_order.items, 0..) |slot, i| {
        if (i > 0) try ctx.writer.print(", ", .{});
        try ctx.writer.print("{X:0>4}", .{slot});
    }
    try ctx.writer.print("\n\nRegistered Boot Entries ({d}):\n", .{bm.entries.items.len});
    for (bm.entries.items) |entry| {
        const star = if (entry.is_active) "*" else " ";
        try ctx.writer.print("  Boot{X:0>4}{s} {s} -> {s}\n", .{
            entry.boot_num,
            star,
            entry.title,
            entry.device_path orelse "(no file pointer)",
        });
    }

    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
    defer executor.deinit();

    // Optional NVRAM boot entry deletion
    if (delete_entry_hex.len > 0) {
        const boot_num = std.fmt.parseInt(u16, delete_entry_hex, 16) catch {
            try ctx.writer.print("\nError: Invalid hex boot entry ID '{s}' (expected e.g. 0003).\n", .{delete_entry_hex});
            return error.InvalidBootEntryId;
        };
        try runNvramDelete(ctx.allocator, &executor, bm, boot_num, force_current, ctx.writer);
    }

    // Optional NVRAM boot order rewrite
    if (order_raw.len > 0) {
        const order = efi.parseBootOrder(ctx.allocator, order_raw) catch |err| {
            try ctx.writer.print("\nError: Invalid boot order '{s}': {t}\n", .{ order_raw, err });
            return err;
        };
        defer ctx.allocator.free(order);
        try runNvramReorder(ctx.allocator, &executor, order, ctx.writer);
    }

    // 2. Scan ESP EFI directory
    const efi_dir_path = try std.fmt.allocPrint(ctx.allocator, "{s}/EFI", .{esp_path});
    defer ctx.allocator.free(efi_dir_path);

    const esp_dirs = boot_probe.scanEspSubdirectories(ctx.allocator, ctx.io, efi_dir_path) catch |err| {
        try ctx.writer.print("\nCould not scan ESP directory '{s}': {t}\n", .{ efi_dir_path, err });
        return;
    };
    defer {
        for (esp_dirs) |d| ctx.allocator.free(d);
        ctx.allocator.free(esp_dirs);
    }

    // 3. Detect orphans
    const orphans = efi.detectOrphanEfiDirectories(ctx.allocator, esp_dirs, bm.entries.items) catch |err| {
        try ctx.writer.print("\nFailed to compute orphan directories: {t}\n", .{err});
        return;
    };
    defer ctx.allocator.free(orphans);

    try ctx.writer.print("\nESP Orphan Analysis:\n", .{});
    if (orphans.len == 0) {
        try ctx.writer.print("  No orphaned EFI directories found. ESP is clean.\n", .{});
    } else {
        try ctx.writer.print("  Found {d} orphaned EFI director{s} with no active NVRAM pointer:\n", .{
            orphans.len,
            if (orphans.len == 1) "y" else "ies",
        });
        for (orphans) |orphan| {
            try ctx.writer.print("    - {s}/EFI/{s}\n", .{ esp_path, orphan });
        }

        if (dry_run) {
            try ctx.writer.print("\nSimulated Cleanup Commands:\n", .{});
            _ = try runOrphanCleanup(ctx.allocator, &executor, esp_path, orphans, ctx.writer);
            try ctx.writer.print("\nTo remove orphaned directories, re-run with: oscraft boot-clean --dry-run=false\n", .{});
        } else {
            try ctx.writer.print("\nRemoving orphaned EFI directories...\n", .{});
            const summary = try runOrphanCleanup(ctx.allocator, &executor, esp_path, orphans, ctx.writer);
            try ctx.writer.print("\nESP cleanup finished: {d} succeeded, {d} failed.\n", .{ summary.succeeded, summary.failed });
        }
    }
}

pub const CleanupSummary = struct {
    succeeded: usize,
    failed: usize,
};

/// Builds and dispatches `efibootmgr -b <XXXX> -B` using BootManager safety guardrails.
pub fn runNvramDelete(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    bm: efi.BootManager,
    boot_num: u16,
    force_current: bool,
    writer: *std.Io.Writer,
) !void {
    const del_args = try bm.buildDeleteArgs(allocator, boot_num, force_current);
    defer {
        allocator.free(del_args[2]);
        allocator.free(del_args);
    }

    if (executor.mode == .dry_run) {
        try writer.print("\n[DRY-RUN] efibootmgr -b {s} -B\n", .{del_args[2]});
    } else {
        try writer.print("\nDeleting UEFI NVRAM entry Boot{s}...\n", .{del_args[2]});
    }
    try executor.dispatch(del_args);
}

/// Builds and dispatches `efibootmgr -o <XXXX,YYYY,...>` using BootManager guardrails.
pub fn runNvramReorder(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    order: []const u16,
    writer: *std.Io.Writer,
) !void {
    const reorder_args = try efi.BootManager.buildReorderArgs(allocator, order);
    defer {
        allocator.free(reorder_args[2]);
        allocator.free(reorder_args);
    }

    if (executor.mode == .dry_run) {
        try writer.print("\n[DRY-RUN] efibootmgr -o {s}\n", .{reorder_args[2]});
    } else {
        try writer.print("\nReordering UEFI boot sequence to {s}...\n", .{reorder_args[2]});
    }
    try executor.dispatch(reorder_args);
}

/// Builds and dispatches removal commands for each orphaned EFI directory via `executor`.
/// Continues past individual failures so one protected/busy directory doesn't skip the rest.
pub fn runOrphanCleanup(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    esp_path: []const u8,
    orphans: []const []const u8,
    writer: *std.Io.Writer,
) !CleanupSummary {
    var summary: CleanupSummary = .{ .succeeded = 0, .failed = 0 };

    for (orphans) |orphan| {
        const rm_args = efi.buildRemoveOrphanDirArgs(allocator, esp_path, orphan) catch |err| {
            try writer.print("  Skipping invalid orphan '{s}': {t}\n", .{ orphan, err });
            summary.failed += 1;
            continue;
        };
        defer {
            allocator.free(rm_args[2]);
            allocator.free(rm_args);
        }

        if (executor.mode == .dry_run) {
            try writer.print("  [DRY-RUN] rm -rf {s}\n", .{rm_args[2]});
            try executor.dispatch(rm_args);
            summary.succeeded += 1;
        } else {
            try writer.print("  Removing {s}...\n", .{rm_args[2]});
            executor.dispatch(rm_args) catch |err| {
                try writer.print("  Failed to remove {s}: {t}\n", .{ rm_args[2], err });
                summary.failed += 1;
                continue;
            };
            summary.succeeded += 1;
        }
    }

    return summary;
}
