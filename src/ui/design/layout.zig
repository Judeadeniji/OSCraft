//! OSCraft — Layout Helpers
//!
//! Common layout patterns for OSCraft's native UI.
//! Uses kit widgets and tokens(c) for colors/sizing.
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const space_mod = @import("tokens/space.zig");
const Space = space_mod.Space;

pub fn headerBar(c: *ui.Context, title: []const u8, subtitle: ?[]const u8, actions: fn (c: *ui.Context) void) void {
    const t = kit.tokens(c);
    const header = ui.div(c).row().wFull().itemsCenter().gap(Space.lg).px(Space.xl).py(Space.md).bg(t.surface);
    defer header.end();

    const titleArea = ui.div(c).column().gap(2);
    defer titleArea.end();
    ui.text(c, title, .{ .size = 15, .weight = .semibold, .color = t.foreground });
    if (subtitle) |s| ui.text(c, s, .{ .size = 11.5, .color = t.muted });

    ui.spacer(c);

    actions(c);
}

pub fn sidebar(c: *ui.Context, width: f32, build: fn (c: *ui.Context) void) void {
    const t = kit.tokens(c);
    const panel = ui.div(c).w(width).hFull().column().p(Space.lg).gap(Space.md).bg(t.surface);
    defer panel.end();
    build(c);
}

pub fn mainContent(c: *ui.Context, build: fn (c: *ui.Context) void) void {
    const t = kit.tokens(c);
    const main = ui.div(c).column().grow().hFull().p(Space.xl).gap(Space.lg).scrollY().scrollbar(.overlay(t.border));
    defer main.end();
    build(c);
}

pub fn twoPane(c: *ui.Context, sidebar_width: f32, sidebar_build: fn (c: *ui.Context) void, main_build: fn (c: *ui.Context) void) void {
    const t = kit.tokens(c);
    const body = ui.div(c).row().wFull().grow().gap(0);
    defer body.end();

    sidebar(c, sidebar_width, sidebar_build);

    _ = c.leaf(.{ .width = .{ .px = 1 }, .height = .fill, .background = t.border }, .none, null);

    mainContent(c, main_build);
}
