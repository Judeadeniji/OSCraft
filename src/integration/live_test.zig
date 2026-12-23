//! OSCraft — Live Integration Test Harness (opt-in, safety-gated)
//!
//! Read-only host smoke tests (`efibootmgr`, `kexec`, `/proc` blocker scan,
//! ESP bootloader detection) run only when `OSCRAFT_LIVE_TESTS=1` is set as
//! root. Mutating loopback-image tests (`sgdisk`, `partprobe`, `mkfs.btrfs`,
//! `btrfs device add`) additionally require `OSCRAFT_LIVE_MUTATE=1`.
//!
//! Every mutating command re-verifies that its target is a `/dev/loopN`
//! device whose sysfs backing file is a fresh sparse image under
//! `/tmp/opencode/oscraft-live-*`, refuses mounted targets, and runs with a
//! hard timeout. Cleanup only unmounts/detaches devices whose backing file
//! still matches the image created by the test.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const builtin = @import("builtin");
const disk = @import("../storage/disk.zig");
const probe = @import("../storage/probe.zig");
const btrfs = @import("../storage/btrfs.zig");
const resize = @import("../storage/resize.zig");
const bootloader = @import("../boot/bootloader.zig");
const boot_probe = @import("../boot/probe.zig");
const efi = @import("../boot/efi.zig");
const kexec = @import("../boot/kexec.zig");

const Io = std.Io;

const work_dir_prefix = "/tmp/opencode/oscraft-live-";

fn envFlag(name: []const u8) bool {
    const value = std.testing.environ.getPosix(name) orelse return false;
    return std.mem.eql(u8, value, "1");
}

fn liveSmokeEnabled() bool {
    if (builtin.os.tag != .linux) return false;
    return envFlag("OSCRAFT_LIVE_TESTS");
}

fn liveMutateEnabled() bool {
    return liveSmokeEnabled() and envFlag("OSCRAFT_LIVE_MUTATE");
}

fn findTool(allocator: std.mem.Allocator, io: Io, name: []const u8) bool {
    const path_env = std.testing.environ.getPosix("PATH") orelse
        "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin";

    var dirs = std.mem.splitScalar(u8, path_env, ':');
    while (dirs.next()) |dir| {
        if (dir.len == 0) continue;
        const full = std.fmt.allocPrint(allocator, "{s}/{s}", .{ dir, name }) catch continue;
        defer allocator.free(full);
        var file = Io.Dir.openFileAbsolute(io, full, .{}) catch continue;
        file.close(io);
        return true;
    }
    return false;
}

fn requireTools(allocator: std.mem.Allocator, io: Io, tools: []const []const u8) !void {
    for (tools) |tool| {
        if (!findTool(allocator, io, tool)) return error.SkipZigTest;
    }
}

/// Gates read-only host smoke tests.
fn requireSmoke(allocator: std.mem.Allocator, io: Io, tools: []const []const u8) !void {
    if (!liveSmokeEnabled()) return error.SkipZigTest;
    if (std.os.linux.geteuid() != 0) return error.SkipZigTest;
    try requireTools(allocator, io, tools);
}

/// Gates follow-up opt-in for mutating loopback-image tests.
fn requireMutate(allocator: std.mem.Allocator, io: Io, tools: []const []const u8) !void {
    if (!liveMutateEnabled()) return error.SkipZigTest;
    if (std.os.linux.geteuid() != 0) return error.SkipZigTest;
    try requireTools(allocator, io, tools);
}

fn isOwnedWorkPath(path: []const u8) bool {
    if (!std.mem.startsWith(u8, path, work_dir_prefix)) return false;
    if (std.mem.indexOf(u8, path, "..") != null) return false;
    return true;
}

/// Returns the block name (e.g. "loop3") for a strict `/dev/loop<digits>` path.
fn loopNameFromDev(loop_dev: []const u8) ?[]const u8 {
    const prefix = "/dev/loop";
    if (!std.mem.startsWith(u8, loop_dev, prefix)) return null;
    const digits = loop_dev[prefix.len..];
    if (digits.len == 0) return null;
    for (digits) |c| {
        if (!std.ascii.isDigit(c)) return null;
    }
    return loop_dev["/dev/".len..];
}

fn makeWorkDir(allocator: std.mem.Allocator, io: Io) ![]u8 {
    var nonce: [4]u8 = undefined;
    io.random(&nonce);
    const suffix = std.mem.readInt(u32, &nonce, .little);

    const path = try std.fmt.allocPrint(allocator, "{s}{d}-{d}", .{
        work_dir_prefix,
        std.os.linux.getpid(),
        suffix,
    });
    errdefer allocator.free(path);
    try Io.Dir.createDirAbsolute(io, path, .default_dir);
    return path;
}

fn cleanupWorkDir(allocator: std.mem.Allocator, io: Io, dir: []const u8) void {
    Io.Dir.deleteDirAbsolute(io, dir) catch |err| {
        std.debug.print("warning: could not remove {s}: {t}\n", .{ dir, err });
    };
    allocator.free(dir);
}

fn removeFileQuiet(io: Io, path: []const u8) void {
    Io.Dir.deleteFileAbsolute(io, path) catch {};
}

fn createSparseImage(io: Io, path: []const u8, size_bytes: u64) !void {
    const file = try Io.Dir.createFileAbsolute(io, path, .{ .truncate = true });
    defer file.close(io);
    try file.setLength(io, size_bytes);
}

const CommandResult = struct {
    stdout: []u8,
    stderr: []u8,
    term: std.process.Child.Term,

    fn deinit(self: *CommandResult, allocator: std.mem.Allocator) void {
        allocator.free(self.stdout);
        allocator.free(self.stderr);
    }
};

/// Every child command is bounded in time and output so a stuck helper cannot hang the suite.
fn runCommand(allocator: std.mem.Allocator, io: Io, argv: []const []const u8) !CommandResult {
    const res = try std.process.run(allocator, io, .{
        .argv = argv,
        .timeout = .{ .duration = .{
            .raw = .fromSeconds(60),
            .clock = .awake,
        } },
        .stdout_limit = .limited(1024 * 1024),
        .stderr_limit = .limited(1024 * 1024),
    });
    return .{
        .stdout = res.stdout,
        .stderr = res.stderr,
        .term = res.term,
    };
}

fn runExpectSuccess(allocator: std.mem.Allocator, io: Io, argv: []const []const u8) !void {
    var res = try runCommand(allocator, io, argv);
    defer res.deinit(allocator);
    if (!res.term.success()) {
        std.debug.print("command failed: {s} {s}\nstderr: {s}\n", .{
            argv[0],
            if (argv.len > 1) argv[1] else "",
            res.stderr,
        });
        return error.CommandFailed;
    }
}

fn runCaptureStdout(allocator: std.mem.Allocator, io: Io, argv: []const []const u8) ![]u8 {
    var res = try runCommand(allocator, io, argv);
    defer res.deinit(allocator);
    if (!res.term.success()) {
        std.debug.print("command failed: {s}\nstderr: {s}\n", .{ argv[0], res.stderr });
        return error.CommandFailed;
    }
    return allocator.dupe(u8, res.stdout);
}

fn readProcMounts(allocator: std.mem.Allocator, io: Io) ![]u8 {
    var file = try Io.Dir.openFileAbsolute(io, "/proc/mounts", .{});
    defer file.close(io);

    var rbuf: [4096]u8 = undefined;
    var reader = std.Io.File.Reader.init(file, io, &rbuf);
    return reader.interface.allocRemaining(allocator, .limited(1024 * 1024));
}

fn isDeviceMounted(allocator: std.mem.Allocator, io: Io, device: []const u8) !bool {
    const content = try readProcMounts(allocator, io);
    defer allocator.free(content);

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        var tokens = std.mem.tokenizeScalar(u8, line, ' ');
        const dev = tokens.next() orelse continue;
        if (std.mem.eql(u8, dev, device)) return true;
    }
    return false;
}

fn isMountOwnedBy(allocator: std.mem.Allocator, io: Io, mount_dir: []const u8, device: []const u8) !bool {
    const content = try readProcMounts(allocator, io);
    defer allocator.free(content);

    var lines = std.mem.splitScalar(u8, content, '\n');
    while (lines.next()) |line| {
        var tokens = std.mem.tokenizeScalar(u8, line, ' ');
        const dev = tokens.next() orelse continue;
        const mp = tokens.next() orelse continue;
        if (std.mem.eql(u8, mp, mount_dir)) {
            return std.mem.eql(u8, dev, device);
        }
    }
    return false;
}

/// Confirms `loop_dev` is a loop device backed by the exact temp image this test created.
fn assertLoopBackedBy(
    allocator: std.mem.Allocator,
    io: Io,
    loop_dev: []const u8,
    image_path: []const u8,
) !void {
    if (!isOwnedWorkPath(image_path)) return error.UnsafeIntegrationPath;
    const loop_name = loopNameFromDev(loop_dev) orelse return error.NotLoopDevice;

    const sys_path = try std.fmt.allocPrint(allocator, "/sys/block/{s}/loop/backing_file", .{loop_name});
    defer allocator.free(sys_path);

    const backing = probe.readSysfsString(allocator, io, sys_path) orelse return error.LoopBackingUnreadable;
    defer allocator.free(backing);

    const backing_trim = std.mem.trimStart(u8, backing, "/");
    const image_trim = std.mem.trimStart(u8, image_path, "/");
    if (!std.mem.eql(u8, backing_trim, image_trim)) return error.LoopBackingMismatch;
}

/// Safety gate run immediately before every mutating command on a loop device.
fn assertSafeLoopMutation(
    allocator: std.mem.Allocator,
    io: Io,
    loop_dev: []const u8,
    image_path: []const u8,
) !void {
    try assertLoopBackedBy(allocator, io, loop_dev, image_path);
    if (try isDeviceMounted(allocator, io, loop_dev)) return error.RefusingMountedLoopDevice;
}

fn attachLoop(allocator: std.mem.Allocator, io: Io, image_path: []const u8) ![]u8 {
    if (!isOwnedWorkPath(image_path)) return error.UnsafeIntegrationPath;
    const stdout = try runCaptureStdout(allocator, io, &.{ "losetup", "--find", "--show", image_path });
    defer allocator.free(stdout);
    const trimmed = std.mem.trim(u8, stdout, " \r\n\t");
    if (trimmed.len == 0) return error.LoopAttachFailed;

    const loop_dev = try allocator.dupe(u8, trimmed);
    errdefer allocator.free(loop_dev);
    try assertLoopBackedBy(allocator, io, loop_dev, image_path);
    return loop_dev;
}

/// Detaches only when the loop device still points at our temp image.
fn safeDetachLoop(allocator: std.mem.Allocator, io: Io, loop_dev: []const u8, image_path: []const u8) void {
    assertLoopBackedBy(allocator, io, loop_dev, image_path) catch |err| {
        std.debug.print("warning: refusing to detach {s}: {t}\n", .{ loop_dev, err });
        return;
    };
    runExpectSuccess(allocator, io, &.{ "losetup", "-d", loop_dev }) catch |err| {
        std.debug.print("warning: failed to detach {s}: {t}\n", .{ loop_dev, err });
    };
}

/// Unmounts only when `mount_dir` is backed by the expected loop device.
fn safeUnmount(allocator: std.mem.Allocator, io: Io, mount_dir: []const u8, loop_dev: []const u8) void {
    const owned = isMountOwnedBy(allocator, io, mount_dir, loop_dev) catch false;
    if (!owned) {
        std.debug.print("warning: refusing to unmount {s}: not backed by {s}\n", .{ mount_dir, loop_dev });
        return;
    }
    runExpectSuccess(allocator, io, &.{ "umount", mount_dir }) catch |err| {
        std.debug.print("warning: failed to unmount {s}: {t}\n", .{ mount_dir, err });
    };
}

test "live: sgdisk creates a GPT partition on a loopback image and sfdisk parser reads it" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireMutate(allocator, io, &.{ "sgdisk", "losetup", "partprobe", "sfdisk" });

    const work_dir = try makeWorkDir(allocator, io);
    defer cleanupWorkDir(allocator, io, work_dir);

    const image_path = try std.fmt.allocPrint(allocator, "{s}/disk.img", .{work_dir});
    defer allocator.free(image_path);
    try createSparseImage(io, image_path, 128 * 1024 * 1024);
    defer removeFileQuiet(io, image_path);

    const loop_dev = try attachLoop(allocator, io, image_path);
    defer {
        safeDetachLoop(allocator, io, loop_dev, image_path);
        allocator.free(loop_dev);
    }

    try assertSafeLoopMutation(allocator, io, loop_dev, image_path);
    try runExpectSuccess(allocator, io, &.{ "sgdisk", "--zap-all", loop_dev });

    try assertSafeLoopMutation(allocator, io, loop_dev, image_path);
    try runExpectSuccess(allocator, io, &.{ "sgdisk", "-n", "1:2048:+65536", "-t", "1:8300", loop_dev });

    const dump = try runCaptureStdout(allocator, io, &.{ "sfdisk", "-d", loop_dev });
    defer allocator.free(dump);

    var parsed = try probe.parseSfdiskDump(allocator, dump);
    defer probe.freeDisk(&parsed);

    try testing.expectEqual(disk.PartitionTableType.GPT, parsed.table_type);
    try testing.expectEqual(@as(usize, 1), parsed.partitions.items.len);
    try testing.expectEqual(@as(u32, 1), parsed.partitions.items[0].part_num);
    try testing.expectEqual(@as(u64, 2048), parsed.partitions.items[0].start_sector);
    try testing.expectEqual(@as(u64, 65536), parsed.partitions.items[0].size_sectors);

    try assertSafeLoopMutation(allocator, io, loop_dev, image_path);
    try runExpectSuccess(allocator, io, &.{ "partprobe", loop_dev });
}

test "live: mkfs.btrfs and btrfs device add pool two loopback devices" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireMutate(allocator, io, &.{ "mkfs.btrfs", "btrfs", "losetup", "mount", "umount" });

    const work_dir = try makeWorkDir(allocator, io);
    defer cleanupWorkDir(allocator, io, work_dir);

    const img_a = try std.fmt.allocPrint(allocator, "{s}/pool_a.img", .{work_dir});
    defer allocator.free(img_a);
    const img_b = try std.fmt.allocPrint(allocator, "{s}/pool_b.img", .{work_dir});
    defer allocator.free(img_b);
    const mount_dir = try std.fmt.allocPrint(allocator, "{s}/mnt", .{work_dir});
    defer allocator.free(mount_dir);

    try createSparseImage(io, img_a, 256 * 1024 * 1024);
    defer removeFileQuiet(io, img_a);
    try createSparseImage(io, img_b, 256 * 1024 * 1024);
    defer removeFileQuiet(io, img_b);

    try Io.Dir.createDirAbsolute(io, mount_dir, .default_dir);
    defer Io.Dir.deleteDirAbsolute(io, mount_dir) catch {};

    const loop_a = try attachLoop(allocator, io, img_a);
    defer {
        safeDetachLoop(allocator, io, loop_a, img_a);
        allocator.free(loop_a);
    }
    const loop_b = try attachLoop(allocator, io, img_b);
    defer {
        safeDetachLoop(allocator, io, loop_b, img_b);
        allocator.free(loop_b);
    }

    try assertSafeLoopMutation(allocator, io, loop_a, img_a);
    try runExpectSuccess(allocator, io, &.{ "mkfs.btrfs", "-f", "-L", "oscraft-live", loop_a });

    try assertSafeLoopMutation(allocator, io, loop_b, img_b);
    try runExpectSuccess(allocator, io, &.{ "mkfs.btrfs", "-f", loop_b });

    try assertSafeLoopMutation(allocator, io, loop_a, img_a);
    // Register cleanup before mounting; safeUnmount only acts if mount_dir is owned by loop_a.
    defer safeUnmount(allocator, io, mount_dir, loop_a);
    try runExpectSuccess(allocator, io, &.{ "mount", "-t", "btrfs", "-o", "noatime,nodev,nosuid", loop_a, mount_dir });

    try assertLoopBackedBy(allocator, io, loop_b, img_b);
    if (try isDeviceMounted(allocator, io, loop_b)) return error.RefusingMountedLoopDevice;
    try runExpectSuccess(allocator, io, &.{ "btrfs", "device", "add", "-f", loop_b, mount_dir });

    const show_output = try runCaptureStdout(allocator, io, &.{ "btrfs", "filesystem", "show", mount_dir });
    defer allocator.free(show_output);

    var fs = try btrfs.parseFilesystemShow(allocator, show_output);
    defer fs.deinit();

    try testing.expect(fs.containsDevice(loop_a));
    try testing.expect(fs.containsDevice(loop_b));
    try testing.expectEqual(@as(u32, 2), fs.total_devices);

    const usage_output = try runCaptureStdout(allocator, io, &.{ "btrfs", "filesystem", "usage", "-b", mount_dir });
    defer allocator.free(usage_output);
    const profiles = btrfs.parseFilesystemUsage(usage_output);
    try testing.expect(profiles.data != null);
    try testing.expect(profiles.metadata != null);
}

test "live: efibootmgr host output parses through BootManager" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireSmoke(allocator, io, &.{"efibootmgr"});

    // Skip on non-UEFI hosts.
    var efi_dir = Io.Dir.openDirAbsolute(io, "/sys/firmware/efi", .{}) catch return error.SkipZigTest;
    efi_dir.close(io);

    var res = try runCommand(allocator, io, &.{"efibootmgr"});
    defer res.deinit(allocator);
    if (!res.term.success()) {
        // efivarfs may be unavailable in containers; treat as non-UEFI host.
        return error.SkipZigTest;
    }

    var bm = efi.BootManager.init(allocator);
    defer bm.deinit();
    try bm.parseOutput(res.stdout);

    if (bm.current_boot) |cur| {
        try testing.expect(bm.isCurrentBoot(cur));
    }
}

test "live: online resize blocker scan walks host /proc safely" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireSmoke(allocator, io, &.{});

    const work_dir = try makeWorkDir(allocator, io);
    defer cleanupWorkDir(allocator, io, work_dir);

    // A fresh, unique directory should have no processes holding files inside it.
    const own_blockers = try resize.findMountBlockers(allocator, io, work_dir);
    defer resize.freeBlockers(allocator, own_blockers);
    try testing.expectEqual(@as(usize, 0), own_blockers.len);

    // Scanning the host root must complete without error; contents are host-dependent.
    const root_blockers = try resize.findMountBlockers(allocator, io, "/");
    defer resize.freeBlockers(allocator, root_blockers);
}

test "live: bootloader detection scans the host ESP when mounted" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireSmoke(allocator, io, &.{});

    const esp_candidates = [_][]const u8{ "/boot/efi", "/efi", "/boot" };
    var found_esp: ?[]const u8 = null;

    for (esp_candidates) |esp| {
        const efi_dir = try std.fmt.allocPrint(allocator, "{s}/EFI", .{esp});
        defer allocator.free(efi_dir);

        var dir = Io.Dir.openDirAbsolute(io, efi_dir, .{ .iterate = true }) catch continue;
        dir.close(io);
        found_esp = esp;
        break;
    }
    const esp = found_esp orelse return error.SkipZigTest;

    const efi_dir = try std.fmt.allocPrint(allocator, "{s}/EFI", .{esp});
    defer allocator.free(efi_dir);

    const esp_dirs = try boot_probe.scanEspSubdirectories(allocator, io, efi_dir);
    defer {
        for (esp_dirs) |d| allocator.free(d);
        allocator.free(esp_dirs);
    }

    const kinds = try bootloader.detectFromEspEntries(allocator, esp_dirs);
    defer allocator.free(kinds);

    // Detection returns a deduplicated, stable-order subset of supported kinds.
    var previous_index: ?usize = null;
    for (kinds) |kind| {
        const idx = @backingInt(kind);
        if (previous_index) |prev| {
            try testing.expect(idx > prev);
        }
        previous_index = idx;
    }
}

test "live: kexec host binary and staging plan build valid load arguments" {
    const testing = std.testing;
    const allocator = testing.allocator;
    const io = testing.io;

    try requireSmoke(allocator, io, &.{"kexec"});

    // Smoke-check that the kexec binary executes cleanly.
    try runExpectSuccess(allocator, io, &.{ "kexec", "--version" });

    // Build a staging plan against the host's current kernel/initrd when present.
    const kernel_candidates = [_][]const u8{ "/boot/vmlinuz", "/boot/vmlinuz-linux" };
    var kernel_path: ?[]const u8 = null;
    for (kernel_candidates) |candidate| {
        var f = Io.Dir.openFileAbsolute(io, candidate, .{}) catch continue;
        f.close(io);
        kernel_path = candidate;
        break;
    }
    const kernel = kernel_path orelse return error.SkipZigTest;

    const initrd_candidates = [_][]const u8{
        "/boot/initrd.img",
        "/boot/initramfs-linux.img",
        "/boot/initrd",
    };
    var initrd_path: ?[]const u8 = null;
    for (initrd_candidates) |candidate| {
        var f = Io.Dir.openFileAbsolute(io, candidate, .{}) catch continue;
        f.close(io);
        initrd_path = candidate;
        break;
    }
    const initrd = initrd_path orelse return error.SkipZigTest;

    const plan = kexec.KexecStagePlan{
        .kernel_path = kernel,
        .initrd_path = initrd,
        .cmdline = "root=live:/dev/sr0 rd.live.image rd.live.ram quiet",
    };
    try plan.validate();

    const args = try plan.buildLoadArgs(allocator);
    defer {
        allocator.free(args[3]);
        allocator.free(args[4]);
        allocator.free(args);
    }
    try testing.expectEqualStrings("kexec", args[0]);
    try testing.expectEqualStrings("-l", args[1]);
    try testing.expectEqualStrings(kernel, args[2]);
}
