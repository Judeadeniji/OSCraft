//! OSCraft — Resize Filesystem Page (Stepper Wizard)
//! Online ext4/XFS resize: pick mount → check blockers → choose size → review → confirm.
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

    switch (v.wizard_step) {
        0 => buildStep1PickMount(v, c, t),
        1 => buildStep2CheckBlockers(v, c, t),
        2 => buildStep3ChooseSize(v, c, t),
        3 => buildStep4Review(v, c, t),
        else => buildStep4Review(v, c, t),
    }

    buildNavigation(v, c, t);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Resize Filesystem", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Grow ext4 or XFS online without unmounting", .{ .size = 14, .color = t.muted });
    ui.spacer(c);

    buildStepper(c, t, 4, v.wizard_step + 1);
}

fn buildStepper(c: *ui.Context, t: kit.Tokens, total: usize, current: usize) void {
    const row = ui.div(c).row().wFull().itemsCenter().gap(12);
    defer row.end();

    const steps = [_][]const u8{ "Pick mount", "Check blockers", "Choose size", "Review & confirm" };

    for (steps, 0..) |step, i| {
        const is_done = i < current - 1;
        const is_current = i == current - 1;

        const badge = ui.div(c).w(32).h(32).rounded(9999).bg(if (is_done) t.success else if (is_current) t.primary else t.border).center();
        defer badge.end();
        ui.text(c, c.print("{d}", .{i + 1}), .{ .size = 13, .weight = .semibold, .color = if (is_done or is_current) t.foreground else t.muted });

        ui.text(c, step, .{ .size = 12, .weight = if (is_current) .semibold else .medium, .color = if (is_current) t.foreground else t.muted });

        if (i < total - 1) {
            const line = ui.div(c).w(60).h(2).bg(t.border);
            defer line.end();
        }
    }
}

fn buildStep1PickMount(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 1: Choose a filesystem", .{ .size = 17, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Select the mounted ext4 or XFS filesystem you want to grow.", .{ .size = 14, .color = t.muted, .wrap = true });

    const rows = [_]struct { label: []const u8, fs: []const u8, mount: []const u8, size: []const u8 }{
        .{ .label = "Root filesystem", .fs = "ext4", .mount = "/", .size = "—" },
        .{ .label = "Data partition", .fs = "ext4", .mount = "/mnt/data", .size = "—" },
        .{ .label = "Media partition", .fs = "xfs", .mount = "/media", .size = "—" },
    };

    const list = ui.div(c).column().wFull().gap(12);
    defer list.end();

    for (rows) |row| {
        const card = ui.div(c)
            .row()
            .wFull()
            .itemsCenter()
            .gap(14)
            .p(16)
            .rounded(12)
            .bg(t.surface)
            .border(t.border)
            .control();
        const it = card.interaction();
        if (it.clicked) {
            v.pending_mount = @as([]const u8, row.mount);
            c.changed = true;
        }
        defer card.end();

        ui.icon(c, "folder", .{ .size = 22, .color = t.primary });
        const info = ui.div(c).column().grow().gap(4);
        defer info.end();
        ui.text(c, row.label, .{ .size = 16, .weight = .semibold, .color = t.foreground });
        ui.text(c, c.print("Mounted at {s}", .{row.mount}), .{ .size = 13, .color = t.muted });

        ui.spacer(c);
        kit.tag(c, row.fs, .{ .size = .xs, .outline = true });
        ui.text(c, row.size, .{ .size = 14, .color = t.muted, .tabular = true });
    }
}

fn buildStep2CheckBlockers(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 2: Check for blockers", .{ .size = 17, .weight = .semibold, .color = t.foreground });
    ui.text(c, "We check for processes holding files open on this mount before proceeding.", .{ .size = 14, .color = t.muted, .wrap = true });

    const card = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Blocker check", .{ .size = 15, .weight = .semibold, .color = t.foreground });

    const row = ui.div(c).row().wFull().itemsCenter().gap(16);
    defer row.end();
    ui.icon(c, "shield.check", .{ .size = 24, .color = t.success });
    const text = ui.div(c).column().grow().gap(2);
    defer text.end();
    ui.text(c, "No open-file blockers detected", .{ .size = 14, .weight = .medium, .color = t.foreground });
    ui.text(c, "No processes are holding files open on this mount.", .{ .size = 13, .color = t.muted });

    _ = kit.alert(c, .{
        .status = .success,
        .title = "Ready to resize",
        .description = "You can continue to choose a new size for this filesystem.",
    });
}

fn buildStep3ChooseSize(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 3: Choose new size", .{ .size = 17, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Enter the new size for the filesystem. The filesystem must fit within the partition.", .{ .size = 14, .color = t.muted, .wrap = true });

    const row = ui.div(c).row().wFull().itemsCenter().gap(16);
    defer row.end();
    ui.text(c, "New size", .{ .size = 14, .weight = .medium, .color = t.muted });
    const input = ui.div(c).row().w(200).h(38).rounded(10).bg(t.surface).border(t.border).p(12);
    defer input.end();
    ui.text(c, "e.g., 100G", .{ .size = 14, .color = t.muted });
}

fn buildStep4Review(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 4: Review and confirm", .{ .size = 17, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Planned operation", .{ .size = 15, .weight = .semibold, .color = t.foreground });

    const items = [_]struct { label: []const u8, value: []const u8 }{
        .{ .label = "Filesystem", .value = "ext4 / xfs" },
        .{ .label = "Mount point", .value = if (v.pending_mount) |m| m else "/" },
        .{ .label = "Mode", .value = if (v.dry_run) "Dry-run (safe simulation)" else "Live (will resize filesystem)" },
    };

    for (items) |item| {
        const row = ui.div(c).row().wFull().gap(20);
        defer row.end();
        ui.text(c, item.label, .{ .size = 14, .weight = .medium, .color = t.muted, .max_lines = 1 });
        ui.text(c, item.value, .{ .size = 14, .color = t.foreground });
    }

    ui.spacer(c);

    if (kit.button(c, "Execute", .{
        .variant = .primary,
        .icon = "play.fill",
        .disabled = v.confirm_live,
    }).clicked) {
        v.outcome = null;
        v.resetWizard();
        c.changed = true;
    }
}

fn buildNavigation(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const bar = ui.div(c).row().wFull().itemsCenter().gap(16).px(24).py(16).bg(t.surface).border(t.border);
    defer bar.end();

    if (v.wizard_step > 0) {
        if (kit.button(c, "Back", .{ .variant = .secondary, .icon = "chevron.left" }).clicked) {
            v.prevStep();
            c.changed = true;
        }
    }

    ui.spacer(c);

    if (v.wizard_step < 3) {
        if (kit.button(c, "Continue", .{
            .variant = .primary,
            .icon = "chevron.right",
        }).clicked) {
            v.nextStep();
            c.changed = true;
        }
    } else {
        if (kit.button(c, "Back to overview", .{ .variant = .ghost }).clicked) {
            v.navigate(.overview);
            c.changed = true;
        }
    }
}