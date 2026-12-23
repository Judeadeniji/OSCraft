//! OSCraft — CLI Loopback Gen Command Module
//!
//! Implements `oscraft loopback-gen <iso>`: parses a flavor flag (auto/ubuntu/
//! arch/fedora/generic), resolves kernel and initrd paths, and prints a GRUB 2
//! loopback menuentry suitable for `/etc/grub.d/40_custom`.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const zli = @import("zli");
const loopback = @import("../boot/loopback.zig");
const kexec = @import("../boot/kexec.zig");
const iso = @import("../boot/iso.zig");

pub fn register(init_options: zli.InitOptions) !*zli.Command {
    const cmd = try zli.Command.init(init_options, .{
        .name = "loopback-gen",
        .description = "Generate GRUB 2 loopback menuentry to boot ISOs without a physical USB",
    }, execute);

    try cmd.addPositionalArg(.{
        .name = "iso",
        .description = "Absolute path to ISO image on disk",
        .required = true,
    });

    try cmd.addFlag(.{
        .name = "title",
        .shortcut = "t",
        .description = "Menuentry display title in GRUB",
        .type = .String,
        .default_value = .{ .String = "" },
    });

    try cmd.addFlag(.{
        .name = "flavor",
        .shortcut = "f",
        .description = "Distribution flavor: auto, ubuntu, arch, fedora, generic",
        .type = .String,
        .default_value = .{ .String = "auto" },
    });

    return cmd;
}

const FlavorFlag = enum {
    auto,
    ubuntu,
    arch,
    fedora,
    generic,

    const map = std.StaticStringMap(FlavorFlag).initComptime(.{
        .{ "auto", .auto },
        .{ "ubuntu", .ubuntu },
        .{ "arch", .arch },
        .{ "fedora", .fedora },
        .{ "generic", .generic },
    });

    fn parse(raw: []const u8) FlavorFlag {
        var buf: [16]u8 = undefined;
        if (raw.len > buf.len) return .generic;
        const lower = std.ascii.lowerString(&buf, raw);
        return map.get(lower) orelse .generic;
    }
};

pub fn execute(ctx: zli.CommandContext) !void {
    const iso_path = ctx.getArg("iso") orelse return error.MissingIsoArgument;
    const title_flag = ctx.flag("title", []const u8);
    const flavor_flag = ctx.flag("flavor", []const u8);

    const flavor: kexec.DistroFlavor = switch (FlavorFlag.parse(flavor_flag)) {
        .auto => blk: {
            if (std.fs.path.isAbsolute(iso_path)) {
                var header_buf: [iso.PvdOffset + iso.IsoSectorSize]u8 = undefined;
                if (iso.inspectIsoFile(ctx.io, iso_path, &header_buf)) |inspected| {
                    break :blk inspected.flavor;
                } else |_| {}
            }
            break :blk iso.detectDistroFlavor(iso_path);
        },
        .ubuntu => .ubuntu_casper,
        .arch => .arch_iso,
        .fedora => .fedora_dracut,
        .generic => .generic,
    };
    const resolved = iso.resolvePathsForFlavor(flavor);
    const kernel_path = resolved.kernel;
    const initrd_path = resolved.initrd;

    const title = if (title_flag.len > 0)
        title_flag
    else
        try std.fmt.allocPrint(ctx.allocator, "Live OS ({s})", .{@tagName(flavor)});
    defer if (title_flag.len == 0) ctx.allocator.free(title);

    const entry = loopback.IsoEntry{
        .title = title,
        .iso_path = iso_path,
        .kernel_in_iso = kernel_path,
        .initrd_in_iso = initrd_path,
        .flavor = flavor,
    };

    const stanza = try loopback.generateGrubStanza(ctx.allocator, entry);
    defer ctx.allocator.free(stanza);

    try ctx.writer.print("Generated GRUB 2 Stanza (append to /etc/grub.d/40_custom):\n\n{s}", .{stanza});
}
