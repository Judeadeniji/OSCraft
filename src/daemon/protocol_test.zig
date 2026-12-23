//! OSCraft — Daemon IPC Protocol Tests
//!
//! Verifies JSON request parsing, strict action/flag allowlisting, live-mode
//! consistency, Polkit gating, CLI argv construction, and response encoding.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const protocol = @import("protocol.zig");

fn parseInArena(arena: std.mem.Allocator, line: []const u8) !protocol.ParsedRequest {
    return protocol.parseRequest(arena, line);
}

test "unit: parse ping, scan, and dry-run resize requests" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const ping = try parseInArena(arena, "{\"action\":\"ping\"}");
    try testing.expectEqual(protocol.Action.ping, ping.action);
    try testing.expect(!ping.live);
    try testing.expect(!protocol.requiresPolkit(ping));

    const scan = try parseInArena(arena, "{\"action\":\"scan\",\"args\":[\"--disk=/dev/sda\"],\"live\":false}");
    try testing.expectEqual(protocol.Action.scan, scan.action);
    try testing.expectEqual(@as(usize, 1), scan.args.len);

    const resize = try parseInArena(arena, "{\"action\":\"resize\",\"args\":[\"--device=/dev/sda2\",\"--mount=/\",\"--dry-run=false\"],\"live\":true}");
    try testing.expectEqual(protocol.Action.resize, resize.action);
    try testing.expect(resize.live);
    try testing.expect(protocol.requiresPolkit(resize));

    const argv = try protocol.buildCliArgv(arena, "/usr/bin/oscraft", resize);
    try testing.expectEqual(@as(usize, 5), argv.len);
    try testing.expectEqualStrings("/usr/bin/oscraft", argv[0]);
    try testing.expectEqualStrings("resize", argv[1]);
    try testing.expectEqualStrings("--device=/dev/sda2", argv[2]);
}

test "unit: reject disallowed flags, values, unknown actions, and live mismatch" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    try testing.expectError(
        error.UnknownAction,
        parseInArena(arena, "{\"action\":\"shell\",\"args\":[\"rm\"]}"),
    );
    try testing.expectError(
        error.FlagNotAllowed,
        parseInArena(arena, "{\"action\":\"resize\",\"args\":[\"--device=/dev/sda2\",\"--evil=true\"]}"),
    );
    try testing.expectError(
        error.InvalidFlagValue,
        parseInArena(arena, "{\"action\":\"resize\",\"args\":[\"--fstype=zfs\"]}"),
    );
    try testing.expectError(
        error.InvalidFlagValue,
        parseInArena(arena, "{\"action\":\"btrfs\",\"args\":[\"--action=destroy\"]}"),
    );
    try testing.expectError(
        error.InvalidFlagValue,
        parseInArena(arena, "{\"action\":\"loopback-gen\",\"args\":[\"/boot/test.iso\",\"--flavor=zfs\"]}"),
    );
    try testing.expectError(
        error.InvalidFlagValue,
        parseInArena(arena, "{\"action\":\"boot-clean\",\"args\":[\"--delete-entry=nothex\"]}"),
    );
    try testing.expectError(
        error.InvalidFlagValue,
        parseInArena(arena, "{\"action\":\"boot-clean\",\"args\":[\"--order=0001,nope\"]}"),
    );
    try testing.expectError(
        error.MissingFlagValue,
        parseInArena(arena, "{\"action\":\"expand\",\"args\":[\"--disk\"]}"),
    );
    try testing.expectError(
        error.LiveModeMismatch,
        parseInArena(arena, "{\"action\":\"expand\",\"args\":[\"--disk=/dev/sda\"],\"live\":true}"),
    );
    try testing.expectError(
        error.LiveModeMismatch,
        parseInArena(arena, "{\"action\":\"expand\",\"args\":[\"--disk=/dev/sda\",\"--dry-run=false\"],\"live\":false}"),
    );
    try testing.expectError(
        error.ControlCharacterInArgument,
        parseInArena(arena, "{\"action\":\"scan\",\"args\":[\"--disk=/dev/sda\\nrm\"]}"),
    );
    try testing.expectError(
        error.PingCannotBeLive,
        parseInArena(arena, "{\"action\":\"ping\",\"live\":true}"),
    );
    try testing.expectError(
        error.InvalidJson,
        parseInArena(arena, "{not-json"),
    );
}

test "unit: positional validation for kexec-stage, iso-kexec, and loopback-gen" {
    const testing = std.testing;
    var arena_state = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const kexec_req = try parseInArena(arena, "{\"action\":\"kexec-stage\",\"args\":[\"/boot/vmlinuz\",\"/boot/initrd\",\"--cmdline=toram quiet\"]}");
    try testing.expectEqual(protocol.Action.kexec_stage, kexec_req.action);

    const unload_req = try parseInArena(arena, "{\"action\":\"kexec-stage\",\"args\":[\"--unload=true\"]}");
    try testing.expectEqual(protocol.Action.kexec_stage, unload_req.action);

    const iso_req = try parseInArena(arena, "{\"action\":\"iso-kexec\",\"args\":[\"/boot/test.iso\",\"--stage-dir=/run/oscraft/kexec\"]}");
    try testing.expectEqual(protocol.Action.iso_kexec, iso_req.action);

    const loop_req = try parseInArena(arena, "{\"action\":\"loopback-gen\",\"args\":[\"/boot/test.iso\",\"--title=Test\"]}");
    try testing.expectEqual(protocol.Action.loopback_gen, loop_req.action);

    try testing.expectError(
        error.WrongPositionalCount,
        parseInArena(arena, "{\"action\":\"iso-kexec\",\"args\":[]}"),
    );
    try testing.expectError(
        error.WrongPositionalCount,
        parseInArena(arena, "{\"action\":\"kexec-stage\",\"args\":[\"/boot/vmlinuz\"]}"),
    );
    try testing.expectError(
        error.WrongPositionalCount,
        parseInArena(arena, "{\"action\":\"scan\",\"args\":[\"extra\"]}"),
    );
}

test "unit: encodeResponse produces parseable JSON" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const encoded = try protocol.encodeResponse(allocator, .{
        .ok = true,
        .action = "ping",
        .dry_run = true,
        .stdout = "pong\n",
    });
    defer allocator.free(encoded);

    const parsed = try std.json.parseFromSlice(std.json.Value, allocator, encoded, .{});
    defer parsed.deinit();
    const obj = parsed.value.object;
    try testing.expect(obj.get("ok").?.bool);
    try testing.expectEqualStrings("ping", obj.get("action").?.string);
    try testing.expectEqualStrings("pong\n", obj.get("stdout").?.string);
}
