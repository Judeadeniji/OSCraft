//! OSCraft — Native GUI Application Entry Point
//!
//! Entry point for the `oscraft-gui` desktop binary; delegates startup to
//! `ui.app.run` with the process init context.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const app = @import("ui/app.zig");

pub fn main(init: std.process.Init) !void {
    try app.run(init);
}
