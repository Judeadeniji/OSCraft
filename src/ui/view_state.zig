//! OSCraft — Native View State & Kexec Actions
//!
//! Interaction state layered over `AppState` for the native nanoui window:
//! disk and partition selection, kexec mode, explicit live-jump confirmation,
//! and fixed-buffer outcome storage. Execution is injectable so tests can
//! verify dry-run and confirmation safety without touching the real kernel.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const services = @import("services.zig");

const AppState = services.AppState;
const KexecResult = services.KexecResult;

pub const KexecExecutor = *const fn (allocator: std.mem.Allocator, io: std.Io, dry_run: bool) anyerror!KexecResult;

/// Result of the last kexec action, kept in fixed storage so the view does
/// not need per-frame heap allocations for its status line.
pub const KexecOutcome = struct {
    ok: bool = false,
    dry_run: bool = true,
    command_buf: [256]u8 = @splat(0),
    command_len: usize = 0,
    message_buf: [256]u8 = @splat(0),
    message_len: usize = 0,

    pub fn command(self: *const KexecOutcome) []const u8 {
        return self.command_buf[0..self.command_len];
    }

    pub fn message(self: *const KexecOutcome) []const u8 {
        return self.message_buf[0..self.message_len];
    }

    fn setCommand(self: *KexecOutcome, text: []const u8) void {
        const n = @min(text.len, self.command_buf.len);
        @memcpy(self.command_buf[0..n], text[0..n]);
        self.command_len = n;
    }

    fn setMessage(self: *KexecOutcome, text: []const u8) void {
        const n = @min(text.len, self.message_buf.len);
        @memcpy(self.message_buf[0..n], text[0..n]);
        self.message_len = n;
    }

    pub fn fromResult(result: KexecResult) KexecOutcome {
        var out: KexecOutcome = .{
            .ok = result.ok,
            .dry_run = result.dryRun,
        };
        out.setCommand(result.command);
        out.setMessage(result.message);
        return out;
    }

    pub fn failure(dry_run: bool, err: anyerror) KexecOutcome {
        var out: KexecOutcome = .{
            .ok = false,
            .dry_run = dry_run,
        };
        out.setCommand("kexec -e");
        var buf: [192]u8 = undefined;
        const msg = std.fmt.bufPrint(&buf, "kexec failed: {s}", .{@errorName(err)}) catch "kexec failed.";
        out.setMessage(msg);
        return out;
    }
};
  /// Current page in the multipage shell.
  pub const Page = enum {
      overview,
      drives,
      expand_storage,
      resize_filesystem,
      btrfs_pool,
      boot_recovery,
      settings,
  };

/// Native-window interaction state layered over the domain AppState.
pub const ViewState = struct {
    app_state: *AppState,
    io: std.Io,

    current_page: Page = .overview,

    /// Wizard step for multi-page flows (expand, resize, etc).
    wizard_step: usize = 0,

    /// Pending disk index for a wizard flow (set when starting from sidebar).
    pending_disk: ?usize = null,

    /// Pending mountpoint for resize flow.
    pending_mount: ?[]const u8 = null,

    selected_partition: ?usize = null,
    dry_run: bool = true,
    confirm_live: bool = false,
    outcome: ?KexecOutcome = null,
    execute_fn: KexecExecutor = services.executeKexecWith,

    pub fn init(app_state: *AppState, io: std.Io) ViewState {
        return .{
            .app_state = app_state,
            .io = io,
        };
    }

    pub fn navigate(self: *ViewState, page: Page) void {
        self.current_page = page;
        self.wizard_step = 0;
        self.pending_disk = null;
        self.pending_mount = null;
        self.outcome = null;
        self.confirm_live = false;
        cChanged(self);
    }

    pub fn selectDisk(self: *ViewState, index: usize) void {
        if (self.confirm_live) return;
        if (index >= self.app_state.diskCount()) return;
        self.app_state.selected_disk = @intCast(index);
        self.selected_partition = null;
    }

    /// Selects or clears the highlighted partition on the current disk.
    pub fn togglePartition(self: *ViewState, index: usize) void {
        if (self.confirm_live) return;
        const d = self.app_state.selectedDisk() orelse return;
        if (index >= d.partitions.items.len) return;
        self.selected_partition = if (self.selected_partition) |sel|
            (if (sel == index) null else index)
        else
            index;
    }

    pub fn refreshDisks(self: *ViewState) void {
        self.app_state.refresh(self.io);
        self.selected_partition = null;
        self.outcome = null;
        self.confirm_live = false;
    }

    /// Runs `kexec -e` in dry-run mode, or live only when the caller carries
    /// an explicit confirmation from the live-jump dialog.
    pub fn runKexec(self: *ViewState, dry_run: bool, confirmed_live: bool) void {
        if (!dry_run and !confirmed_live) {
            self.app_state.setStatus("Live kexec blocked: explicit confirmation required.", .{});
            return;
        }

        var arena_state = std.heap.ArenaAllocator.init(self.app_state.allocator);
        defer arena_state.deinit();
        const arena = arena_state.allocator();

        const result = self.execute_fn(arena, self.io, dry_run) catch |err| {
            self.outcome = KexecOutcome.failure(dry_run, err);
            self.app_state.setStatus("kexec failed: {s}.", .{@errorName(err)});
            return;
        };
        self.outcome = KexecOutcome.fromResult(result);
        self.app_state.setStatus("{s}", .{result.message});
    }

    pub fn startExpand(self: *ViewState, disk_index: usize) void {
        self.current_page = .expand_storage;
        self.wizard_step = 0;
        self.pending_disk = @intCast(disk_index);
        self.outcome = null;
        self.confirm_live = false;
    }

    pub fn startResize(self: *ViewState, mount: []const u8) void {
        self.current_page = .resize_filesystem;
        self.wizard_step = 0;
        self.pending_mount = @as([]const u8, mount);
        self.outcome = null;
        self.confirm_live = false;
    }

    pub fn nextStep(self: *ViewState) void {
        self.wizard_step += 1;
    }

    pub fn prevStep(self: *ViewState) void {
        if (self.wizard_step > 0) self.wizard_step -= 1;
    }

    pub fn resetWizard(self: *ViewState) void {
        self.wizard_step = 0;
        self.outcome = null;
        self.confirm_live = false;
    }
};

/// Mark the view as changed so nanoui redraws.
fn cChanged(v: *ViewState) void {
    // The view's caller sets `c.changed = true` on its context; this is a
    // convenience hook that pages call through their context.
    _ = v;
}
