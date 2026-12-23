//! OSCraft — CLI Integrated ISO → kexec Command Module
//!
//! Implements `oscraft iso-kexec <iso>`: inspects the ISO9660 header, resolves
//! flavor kernel/initrd paths and command line, extracts kernel/initrd into
//! memory and stages them on disk in live mode, then dispatches `kexec -l`
//! (and optionally `kexec -e`). Dry-run is the default.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const iso = @import("../boot/iso.zig");
const iso_extract = @import("../boot/iso_extract.zig");
const kexec = @import("../boot/kexec.zig");
const exec = @import("../system/exec.zig");
const kexec_stage_cmd = @import("kexec_stage.zig");

const Io = std.Io;

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "iso-kexec",
        .description = "Inspect an ISO, extract its kernel/initrd, and stage it for kexec in one command",
    }, execute);

    try cmd.addPositionalArg(.{
        .name = "iso",
        .description = "Absolute path to ISO image on disk",
        .required = true,
    });

    try cmd.addFlag(.{
        .name = "cmdline",
        .shortcut = "c",
        .description = "Override kernel command line (default: flavor template rendered with ISO label/path)",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "stage-dir",
        .shortcut = "s",
        .description = "Directory where extracted kernel/initrd are staged for kexec -l",
        .type = .String,
        .default_value = .{ .String = "/run/oscraft/kexec" },
    });

    try cmd.addFlag(.{
        .name = "execute",
        .shortcut = "e",
        .description = "Immediately execute kexec -e after staging the extracted kernel",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate ISO inspection and kexec commands without extracting or booting",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    return cmd;
}

pub fn execute(ctx: zli.CommandContext) !void {
    const iso_path = ctx.getArg("iso") orelse return error.MissingIsoArgument;
    const cmdline_override = ctx.flag("cmdline", []const u8);
    const stage_dir = ctx.flag("stage-dir", []const u8);
    const execute_jump = ctx.flag("execute", bool);
    const dry_run = ctx.flag("dry-run", bool);

    if (!std.fs.path.isAbsolute(iso_path)) {
        try ctx.writer.print("Error: ISO path must be absolute: {s}\n", .{iso_path});
        return error.IsoPathMustBeAbsolute;
    }
    if (!std.fs.path.isAbsolute(stage_dir)) {
        try ctx.writer.print("Error: Stage directory must be absolute: {s}\n", .{stage_dir});
        return error.StagePathMustBeAbsolute;
    }

    var file = Io.Dir.openFileAbsolute(ctx.io, iso_path, .{}) catch |err| {
        try ctx.writer.print("Error: Unable to open ISO '{s}': {t}\n", .{ iso_path, err });
        return err;
    };
    defer file.close(ctx.io);

    var header: [iso.PvdOffset + iso.IsoSectorSize]u8 = undefined;
    const n = try file.readPositionalAll(ctx.io, &header, 0);
    const inspection = iso.inspectIsoHeaderBytes(header[0..n], iso_path) catch |err| {
        try ctx.writer.print("Error: Unable to inspect ISO '{s}': {t}\n", .{ iso_path, err });
        return err;
    };

    const cmdline = if (cmdline_override.len > 0)
        try ctx.allocator.dupe(u8, cmdline_override)
    else
        try iso.renderInspectionCmdline(ctx.allocator, inspection, iso_path);
    defer ctx.allocator.free(cmdline);

    const kernel_stage = try std.fs.path.join(ctx.allocator, &.{ stage_dir, "vmlinuz" });
    defer ctx.allocator.free(kernel_stage);
    const initrd_stage = try std.fs.path.join(ctx.allocator, &.{ stage_dir, "initrd.img" });
    defer ctx.allocator.free(initrd_stage);

    try ctx.writer.print("ISO Inspection:\n", .{});
    try ctx.writer.print("  Image:        {s}\n", .{iso_path});
    try ctx.writer.print("  Volume ID:    {s}\n", .{inspection.volume_id});
    try ctx.writer.print("  Flavor:       {s}\n", .{@tagName(inspection.flavor)});
    try ctx.writer.print("  Kernel in ISO:{s}\n", .{inspection.kernel_in_iso});
    try ctx.writer.print("  Initrd in ISO:{s}\n", .{inspection.initrd_in_iso});
    try ctx.writer.print("  Cmdline:      {s}\n", .{cmdline});
    try ctx.writer.print("  Stage Dir:    {s}\n\n", .{stage_dir});

    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
    defer executor.deinit();

    if (mode == .dry_run) {
        const plan = kexec.KexecStagePlan{
            .kernel_path = kernel_stage,
            .initrd_path = initrd_stage,
            .cmdline = cmdline,
        };
        try ctx.writer.print("Dry-run: kernel/initrd were NOT extracted.\n", .{});
        try kexec_stage_cmd.runKexecStage(ctx.allocator, &executor, plan, execute_jump, ctx.writer);
        return;
    }

    // Live: create stage directory, extract kernel/initrd into memory, then stage files.
    try Io.Dir.cwd().createDirPath(ctx.io, stage_dir);

    var extracted = iso_extract.extractKernelAndInitrdFromOpenIso(
        ctx.allocator,
        ctx.io,
        file,
        inspection,
        iso_extract.DefaultMaxFileBytes,
    ) catch |err| {
        try ctx.writer.print("Error: Failed to extract kernel/initrd from ISO: {t}\n", .{err});
        return err;
    };
    defer extracted.deinit(ctx.allocator);

    try ctx.writer.print("Extracted kernel ({d} bytes) and initrd ({d} bytes) into memory.\n", .{
        extracted.kernel.len,
        extracted.initrd.len,
    });

    try writeStagedFile(ctx.io, kernel_stage, extracted.kernel);
    try writeStagedFile(ctx.io, initrd_stage, extracted.initrd);

    try ctx.writer.print("Staged files written to {s}\n", .{stage_dir});

    const plan = kexec.KexecStagePlan{
        .kernel_path = kernel_stage,
        .initrd_path = initrd_stage,
        .cmdline = cmdline,
    };
    try kexec_stage_cmd.runKexecStage(ctx.allocator, &executor, plan, execute_jump, ctx.writer);
}

fn writeStagedFile(io: Io, path: []const u8, bytes: []const u8) !void {
    const file = try Io.Dir.createFileAbsolute(io, path, .{ .truncate = true });
    defer file.close(io);
    var wbuf: [4096]u8 = undefined;
    var fw = Io.File.Writer.init(file, io, &wbuf);
    try fw.interface.writeAll(bytes);
    try fw.interface.flush();
}
