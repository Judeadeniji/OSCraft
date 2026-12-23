//! OSCraft — Boot Engine: ISO9660 Kernel/Initrd Extraction
//!
//! Resolves paths inside an ISO9660 image (including Rock Ridge `NM` names)
//! and reads the kernel and initrd into memory for the integrated ISO → kexec
//! workflow. Directory parsing is pure and tested against synthetic records.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const iso = @import("iso.zig");

const Io = std.Io;

pub const IsoSectorSize: usize = iso.IsoSectorSize;
pub const DefaultMaxFileBytes: usize = 1024 * 1024 * 1024;

pub const IsoExtractError = error{
    InvalidIsoHeader,
    InvalidIsoDirectory,
    IsoFileNotFound,
    IsoPathIsDirectory,
    IsoFileTooLarge,
    UnexpectedEndOfIso,
    PathTraversalNotAllowed,
};

pub const IsoEntry = struct {
    extent_lba: u32,
    size_bytes: u32,
    is_dir: bool,
};

pub const ExtractedIsoFiles = struct {
    kernel: []u8,
    initrd: []u8,

    pub fn deinit(self: *ExtractedIsoFiles, allocator: std.mem.Allocator) void {
        allocator.free(self.kernel);
        allocator.free(self.initrd);
        self.* = undefined;
    }
};

fn readU32Le(bytes: []const u8) u32 {
    return @as(u32, bytes[0]) |
        (@as(u32, bytes[1]) << 8) |
        (@as(u32, bytes[2]) << 16) |
        (@as(u32, bytes[3]) << 24);
}

/// Parses the root directory record inside the 2048-byte Primary Volume Descriptor sector.
pub fn parsePvdRoot(pvd_sector: []const u8) !IsoEntry {
    if (pvd_sector.len < IsoSectorSize) return error.InvalidIsoHeader;
    if (pvd_sector[0] != 0x01 or !std.mem.eql(u8, pvd_sector[1..6], "CD001")) {
        return error.InvalidIsoHeader;
    }
    const root_rec = pvd_sector[156 .. 156 + 34];
    if (root_rec[0] < 34) return error.InvalidIsoDirectory;
    return .{
        .extent_lba = readU32Le(root_rec[2..6]),
        .size_bytes = readU32Le(root_rec[10..14]),
        .is_dir = true,
    };
}

fn extractRecordName(record: []const u8, name_buf: *[256]u8) ?[]const u8 {
    if (record.len < 33) return null;
    const id_len: usize = record[32];
    if (33 + id_len > record.len) return null;
    const id_raw = record[33 .. 33 + id_len];

    // Skip "." and ".." records.
    if (id_len == 1 and (id_raw[0] == 0 or id_raw[0] == 1)) return null;

    // Rock Ridge SUSP `NM` alternate name, when present.
    var pos: usize = 33 + id_len;
    if ((id_len & 1) == 0) pos += 1; // padding byte after even-length identifier
    var have_nm = false;
    var nm_len: usize = 0;
    while (pos + 4 <= record.len) {
        const entry_len: usize = record[pos + 2];
        if (entry_len < 4 or pos + entry_len > record.len) break;
        if (std.mem.eql(u8, record[pos .. pos + 2], "NM") and entry_len > 4) {
            const flags = record[pos + 4];
            if ((flags & 0x02) == 0 and (flags & 0x04) == 0) {
                const nm = record[pos + 5 .. pos + entry_len];
                const copy_len = @min(nm.len, name_buf.len - nm_len);
                @memcpy(name_buf[nm_len .. nm_len + copy_len], nm[0..copy_len]);
                nm_len += copy_len;
                have_nm = true;
            }
        }
        pos += entry_len;
    }
    if (have_nm and nm_len > 0) return name_buf[0..nm_len];

    // Plain ISO9660 identifier: trim `;1` version suffix and trailing dot.
    var end: usize = id_raw.len;
    if (std.mem.indexOfScalar(u8, id_raw, ';')) |semi| end = semi;
    while (end > 0 and id_raw[end - 1] == '.') : (end -= 1) {}
    if (end == 0 or end > name_buf.len) return null;
    @memcpy(name_buf[0..end], id_raw[0..end]);
    return name_buf[0..end];
}

fn recordMatches(record: []const u8, component: []const u8) bool {
    if (record.len < 33) return false;
    var name_buf: [256]u8 = undefined;
    const name = extractRecordName(record, &name_buf) orelse return false;
    return std.ascii.eqlIgnoreCase(name, component);
}

/// Searches an in-memory ISO9660 directory extent for `component`.
pub fn findEntryInDirectory(dir_bytes: []const u8, component: []const u8) ?IsoEntry {
    var offset: usize = 0;
    while (offset + 33 <= dir_bytes.len) {
        const rec_len: usize = dir_bytes[offset];
        if (rec_len == 0) {
            // Advance to the next logical sector; directory records never cross sectors.
            offset = ((offset / IsoSectorSize) + 1) * IsoSectorSize;
            continue;
        }
        if (rec_len < 33 or offset + rec_len > dir_bytes.len) return null;
        const rec = dir_bytes[offset .. offset + rec_len];
        if (recordMatches(rec, component)) {
            const flags = rec[25];
            return .{
                .extent_lba = readU32Le(rec[2..6]),
                .size_bytes = readU32Le(rec[10..14]),
                .is_dir = (flags & 0x02) != 0,
            };
        }
        offset += rec_len;
    }
    return null;
}

fn readExtent(
    allocator: std.mem.Allocator,
    io: Io,
    file: Io.File,
    extent_lba: u32,
    size_bytes: u32,
    max_bytes: usize,
) ![]u8 {
    if (size_bytes > max_bytes) return error.IsoFileTooLarge;
    const buf = try allocator.alloc(u8, size_bytes);
    errdefer allocator.free(buf);
    const offset: u64 = @as(u64, extent_lba) * IsoSectorSize;
    const n = try file.readPositionalAll(io, buf, offset);
    if (n != size_bytes) return error.UnexpectedEndOfIso;
    return buf;
}

/// Resolves a slash-separated path inside an already-open ISO file.
/// Returns null when the path does not exist.
pub fn resolvePathInOpenIso(
    allocator: std.mem.Allocator,
    io: Io,
    file: Io.File,
    path_in_iso: []const u8,
    max_dir_bytes: usize,
) !?IsoEntry {
    var pvd: [IsoSectorSize]u8 = undefined;
    const n = try file.readPositionalAll(io, &pvd, iso.PvdOffset);
    if (n != IsoSectorSize) return error.InvalidIsoHeader;
    var current = try parsePvdRoot(&pvd);

    var cur_lba = current.extent_lba;
    var cur_size = current.size_bytes;

    var comps = std.mem.splitScalar(u8, path_in_iso, '/');
    var matched_any = false;
    while (comps.next()) |raw| {
        if (raw.len == 0 or std.mem.eql(u8, raw, ".")) continue;
        if (std.mem.eql(u8, raw, "..")) return error.PathTraversalNotAllowed;

        // A file cannot contain further path components.
        if (!current.is_dir) return null;

        const dir_buf = try readExtent(allocator, io, file, cur_lba, cur_size, max_dir_bytes);
        defer allocator.free(dir_buf);

        const entry = findEntryInDirectory(dir_buf, raw) orelse return null;
        matched_any = true;
        current = entry;
        if (entry.is_dir) {
            cur_lba = entry.extent_lba;
            cur_size = entry.size_bytes;
        }
    }

    if (!matched_any) return null;
    return current;
}

/// Reads a file at `path_in_iso` from an already-open ISO into memory.
pub fn extractFileFromOpenIso(
    allocator: std.mem.Allocator,
    io: Io,
    file: Io.File,
    path_in_iso: []const u8,
    max_bytes: usize,
) ![]u8 {
    const entry = (try resolvePathInOpenIso(allocator, io, file, path_in_iso, 16 * 1024 * 1024)) orelse
        return error.IsoFileNotFound;
    if (entry.is_dir) return error.IsoPathIsDirectory;
    if (entry.size_bytes > max_bytes) return error.IsoFileTooLarge;
    return readExtent(allocator, io, file, entry.extent_lba, entry.size_bytes, max_bytes);
}

/// Extracts both the flavor kernel and initrd from an already-open ISO file.
pub fn extractKernelAndInitrdFromOpenIso(
    allocator: std.mem.Allocator,
    io: Io,
    file: Io.File,
    inspection: iso.IsoInspection,
    max_bytes: usize,
) !ExtractedIsoFiles {
    const kernel = try extractFileFromOpenIso(allocator, io, file, inspection.kernel_in_iso, max_bytes);
    errdefer allocator.free(kernel);
    const initrd = try extractFileFromOpenIso(allocator, io, file, inspection.initrd_in_iso, max_bytes);
    return .{ .kernel = kernel, .initrd = initrd };
}

/// Opens an ISO by absolute path, inspects its PVD, and extracts kernel/initrd into memory.
pub fn extractKernelAndInitrd(
    allocator: std.mem.Allocator,
    io: Io,
    iso_path: []const u8,
    max_bytes: usize,
) !ExtractedIsoFiles {
    var file = try Io.Dir.openFileAbsolute(io, iso_path, .{});
    defer file.close(io);

    var header: [iso.PvdOffset + iso.IsoSectorSize]u8 = undefined;
    const n = try file.readPositionalAll(io, &header, 0);
    const inspection = try iso.inspectIsoHeaderBytes(header[0..n], iso_path);
    return extractKernelAndInitrdFromOpenIso(allocator, io, file, inspection, max_bytes);
}
