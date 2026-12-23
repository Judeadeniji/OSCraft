//! OSCraft — Daemon Server Request Handling Tests
//!
//! Exercises the socket-independent request handler: ping responses, protocol
//! rejection, fail-closed authorization for live mutations, and dry-run CLI
//! dispatch through a configured binary.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const server = @import("server.zig");

fn arenaFor(arena_state: *std.heap.ArenaAllocator) std.mem.Allocator {
    return arena_state.allocator();
}

test "unit: daemon handler answers ping without authorization" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arenaFor(&arena_state);

    const response = server.handleRequestLine(
        arena,
        testing.io,
        "{\"action\":\"ping\"}",
        null,
        .{},
    );

    try testing.expect(response.ok);
    try testing.expectEqualStrings("ping", response.action);
    try testing.expectEqualStrings("pong\n", response.stdout.?);
}

test "unit: daemon handler rejects malformed requests and unauthorized live mutations" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arenaFor(&arena_state);

    const malformed = server.handleRequestLine(arena, testing.io, "{not-json", null, .{});
    try testing.expect(!malformed.ok);
    try testing.expectEqualStrings("InvalidJson", malformed.error_message.?);

    const denied = server.handleRequestLine(
        arena,
        testing.io,
        "{\"action\":\"resize\",\"args\":[\"--device=/dev/sda2\",\"--dry-run=false\"],\"live\":true}",
        null,
        .{ .cli_bin = "/nonexistent/oscraft" },
    );
    try testing.expect(!denied.ok);
    try testing.expectEqualStrings("resize", denied.action);
    try testing.expectEqualStrings("Polkit authorization denied", denied.error_message.?);
}

test "unit: daemon socket group lookup parses etc group format" {
    const testing = std.testing;
    const content =
        \\# comment
        \\root:x:0:
        \\oscraft:x:995:
        \\wheel:x:10:root
    ;

    try testing.expectEqual(@as(?u32, 995), server.parseGidFromGroupFile(content, "oscraft"));
    try testing.expectEqual(@as(?u32, 0), server.parseGidFromGroupFile(content, "root"));
    try testing.expectEqual(@as(?u32, null), server.parseGidFromGroupFile(content, "missing"));
    try testing.expectEqual(@as(?u32, null), server.parseGidFromGroupFile("oscraft:x:notanumber:\n", "oscraft"));
}

test "unit: daemon handler runs dry-run requests through the configured CLI" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arenaFor(&arena_state);

    const response = server.handleRequestLine(
        arena,
        testing.io,
        "{\"action\":\"scan\",\"args\":[\"--disk=/dev/sda\"],\"live\":false}",
        null,
        .{ .cli_bin = "/bin/true" },
    );

    try testing.expect(response.ok);
    try testing.expectEqualStrings("scan", response.action);
    try testing.expect(response.dry_run);
    try testing.expectEqual(@as(?u8, 0), response.exit_code);
}
