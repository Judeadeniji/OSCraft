//! OSCraft — Expand Storage Page (Stepper Wizard)
//! Live Btrfs expansion: pick disk → pick gap → choose size → review → confirm.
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

    if (v.app_state.diskCount() == 0) {
        buildEmptyState(v, c, t);
        return;
    }

    switch (v.wizard_step) {
        0 => buildStep1PickDisk(v, c, t),
        1 => buildStep2PickGap(v, c, t),
        2 => buildStep3ChooseSize(v, c, t),
        3 => buildStep4Review(v, c, t),
        else => buildStep4Review(v, c, t),
    }

    buildNavigation(v, c, t);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Expand Storage", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Add unallocated space to a Btrfs pool without rebooting", .{ .size = 14, .color = t.muted });
    ui.spacer(c);

    // Step indicator
    buildStepper(c, t, 4, v.wizard_step + 1);
}

fn buildStepper(c: *ui.Context, t: kit.Tokens, total: usize, current: usize) void {
    const row = ui.div(c).row().wFull().itemsCenter().gap(12);
    defer row.end();

    const steps = [_][]const u8{ "Pick disk", "Pick gap", "Choose size", "Review & confirm" };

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

fn buildEmptyState(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const empty_box = ui.div(c).column().wFull().grow().center().p(32).gap(16).rounded(t.radius).bg(t.surface).border(t.border);
    defer empty_box.end();

    kit.empty(c, .{
        .icon = "internaldrive",
        .title = "No physical drives detected",
        .description = "OSCraft reads live block devices from /sys/block.",
    });

    if (kit.button(c, "Scan again", .{
        .variant = .primary,
        .icon = "arrow.clockwise",
        .disabled = v.confirm_live,
    }).clicked) {
        v.refreshDisks();
        c.changed = true;
    }
}

fn buildStep1PickDisk(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 1: Choose a disk", .{ .size = 17, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Select the physical drive that has unallocated space you want to expand into.", .{ .size = 14, .color = t.muted, .wrap = true });

    const list = ui.div(c).column().wFull().gap(12).scrollY().scrollbar(.{ .overlay = t.border });
    defer list.end();

    const selected_index: ?usize = v.pending_disk;
    for (v.app_state.disks_list, 0..) |*d, i| {
        const is_selected = selected_index != null and selected_index.? == i;
        const card = ui.div(c)
            .row()
            .wFull()
            .itemsCenter()
            .gap(14)
            .p(16)
            .rounded(12)
            .bg(if (is_selected) t.primary.alpha(0.10) else t.surface)
            .border(if (is_selected) t.primary.alpha(0.65) else t.border)
            .control();
        const it = card.interaction();
        if (it.clicked) {
            v.pending_disk = i;
            c.changed = true;
        }
        defer card.end();

        ui.icon(c, "internaldrive", .{ .size = 22, .color = if (is_selected) t.primary else t.muted });
        const info = ui.div(c).column().grow().gap(4);
        defer info.end();
        ui.text(c, d.node, .{ .size = 16, .weight = .semibold, .color = t.foreground });
        ui.text(c, d.model, .{ .size = 13, .color = t.muted, .max_lines = 1 });

        ui.spacer(c);
        ui.text(c, fmtBytes(c, d.size_bytes), .{ .size = 14, .color = t.muted, .tabular = true });
    }
}

fn buildStep2PickGap(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 2: Choose unallocated space", .{ .size = 17, .weight = .semibold, .color = t.foreground });

    if (v.pending_disk) |idx| {
        if (idx < v.app_state.diskCount()) {
            const d = v.app_state.disks_list[idx];
            if (d.gaps.items.len == 0) {
                ui.text(c, "No unallocated gaps found on this drive.", .{ .size = 14, .color = t.danger, .wrap = true });
                return;
            }

            for (d.gaps.items, 0..) |gap, i| {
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
                // TODO: select gap
                defer card.end();

                ui.icon(c, "circle", .{ .size = 20, .color = t.muted });
                const info = ui.div(c).column().grow().gap(4);
                defer info.end();
                ui.text(c, c.print("Gap {d}", .{i + 1}), .{ .size = 15, .weight = .semibold, .color = t.foreground });
                ui.text(c, c.print("{d:.2} GiB ({d} sectors)", .{ gap.sizeGiB(), gap.end_sector - gap.start_sector }), .{ .size = 13, .color = t.muted });

                ui.spacer(c);
                ui.text(c, if (gap.is_aligned) "1 MiB aligned" else "Needs alignment", .{ .size = 12, .color = if (gap.is_aligned) t.success else t.warning });
            }
        }
    }
}

fn buildStep3ChooseSize(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 3: Choose expansion size", .{ .size = 17, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Enter the amount of space to allocate from the chosen gap. Leave empty to use the entire gap.", .{ .size = 14, .color = t.muted, .wrap = true });

    const row = ui.div(c).row().wFull().itemsCenter().gap(16);
    defer row.end();
    ui.text(c, "Size", .{ .size = 14, .weight = .medium, .color = t.muted });
    // Input placeholder
    const input = ui.div(c).row().w(200).h(38).rounded(10).bg(t.surface).border(t.border).p(12);
    defer input.end();
    ui.text(c, "e.g., 50G", .{ .size = 14, .color = t.muted });
}

fn buildStep4Review(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).column().wFull().gap(16).p(24);
    defer main.end();

    ui.text(c, "Step 4: Review and confirm", .{ .size = 17, .weight = .semibold, .color = t.foreground });

    // Review card
    const card = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Planned operation", .{ .size = 15, .weight = .semibold, .color = t.foreground });

    const items = [_]struct { label: []const u8, value: []const u8 }{
        .{ .label = "Target disk", .value = if (v.pending_disk) |idx| v.app_state.disks_list[idx].node else "Not selected" },
        .{ .label = "Operation", .value = "Create partition and pool into Btrfs" },
        .{ .label = "Mode", .value = if (v.dry_run) "Dry-run (safe simulation)" else "Live (will modify disk)" },
    };

    for (items) |item| {
        const row = ui.div(c).row().wFull().gap(20);
        defer row.end();
        ui.text(c, item.label, .{ .size = 14, .weight = .medium, .color = t.muted, .max_lines = 1 });
        ui.text(c, item.value, .{ .size = 14, .color = t.foreground, .mono = std.mem.startsWith(u8, item.value, "/") });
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

/// Formats a byte count into a compact, human-readable string. The returned
/// slice is owned by the current frame (`c.print`).
fn fmtBytes(c: *ui.Context, bytes: u64) []const u8 {
    const gib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0 * 1024.0);
    if (gib >= 1.0) return c.print("{d:.2} GiB", .{gib});
    const mib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0);
    if (mib >= 1.0) return c.print("{d:.1} MiB", .{mib});
    return c.print("{d} B", .{bytes});
}