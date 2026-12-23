//! OSCraft — Boot Partition Classification Helpers
//!
//! Recognizes boot-related mountpoints and heuristically identifies EFI,
//! boot, and live-boot partitions for the native UI.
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
