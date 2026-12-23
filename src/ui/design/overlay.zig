//! OSCraft — Overlay Components
//! Thin wrappers around kit.overlay components with OSCraft-specific defaults.
//! All use tokens(c) from kit.tokens(c) for colors.
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;

pub fn dialog(c: *ui.Context, id: []const u8, open: *bool, opts: DialogOptions) ?kit.Dialog {
    return kit.dialog(c, id, open, .{
        .title = opts.title,
        .description = opts.description,
        .ok = opts.ok,
        .cancel = opts.cancel,
        .ok_variant = opts.ok_variant,
        .width = opts.width,
    });
}

pub fn sheet(c: *ui.Context, id: []const u8, open: *bool, opts: SheetOptions) ?ui.Div {
    return kit.sheet(c, id, open, .{
        .side = switch (opts.side) {
            .left => .left,
            .right => .right,
            .bottom => .bottom,
        },
        .size = opts.size,
        .title = opts.title,
    });
}

pub fn tooltip(c: *ui.Context, trigger: ui.Interaction, text: []const u8, opts: TooltipOptions) void {
    kit.tooltip(c, trigger, text, .{ .placement = opts.placement, .delay = opts.delay });
}

pub fn popover(c: *ui.Context, id: []const u8, open: *bool, anchor: ?ui.Rect, opts: PopoverOptions) ?kit.Popover {
    return kit.popover(c, id, open, anchor, .{
        .placement = opts.placement,
        .width = opts.width,
        .padding = opts.padding,
        .gap = opts.gap,
        .dismissable = opts.dismissable,
        .glass = opts.glass,
    });
}

pub fn menu(c: *ui.Context, id: []const u8, open: *bool, anchor: ?ui.Rect, items: []const kit.MenuItem, opts: MenuOptions) ?usize {
    return kit.menu(c, id, open, anchor, items, .{
        .placement = opts.placement,
        .width = opts.width,
        .glass = opts.glass,
    });
}

pub const Toaster = kit.Toaster;

pub const DialogOptions = struct {
    title: []const u8 = "",
    description: []const u8 = "",
    ok: []const u8 = "OK",
    cancel: []const u8 = "Cancel",
    ok_variant: kit.Variant = .primary,
    width: f32 = 470,
};

pub const SheetSide = enum { left, right, bottom };

pub const SheetOptions = struct {
    side: SheetSide = .right,
    size: f32 = 360,
    title: []const u8 = "",
};

pub const TooltipOptions = struct {
    placement: kit.Placement = .top,
    delay: f32 = 0.5,
};

pub const PopoverOptions = struct {
    placement: kit.Placement = .bottom_start,
    width: ?f32 = null,
    padding: f32 = 12,
    gap: f32 = 6,
    dismissable: bool = true,
    glass: bool = false,
};

pub const MenuOptions = struct {
    placement: kit.Placement = .bottom_start,
    width: f32 = 220,
    glass: bool = false,
};
