//! OSCraft — Privileged Daemon: IPC Protocol & Request Validation
//!
//! Defines the newline-delimited JSON IPC schema between unprivileged clients
//! and `oscraftd`, validates every requested action/flag against a strict
//! allowlist, and maps requests onto the `oscraft` CLI argv vector.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");

pub const max_request_bytes: usize = 64 * 1024;

pub const Action = enum {
    ping,
    scan,
    expand,
    resize,
    btrfs,
    boot_clean,
    boot_regen,
    kexec_stage,
    iso_kexec,
    loopback_gen,

    const map = std.StaticStringMap(Action).initComptime(.{
        .{ "ping", .ping },
        .{ "scan", .scan },
        .{ "expand", .expand },
        .{ "resize", .resize },
        .{ "btrfs", .btrfs },
        .{ "boot-clean", .boot_clean },
        .{ "boot-regen", .boot_regen },
        .{ "kexec-stage", .kexec_stage },
        .{ "iso-kexec", .iso_kexec },
        .{ "loopback-gen", .loopback_gen },
    });

    pub fn parse(raw: []const u8) ?Action {
        return map.get(raw);
    }

    pub fn cliName(self: Action) []const u8 {
        return switch (self) {
            .ping => "ping",
            .scan => "scan",
            .expand => "expand",
            .resize => "resize",
            .btrfs => "btrfs",
            .boot_clean => "boot-clean",
            .boot_regen => "boot-regen",
            .kexec_stage => "kexec-stage",
            .iso_kexec => "iso-kexec",
            .loopback_gen => "loopback-gen",
        };
    }

    /// Whether the action can mutate system state when run live.
    pub fn isMutating(self: Action) bool {
        return switch (self) {
            .ping, .scan, .loopback_gen => false,
            .expand, .resize, .btrfs, .boot_clean, .boot_regen, .kexec_stage, .iso_kexec => true,
        };
    }
};

pub const Request = struct {
    action: []const u8,
    args: []const []const u8 = &.{},
    live: bool = false,
};

pub const ParsedRequest = struct {
    action: Action,
    args: []const []const u8,
    live: bool,
};

pub const ValidationError = error{
    InvalidJson,
    UnknownAction,
    InvalidArgument,
    ArgumentTooLong,
    TooManyPositionals,
    WrongPositionalCount,
    MissingFlagValue,
    FlagNotAllowed,
    InvalidFlagValue,
    LiveModeMismatch,
    PingCannotBeLive,
    ControlCharacterInArgument,
};

const FlagSchema = struct {
    name: []const u8,
    takes_value: bool = true,
};

fn schemaFor(action: Action) []const FlagSchema {
    return switch (action) {
        .ping => &.{},
        .scan => &.{
            .{ .name = "disk" },
        },
        .expand => &.{
            .{ .name = "disk" },
            .{ .name = "mount" },
            .{ .name = "size" },
            .{ .name = "dry-run", .takes_value = false },
        },
        .resize => &.{
            .{ .name = "device" },
            .{ .name = "mount" },
            .{ .name = "fstype" },
            .{ .name = "allow-root", .takes_value = false },
            .{ .name = "force", .takes_value = false },
            .{ .name = "dry-run", .takes_value = false },
        },
        .btrfs => &.{
            .{ .name = "action" },
            .{ .name = "mount" },
            .{ .name = "device" },
            .{ .name = "balance-op" },
            .{ .name = "force", .takes_value = false },
            .{ .name = "allow-root", .takes_value = false },
            .{ .name = "dry-run", .takes_value = false },
        },
        .boot_clean => &.{
            .{ .name = "esp" },
            .{ .name = "dry-run", .takes_value = false },
            .{ .name = "delete-entry" },
            .{ .name = "order" },
            .{ .name = "force-current", .takes_value = false },
        },
        .boot_regen => &.{
            .{ .name = "esp" },
            .{ .name = "kind" },
            .{ .name = "grub-config" },
            .{ .name = "dry-run", .takes_value = false },
        },
        .kexec_stage => &.{
            .{ .name = "cmdline" },
            .{ .name = "dry-run", .takes_value = false },
            .{ .name = "execute", .takes_value = false },
            .{ .name = "unload", .takes_value = false },
        },
        .iso_kexec => &.{
            .{ .name = "cmdline" },
            .{ .name = "stage-dir" },
            .{ .name = "execute", .takes_value = false },
            .{ .name = "dry-run", .takes_value = false },
        },
        .loopback_gen => &.{
            .{ .name = "title" },
            .{ .name = "flavor" },
        },
    };
}

fn expectedPositionalRange(action: Action) struct { min: usize, max: usize } {
    return switch (action) {
        .ping, .scan, .expand, .resize, .btrfs, .boot_clean, .boot_regen => .{ .min = 0, .max = 0 },
        .kexec_stage => .{ .min = 0, .max = 2 }, // 0 only when --unload=true
        .iso_kexec => .{ .min = 1, .max = 1 },
        .loopback_gen => .{ .min = 1, .max = 1 },
    };
}

fn hasControlChar(s: []const u8) bool {
    for (s) |c| {
        if (c == 0 or c == '\n' or c == '\r' or c == '\t') return true;
    }
    return false;
}

fn findFlagSchema(action: Action, name: []const u8) ?FlagSchema {
    for (schemaFor(action)) |flag| {
        if (std.mem.eql(u8, flag.name, name)) return flag;
    }
    return null;
}

fn isHexDigit(c: u8) bool {
    return std.ascii.isHex(c);
}

fn validHexBootEntry(value: []const u8) bool {
    if (value.len == 0 or value.len > 4) return false;
    for (value) |c| {
        if (!isHexDigit(c)) return false;
    }
    return true;
}

fn validBootOrder(value: []const u8) bool {
    if (value.len == 0) return false;
    var entries = std.mem.splitScalar(u8, value, ',');
    var count: usize = 0;
    while (entries.next()) |entry| {
        if (!validHexBootEntry(entry)) return false;
        count += 1;
    }
    return count > 0;
}

fn validateFlagValue(action: Action, name: []const u8, value: []const u8) ValidationError!void {
    if (std.mem.eql(u8, name, "dry-run") or
        std.mem.eql(u8, name, "allow-root") or
        std.mem.eql(u8, name, "force") or
        std.mem.eql(u8, name, "force-current") or
        std.mem.eql(u8, name, "execute") or
        std.mem.eql(u8, name, "unload"))
    {
        if (!std.mem.eql(u8, value, "true") and !std.mem.eql(u8, value, "false")) {
            return error.InvalidFlagValue;
        }
        return;
    }

    if (action == .btrfs and std.mem.eql(u8, name, "action")) {
        const allowed = [_][]const u8{ "show", "usage", "add", "remove", "balance" };
        for (allowed) |v| if (std.mem.eql(u8, value, v)) return;
        return error.InvalidFlagValue;
    }
    if (action == .btrfs and std.mem.eql(u8, name, "balance-op")) {
        const allowed = [_][]const u8{ "start", "status", "pause", "resume", "cancel" };
        for (allowed) |v| if (std.mem.eql(u8, value, v)) return;
        return error.InvalidFlagValue;
    }
    if (action == .resize and std.mem.eql(u8, name, "fstype")) {
        const allowed = [_][]const u8{ "auto", "ext4", "xfs" };
        for (allowed) |v| if (std.mem.eql(u8, value, v)) return;
        return error.InvalidFlagValue;
    }
    if (action == .boot_regen and std.mem.eql(u8, name, "kind")) {
        const allowed = [_][]const u8{ "auto", "grub", "systemd-boot", "limine", "refind" };
        for (allowed) |v| if (std.mem.eql(u8, value, v)) return;
        return error.InvalidFlagValue;
    }
    if (action == .boot_clean and std.mem.eql(u8, name, "delete-entry")) {
        if (!validHexBootEntry(value)) return error.InvalidFlagValue;
        return;
    }
    if (action == .boot_clean and std.mem.eql(u8, name, "order")) {
        if (!validBootOrder(value)) return error.InvalidFlagValue;
        return;
    }
    if (action == .loopback_gen and std.mem.eql(u8, name, "flavor")) {
        const allowed = [_][]const u8{ "auto", "ubuntu", "arch", "fedora", "generic" };
        for (allowed) |v| if (std.mem.eql(u8, value, v)) return;
        return error.InvalidFlagValue;
    }
}

/// Parses and validates a request line. All returned slices are borrowed from
/// `line`/JSON parsed allocations; use an arena for `allocator` or keep the
/// parsed lifecycle alive. This function allocates via `std.json.parseFromSliceLeaky`.
pub fn parseRequest(allocator: std.mem.Allocator, line: []const u8) !ParsedRequest {
    if (line.len == 0 or line.len > max_request_bytes) return error.InvalidArgument;

    const request = std.json.parseFromSliceLeaky(Request, allocator, line, .{
        .max_value_len = max_request_bytes,
    }) catch return error.InvalidJson;

    const action = Action.parse(request.action) orelse {
        // Unknown action is not an argument error.
        return error.UnknownAction;
    };

    if (action == .ping) {
        if (request.live) return error.PingCannotBeLive;
        if (request.args.len != 0) return error.InvalidArgument;
        return .{ .action = action, .args = &.{}, .live = false };
    }

    if (request.args.len > 64) return error.TooManyPositionals;

    var positionals: usize = 0;
    var has_live_flag = false;
    var unload_true = false;

    for (request.args) |arg| {
        if (arg.len == 0 or arg.len > 4096) return error.ArgumentTooLong;
        if (hasControlChar(arg)) return error.ControlCharacterInArgument;

        if (std.mem.startsWith(u8, arg, "--")) {
            const body = arg[2..];
            if (body.len == 0) return error.InvalidArgument;

            var name: []const u8 = body;
            var value: ?[]const u8 = null;
            if (std.mem.indexOfScalar(u8, body, '=')) |eq| {
                name = body[0..eq];
                value = body[eq + 1 ..];
                if (value.?.len == 0) return error.MissingFlagValue;
            }
            if (name.len == 0) return error.InvalidArgument;

            const schema = findFlagSchema(action, name) orelse return error.FlagNotAllowed;
            if (schema.takes_value) {
                const v = value orelse return error.MissingFlagValue;
                try validateFlagValue(action, name, v);
            } else {
                const v = value orelse "true";
                try validateFlagValue(action, name, v);
                if (std.mem.eql(u8, name, "dry-run") and std.mem.eql(u8, v, "false")) {
                    has_live_flag = true;
                }
                if (std.mem.eql(u8, name, "unload") and std.mem.eql(u8, v, "true")) {
                    unload_true = true;
                }
            }
        } else {
            if (arg[0] == '-') return error.InvalidArgument;
            positionals += 1;
        }
    }

    const range = expectedPositionalRange(action);
    if (positionals < range.min or positionals > range.max) return error.WrongPositionalCount;

    if (action == .kexec_stage) {
        if (unload_true) {
            if (positionals != 0) return error.WrongPositionalCount;
        } else if (positionals != 2) {
            return error.WrongPositionalCount;
        }
    }

    if (request.live != has_live_flag) return error.LiveModeMismatch;

    return .{
        .action = action,
        .args = request.args,
        .live = request.live,
    };
}

/// True when the validated request is permitted to mutate state live and must
/// therefore pass Polkit (or peer-uid 0) authorization.
pub fn requiresPolkit(req: ParsedRequest) bool {
    return req.live and req.action.isMutating();
}

/// Builds the argv for the unprivileged/privileged CLI binary. Returned argv
/// slices borrow from `req.args` and `cli_bin`.
pub fn buildCliArgv(
    allocator: std.mem.Allocator,
    cli_bin: []const u8,
    req: ParsedRequest,
) ![]const []const u8 {
    if (req.action == .ping) return allocator.alloc([]const u8, 0);

    const argv = try allocator.alloc([]const u8, req.args.len + 2);
    argv[0] = cli_bin;
    argv[1] = req.action.cliName();
    for (req.args, 0..) |arg, i| argv[i + 2] = arg;
    return argv;
}

pub const Response = struct {
    ok: bool,
    action: []const u8,
    dry_run: bool = true,
    exit_code: ?u8 = null,
    stdout: ?[]const u8 = null,
    stderr: ?[]const u8 = null,
    error_message: ?[]const u8 = null,
};

pub fn encodeResponse(allocator: std.mem.Allocator, response: Response) ![]u8 {
    return std.json.Stringify.valueAlloc(allocator, response, .{});
}
