//! OSCraft — Design Tokens: Icon Names
//! OSCraft-specific SF Symbol identifiers used with kit.icon(c, name, options).

pub const Icons = struct {
    // Device/Storage
    const internaldrive: []const u8 = "internaldrive";
    const cpu: []const u8 = "cpu";
    const memorychip: []const u8 = "memorychip";

    // Partition / Topology
    const square_grid_2x2: []const u8 = "square.grid.2x2";

    // Filesystem / Mount
    const folder: []const u8 = "folder";
    const folder_fill: []const u8 = "folder.fill";
    const checkmark_circle_fill: []const u8 = "checkmark.circle.fill";

    // Status / Actions
    const checkmark: []const u8 = "checkmark";
    const xmark_octagon_fill: []const u8 = "xmark.octagon.fill";
    const exclamation_triangle_fill: []const u8 = "exclamationmark.triangle.fill";
    const info_circle_fill: []const u8 = "info.circle.fill";
    const lock_fill: []const u8 = "lock.fill";
    const unlock_fill: []const u8 = "lock.open.fill";
    const play_fill: []const u8 = "play.fill";
    const pause_fill: []const u8 = "pause.fill";
    const stop_fill: []const u8 = "stop.fill";
    const refresh_clockwise: []const u8 = "arrow.clockwise";
    const eject_fill: []const u8 = "eject.fill";

    // Navigation
    const chevron_right: []const u8 = "chevron.right";
    const chevron_left: []const u8 = "chevron.left";
    const chevron_up: []const u8 = "chevron.up";
    const chevron_down: []const u8 = "chevron.down";
    const chevron_up_down: []const u8 = "chevron.up.chevron.down";

    // Boot / Kernel
    const cpu_fill: []const u8 = "cpu";
    const terminal: []const u8 = "terminal";
};
