//! OSCraft — Native View & Kexec State Tests
//!
//! Exercises the native nanoui view headlessly with `ui.Tester`: disk
//! inventory, partition topology, dry-run execution, and the explicit
//! confirmation gate before a live `kexec -e`. A stub executor keeps tests
//! away from the real kernel.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const disk = @import("../storage/disk.zig");
const services = @import("services.zig");
const view = @import("view.zig");
const view_state = @import("view_state.zig");

const AppState = services.AppState;
const ViewState = view_state.ViewState;

/// A stub that records calls instead of running `kexec -e`.
const StubExecutor = struct {
    var calls: usize = 0;
    var last_dry_run: bool = true;

    fn run(_: std.mem.Allocator, _: std.Io, dry_run: bool) anyerror!services.KexecResult {
        calls += 1;
        last_dry_run = dry_run;
        return .{
            .ok = true,
            .dryRun = dry_run,
            .command = "kexec -e",
            .message = if (dry_run)
                "Dry-run validated: kexec -e staged without rebooting."
            else
                "kexec -e executed.",
        };
    }

    fn reset() void {
        calls = 0;
        last_dry_run = true;
    }
};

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

fn initFixture(a: std.mem.Allocator, state: *AppState) !void {
    state.* = AppState.init(a);
    state.disks_list = try fakeDisks(a);
    state.selected_disk = 0;
    state.setStatus("Found 1 drive(s).", .{});
}

test "view_state: disk and partition selection stays in bounds" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state: AppState = undefined;
    try initFixture(a, &state);
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);

    vs.selectDisk(5);
    try std.testing.expectEqual(@as(i32, 0), state.selected_disk);

    vs.selectDisk(0);
    try std.testing.expectEqual(@as(?usize, null), vs.selected_partition);

    vs.togglePartition(0);
    try std.testing.expectEqual(@as(?usize, 0), vs.selected_partition);
    vs.togglePartition(1);
    try std.testing.expectEqual(@as(?usize, 1), vs.selected_partition);
    vs.togglePartition(1);
    try std.testing.expectEqual(@as(?usize, null), vs.selected_partition);
    vs.togglePartition(99);
    try std.testing.expectEqual(@as(?usize, null), vs.selected_partition);

    vs.togglePartition(0);
    vs.confirm_live = true;
    vs.togglePartition(1);
    vs.selectDisk(0);
    try std.testing.expectEqual(@as(?usize, 0), vs.selected_partition);
    try std.testing.expectEqual(@as(i32, 0), state.selected_disk);
}

test "view_state: live kexec needs explicit confirmation" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state: AppState = undefined;
    try initFixture(a, &state);
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);
    vs.execute_fn = StubExecutor.run;
    StubExecutor.reset();

    vs.runKexec(false, false);
    try std.testing.expectEqual(@as(usize, 0), StubExecutor.calls);
    try std.testing.expect(std.mem.indexOf(u8, state.status(), "confirmation") != null);

    vs.runKexec(true, false);
    try std.testing.expectEqual(@as(usize, 1), StubExecutor.calls);
    try std.testing.expect(StubExecutor.last_dry_run);
    try std.testing.expect(vs.outcome != null);
    try std.testing.expect(vs.outcome.?.ok);
    try std.testing.expect(vs.outcome.?.dry_run);
    try std.testing.expectEqualStrings("kexec -e", vs.outcome.?.command());
    try std.testing.expect(std.mem.indexOf(u8, state.status(), "Dry-run") != null);

    vs.runKexec(false, true);
    try std.testing.expectEqual(@as(usize, 2), StubExecutor.calls);
    try std.testing.expect(!StubExecutor.last_dry_run);
    try std.testing.expect(vs.outcome != null);
    try std.testing.expect(!vs.outcome.?.dry_run);
}

test "view: renders disk inventory, topology and kexec controls" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state: AppState = undefined;
    try initFixture(a, &state);
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);
    vs.navigate(.drives);
    var t: ui.Tester = undefined;
    try t.init(std.testing.allocator, ui.View.init(&vs, view.build), .{
        .width = 1120,
        .height = 760,
    });
    defer t.deinit();

    try std.testing.expect(t.hasText("OSCraft"));
    try std.testing.expect(t.hasText("Drives"));
    try std.testing.expect(t.hasText("/dev/sda"));
    try std.testing.expect(t.hasText("Partition topology"));
    try std.testing.expect(t.hasText("EFI System"));
    try std.testing.expect(t.hasText("BOOT"));
    try std.testing.expect(t.hasText("/boot/efi"));
    try std.testing.expect(t.hasText("Refresh disks"));

    try t.clickText("/dev/sda1");
    try std.testing.expectEqual(@as(?usize, 0), vs.selected_partition);
    try std.testing.expect(t.hasText("Selected partition"));
    try std.testing.expect(t.hasText("Boot partition"));
}

test "view: empty state offers a rescan" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state = AppState.init(a);
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);
    vs.navigate(.drives);
    var t: ui.Tester = undefined;
    try t.init(std.testing.allocator, ui.View.init(&vs, view.build), .{
        .width = 1120,
        .height = 760,
    });
    defer t.deinit();

    try std.testing.expect(t.hasText("No physical drives detected"));
    try std.testing.expect(t.hasText("Scan again"));
    try std.testing.expect(!t.hasText("Run dry-run"));
}

test "view: dry-run runs, live execution waits for dialog confirmation" {
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    const a = arena_state.allocator();

    var state: AppState = undefined;
    try initFixture(a, &state);
    defer state.deinit();

    var vs = ViewState.init(&state, std.testing.io);
    vs.navigate(.boot_recovery);
    vs.execute_fn = StubExecutor.run;
    StubExecutor.reset();

    var t: ui.Tester = undefined;
    try t.init(std.testing.allocator, ui.View.init(&vs, view.build), .{
        .width = 1120,
        .height = 1200,
    });
    defer t.deinit();

    try t.clickText("Run dry-run");
    t.settle(0.4);
    try std.testing.expectEqual(@as(usize, 1), StubExecutor.calls);
    try std.testing.expect(StubExecutor.last_dry_run);
    try std.testing.expect(t.hasText("Dry-run complete"));

    try t.clickText("Live kexec");
    t.settle(0.2);
    try std.testing.expect(!vs.dry_run);
    try std.testing.expect(t.hasText("Execute live kexec"));

    try t.clickText("Execute live kexec");
    t.settle(0.3);
    try std.testing.expect(vs.confirm_live);
    try std.testing.expectEqual(@as(usize, 1), StubExecutor.calls);
    try std.testing.expect(t.hasText("Execute live kexec jump?"));

    try t.clickText("Cancel");
    t.settle(0.4);
    try std.testing.expect(!vs.confirm_live);
    try std.testing.expectEqual(@as(usize, 1), StubExecutor.calls);

    try t.clickText("Execute live kexec");
    t.settle(0.3);
    try std.testing.expect(vs.confirm_live);

    try t.clickText("Execute kexec -e");
    t.settle(0.4);
    try std.testing.expectEqual(@as(usize, 2), StubExecutor.calls);
    try std.testing.expect(!StubExecutor.last_dry_run);
    try std.testing.expect(!vs.confirm_live);
    try std.testing.expect(vs.outcome != null);
    try std.testing.expect(!vs.outcome.?.dry_run);
    try std.testing.expect(t.hasText("Live kexec executed"));
}
