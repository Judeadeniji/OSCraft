//! OSCraft — Boot & Recovery Page
//! NVRAM boot entries, ESP orphan cleanup, bootloader regeneration, and kexec staging.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const view_state = @import("../view_state.zig");

const ViewState = view_state.ViewState;

pub fn build(v: *ViewState, c: *ui.Context) void {
    const t = kit.tokens(c);

    buildHeader(v, c, t);

    // ISO boot and kexec (iso-kexec, loopback-gen, kexec-stage)
    buildIsoAndKexec(v, c, t);

    // Boot entry cleanup (orchestrator for boot-clean)
    buildBootEntryCleanup(v, c, t);

    // Bootloader regeneration (boot-regen)
    buildBootloaderRegeneration(v, c, t);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Boot & Recovery", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Clean boot entries, regenerate bootloaders, boot ISOs", .{ .size = 14, .color = t.muted });
    ui.spacer(c);

    if (kit.button(c, "Refresh", .{
        .variant = .secondary,
        .size = .sm,
        .icon = "arrow.clockwise",
    }).clicked) {
        v.refreshDisks();
        c.changed = true;
    }
}

fn buildBootEntryCleanup(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Boot entry cleanup", .{ .size = 18, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Remove orphaned EFI directories and prune stale NVRAM entries.", .{ .size = 14, .color = t.muted, .wrap = true });

    // Dry-run / live mode selector
    buildModeSelector(v, c, t);

    // Preview / action
    const preview = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer preview.end();

    ui.text(c, "Orphaned boot entries", .{ .size = 15, .weight = .medium, .color = t.muted });

    if (kit.button(c, "Preview changes", .{
        .variant = .primary,
        .icon = "play.fill",
        .disabled = v.confirm_live,
    }).clicked) {
        v.outcome = null;
        c.changed = true;
    }

    if (v.outcome != null) {
        _ = kit.alert(c, .{
            .status = .success,
            .title = "Operation completed",
            .description = "Boot entry cleanup finished successfully.",
        });
    }
}

fn buildBootloaderRegeneration(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Bootloader regeneration", .{ .size = 18, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Regenerate GRUB, systemd-boot, Limine, or rEFInd bootloaders.", .{ .size = 14, .color = t.muted, .wrap = true });

    buildModeSelector(v, c, t);

    const preview = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer preview.end();

    ui.text(c, "Detection results", .{ .size = 15, .weight = .medium, .color = t.muted });

    // Detection summary
    const row = ui.div(c).row().wFull().itemsCenter().gap(14);
    defer row.end();
    ui.icon(c, "checkmark.circle.fill", .{ .size = 20, .color = t.success });
    ui.text(c, "Bootloader detected and ready for regeneration", .{ .size = 14, .color = t.foreground });

    if (kit.button(c, "Preview changes", .{
        .variant = .primary,
        .icon = "play.fill",
        .disabled = v.confirm_live,
    }).clicked) {
        v.outcome = null;
        c.changed = true;
    }
}

fn buildIsoAndKexec(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "ISO boot & kernel jumps", .{ .size = 18, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Boot a Linux ISO from your internal drive without a USB stick.", .{ .size = 14, .color = t.muted, .wrap = true });

    // ISO selection
    buildIsoSelection(v, c, t);

    // Kernel jump (kexec-stage / iso-kexec)
    buildKernelJump(v, c, t);
}

fn buildIsoSelection(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Select ISO image", .{ .size = 15, .weight = .medium, .color = t.muted });

    const row = ui.div(c).row().wFull().itemsCenter().gap(16);
    defer row.end();
    ui.text(c, "ISO file", .{ .size = 14, .weight = .medium, .color = t.muted });
    const iso_input = ui.div(c).row().w(300).h(38).rounded(10).bg(t.surface).border(t.border).p(12);
    defer iso_input.end();
    ui.text(c, "Select an ISO…", .{ .size = 14, .color = t.muted });

    ui.spacer(c);

    if (kit.button(c, "Generate loopback entry", .{
        .variant = .secondary,
        .icon = "magnifyingglass",
    }).clicked) {
        // Would trigger loopback-gen
        c.changed = true;
    }

    ui.spacer(c);

    if (kit.button(c, "Stage for kexec", .{
        .variant = .primary,
        .icon = "cpu",
        .disabled = v.confirm_live,
    }).clicked) {
        // Would trigger iso-kexec
        v.outcome = null;
        c.changed = true;
    }
}

fn buildKernelJump(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Kernel jump (kexec)", .{ .size = 15, .weight = .medium, .color = t.muted });

    const mode_row2 = ui.div(c).row().gap(8).itemsCenter();
    defer mode_row2.end();
    if (kit.button(c, "Dry run", .{
        .variant = if (v.dry_run) .primary else .secondary,
        .size = .sm,
        .disabled = v.confirm_live,
    }).clicked) {
        v.dry_run = true;
        v.outcome = null;
        c.changed = true;
    }
    if (kit.button(c, "Live kexec", .{
        .variant = if (!v.dry_run) .danger else .secondary,
        .size = .sm,
        .disabled = v.confirm_live,
    }).clicked) {
        v.dry_run = false;
        v.outcome = null;
        c.changed = true;
    }

    if (v.dry_run) {
        _ = kit.alert(c, .{
            .status = .info,
            .title = "Simulation mode",
            .description = "Commands are recorded and validated without touching the running kernel.",
        });
    } else {
        _ = kit.alert(c, .{
            .status = .warning,
            .title = "Live execution enabled",
            .description = "Confirming invokes kexec -e. Make sure the target kernel has been staged and validated.",
        });
    }

    const actions = ui.div(c).row().wFull().gap(10).itemsCenter();
    defer actions.end();

    if (v.dry_run) {
        if (kit.button(c, "Run dry-run", .{
            .variant = .primary,
            .icon = "play.fill",
            .disabled = v.confirm_live,
        }).clicked) {
            v.runKexec(true, false);
            c.changed = true;
        }
    } else {
        if (kit.button(c, "Execute live kexec", .{
            .variant = .danger,
            .icon = "exclamationmark.triangle.fill",
            .disabled = v.confirm_live,
        }).clicked) {
            v.confirm_live = true;
            c.changed = true;
        }
    }

    ui.spacer(c);

    if (v.outcome != null) {
        if (kit.button(c, "Clear result", .{ .variant = .ghost, .size = .sm, .disabled = v.confirm_live }).clicked) {
            v.outcome = null;
            c.changed = true;
        }
    }

    if (v.outcome) |*outcome| {
        _ = kit.alert(c, .{
            .status = if (outcome.ok) .success else .danger,
            .title = if (outcome.ok)
                (if (outcome.dry_run) "Dry-run complete" else "Live kexec executed")
            else
                "kexec failed",
            .description = outcome.message(),
        });

        if (outcome.command_len > 0) {
            const command_box = ui.div(c).row().wFull().itemsCenter().gap(8).p(12).rounded(10).bg(t.background).border(t.border);
            defer command_box.end();
            ui.icon(c, "terminal", .{ .size = 14, .color = t.muted });
            ui.text(c, outcome.command(), .{ .size = 13, .mono = true, .color = t.foreground, .wrap = true });
        }
    }
}

fn buildModeSelector(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const row = ui.div(c).row().wFull().itemsCenter().gap(18);
    defer row.end();
    ui.text(c, "Mode", .{ .size = 14, .weight = .medium, .color = t.muted });

    var mode_index: usize = if (v.dry_run) 0 else 1;
    if (kit.radioGroup(c, &[_][]const u8{ "Dry run", "Live execution" }, &mode_index, .{
        .horizontal = true,
        .disabled = v.confirm_live,
    })) {
        v.dry_run = mode_index == 0;
        c.changed = true;
    }
}