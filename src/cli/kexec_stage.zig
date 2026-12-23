//! OSCraft — CLI kexec Stage Command Module
//!
//! Implements `oscraft kexec-stage <kernel> <initrd>`: validates a
//! KexecStagePlan and dispatches `kexec -l`, optionally followed by `kexec -e`
//! with --execute. Defaults to dry-run so commands are recorded but never load
//! or boot a kernel.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const kexec = @import("../boot/kexec.zig");
const exec = @import("../system/exec.zig");

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "kexec-stage",
        .description = "Stage and optionally execute an instant zero-reboot OS jump using kexec",
    }, execute);

    try cmd.addPositionalArg(.{
        .name = "kernel",
        .description = "Path to kernel image (vmlinuz)",
        .required = true,
    });

    try cmd.addPositionalArg(.{
        .name = "initrd",
        .description = "Path to initial ramdisk image (initrd/initramfs)",
        .required = true,
    });

    try cmd.addFlag(.{
        .name = "cmdline",
        .shortcut = "c",
        .description = "Kernel commandline arguments (must include live/toram flag)",
        .type = .String,
        .default_value = .{ .String = "toram quiet splash" },
    });

    try cmd.addFlag(.{
        .name = "dry-run",
        .shortcut = "n",
        .description = "Simulate kexec commands without loading or booting a kernel",
        .type = .Bool,
        .default_value = .{ .Bool = true },
    });

    try cmd.addFlag(.{
        .name = "execute",
        .shortcut = "e",
        .description = "Immediately execute kexec -e after staging the kernel",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    try cmd.addFlag(.{
        .name = "unload",
        .shortcut = "u",
        .description = "Unload any currently staged kexec kernel (kexec -u) instead of loading",
        .type = .Bool,
        .default_value = .{ .Bool = false },
    });

    return cmd;
}

pub fn execute(ctx: zli.CommandContext) !void {
    const dry_run = ctx.flag("dry-run", bool);
    const unload = ctx.flag("unload", bool);

    const mode: exec.ExecutionMode = if (dry_run) .dry_run else .live;
    var executor = exec.SystemExecutor.init(ctx.allocator, ctx.io, mode);
    defer executor.deinit();

    if (unload) {
        try runKexecUnload(ctx.allocator, &executor, ctx.writer);
        return;
    }

    const kernel = ctx.getArg("kernel") orelse return error.MissingKernelArgument;
    const initrd = ctx.getArg("initrd") orelse return error.MissingInitrdArgument;
    const cmdline = ctx.flag("cmdline", []const u8);
    const execute_jump = ctx.flag("execute", bool);

    if (mode == .live) {
        verifyFileExists(ctx.io, kernel) catch {
            try ctx.writer.print("Error: Kernel image not found or unreadable: {s}\n", .{kernel});
            return error.KernelFileNotFound;
        };
        verifyFileExists(ctx.io, initrd) catch {
            try ctx.writer.print("Error: Initrd image not found or unreadable: {s}\n", .{initrd});
            return error.InitrdFileNotFound;
        };
    }

    const plan = kexec.KexecStagePlan{
        .kernel_path = kernel,
        .initrd_path = initrd,
        .cmdline = cmdline,
    };

    try runKexecStage(ctx.allocator, &executor, plan, execute_jump, ctx.writer);
}

fn verifyFileExists(io: std.Io, path: []const u8) !void {
    var file = if (std.fs.path.isAbsolute(path))
        try std.Io.Dir.openFileAbsolute(io, path, .{})
    else
        try std.Io.Dir.cwd().openFile(io, path, .{});
    file.close(io);
}

/// Dispatches `kexec -u` to unload any staged kernel.
pub fn runKexecUnload(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    writer: *std.Io.Writer,
) !void {
    const unload_args = try kexec.KexecStagePlan.buildUnloadArgs(allocator);
    defer allocator.free(unload_args);

    if (executor.mode == .dry_run) {
        try writer.print("Unload Plan for Zero-Reboot kexec (DRY-RUN):\n", .{});
        try writer.print("  [DRY-RUN] kexec -u\n", .{});
        try writer.print("\nTo apply live, re-run with --unload --dry-run=false\n", .{});
    } else {
        try writer.print("Unloading staged kexec kernel (kexec -u)...\n", .{});
    }
    try executor.dispatch(unload_args);
}

/// Validates `plan` and dispatches `kexec -l` (and `kexec -e` when `execute_jump` is true).
pub fn runKexecStage(
    allocator: std.mem.Allocator,
    executor: *exec.SystemExecutor,
    plan: kexec.KexecStagePlan,
    execute_jump: bool,
    writer: *std.Io.Writer,
) !void {
    try plan.validate();

    const load_args = try plan.buildLoadArgs(allocator);
    defer {
        allocator.free(load_args[3]);
        allocator.free(load_args[4]);
        allocator.free(load_args);
    }

    if (executor.mode == .dry_run) {
        try writer.print("Staging Plan for Zero-Reboot kexec (DRY-RUN):\n", .{});
        try writer.print("  1. Load command: ", .{});
        for (load_args, 0..) |arg, i| {
            if (i > 0) try writer.print(" ", .{});
            try writer.print("{s}", .{arg});
        }
        try writer.print("\n", .{});
        try executor.dispatch(load_args);

        if (execute_jump) {
            try writer.print("  2. Execute jump: kexec -e\n", .{});
            try executor.executeKexecJump();
        } else {
            try writer.print("  2. Next step:    kexec -e (pass --execute to jump immediately)\n", .{});
        }
        try writer.print("\nTo apply live, re-run with --dry-run=false\n", .{});
        return;
    }

    try writer.print("Staging kernel {s} via kexec -l...\n", .{plan.kernel_path});
    try executor.dispatch(load_args);
    try writer.print("Kernel staged successfully.\n", .{});

    if (execute_jump) {
        try writer.print("Executing zero-reboot jump (kexec -e)...\n", .{});
        try executor.executeKexecJump();
    } else {
        try writer.print("Ready. Run `kexec -e` (or re-run with --execute) to switch kernels.\n", .{});
    }
}
