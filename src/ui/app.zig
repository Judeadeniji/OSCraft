//! OSCraft — Native GUI Host & Entry Orchestrator
//!
//! `nanoui` GUI entry orchestrator. Refreshes AppState from live disks,
//! creates the nanoui app, and opens the main native window backed by
//! `ui.View` (see `view.zig`).
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
pub const boot_partition = @import("boot_partition.zig");
pub const services = @import("services.zig");
pub const view = @import("view.zig");
pub const design_tokens = @import("design/tokens.zig");
pub const design_button = @import("design/button.zig");
pub const design_display = @import("design/display.zig");
pub const design_form = @import("design/form.zig");
pub const design_overlay = @import("design/overlay.zig");
pub const design_layout = @import("design/layout.zig");
pub const design_icons = @import("design/tokens/icons.zig");

pub const isBootPartition = boot_partition.isBootPartition;
pub const AppState = services.AppState;
pub const KexecResult = services.KexecResult;
pub const ViewState = view.ViewState;

/// Arc-style custom theme matching DESIGN.md light palette.
fn oscraftTheme() ui.Theme {
    return .{
        .dark = false,
        .background = ui.Color.hex(0xfcfcfc),
        .surface = ui.Color.hex(0xffffff),
        .surface_hover = ui.Color.hex(0xf6f6f6),
        .text = ui.Color.hex(0x171717),
        .muted = ui.Color.hex(0x696969),
        .border = ui.Color.hex(0xececec),
        .accent = ui.Color.hex(0x0f67e0),
        .accent_hover = ui.Color.hex(0x0051a5),
        .accent_text = ui.Color.white,
        .track = ui.Color.hex(0xd9d9d9),
        .knob = ui.Color.white,
        .danger = ui.Color.hex(0xcd1526),
        .success = ui.Color.hex(0x00812e),
        .shadow = .{ .a = 0.08 },
        .font = null,
        .mono_font = null,
    };
}

/// Entry point for `zig17 build gui` — launched from `src/gui_main.zig`.
pub fn run(init: std.process.Init) !void {
    const allocator = init.gpa;

    var state = AppState.init(allocator);
    defer state.deinit();
    state.refresh(init.io);

    var view_state = ViewState.init(&state, init.io);

    const app = try nanoui.App.create(init, .{ .name = "OSCraft" });
    defer app.destroy();

    _ = try app.newWindow(.{
        .title = "OSCraft — Live Disk Manager & Zero-Reboot Engine",
        .width = 1120,
        .height = 760,
        .theme = oscraftTheme(),
        .content = .{
            .view = ui.View.init(&view_state, view.build),
        },
    });

    try app.run();
}
