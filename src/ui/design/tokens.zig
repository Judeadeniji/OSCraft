//! OSCraft — Design Tokens (barrel)
//! Re-exports all token sub-modules plus kit type aliases.
const nanoui = @import("nanoui");
const kit = nanoui.kit;

pub const Color = colors.Color;
pub const Status = colors.Status;
pub const TextStyle = text.TextStyle;
pub const Size = kit.Size;
pub const Tokens = kit.Tokens;

pub const colors = @import("tokens/colors.zig");
pub const space = @import("tokens/space.zig");
pub const radius = @import("tokens/radius.zig");
pub const text = @import("tokens/text.zig");
pub const icons = @import("tokens/icons.zig");
pub const utils = @import("tokens/utils.zig");
