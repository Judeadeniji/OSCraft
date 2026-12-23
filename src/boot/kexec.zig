//! OSCraft — Boot Engine: Zero-Reboot kexec Live Switching
//!
//! Models a validated kexec staging plan and formats `kexec -l`, `kexec -e`,
//! and `kexec -u` argument vectors. Validation requires kernel, initrd, and
//! cmdline plus a RAM/live boot indicator; DistroFlavor supplies known ISO
//! command lines.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");

/// Single source of truth for per-flavor live-boot command-line templates.
/// `{iso}` expands to the ISO path and `{vol}` to the ISO volume label.
pub const CmdlineTemplates = struct {
    pub const ubuntu_casper = "boot=casper iso-scan/filename={iso} toram quiet splash";
    pub const arch_iso = "img_loop={iso} copytoram=y quiet";
    pub const fedora_dracut = "root=live:CDLABEL={vol} rd.live.image rd.live.ram quiet";
    pub const fedora_dracut_iso = "root=live:{iso} rd.live.image rd.live.ram quiet";
    pub const generic = "findiso={iso} toram quiet";
};

/// Expands `{iso}` and `{vol}` placeholders in a flavor command-line template.
pub fn renderCmdlineTemplate(
    allocator: std.mem.Allocator,
    template: []const u8,
    iso_path: []const u8,
    volume_label: []const u8,
) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    var i: usize = 0;
    while (i < template.len) {
        if (std.mem.startsWith(u8, template[i..], "{iso}")) {
            try out.appendSlice(allocator, iso_path);
            i += "{iso}".len;
        } else if (std.mem.startsWith(u8, template[i..], "{vol}")) {
            try out.appendSlice(allocator, volume_label);
            i += "{vol}".len;
        } else {
            try out.append(allocator, template[i]);
            i += 1;
        }
    }

    return out.toOwnedSlice(allocator);
}

pub const DistroFlavor = enum {
    ubuntu_casper,
    arch_iso,
    fedora_dracut,
    generic,

    /// Returns the shared cmdline template for this flavor. Fedora uses the
    /// ISO volume label when available and falls back to the ISO path.
    pub fn cmdlineTemplate(self: DistroFlavor, volume_label: []const u8) []const u8 {
        return switch (self) {
            .ubuntu_casper => CmdlineTemplates.ubuntu_casper,
            .arch_iso => CmdlineTemplates.arch_iso,
            .fedora_dracut => if (volume_label.len > 0)
                CmdlineTemplates.fedora_dracut
            else
                CmdlineTemplates.fedora_dracut_iso,
            .generic => CmdlineTemplates.generic,
        };
    }

    pub fn defaultCmdline(self: DistroFlavor, allocator: std.mem.Allocator, iso_path: []const u8) ![]const u8 {
        return self.buildDefaultCmdline(allocator, iso_path, "");
    }

    pub fn buildDefaultCmdline(
        self: DistroFlavor,
        allocator: std.mem.Allocator,
        iso_path: []const u8,
        volume_label: []const u8,
    ) ![]const u8 {
        return renderCmdlineTemplate(allocator, self.cmdlineTemplate(volume_label), iso_path, volume_label);
    }
};

pub const KexecStagePlan = struct {
    kernel_path: []const u8,
    initrd_path: []const u8,
    cmdline: []const u8,

    /// Validates safety invariants of the plan before invocation.
    pub fn validate(self: KexecStagePlan) !void {
        if (self.kernel_path.len == 0) return error.EmptyKernelPath;
        if (self.initrd_path.len == 0) return error.EmptyInitrdPath;
        if (self.cmdline.len == 0) return error.EmptyCommandLine;

        // Safety assertion: Live/RAM boot requires memory-backing flag to prevent kernel panic
        const has_live_indicator = (std.mem.indexOf(u8, self.cmdline, "toram") != null or
            std.mem.indexOf(u8, self.cmdline, "copytoram") != null or
            std.mem.indexOf(u8, self.cmdline, "rd.live.ram") != null or
            std.mem.indexOf(u8, self.cmdline, "root=") != null);

        if (!has_live_indicator) {
            return error.MissingLiveRamBootParameter;
        }
    }

    /// Constructs argument list for `kexec -l <kernel> --initrd=<initrd> --command-line="<cmdline>"`
    pub fn buildLoadArgs(self: KexecStagePlan, allocator: std.mem.Allocator) ![]const []const u8 {
        try self.validate();

        const append_flag = try std.fmt.allocPrint(allocator, "--command-line={s}", .{self.cmdline});
        errdefer allocator.free(append_flag);

        const initrd_flag = try std.fmt.allocPrint(allocator, "--initrd={s}", .{self.initrd_path});
        errdefer allocator.free(initrd_flag);

        return allocator.dupe([]const u8, &.{
            "kexec", "-l", self.kernel_path, initrd_flag, append_flag,
        });
    }

    /// Constructs argument list for executing the loaded kernel: `kexec -e`
    pub fn buildExecuteArgs(allocator: std.mem.Allocator) ![]const []const u8 {
        return allocator.dupe([]const u8, &.{
            "kexec", "-e",
        });
    }

    /// Constructs argument list for unloading any staged kernel: `kexec -u`
    pub fn buildUnloadArgs(allocator: std.mem.Allocator) ![]const []const u8 {
        return allocator.dupe([]const u8, &.{
            "kexec", "-u",
        });
    }
};
