//! OSCraft — Embedded Webview Assets
//!
//! Embeds the Vite-built frontend bundle (HTML, CSS, JS, and route chunk) into
//! the native GUI binary as nanoui assets served from `src/ui/dist`.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const nanoui = @import("nanoui");

/// Static frontend bundle assets embedded into the native GUI binary.
pub const assets = [_]nanoui.Asset{
    .{
        .path = "/index.html",
        .data = @embedFile("dist/index.html"),
        .mime = "text/html; charset=utf-8",
    },
    .{
        .path = "/assets/index.css",
        .data = @embedFile("dist/assets/index.css"),
        .mime = "text/css; charset=utf-8",
    },
    .{
        .path = "/assets/index.js",
        .data = @embedFile("dist/assets/index.js"),
        .mime = "application/javascript; charset=utf-8",
    },
    .{
        .path = "/assets/routes.js",
        .data = @embedFile("dist/assets/routes.js"),
        .mime = "application/javascript; charset=utf-8",
    },
};
