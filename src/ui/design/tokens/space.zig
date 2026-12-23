//! OSCraft — Design Tokens: Spacing Scale
//! 4px grid: 4, 8, 12, 16, 24, 32, 48, 64.
//! Control heights: sm 32 / md 38 / lg 42.
//! Page padding: 24–32.
const nanoui = @import("nanoui");
const kit = nanoui.kit;

/// Spacing values in points (4px grid)
pub const Space = struct {
    xs: f32 = 4,
    sm: f32 = 8,
    md: f32 = 12,
    lg: f32 = 16,
    xl: f32 = 24,
    xxl: f32 = 32,
    xxxl: f32 = 48,
    xxxxl: f32 = 64,
};

/// Control heights
pub const ControlHeight = struct {
    sm: f32 = 32,
    md: f32 = 38,
    lg: f32 = 42,
};

/// Page padding range (min, max)
pub const PagePadding = struct {
    min: f32 = 24,
    max: f32 = 32,
};
