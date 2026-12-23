//! OSCraft — Design Tokens: Border Radius Scale
//! Arc radii: control 14 / panel 20 / surface 24 / pill 9999.
/// Nested corners are concentric (inner = outer - padding).
pub const Radius = struct {
    control: f32 = 14,
    panel: f32 = 20,
    surface: f32 = 24,
    pill: f32 = 9999,
};
