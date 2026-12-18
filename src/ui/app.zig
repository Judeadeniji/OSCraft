//! OSCraft — Web UI Host & Entry Orchestrator
//!
//! `nanoui` GUI entry orchestrator. Refreshes AppState from live disks, creates
//! the nanoui app, binds StorageService and KernelService IPC namespaces, and
//! opens the main window serving the embedded frontend assets.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
pub const assets_mod = @import("assets.zig");
pub const dto = @import("dto.zig");
pub const services = @import("services.zig");

pub const assets = assets_mod.assets;
pub const PartitionDto = dto.PartitionDto;
pub const DiskDto = dto.DiskDto;
pub const isBootPartition = dto.isBootPartition;
pub const AppState = services.AppState;
pub const StorageService = services.StorageService;
pub const KernelService = services.KernelService;
pub const ExecuteKexecOptions = services.ExecuteKexecOptions;
pub const KexecResult = services.KexecResult;

/// Entry point for `zig17 build gui` — launched from `src/gui_main.zig`.
pub fn run(init: std.process.Init) !void {
    const allocator = init.gpa;

    var state = AppState.init(allocator);
    defer state.deinit();
    state.refresh(init.io);

    const app = try nanoui.App.create(init, .{ .name = "OSCraft" });
    defer app.destroy();

    var storage_service: StorageService = .{
        .app_state = &state,
        .io = init.io,
    };
    try app.bind(&storage_service);

    var kernel_service: KernelService = .{
        .io = init.io,
    };
    try app.bind(&kernel_service);

    _ = try app.newWindow(.{
        .title = "OSCraft — Live Disk Manager & Zero-Reboot Engine",
        .width = 1120,
        .height = 760,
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
