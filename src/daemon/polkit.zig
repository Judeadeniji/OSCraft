//! OSCraft — Privileged Daemon: Polkit Authorization
//!
//! Authorizes live mutations through `pkcheck` using the caller's pid obtained
//! from `SO_PEERCRED` on the Unix-domain socket. Root (uid 0) is implicitly
//! authorized; every non-root live request must pass Polkit.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");

pub const action_id = "org.oscraft.mutate";

pub const PkcheckTimeoutSeconds: u32 = 30;

/// Builds `pkcheck --action-id <action> --process <pid>`. Caller frees each
/// owned string in the returned slice and the slice itself.
pub fn buildPkcheckArgs(
    allocator: std.mem.Allocator,
    action: []const u8,
    pid: i32,
) ![]const []const u8 {
    if (action.len == 0) return error.EmptyActionId;
    if (pid <= 0) return error.InvalidPeerPid;

    const pid_str = try std.fmt.allocPrint(allocator, "{d}", .{pid});
    errdefer allocator.free(pid_str);
    const args = try allocator.alloc([]const u8, 5);
    args[0] = "pkcheck";
    args[1] = "--action-id";
    args[2] = action;
    args[3] = "--process";
    args[4] = pid_str;
    return args;
}

pub fn freePkcheckArgs(allocator: std.mem.Allocator, args: []const []const u8) void {
    if (args.len >= 5) allocator.free(args[4]);
    allocator.free(args);
}

/// Returns true when `peer_uid` is root or `pkcheck` authorizes `peer_pid` for
/// the requested action. Missing/unrunnable `pkcheck` fails closed.
pub fn authorize(
    allocator: std.mem.Allocator,
    io: std.Io,
    peer_uid: ?u32,
    peer_pid: i32,
    action: []const u8,
) bool {
    const uid = peer_uid orelse return false;
    if (uid == 0) return true;
    if (peer_pid <= 0) return false;

    const args = buildPkcheckArgs(allocator, action, peer_pid) catch return false;
    defer freePkcheckArgs(allocator, args);

    const res = std.process.run(allocator, io, .{
        .argv = args,
        .timeout = .{ .duration = .{
            .raw = .fromSeconds(PkcheckTimeoutSeconds),
            .clock = .awake,
        } },
        .stdout_limit = .limited(64 * 1024),
        .stderr_limit = .limited(64 * 1024),
    }) catch return false;
    defer {
        allocator.free(res.stdout);
        allocator.free(res.stderr);
    }
    return res.term.success();
}
