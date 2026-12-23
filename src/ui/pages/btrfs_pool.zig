//! OSCraft — Btrfs Pool Page
//! Inspect Btrfs pools and add/remove member devices.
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

    // Pool summary
    buildPoolSummary(v, c, t);

    // Device management actions
    buildDeviceManagement(v, c, t);

    // Balance operations
    buildBalanceOperations(v, c, t);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Btrfs Pool", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Inspect and manage Btrfs member devices", .{ .size = 14, .color = t.muted });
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

fn buildPoolSummary(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Pool overview", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    const items = [_]struct { label: []const u8, value: []const u8 }{
        .{ .label = "Filesystem UUID", .value = "—" },
        .{ .label = "Label", .value = "—" },
        .{ .label = "Total devices", .value = "1" },
        .{ .label = "Total size", .value = "—" },
        .{ .label = "Total used", .value = "—" },
    };

    for (items) |item| {
        const row = ui.div(c).row().wFull().gap(20);
        defer row.end();
        ui.text(c, item.label, .{ .size = 14, .weight = .medium, .color = t.muted, .max_lines = 1 });
        ui.text(c, item.value, .{ .size = 14, .color = t.foreground, .mono = std.mem.startsWith(u8, item.value, "/") });
    }
}

fn buildDeviceManagement(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Member devices", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    // Device list
    const card = ui.div(c).column().wFull().gap(12).p(18).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "Devices in pool", .{ .size = 15, .weight = .medium, .color = t.muted });

    // Placeholder devices
    for (0..3) |_| {
        const row = ui.div(c).row().wFull().itemsCenter().gap(14).p(12).rounded(10).bg(t.background).border(t.border);
        defer row.end();
        ui.icon(c, "internaldrive", .{ .size = 20, .color = t.muted });
        const info = ui.div(c).column().grow().gap(2);
        defer info.end();
        ui.text(c, "/dev/sdX", .{ .size = 14, .color = t.foreground, .mono = true });
        ui.text(c, "— GiB", .{ .size = 12, .color = t.muted });
        ui.spacer(c);
        kit.tag(c, "Online", .{ .status = .success, .size = .xs });
    }
}

fn buildBalanceOperations(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Balance operations", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const actions = ui.div(c).row().wFull().gap(16);
    defer actions.end();

    // Balance start
    buildActionButton(c, t, "Start balance", "Rebalance data and metadata", "play.circle");
    // Balance pause
    buildActionButton(c, t, "Pause balance", "Pause a running balance operation", "pause.circle");
    // Balance cancel
    buildActionButton(c, t, "Cancel balance", "Cancel a running balance operation", "xmark.circle");
}

fn buildActionButton(c: *ui.Context, t: kit.Tokens, title: []const u8, description: []const u8, icon: []const u8) void {
    const card = ui.div(c).column().w(280).p(20).gap(12).rounded(t.radius).bg(t.surface).border(t.border).control();
    defer card.end();

    ui.icon(c, icon, .{ .size = 20, .color = t.primary });
    ui.text(c, title, .{ .size = 15, .weight = .semibold, .color = t.foreground });
    ui.text(c, description, .{ .size = 13, .color = t.muted, .wrap = true, .max_lines = 2 });
}