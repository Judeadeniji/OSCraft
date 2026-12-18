//! OSCraft — Webview Wire DTOs & Domain Mapping
//!
//! Defines JSON wire types (DiskDto, PartitionDto) for the webview and maps
//! domain Disk/Partition data into them. Includes BootMountKind and
//! isBootPartition heuristics for mountpoints, EFI filesystems, and live mounts.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("../storage/disk.zig");

/// Boot-related mountpoints recognized by the UI.
pub const BootMountKind = enum {
    boot,
    boot_efi,
    efi,
    live,

    const map = std.StaticStringMap(BootMountKind).initComptime(.{
        .{ "/boot", .boot },
        .{ "/boot/efi", .boot_efi },
        .{ "/efi", .efi },
        .{ "/run/live", .live },
    });

    pub fn fromMountPoint(mp: []const u8) ?BootMountKind {
        return map.get(mp);
    }
};

/// JSON-serializable partition representation for the webview frontend.
pub const PartitionDto = struct {
    name: []const u8,
    label: []const u8,
    fsType: []const u8,
    sizeBytes: u64,
    mountPoint: ?[]const u8 = null,
    isBoot: bool = false,
};

/// JSON-serializable disk representation for the webview frontend.
pub const DiskDto = struct {
    path: []const u8,
    model: []const u8,
    sizeBytes: u64,
    tableType: disk.PartitionTableType,
    partitions: []const PartitionDto,
};

/// Returns true if a partition appears to be an EFI, boot, or live-boot partition.
pub fn isBootPartition(p: disk.Partition) bool {
    if (p.mountpoint) |mp| {
        if (BootMountKind.fromMountPoint(mp) != null) return true;
    }
    if (p.fstype) |fs| {
        switch (disk.FilesystemType.fromString(fs)) {
            .vfat, .fat32 => {
                if (p.label) |lbl| {
                    if (std.mem.indexOf(u8, lbl, "EFI") != null or
                        std.mem.indexOf(u8, lbl, "BOOT") != null or
                        std.mem.indexOf(u8, lbl, "boot") != null)
                    {
                        return true;
                    }
                }
            },
            else => {},
        }
    }
    return false;
}

/// Serializes probed disks into DTOs allocated on `arena` for webview consumption.
pub fn disksToDto(arena: std.mem.Allocator, disks_list: []const disk.Disk) ![]DiskDto {
    const dtos = try arena.alloc(DiskDto, disks_list.len);
    for (disks_list, 0..) |d, i| {
        const parts = try arena.alloc(PartitionDto, d.partitions.items.len);
        for (d.partitions.items, 0..) |p, j| {
            parts[j] = .{
                .name = p.node,
                .label = p.label orelse p.name,
                .fsType = p.fstype orelse "unknown",
                .sizeBytes = p.size_bytes,
                .mountPoint = p.mountpoint,
                .isBoot = isBootPartition(p),
            };
        }
        dtos[i] = .{
            .path = d.node,
            .model = d.model,
            .sizeBytes = d.size_bytes,
            .tableType = d.table_type,
            .partitions = parts,
        };
    }
    return dtos;
}
