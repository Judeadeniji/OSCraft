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
    tableType: []const u8,
    partitions: []const PartitionDto,
};

/// Returns true if a partition appears to be an EFI, boot, or live-boot partition.
pub fn isBootPartition(p: disk.Partition) bool {
    if (p.mountpoint) |mp| {
        if (std.mem.eql(u8, mp, "/boot") or
            std.mem.eql(u8, mp, "/boot/efi") or
            std.mem.eql(u8, mp, "/efi") or
            std.mem.eql(u8, mp, "/run/live"))
        {
            return true;
        }
    }
    if (p.fstype) |fs| {
        if (std.mem.eql(u8, fs, "vfat") or std.mem.eql(u8, fs, "fat32")) {
            if (p.label) |lbl| {
                if (std.mem.indexOf(u8, lbl, "EFI") != null or
                    std.mem.indexOf(u8, lbl, "BOOT") != null or
                    std.mem.indexOf(u8, lbl, "boot") != null)
                {
                    return true;
                }
            }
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
            .tableType = "GPT",
            .partitions = parts,
        };
    }
    return dtos;
}
