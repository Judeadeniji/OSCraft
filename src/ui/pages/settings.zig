//! OSCraft — Settings Page
//! Application preferences, accessibility, and theme options.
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

    // Appearance
    buildAppearance(v, c, t);

    // Execution defaults
    buildExecutionDefaults(v, c, t);

    // Accessibility
    buildAccessibility(v, c, t);

    // About
    buildAbout(v, c, t);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Settings", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Customize how OSCraft behaves", .{ .size = 14, .color = t.muted });
    ui.spacer(c);
}

fn buildAppearance(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Appearance", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    // Theme toggle
    buildToggleRow(c, t, "Dark mode", "Use dark color scheme when supported", true);

    // Density
    buildToggleRow(c, t, "Compact spacing", "Tighten layout spacing", false);
}

fn buildExecutionDefaults(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Execution defaults", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    // Dry-run default toggle
    buildToggleRow(c, t, "Default to dry-run", "Always start in safe simulation mode", true);

    // Confirmation
    buildToggleRow(c, t, "Always confirm live actions", "Require explicit confirmation before any live execution", true);
}

fn buildAccessibility(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Accessibility", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    // Reduced motion
    buildToggleRow(c, t, "Reduced motion", "Minimize animations and transitions", true);

    // Large text
    buildToggleRow(c, t, "Large text", "Increase text size throughout the app", false);
}

fn buildAbout(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "About", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const card = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    ui.text(c, "OSCraft", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Live Disk Manager · Zero-Reboot Kernel Engine", .{ .size = 14, .color = t.muted });
    ui.text(c, "Version 0.1.0", .{ .size = 14, .color = t.muted });
    ui.text(c, "Built with Zig 0.17 and nanoui. License: MIT.", .{ .size = 13, .color = t.muted, .wrap = true });
}

fn buildToggleRow(c: *ui.Context, t: kit.Tokens, title: []const u8, description: []const u8, checked: bool) void {
    const row = ui.div(c).row().wFull().itemsCenter().gap(16);
    defer row.end();

    const text = ui.div(c).column().grow().gap(2);
    defer text.end();
    ui.text(c, title, .{ .size = 15, .weight = .medium, .color = t.foreground });
    ui.text(c, description, .{ .size = 13, .color = t.muted });

    ui.spacer(c);

    // Toggle switch
    const toggle = ui.div(c).w(48).h(28).rounded(9999).bg(if (checked) t.primary else t.border).control();
    const it = toggle.interaction();
    if (it.clicked) {
        c.changed = true;
    }
    defer toggle.end();

    const knob = ui.div(c).w(24).h(24).rounded(9999).bg(t.foreground).center();
    defer knob.end();
    if (checked) {
        // Position knob to the right would require more advanced layout; keep simple
    }
}