//! OSCraft — Button Components
//!
//! Div-based native button with full states (hover, focus, press,
//! disabled, loading), Arc radii/spacing/type, and keyboard focus via
//! `c.interact(..., .{ .focusable = true })`.
//!
//! Variant vocabulary: primary, secondary, danger, ghost, outline.
//! Sizes: sm (32pt), md (38pt), lg (42pt). Radius: control 14pt; pill
//! for fully rounded ends.
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const tokens = @import("tokens/colors.zig");

pub const Variant = enum { primary, secondary, danger, ghost, outline };
pub const Size = enum { sm, md, lg };

pub const ButtonOptions = struct {
    variant: Variant = .primary,
    size: Size = .md,
    icon: []const u8 = "",
    icon_after: []const u8 = "",
    disabled: bool = false,
    loading: bool = false,
    selected: bool = false,
    full_width: bool = false,
    tooltip: []const u8 = "",
    pill: bool = false,
};

pub const PrimaryButtonOptions = ButtonOptions;
pub const DangerButtonOptions = ButtonOptions;
pub const SecondaryButtonOptions = ButtonOptions;
pub const GhostButtonOptions = ButtonOptions;

pub fn sizeHeight(s: Size) f32 {
    return switch (s) {
        .sm => 32,
        .md => 38,
        .lg => 42,
    };
}

pub fn sizeText(s: Size) f32 {
    return switch (s) {
        .sm => 12,
        .md => 14,
        .lg => 16,
    };
}

fn look(t: kit.Tokens, v: Variant) struct { bg: ui.Color, fg: ui.Color, border: ?ui.Color } {
    return switch (v) {
        .primary => .{ .bg = t.primary, .fg = t.primary_foreground, .border = null },
        .secondary => .{ .bg = t.surface_hover, .fg = t.foreground, .border = t.border },
        .danger => .{ .bg = t.danger, .fg = .white, .border = null },
        .ghost => .{ .bg = t.surface_hover.alpha(0), .fg = t.foreground, .border = null },
        .outline => .{ .bg = t.surface.alpha(0), .fg = t.accent, .border = t.accent },
    };
}

/// A Div-based native button with full states.
pub fn button(c: *ui.Context, label: []const u8, opts: ButtonOptions) ui.Interaction {
    const t = kit.tokens(c);
    const txt = sizeText(opts.size);
    var d = ui.div(c).row().itemsCenter().justifyCenter().gap(6).control();
    if (opts.full_width) d = d.wFull();
    d = if (opts.pill) d.roundedFull() else d.rounded(14);
    // focusable for keyboard activation
    const it = d.interaction();
    if (it.id != 0) {
        _ = c.interact(d.index, .{ .focusable = true });
    }
    defer d.end();
    const live = !opts.disabled and !opts.loading;
    // hover and press animations
    const hover = c.animate(it.id, 0, if (live and it.hovered) 1 else 0, 18);
    const press = c.animate(it.id, 1, if (live and it.pressed) 1 else 0, 24);
    const l = look(t, opts.variant);
    const n = c.node(d.index);
    var bg = l.bg;
    // hover/press adjustments
    if (bg.a > 0.99 and opts.variant != .ghost and opts.variant != .outline) {
        bg = bg.mix(t.surface, hover * 0.08).mix(t.border, press * 0.3);
    }
    n.style.background = bg;
    n.style.border = l.border;
    if (opts.variant == .ghost) n.style.background = l.bg;
    // disabled / loading opacity
    const dim = if (opts.disabled or opts.loading) 0.45 else 1;
    n.style.opacity = dim;
    // press scale ~0.97
    n.style.scale = if (live and it.pressed) 0.97 else 1;
    // children: icon, label
    if (opts.loading) {
        kit.spinner(c, .{ .size = txt, .color = l.fg });
    } else if (opts.icon.len > 0) {
        ui.icon(c, opts.icon, .{ .size = txt, .weight = .medium, .color = l.fg });
    }
    if (label.len > 0) {
        ui.text(c, label, .{ .size = txt, .weight = .medium, .color = l.fg });
    }
    if (opts.icon_after.len > 0) {
        ui.icon(c, opts.icon_after, .{ .size = txt * 0.85, .weight = .medium, .color = l.fg });
    }
    if (opts.tooltip.len > 0) kit.tooltip(c, it, opts.tooltip, .{});
    return it;
}

pub fn primaryButton(c: *ui.Context, label: []const u8, opts: PrimaryButtonOptions) ui.Interaction {
    var o = opts;
    o.variant = .primary;
    return button(c, label, o);
}

pub fn dangerButton(c: *ui.Context, label: []const u8, opts: DangerButtonOptions) ui.Interaction {
    var o = opts;
    o.variant = .danger;
    return button(c, label, o);
}

pub fn secondaryButton(c: *ui.Context, label: []const u8, opts: SecondaryButtonOptions) ui.Interaction {
    var o = opts;
    o.variant = .secondary;
    return button(c, label, o);
}

pub fn ghostButton(c: *ui.Context, label: []const u8, opts: GhostButtonOptions) ui.Interaction {
    var o = opts;
    o.variant = .ghost;
    return button(c, label, o);
}

pub fn iconButton(c: *ui.Context, icon: []const u8, opts: ButtonOptions) ui.Interaction {
    var o = opts;
    o.icon = icon;
    o.label = "";
    return button(c, "", o);
}
