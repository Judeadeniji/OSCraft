//! OSCraft — Storage Engine: Btrfs Live Pooling & Inspection
//!
//! Models Btrfs devices, allocation profiles, and multi-device filesystems, and
//! builds `btrfs device add/remove` argument vectors. Also parses human-readable
//! size strings (B/KiB/MiB/GiB/TiB) and allocation mode tokens via StaticStringMap.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");

pub const BtrfsDevice = struct {
    devid: u32,
    path: []const u8,
    size_bytes: u64,
    used_bytes: u64,
    is_missing: bool = false,
};

pub const AllocationMode = enum {
    single,
    dup,
    raid0,
    raid1,
    raid5,
    raid6,
    raid10,
    unknown,

    const map = std.StaticStringMap(AllocationMode).initComptime(.{
        .{ "single", .single },
        .{ "DUP", .dup },
        .{ "dup", .dup },
        .{ "RAID0", .raid0 },
        .{ "RAID1", .raid1 },
        .{ "RAID5", .raid5 },
        .{ "RAID6", .raid6 },
        .{ "RAID10", .raid10 },
    });

    pub fn parse(str: []const u8) AllocationMode {
        return map.get(str) orelse .unknown;
    }
};

pub const ProfileUsage = struct {
    mode: AllocationMode,
    total_bytes: u64,
    used_bytes: u64,
};

pub const FilesystemProfiles = struct {
    data: ?ProfileUsage = null,
    metadata: ?ProfileUsage = null,
    system: ?ProfileUsage = null,
    global_reserve: ?ProfileUsage = null,
};

pub const BtrfsFilesystem = struct {
    allocator: std.mem.Allocator,
    label: ?[]const u8,
    uuid: []const u8,
    total_devices: u32,
    devices: std.ArrayListUnmanaged(BtrfsDevice),
    owns_strings: bool = false,

    pub fn deinit(self: *BtrfsFilesystem) void {
        if (self.owns_strings) {
            if (self.label) |lbl| self.allocator.free(lbl);
            if (self.uuid.len > 0) self.allocator.free(self.uuid);
            for (self.devices.items) |dev| {
                self.allocator.free(dev.path);
            }
        }
        self.devices.deinit(self.allocator);
    }

    /// Checks if a given device node (e.g. "/dev/nvme0n1p3") is already part of this filesystem.
    pub fn containsDevice(self: BtrfsFilesystem, path: []const u8) bool {
        for (self.devices.items) |dev| {
            if (std.mem.eql(u8, dev.path, path)) {
                return true;
            }
        }
        return false;
    }

    /// Total capacity summed across all member devices.
    pub fn totalSizeBytes(self: BtrfsFilesystem) u64 {
        var total: u64 = 0;
        for (self.devices.items) |dev| {
            total += dev.size_bytes;
        }
        return total;
    }

    /// Total space currently used across all member devices.
    pub fn totalUsedBytes(self: BtrfsFilesystem) u64 {
        var total: u64 = 0;
        for (self.devices.items) |dev| {
            total += dev.used_bytes;
        }
        return total;
    }
};

/// Builds the argument list for a live `btrfs device add` command.
pub fn buildDeviceAddArgs(
    allocator: std.mem.Allocator,
    target_device: []const u8,
    mountpoint: []const u8,
    force: bool,
) ![]const []const u8 {
    if (force) {
        return allocator.dupe([]const u8, &.{
            "btrfs", "device", "add", "-f", target_device, mountpoint,
        });
    } else {
        return allocator.dupe([]const u8, &.{
            "btrfs", "device", "add", target_device, mountpoint,
        });
    }
}

/// Builds the argument list for a live `btrfs device remove` command.
pub fn buildDeviceRemoveArgs(
    allocator: std.mem.Allocator,
    target_device: []const u8,
    mountpoint: []const u8,
) ![]const []const u8 {
    return allocator.dupe([]const u8, &.{
        "btrfs", "device", "remove", target_device, mountpoint,
    });
}

pub const BalanceAction = enum {
    start,
    status,
    pause,
    @"resume",
    cancel,

    const map = std.StaticStringMap(BalanceAction).initComptime(.{
        .{ "start", .start },
        .{ "status", .status },
        .{ "pause", .pause },
        .{ "resume", .@"resume" },
        .{ "cancel", .cancel },
    });

    pub fn parse(raw: []const u8) ?BalanceAction {
        return map.get(raw);
    }

    pub fn isMutating(self: BalanceAction) bool {
        return self != .status;
    }

    pub fn subcommand(self: BalanceAction) []const u8 {
        return switch (self) {
            .start => "start",
            .status => "status",
            .pause => "pause",
            .@"resume" => "resume",
            .cancel => "cancel",
        };
    }
};

/// Builds the argument list for `btrfs balance <action> <mountpoint>`.
pub fn buildBalanceArgs(
    allocator: std.mem.Allocator,
    action: BalanceAction,
    mountpoint: []const u8,
) ![]const []const u8 {
    return allocator.dupe([]const u8, &.{
        "btrfs", "balance", action.subcommand(), mountpoint,
    });
}

const ProfileKind = enum {
    data,
    metadata,
    system,
    global_reserve,

    const map = std.StaticStringMap(ProfileKind).initComptime(.{
        .{ "Data", .data },
        .{ "Metadata", .metadata },
        .{ "System", .system },
        .{ "GlobalReserve", .global_reserve },
    });

    fn parse(raw: []const u8) ?ProfileKind {
        return map.get(raw);
    }
};

/// Parses output from `btrfs filesystem show <mountpoint>` for a single filesystem.
pub fn parseFilesystemShow(allocator: std.mem.Allocator, output: []const u8) !BtrfsFilesystem {
    var fs = BtrfsFilesystem{
        .allocator = allocator,
        .label = null,
        .uuid = "",
        .total_devices = 0,
        .devices = .empty,
        .owns_strings = true,
    };
    errdefer fs.deinit();

    var found_header = false;
    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \r\t");
        if (line.len == 0) continue;

        if (std.mem.startsWith(u8, line, "Label:")) {
            if (found_header) break;
            found_header = true;

            const after_label = std.mem.trim(u8, line["Label:".len..], " \t");
            if (std.mem.indexOf(u8, after_label, "uuid:")) |uuid_idx| {
                const label_raw = std.mem.trim(u8, after_label[0..uuid_idx], " \t");
                if (label_raw.len > 0 and !std.mem.eql(u8, label_raw, "none")) {
                    const unquoted = std.mem.trim(u8, label_raw, "'\"");
                    if (unquoted.len > 0) {
                        fs.label = try allocator.dupe(u8, unquoted);
                    }
                }
                const uuid_raw = std.mem.trim(u8, after_label[uuid_idx + "uuid:".len ..], " \t");
                fs.uuid = try allocator.dupe(u8, uuid_raw);
            }
            continue;
        }

        if (std.mem.startsWith(u8, line, "Total devices")) {
            var tokens = std.mem.tokenizeScalar(u8, line, ' ');
            _ = tokens.next(); // "Total"
            _ = tokens.next(); // "devices"
            if (tokens.next()) |count_str| {
                fs.total_devices = std.fmt.parseInt(u32, count_str, 10) catch 0;
            }
            continue;
        }

        if (std.mem.startsWith(u8, line, "devid")) {
            var tokens = std.mem.tokenizeScalar(u8, line, ' ');
            _ = tokens.next(); // "devid"
            const devid_str = tokens.next() orelse continue;
            const devid = std.fmt.parseInt(u32, devid_str, 10) catch continue;

            var size_bytes: u64 = 0;
            var used_bytes: u64 = 0;
            var path_str: ?[]const u8 = null;
            var is_missing = false;

            while (tokens.next()) |tok| {
                if (std.mem.eql(u8, tok, "size")) {
                    if (tokens.next()) |v| size_bytes = parseHumanSize(v) orelse 0;
                } else if (std.mem.eql(u8, tok, "used")) {
                    if (tokens.next()) |v| used_bytes = parseHumanSize(v) orelse 0;
                } else if (std.mem.eql(u8, tok, "path")) {
                    if (tokens.next()) |v| path_str = v;
                } else if (std.mem.eql(u8, tok, "MISSING")) {
                    is_missing = true;
                }
            }

            const final_path = if (path_str) |p|
                try allocator.dupe(u8, p)
            else if (is_missing)
                try allocator.dupe(u8, "MISSING")
            else
                continue;
            errdefer allocator.free(final_path);

            try fs.devices.append(allocator, .{
                .devid = devid,
                .path = final_path,
                .size_bytes = size_bytes,
                .used_bytes = used_bytes,
                .is_missing = is_missing,
            });
        }
    }

    if (!found_header) return error.FilesystemNotFound;
    if (fs.total_devices == 0) {
        fs.total_devices = @intCast(fs.devices.items.len);
    }
    return fs;
}

/// Parses profile allocation lines from `btrfs filesystem usage <mountpoint>`.
pub fn parseFilesystemUsage(output: []const u8) FilesystemProfiles {
    var profiles: FilesystemProfiles = .{};

    var lines = std.mem.splitScalar(u8, output, '\n');
    while (lines.next()) |raw_line| {
        const line = std.mem.trim(u8, raw_line, " \r\t");
        if (line.len == 0) continue;

        const comma_idx = std.mem.indexOfScalar(u8, line, ',') orelse continue;
        const kind = ProfileKind.parse(line[0..comma_idx]) orelse continue;

        const colon_idx = std.mem.indexOfScalar(u8, line[comma_idx + 1 ..], ':') orelse continue;
        const mode_str = std.mem.trim(u8, line[comma_idx + 1 .. comma_idx + 1 + colon_idx], " \t");
        const rest = line[comma_idx + 1 + colon_idx + 1 ..];

        var total_bytes: u64 = 0;
        var used_bytes: u64 = 0;

        var fields = std.mem.tokenizeScalar(u8, rest, ',');
        while (fields.next()) |raw_field| {
            const field = std.mem.trim(u8, raw_field, " \t");
            if (std.mem.startsWith(u8, field, "Size:")) {
                total_bytes = parseHumanSize(field["Size:".len..]) orelse 0;
            } else if (std.mem.startsWith(u8, field, "Used:")) {
                const used_part = std.mem.trim(u8, field["Used:".len..], " \t");
                var end: usize = 0;
                while (end < used_part.len and used_part[end] != ' ') : (end += 1) {}
                used_bytes = parseHumanSize(used_part[0..end]) orelse 0;
            }
        }

        const usage = ProfileUsage{
            .mode = AllocationMode.parse(mode_str),
            .total_bytes = total_bytes,
            .used_bytes = used_bytes,
        };

        switch (kind) {
            .data => profiles.data = usage,
            .metadata => profiles.metadata = usage,
            .system => profiles.system = usage,
            .global_reserve => profiles.global_reserve = usage,
        }
    }

    return profiles;
}

pub const SizeUnit = enum {
    B,
    KiB,
    MiB,
    GiB,
    TiB,

    const map = std.StaticStringMap(SizeUnit).initComptime(.{
        .{ "", .B },
        .{ "B", .B },
        .{ "K", .KiB },
        .{ "KiB", .KiB },
        .{ "M", .MiB },
        .{ "MiB", .MiB },
        .{ "G", .GiB },
        .{ "GiB", .GiB },
        .{ "T", .TiB },
        .{ "TiB", .TiB },
    });

    pub fn parse(unit_str: []const u8) ?SizeUnit {
        return map.get(unit_str);
    }

    pub fn multiplier(self: SizeUnit) f64 {
        return switch (self) {
            .B => 1.0,
            .KiB => 1024.0,
            .MiB => 1024.0 * 1024.0,
            .GiB => 1024.0 * 1024.0 * 1024.0,
            .TiB => 1024.0 * 1024.0 * 1024.0 * 1024.0,
        };
    }
};

/// Helper to parse human-readable sizes (e.g., "117.81GiB", "80.25MiB", "16.00KiB", "0.00B") into bytes.
pub fn parseHumanSize(str: []const u8) ?u64 {
    const trimmed = std.mem.trim(u8, str, " \t\r\n");
    if (trimmed.len == 0) return null;

    var num_len: usize = 0;
    while (num_len < trimmed.len and (std.ascii.isDigit(trimmed[num_len]) or trimmed[num_len] == '.')) : (num_len += 1) {}

    const num_str = trimmed[0..num_len];
    if (num_str.len == 0) return null;
    const unit_str = std.mem.trim(u8, trimmed[num_len..], " \t");

    const val = std.fmt.parseFloat(f64, num_str) catch return null;
    if (!std.math.isFinite(val) or val < 0.0) return null;

    const unit = SizeUnit.parse(unit_str) orelse return null;
    const scaled = val * unit.multiplier();
    if (!std.math.isFinite(scaled) or scaled < 0.0 or scaled >= @as(f64, @floatFromInt(std.math.maxInt(u64)))) {
        return null;
    }

    return @as(u64, @intFromFloat(scaled));
}
