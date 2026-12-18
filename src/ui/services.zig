//! OSCraft — Nanoui Webview IPC Services
//!
//! Holds shared AppState (probing, disk selection, status messages) and defines
//! the nanoui IPC services: `storage.probeDisks` returns disk DTOs and
//! `kernel.executeKexec` dispatches `kexec -e` in dry-run or live mode.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const disk = @import("../storage/disk.zig");
const probe = @import("../storage/probe.zig");
const kexec = @import("../boot/kexec.zig");
const exec = @import("../system/exec.zig");
const dto = @import("dto.zig");

/// Core application state shared between the host process and webview IPC.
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
        self.disks_list = probe.probeAllDisks(self.allocator, io) catch &[_]disk.Disk{};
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

    pub fn toDto(self: *const AppState, arena: std.mem.Allocator) ![]dto.DiskDto {
        return dto.disksToDto(arena, self.disks_list);
    }
};

/// Service bound to nanoui webview IPC under the "storage" namespace.
pub const StorageService = struct {
    pub const nanoui_name = "storage";

    app_state: *AppState,
    io: std.Io,

    pub const nanoui_params = .{
        .probeDisks = .{},
    };

    pub fn probeDisks(self: *StorageService, call: *nanoui.Call) ![]dto.DiskDto {
        self.app_state.refresh(self.io);
        return self.app_state.toDto(call.arena);
    }
};

pub const ExecuteKexecOptions = struct {
    dryRun: bool = true,
};

pub const KexecResult = struct {
    ok: bool,
    dryRun: bool,
    command: []const u8,
    message: []const u8,
};

/// Service bound to nanoui webview IPC under the "kernel" namespace.
pub const KernelService = struct {
    pub const nanoui_name = "kernel";

    io: std.Io,

    pub const nanoui_params = .{
        .executeKexec = .{"opts"},
    };

    pub fn executeKexec(self: *KernelService, call: *nanoui.Call, opts: ExecuteKexecOptions) !KexecResult {
        const mode: exec.ExecutionMode = if (opts.dryRun) .dry_run else .live;
        var executor = exec.SystemExecutor.init(call.arena, self.io, mode);
        defer executor.deinit();

        const args = try kexec.KexecStagePlan.buildExecuteArgs(call.arena);
        const cmd_str = try std.mem.join(call.arena, " ", args);

        try executor.executeKexecJump();

        return .{
            .ok = true,
            .dryRun = opts.dryRun,
            .command = cmd_str,
            .message = if (opts.dryRun)
                "Dry-run validated: kexec -e staged without rebooting."
            else
                "kexec -e executed.",
        };
    }
};
