//! OSCraft — Design Tokens: Text Styles
//! Semantic names for common text roles. All use tokens(c) for color.

const nanoui = @import("nanoui");
const ui = nanoui.ui;

pub const TextStyle = ui.TextStyle;

/// Text styles — semantic names for common text roles
pub const TextStyles = struct {
    /// Large title (window headers)
    display: TextStyle = .{ .size = 22, .weight = .bold },

    /// Section title
    title: TextStyle = .{ .size = 15, .weight = .semibold },

    /// Subtitle / card title
    title_small: TextStyle = .{ .size = 13, .weight = .medium },

    /// Body text
    body: TextStyle = .{ .size = 12.5, .weight = .medium, .wrap = true, .max_lines = 4 },

    /// Muted body
    body_muted: TextStyle = .{ .size = 12.5, .weight = .medium, .wrap = true, .max_lines = 4 },

    /// Small caption
    caption: TextStyle = .{ .size = 11.5, .weight = .medium, .wrap = true, .max_lines = 2 },

    /// Tiny label (chips, tags)
    label: TextStyle = .{ .size = 11, .weight = .medium, .truncate = .ellipsis },

    /// Monospace (device paths, sector counts)
    mono: TextStyle = .{ .size = 12, .weight = .medium, .mono = true },

    /// Monospace small
    mono_small: TextStyle = .{ .size = 11, .weight = .medium, .mono = true },
};
