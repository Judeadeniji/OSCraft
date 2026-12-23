//! OSCraft — Design Tokens: Utilities
//! Utility functions for design tokens.

const nanoui = @import("nanoui");
const ui = nanoui.ui;

/// Format bytes to human-readable string (uses frame allocator)
pub fn fmtBytes(c: *ui.Context, bytes: u64) []const u8 {
    const gib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0 * 1024.0);
    if (gib >= 1.0) return c.print("{d:.2} GiB", .{gib});
    const mib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0);
    if (mib >= 1.0) return c.print("{d:.1} MiB", .{mib});
    const kib = @as(f64, @floatFromInt(bytes)) / 1024.0;
    if (kib >= 1.0) return c.print("{d:.0} KiB", .{kib});
    return c.print("{d} B", .{bytes});
}
