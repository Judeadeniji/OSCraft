//! OSCraft — Application State & Web IPC Unit Tests
//!
//! Tests AppState lifecycle and selection, DTO serialization for the webview,
//! boot-partition detection, and registered IPC service names.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("../storage/disk.zig");
const app = @import("app.zig");

test "app: AppState initialization and status" {
    const allocator = std.testing.allocator;

    var state = app.AppState.init(allocator);
    defer state.deinit();

    try std.testing.expectEqualStrings("Ready.", state.status());
    try std.testing.expectEqual(@as(usize, 0), state.diskCount());
    try std.testing.expectEqual(@as(i32, -1), state.selected_disk);
    try std.testing.expect(state.selectedDisk() == null);

    state.setStatus("Scanned {d} disks.", .{3});
    try std.testing.expectEqualStrings("Scanned 3 disks.", state.status());
}

test "app: AppState selectedDisk management" {
    const allocator = std.testing.allocator;

    var state = app.AppState.init(allocator);
    defer state.deinit();

    const sda_node = try allocator.dupe(u8, "/dev/sda");
    const sdb_node = try allocator.dupe(u8, "/dev/sdb");

    var fake_disks = try allocator.alloc(disk.Disk, 2);
    fake_disks[0] = disk.Disk{
        .allocator = allocator,
        .name = "sda",
        .node = sda_node,
        .model = "Drive 1",
        .size_sectors = 1000,
        .size_bytes = 1000 * 512,
        .partitions = .empty,
        .gaps = .empty,
    };
    fake_disks[1] = disk.Disk{
        .allocator = allocator,
        .name = "sdb",
        .node = sdb_node,
        .model = "Drive 2",
        .size_sectors = 2000,
        .size_bytes = 2000 * 512,
        .partitions = .empty,
        .gaps = .empty,
    };

    state.disks_list = fake_disks;
    state.selected_disk = 1;

    const sel = state.selectedDisk();
    try std.testing.expect(sel != null);
    try std.testing.expectEqualStrings("sdb", sel.?.name);

    state.selected_disk = -1;
    try std.testing.expect(state.selectedDisk() == null);
}

test "app: toDto serialization for webview" {
    const allocator = std.testing.allocator;

    var state = app.AppState.init(allocator);
    defer state.deinit();

    const sda_node = try allocator.dupe(u8, "/dev/sda");
    var fake_disks = try allocator.alloc(disk.Disk, 1);
    fake_disks[0] = disk.Disk{
        .allocator = allocator,
        .name = "sda",
        .node = sda_node,
        .model = "Test Drive",
        .size_sectors = 1000,
        .size_bytes = 1000 * 512,
        .partitions = .empty,
        .gaps = .empty,
    };

    state.disks_list = fake_disks;

    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const dtos = try state.toDto(arena_state.allocator());

    try std.testing.expectEqual(@as(usize, 1), dtos.len);
    try std.testing.expectEqualStrings("/dev/sda", dtos[0].path);
    try std.testing.expectEqualStrings("Test Drive", dtos[0].model);
    try std.testing.expectEqual(disk.PartitionTableType.GPT, dtos[0].tableType);
}

test "app: isBootPartition detection and IPC service names" {
    try std.testing.expectEqualStrings("storage", app.StorageService.nanoui_name);
    try std.testing.expectEqualStrings("kernel", app.KernelService.nanoui_name);

    const efi_part = disk.Partition{
        .name = "nvme0n1p1",
        .node = "/dev/nvme0n1p1",
        .part_num = 1,
        .start_sector = 2048,
        .size_sectors = 2097152,
        .size_bytes = 1073741824,
        .fstype = "vfat",
        .label = "EFI System",
        .mountpoint = "/boot/efi",
    };
    try std.testing.expect(app.isBootPartition(efi_part));

    const root_part = disk.Partition{
        .name = "nvme0n1p2",
        .node = "/dev/nvme0n1p2",
        .part_num = 2,
        .start_sector = 2099200,
        .size_sectors = 4096000,
        .size_bytes = 2097152000,
        .fstype = "btrfs",
        .label = "OSCraft-Root",
        .mountpoint = "/",
    };
    try std.testing.expect(!app.isBootPartition(root_part));
}
