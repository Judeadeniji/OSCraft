//! OSCraft — Boot Engine: ISO9660 Kernel/Initrd Extraction Tests
//!
//! Builds a synthetic in-memory ISO9660 image with a PVD, root directory,
//! `casper` directory, kernel, and initrd file, writes it to a temp file, and
//! verifies extraction, missing-file handling, and path traversal rejection.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const iso = @import("iso.zig");
const iso_extract = @import("iso_extract.zig");

const Io = std.Io;

fn putU32Le(bytes: []u8, value: u32) void {
    bytes[0] = @truncate(value);
    bytes[1] = @truncate(value >> 8);
    bytes[2] = @truncate(value >> 16);
    bytes[3] = @truncate(value >> 24);
}

fn putU32Be(bytes: []u8, value: u32) void {
    bytes[0] = @truncate(value >> 24);
    bytes[1] = @truncate(value >> 16);
    bytes[2] = @truncate(value >> 8);
    bytes[3] = @truncate(value);
}

fn writeU32Both(bytes: []u8, value: u32) void {
    putU32Le(bytes[0..4], value);
    putU32Be(bytes[4..8], value);
}

fn buildDirRecord(
    record: []u8,
    record_len: usize,
    name: []const u8,
    extent_lba: u32,
    size_bytes: u32,
    is_dir: bool,
) void {
    @memset(record, 0);
    record[0] = @intCast(record_len);
    writeU32Both(record[2..10], extent_lba);
    writeU32Both(record[10..18], size_bytes);
    record[25] = if (is_dir) 0x02 else 0x00;
    record[32] = @intCast(name.len);
    @memcpy(record[33 .. 33 + name.len], name);
}

fn writeDirectory(
    dir_sector: []u8,
    parent_lba: u32,
    parent_size: u32,
    entries: []const struct { name: []const u8, lba: u32, size: u32, is_dir: bool },
) usize {
    @memset(dir_sector, 0);
    var offset: usize = 0;

    // "." and ".." entries.
    buildDirRecord(dir_sector[offset..], 34, &.{0}, parent_lba, parent_size, true);
    dir_sector[offset + 33] = 0;
    offset += 34;
    buildDirRecord(dir_sector[offset..], 34, &.{1}, parent_lba, parent_size, true);
    dir_sector[offset + 33] = 1;
    offset += 34;

    for (entries) |e| {
        const rec_len = 33 + e.name.len + (if ((e.name.len & 1) == 0) @as(usize, 1) else 0);
        buildDirRecord(dir_sector[offset..], rec_len, e.name, e.lba, e.size, e.is_dir);
        offset += rec_len;
    }
    return offset;
}

fn buildSyntheticIso(allocator: std.mem.Allocator) ![]u8 {
    const sector = iso.IsoSectorSize;
    const total_sectors: usize = 32;
    const data = try allocator.alloc(u8, total_sectors * sector);
    errdefer allocator.free(data);
    @memset(data, 0);

    // Primary Volume Descriptor at sector 16.
    const pvd = data[iso.PvdOffset .. iso.PvdOffset + sector];
    pvd[0] = 0x01;
    @memcpy(pvd[1..6], "CD001");
    @memcpy(pvd[40 .. 40 + "UBUNTU_TEST".len], "UBUNTU_TEST");

    const root_lba: u32 = 20;
    const casper_lba: u32 = 21;
    const kernel_lba: u32 = 22;
    const initrd_lba: u32 = 23;
    const kernel = "FAKE-KERNEL-IMAGE";
    const initrd = "FAKE-INITRD-DATA";

    writeU32Both(pvd[156 + 2 .. 156 + 10], root_lba);
    writeU32Both(pvd[156 + 10 .. 156 + 18], @intCast(sector));
    pvd[156] = 34;
    pvd[156 + 25] = 0x02;
    pvd[156 + 32] = 1;
    pvd[156 + 33] = 0;

    const root_dir = data[root_lba * sector .. (root_lba + 1) * sector];
    _ = writeDirectory(root_dir, root_lba, @intCast(sector), &.{
        .{ .name = "CASPER", .lba = casper_lba, .size = @intCast(sector), .is_dir = true },
    });

    const casper_dir = data[casper_lba * sector .. (casper_lba + 1) * sector];
    _ = writeDirectory(casper_dir, root_lba, @intCast(sector), &.{
        .{ .name = "VMLINUZ.;1", .lba = kernel_lba, .size = @intCast(kernel.len), .is_dir = false },
        .{ .name = "INITRD.;1", .lba = initrd_lba, .size = @intCast(initrd.len), .is_dir = false },
    });

    @memcpy(data[kernel_lba * sector .. kernel_lba * sector + kernel.len], kernel);
    @memcpy(data[initrd_lba * sector .. initrd_lba * sector + initrd.len], initrd);

    return data;
}

test "unit: extract synthetic ISO kernel and initrd into memory" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const iso_bytes = try buildSyntheticIso(allocator);
    defer allocator.free(iso_bytes);

    var tmp = testing.tmpDir(.{ .iterate = false });
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "synthetic.iso", .data = iso_bytes });

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(testing.io, &path_buf);
    const iso_path = try std.fmt.allocPrint(allocator, "{s}/synthetic.iso", .{path_buf[0..n]});
    defer allocator.free(iso_path);

    var extracted = try iso_extract.extractKernelAndInitrd(
        allocator,
        testing.io,
        iso_path,
        1024 * 1024,
    );
    defer extracted.deinit(allocator);

    try testing.expectEqualStrings("FAKE-KERNEL-IMAGE", extracted.kernel);
    try testing.expectEqualStrings("FAKE-INITRD-DATA", extracted.initrd);
}

test "unit: extraction rejects missing files, directories, and traversal" {
    const testing = std.testing;
    const allocator = testing.allocator;

    const iso_bytes = try buildSyntheticIso(allocator);
    defer allocator.free(iso_bytes);

    var tmp = testing.tmpDir(.{ .iterate = false });
    defer tmp.cleanup();
    try tmp.dir.writeFile(testing.io, .{ .sub_path = "synthetic.iso", .data = iso_bytes });

    var path_buf: [std.fs.max_path_bytes]u8 = undefined;
    const n = try tmp.dir.realPath(testing.io, &path_buf);
    const iso_path = try std.fmt.allocPrint(allocator, "{s}/synthetic.iso", .{path_buf[0..n]});
    defer allocator.free(iso_path);

    var file = try Io.Dir.openFileAbsolute(testing.io, iso_path, .{});
    defer file.close(testing.io);

    try testing.expectError(
        error.IsoFileNotFound,
        iso_extract.extractFileFromOpenIso(allocator, testing.io, file, "/casper/missing", 1024),
    );
    try testing.expectError(
        error.IsoPathIsDirectory,
        iso_extract.extractFileFromOpenIso(allocator, testing.io, file, "/casper", 1024),
    );
    try testing.expectError(
        error.PathTraversalNotAllowed,
        iso_extract.extractFileFromOpenIso(allocator, testing.io, file, "/casper/../vmlinuz", 1024),
    );
    try testing.expectError(
        error.IsoFileNotFound,
        iso_extract.extractFileFromOpenIso(allocator, testing.io, file, "/casper/vmlinuz/extra", 1024),
    );
    try testing.expectError(
        error.IsoFileTooLarge,
        iso_extract.extractFileFromOpenIso(allocator, testing.io, file, "/casper/vmlinuz", 4),
    );
}
