//! OSCraft — Daemon Polkit Authorization Tests
//!
//! Verifies pkcheck argv construction and fail-closed behavior for root,
//! invalid pid, and missing peer credentials. Live pkcheck execution is not
//! required by unit tests.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const polkit = @import("polkit.zig");

test "unit: build pkcheck arguments and reject invalid inputs" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const args = try polkit.buildPkcheckArgs(allocator, polkit.action_id, 4242);
    defer polkit.freePkcheckArgs(allocator, args);

    try testing.expectEqual(@as(usize, 5), args.len);
    try testing.expectEqualStrings("pkcheck", args[0]);
    try testing.expectEqualStrings("--action-id", args[1]);
    try testing.expectEqualStrings("org.oscraft.mutate", args[2]);
    try testing.expectEqualStrings("--process", args[3]);
    try testing.expectEqualStrings("4242", args[4]);

    try testing.expectError(error.EmptyActionId, polkit.buildPkcheckArgs(allocator, "", 1));
    try testing.expectError(error.InvalidPeerPid, polkit.buildPkcheckArgs(allocator, polkit.action_id, 0));
    try testing.expectError(error.InvalidPeerPid, polkit.buildPkcheckArgs(allocator, polkit.action_id, -5));
}

test "unit: root is authorized and missing credentials fail closed" {
    const testing = std.testing;
    const allocator = testing.allocator;

    try testing.expect(polkit.authorize(allocator, testing.io, 0, -1, polkit.action_id));
    try testing.expect(!polkit.authorize(allocator, testing.io, null, 1, polkit.action_id));
    try testing.expect(!polkit.authorize(allocator, testing.io, 1000, -1, polkit.action_id));
}
