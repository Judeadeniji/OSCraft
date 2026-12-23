//! OSCraft — Display Components
//!
//! Div-based native display components with full states (hover, focus, press, disabled, loading, empty), Arc radii/spacing/type, and accessibility.
//!
//! All use tokens(c) from kit.tokens(c) for colors.
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;

pub const StatusTagOptions = struct {
    size: kit.Size = kit.Size.sm,
    outline: bool = false,
    pill: bool = false,
    icon: []const u8 = "",
};

pub const StatusAlertOptions = struct {
    closable: bool = false,
};

pub const SkeletonOptions = struct {
    width: ui.Length = .fill,
    height: f32 = 14,
    radius: f32 = 6,
    circle: bool = false,
};

pub const SpinnerOptions = struct {
    size: f32 = 16,
    color: ?ui.Color = null,
};

pub const ProgressBarOptions = struct {
    status: kit.Status = .info,
    height: f32 = 6,
};

pub const RingGaugeOptions = struct {
    size: f32 = 56,
    label: []const u8 = "",
    color: ?ui.Color = null,
};

pub const SeparatorOptions = struct {
    vertical: bool = false,
    label: []const u8 = "",
};

pub const EmptyStateOptions = struct {
    icon: []const u8 = "internaldrive",
    title: []const u8 = "Nothing here",
    description: []const u8 = "",
};

pub fn statusTag(c: *ui.Context, label: []const u8, status: kit.Status, opts: StatusTagOptions) void {
    // status tag with border radius based on size
    const radius = switch (opts.size) {
        .sm => 6,
        .md => 8,
        .lg => 12,
        .pill => 9999,
        else => 6,
    };
    _ = kit.tag(c, label, .{
        .status = status,
        .size = opts.size,
        .outline = opts.outline,
        .pill = opts.pill,
        .icon = opts.icon,
        .radius = radius,
    });
}

pub fn statusAlert(c: *ui.Context, status: kit.Status, title: []const u8, description: []const u8, closable: bool) bool {
    return kit.alert(c, .{
        .status = status,
        .title = title,
        .description = description,
        .closable = closable,
    });
}

pub fn skeleton(c: *ui.Context, opts: SkeletonOptions) void {
    _ = kit.skeleton(c, .{
        .width = opts.width,
        .height = opts.height,
        .radius = if (opts.circle) opts.height / 2 else opts.radius,
        .circle = opts.circle,
    });
}

pub fn spinner(c: *ui.Context, opts: SpinnerOptions) void {
    _ = kit.spinner(c, .{ .size = opts.size, .color = opts.color });
}

pub fn progressBar(c: *ui.Context, value: f32, opts: ProgressBarOptions) void {
    _ = kit.progress(c, value, .{ .status = opts.status, .height = opts.height });
}

pub fn ringGauge(c: *ui.Context, value: f32, opts: RingGaugeOptions) void {
    _ = kit.ring(c, value, .{ .size = opts.size, .label = opts.label, .color = opts.color });
}

pub fn separator(c: *ui.Context, opts: SeparatorOptions) void {
    _ = kit.separator(c, .{ .vertical = opts.vertical, .label = opts.label });
}

pub fn emptyState(c: *ui.Context, opts: EmptyStateOptions) void {
    _ = kit.empty(c, .{
        .icon = opts.icon,
        .title = opts.title,
        .description = opts.description,
    });
}
