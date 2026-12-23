//! OSCraft — Privileged Daemon: Unix-Domain Socket Server
//!
//! Serves newline-delimited JSON requests over a Unix-domain socket
//! (`/run/oscraftd.sock` by default), extracts peer credentials with
//! `SO_PEERCRED`, enforces Polkit authorization on live mutations, and
//! dispatches validated requests to the `oscraft` CLI binary with bounded
//! time and output limits.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const protocol = @import("protocol.zig");
const polkit = @import("polkit.zig");

const Io = std.Io;

pub const default_socket_path = "/run/oscraftd.sock";
pub const default_cli_bin = "/usr/bin/oscraft";

pub const Config = struct {
    socket_path: []const u8 = default_socket_path,
    cli_bin: []const u8 = default_cli_bin,
    /// Handle one connection then return (useful for socket-activated or test runs).
    once: bool = false,
    /// Timeout for CLI subprocesses in seconds.
    command_timeout_seconds: u32 = 600,
};

pub const PeerCred = extern struct {
    pid: i32,
    uid: u32,
    gid: u32,
};

pub fn peerCredentials(socket_handle: std.posix.fd_t) ?PeerCred {
    var cred: PeerCred = undefined;
    var optlen: std.os.linux.socklen_t = @sizeOf(PeerCred);
    const rc = std.os.linux.getsockopt(
        socket_handle,
        @intCast(std.os.linux.SOL.SOCKET),
        std.os.linux.SO.PEERCRED,
        @ptrCast(&cred),
        &optlen,
    );
    if (std.os.linux.errno(rc) != .SUCCESS) return null;
    if (optlen < @sizeOf(PeerCred)) return null;
    return cred;
}

fn sendResponse(
    allocator: std.mem.Allocator,
    io: Io,
    stream: std.Io.net.Stream,
    response: protocol.Response,
) void {
    const encoded = protocol.encodeResponse(allocator, response) catch return;
    defer allocator.free(encoded);

    var wbuf: [4096]u8 = undefined;
    var writer = std.Io.net.Stream.Writer.init(stream, io, &wbuf);
    writer.interface.writeAll(encoded) catch return;
    writer.interface.writeAll("\n") catch return;
    writer.interface.flush() catch return;
}

/// Processes one already-read request line and returns the response. All
/// response strings (including subprocess stdout/stderr) are allocated from
/// `allocator`, so callers should pass an arena. Pure enough for unit tests and
/// shared verbatim with the socket loop.
pub fn handleRequestLine(
    allocator: std.mem.Allocator,
    io: Io,
    line: []const u8,
    cred: ?PeerCred,
    config: Config,
) protocol.Response {
    const req = protocol.parseRequest(allocator, line) catch |err| {
        return .{
            .ok = false,
            .action = "",
            .error_message = @errorName(err),
        };
    };

    if (req.action == .ping) {
        return .{
            .ok = true,
            .action = "ping",
            .dry_run = true,
            .stdout = "pong\n",
        };
    }

    if (protocol.requiresPolkit(req)) {
        const peer_uid: ?u32 = if (cred) |c| c.uid else null;
        const peer_pid: i32 = if (cred) |c| c.pid else -1;
        if (!polkit.authorize(allocator, io, peer_uid, peer_pid, polkit.action_id)) {
            return .{
                .ok = false,
                .action = req.action.cliName(),
                .dry_run = !req.live,
                .error_message = "Polkit authorization denied",
            };
        }
    }

    const argv = protocol.buildCliArgv(allocator, config.cli_bin, req) catch |err| {
        return .{
            .ok = false,
            .action = req.action.cliName(),
            .dry_run = !req.live,
            .error_message = @errorName(err),
        };
    };

    const res = std.process.run(allocator, io, .{
        .argv = argv,
        .timeout = .{ .duration = .{
            .raw = .fromSeconds(config.command_timeout_seconds),
            .clock = .awake,
        } },
        .stdout_limit = .limited(1024 * 1024),
        .stderr_limit = .limited(1024 * 1024),
    }) catch |err| {
        return .{
            .ok = false,
            .action = req.action.cliName(),
            .dry_run = !req.live,
            .error_message = @errorName(err),
        };
    };

    const exit_code: ?u8 = switch (res.term) {
        .exited => |code| code,
        else => null,
    };
    return .{
        .ok = res.term.success(),
        .action = req.action.cliName(),
        .dry_run = !req.live,
        .exit_code = exit_code,
        .stdout = res.stdout,
        .stderr = res.stderr,
        .error_message = if (res.term.success()) null else "CLI command failed",
    };
}

fn handleConnection(
    allocator: std.mem.Allocator,
    io: Io,
    stream: std.Io.net.Stream,
    config: Config,
) void {
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const cred = peerCredentials(stream.socket.handle);

    var rbuf: [4096]u8 = undefined;
    var reader = std.Io.net.Stream.Reader.init(stream, io, &rbuf);
    const line_opt = reader.interface.takeDelimiter('\n') catch null;
    const raw_line = line_opt orelse {
        sendResponse(allocator, io, stream, .{
            .ok = false,
            .action = "",
            .error_message = "empty or malformed request",
        });
        return;
    };
    const line = std.mem.trim(u8, raw_line, " \t\r");

    sendResponse(allocator, io, stream, handleRequestLine(arena, io, line, cred, config));
}

pub const socket_group_name = "oscraft";

/// Parses a gid for `group_name` out of `/etc/group`-formatted text. Pure and
/// testable so socket permission setup does not depend on host group state.
pub fn parseGidFromGroupFile(content: []const u8, group_name: []const u8) ?u32 {
    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        if (line.len == 0 or line[0] == '#') continue;
        var fields = std.mem.splitScalar(u8, line, ':');
        const name = fields.next() orelse continue;
        _ = fields.next() orelse continue; // password placeholder
        const gid_text = fields.next() orelse continue;
        if (!std.mem.eql(u8, name, group_name)) continue;
        return std.fmt.parseInt(u32, gid_text, 10) catch null;
    }
    return null;
}

fn findGroupGid(allocator: std.mem.Allocator, io: Io, group_name: []const u8) ?u32 {
    var file = Io.Dir.openFileAbsolute(io, "/etc/group", .{}) catch return null;
    defer file.close(io);
    const buf = allocator.alloc(u8, 64 * 1024) catch return null;
    defer allocator.free(buf);
    const n = file.readPositionalAll(io, buf, 0) catch return null;
    return parseGidFromGroupFile(buf[0..n], group_name);
}

/// Restricts the socket to root + the `oscraft` group (0660) when that group
/// exists, falling back to root-only access.
fn configureSocketPermissions(allocator: std.mem.Allocator, io: Io, socket_path: []const u8) void {
    const path_z = allocator.dupeSentinel(u8, socket_path, 0) catch return;
    defer allocator.free(path_z);
    if (findGroupGid(allocator, io, socket_group_name)) |gid| {
        _ = std.os.linux.chown(path_z.ptr, 0, gid);
    }
    _ = std.os.linux.chmod(path_z.ptr, 0o660);
}

/// Runs the daemon accept loop until an unrecoverable error. Handles one
/// connection at a time; each connection is bounded by the request line size,
/// Polkit timeout, and CLI subprocess timeout.
pub fn serve(allocator: std.mem.Allocator, io: Io, config: Config) !void {
    const address = try std.Io.net.UnixAddress.init(config.socket_path);

    // Remove a stale socket path left by a prior unclean shutdown.
    Io.Dir.deleteFileAbsolute(io, config.socket_path) catch {};

    var server = try address.listen(io, .{});
    defer server.deinit(io);

    configureSocketPermissions(allocator, io, config.socket_path);

    if (config.once) {
        var stream = try server.accept(io);
        handleConnection(allocator, io, stream, config);
        stream.close(io);
        return;
    }

    while (true) {
        var stream = server.accept(io) catch |err| switch (err) {
            error.Canceled => return,
            else => continue,
        };
        handleConnection(allocator, io, stream, config);
        stream.close(io);
    }
}
