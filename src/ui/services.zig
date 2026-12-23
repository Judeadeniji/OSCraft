//! OSCraft — Native UI State & Kexec Actions
//!
//! Holds shared AppState (probing, disk selection, status messages) for the
//! native nanoui window and dispatches `kexec -e` in dry-run or live mode.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk = @import("../storage/disk.zig");
const probe = @import("../storage/probe.zig");
const kexec = @import("../boot/kexec.zig");
const exec = @import("../system/exec.zig");

/// Core application state shared by the native UI view and actions.
pub const AppState = struct {
    allocator: std.mem.Allocator,
    disks_list: []disk.Disk,
    selected_disk: i32,
    status_buf: [256]u8,
    status_len: usize,

    pub fn init(allocator: std.mem.Allocator) AppState {
        var s = AppState{
            .allocator = allocator,
            .disks_list = &[_]disk.Disk{},
            .selected_disk = -1,
            .status_buf = undefined,
            .status_len = 0,
        };
        const msg = "Ready.";
        @memcpy(s.status_buf[0..msg.len], msg);
        s.status_len = msg.len;
        return s;
    }

    pub fn deinit(self: *AppState) void {
        for (self.disks_list) |*d| {
            probe.freeDisk(d);
        }
        if (self.disks_list.len > 0) {
            self.allocator.free(self.disks_list);
            self.disks_list = &[_]disk.Disk{};
        }
    }

    pub fn status(self: *const AppState) []const u8 {
        return self.status_buf[0..self.status_len];
    }

    pub fn disks(self: *const AppState) []const disk.Disk {
        return self.disks_list;
    }

    pub fn diskCount(self: *const AppState) usize {
        return self.disks_list.len;
    }

    pub fn selectedDisk(self: *AppState) ?*disk.Disk {
        if (self.selected_disk < 0 or self.selected_disk >= self.disks_list.len) return null;
        return &self.disks_list[@intCast(self.selected_disk)];
    }

    pub fn refresh(self: *AppState, io: std.Io) void {
        self.deinit();
        self.disks_list = probe.probeAllDisksWithMetadata(self.allocator, io) catch &[_]disk.Disk{};
        if (self.disks_list.len > 0) {
            self.selected_disk = 0;
            self.setStatus("Found {d} drive(s).", .{self.disks_list.len});
        } else {
            self.selected_disk = -1;
            self.setStatus("No physical drives detected.", .{});
        }
    }

    pub fn setStatus(self: *AppState, comptime fmt: []const u8, args: anytype) void {
        const written = std.fmt.bufPrint(&self.status_buf, fmt, args) catch self.status_buf[0..0];
        self.status_len = written.len;
    }
};

pub const KexecResult = struct {
    ok: bool,
    dryRun: bool,
    command: []const u8,
    message: []const u8,
};

/// Validates and executes the `kexec -e` jump in dry-run or live mode.
/// Callers own the returned strings through `allocator` (an arena fits).
pub fn executeKexecWith(allocator: std.mem.Allocator, io: std.Io, dry_run: bool) !KexecResult {
    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(allocator, io, mode);
    defer executor.deinit();

    const args = try kexec.KexecStagePlan.buildExecuteArgs(allocator);
    defer allocator.free(args);
    const cmd_str = try std.mem.join(allocator, " ", args);

    try executor.executeKexecJump();

    return .{
        .ok = true,
        .dryRun = dry_run,
        .command = cmd_str,
        .message = if (dry_run)
            "Dry-run validated: kexec -e staged without rebooting."
        else
            "kexec -e executed.",
    };
}
