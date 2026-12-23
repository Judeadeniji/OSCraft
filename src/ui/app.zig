//! OSCraft — Web UI Host & Entry Orchestrator
//!
//! `nanoui` GUI entry orchestrator. Refreshes AppState from live disks, creates
//! the nanoui app, and opens the main window serving the embedded React
//! frontend through nanoui page mode.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
pub const assets_mod = @import("assets.zig");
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

pub const assets = assets_mod.assets;
pub const isBootPartition = boot_partition.isBootPartition;
pub const AppState = services.AppState;
pub const KexecResult = services.KexecResult;
pub const ViewState = view.ViewState;

/// Entry point for `zig17 build gui` — launched from `src/gui_main.zig`.
pub fn run(init: std.process.Init) !void {
    const allocator = init.gpa;

    var state = AppState.init(allocator);
    defer state.deinit();
    state.refresh(init.io);

    const app = try nanoui.App.create(init, .{ .name = "OSCraft" });
    defer app.destroy();

    _ = try app.newWindow(.{
        .title = "OSCraft — Live Disk Manager & Zero-Reboot Engine",
        .width = 1180,
        .height = 800,
        .content = .{
            .page = .{
                .url = "/",
                .assets = &assets,
                .inspectable = true,
            },
        },
    });

    try app.run();
}
