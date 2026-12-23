//! OSCraft — Headless Screenshot Harness (temporary design tooling)
const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const disk = @import("../storage/disk.zig");
const services = @import("services.zig");
const view = @import("view.zig");
const view_state = @import("view_state.zig");

const AppState = services.AppState;
const ViewState = view_state.ViewState;

fn fakeDisks(a: std.mem.Allocator) ![]disk.Disk {
    var parts = std.ArrayListUnmanaged(disk.Partition).empty;
    try parts.append(a, .{
        .name = "sda1",
        .node = try a.dupe(u8, "/dev/sda1"),
        .part_num = 1,
        .start_sector = 2048,
        .size_sectors = 2097152,
        .size_bytes = 1073741824,
        .fstype = "vfat",
        .label = "EFI System",
        .mountpoint = "/boot/efi",
    });
    try parts.append(a, .{
        .name = "sda2",
        .node = try a.dupe(u8, "/dev/sda2"),
        .part_num = 2,
        .start_sector = 2099200,
        .size_sectors = 8388608,
        .size_bytes = 4294967296,
        .fstype = "btrfs",
        .label = "OSCraft-Root",
        .mountpoint = "/",
    });

    const disks = try a.alloc(disk.Disk, 1);
    disks[0] = .{
        .allocator = a,
        .name = "sda",
        .node = try a.dupe(u8, "/dev/sda"),
        .model = "Test Disk",
        .size_sectors = 20971520,
        .size_bytes = 10737418240,
        .partitions = parts,
        .gaps = .empty,
    };
    return disks;
}

fn shot(vs: *ViewState, path: []const u8, w: f32, h: f32) !void {
    var t: ui.Tester = undefined;
    try t.init(std.testing.allocator, ui.View.init(vs, view.build), .{
        .width = w,
        .height = h,
    });
    defer t.deinit();
    try t.screenshot(path);
}

test "shots" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state: AppState = undefined;
    state = AppState.init(a);
    state.disks_list = try fakeDisks(a);
    state.selected_disk = 0;
    state.setStatus("Found 1 drive(s).", .{});
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);

    const w: f32 = 1120;
    const h: f32 = 760;

    vs.navigate(.overview);
    try shot(&vs, ".zig-cache/shots/01-overview.png", w, h);

    vs.navigate(.drives);
    vs.togglePartition(0);
    try shot(&vs, ".zig-cache/shots/02-drives.png", w, h);

    vs.navigate(.expand_storage);
    try shot(&vs, ".zig-cache/shots/03-expand-0.png", w, h);
    vs.wizard_step = 1;
    try shot(&vs, ".zig-cache/shots/04-expand-1.png", w, h);
    vs.wizard_step = 2;
    try shot(&vs, ".zig-cache/shots/05-expand-2.png", w, h);
    vs.wizard_step = 3;
    try shot(&vs, ".zig-cache/shots/06-expand-3.png", w, h);

    vs.navigate(.resize_filesystem);
    try shot(&vs, ".zig-cache/shots/07-resize-0.png", w, h);
    vs.wizard_step = 3;
    try shot(&vs, ".zig-cache/shots/08-resize-3.png", w, h);

    vs.navigate(.btrfs_pool);
    try shot(&vs, ".zig-cache/shots/09-btrfs.png", w, h);

    vs.navigate(.boot_recovery);
    try shot(&vs, ".zig-cache/shots/10-boot.png", w, h);

    vs.navigate(.settings);
    try shot(&vs, ".zig-cache/shots/11-settings.png", w, h);
}

test "debug geometry" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();
    var state: AppState = undefined;
    state = AppState.init(a);
    state.disks_list = try fakeDisks(a);
    state.selected_disk = 0;
    state.setStatus("Found 1 drive(s).", .{});
    defer state.deinit();
    var vs = ViewState.init(&state, std.testing.io);
    vs.navigate(.overview);
    var t: ui.Tester = undefined;
    try t.init(std.testing.allocator, ui.View.init(&vs, view.build), .{ .width = 1120, .height = 760 });
    defer t.deinit();
    for (t.ctx.nodes.items, 0..) |n, i| {
        if (i >= 50 and i <= 60) {
            const dir = n.style.direction;
            const kind = switch (n.content) {
                .text => |tx| tx.str,
                .icon => |ic| ic.name,
                else => "-",
            };
            std.debug.print("node {d}: {s} parent={d} nchild={d} dir={s} rect=({d:.1},{d:.1} {d:.1}x{d:.1}) meas=({d:.1}x{d:.1}) w={s} h={s} grow={d:.0} flex={}\n", .{ i, kind, n.parent, n.child_count, @tagName(dir), n.rect.x, n.rect.y, n.rect.w, n.rect.h, n.measured.w, n.measured.h, @tagName(std.meta.activeTag(n.style.width)), @tagName(std.meta.activeTag(n.style.height)), n.style.grow, n.flexible });
        }
    }
}
