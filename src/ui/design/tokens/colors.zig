//! OSCraft — Design Tokens: Colors
//! Color type aliases plus status color/icon helpers built on kit.Tokens.
//! Light and dark palettes follow the Arc UI design system (uiarc.dev).

const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;

pub const Color = ui.Color;
pub const Status = kit.Status;

// Light palette: bg #fcfcfc, surface #ffffff, muted surface #f6f6f6,
// fg #171717, secondary #525252, muted text #696969,
// border #ececec, border-subtle #f4f4f4, border-strong #d9d9d9,
// accent #0f67e0, success #00812e, warning #af6200, danger #cd1526
pub const LightColors = struct {
    background: Color = .hex(0xfcfcfc),
    surface: Color = .hex(0xffffff),
    surface_hover: Color = .hex(0xf6f6f6),
    foreground: Color = .hex(0x171717),
    text_secondary: Color = .hex(0x525252),
    text_muted: Color = .hex(0x696969),
    border: Color = .hex(0xececec),
    border_subtle: Color = .hex(0xf4f4f4),
    border_strong: Color = .hex(0xd9d9d9),
    accent: Color = .hex(0x0f67e0),
    accent_hover: Color = .hex(0x0051a5),
    accent_text: Color = .hex(0xffffff),
    success: Color = .hex(0x00812e),
    warning: Color = .hex(0xaf6200),
    danger: Color = .hex(0xcd1526),
};

// Dark palette: bg #0e0e0f, surface #151516, surface-raised #19191a,
// surface-muted #1e1e1f, fg #ebebeb, secondary #b4b4b4,
// muted #959595, border #252526, border-subtle #1d1d1e,
// border-strong #353536, accent #297cef, success #52d678,
// warning #ffbc36, danger #ff6e6e
pub const DarkColors = struct {
    background: Color = .hex(0x0e0e0f),
    surface: Color = .hex(0x151516),
    surface_hover: Color = .hex(0x1e1e1f),
    foreground: Color = .hex(0xebebeb),
    text_secondary: Color = .hex(0xb4b4b4),
    text_muted: Color = .hex(0x959595),
    border: Color = .hex(0x252526),
    border_subtle: Color = .hex(0x1d1d1e),
    border_strong: Color = .hex(0x353536),
    accent: Color = .hex(0x297cef),
    accent_hover: Color = .hex(0x1e5ba4),
    accent_text: Color = .hex(0xffffff),
    success: Color = .hex(0x52d678),
    warning: Color = .hex(0xffbc36),
    danger: Color = .hex(0xff6e6e),
};

/// Get theme tokens from context (light/dark aware)
pub fn tokens(c: *ui.Context) kit.Tokens {
    return kit.tokens(c);
}

/// Get light color by semantic name
pub fn lightColor(name: []const u8) Color {
    return switch (name) {
        .background => LightColors.background,
        .surface => LightColors.surface,
        .surface_hover => LightColors.surface_hover,
        .foreground => LightColors.foreground,
        .text_secondary => LightColors.text_secondary,
        .text_muted => LightColors.text_muted,
        .border => LightColors.border,
        .border_subtle => LightColors.border_subtle,
        .border_strong => LightColors.border_strong,
        .accent => LightColors.accent,
        .accent_hover => LightColors.accent_hover,
        .accent_text => LightColors.accent_text,
        .success => LightColors.success,
        .warning => LightColors.warning,
        .danger => LightColors.danger,
        else => LightColors.background,
    };
}

/// Get dark color by semantic name
pub fn darkColor(name: []const u8) Color {
    return switch (name) {
        .background => DarkColors.background,
        .surface => DarkColors.surface,
        .surface_hover => DarkColors.surface_hover,
        .foreground => DarkColors.foreground,
        .text_secondary => DarkColors.text_secondary,
        .text_muted => DarkColors.text_muted,
        .border => DarkColors.border,
        .border_subtle => DarkColors.border_subtle,
        .border_strong => DarkColors.border_strong,
        .accent => DarkColors.accent,
        .accent_hover => DarkColors.accent_hover,
        .accent_text => DarkColors.accent_text,
        .success => DarkColors.success,
        .warning => DarkColors.warning,
        .danger => DarkColors.danger,
        else => DarkColors.background,
    };
}

/// Get status color from tokens
pub fn statusColor(c: *ui.Context, status: Status) Color {
    return kit.statusColor(tokens(c), status);
}

/// Get status icon
pub fn statusIcon(status: Status) []const u8 {
    return kit.statusIcon(status);
}
