//! OSCraft — Core Module Registry
//!
//! Public module registry for OSCraft. Re-exports the storage, boot, system,
//! cli, and ui namespaces and imports every companion test file so
//! `zig build test` runs the full suite from this root module.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const disk_mod = @import("storage/disk.zig");
const btrfs_mod = @import("storage/btrfs.zig");
const storage_probe_mod = @import("storage/probe.zig");
const storage_sfdisk_mod = @import("storage/sfdisk.zig");
const storage_expand_mod = @import("storage/expand.zig");
const efi_mod = @import("boot/efi.zig");
const kexec_mod = @import("boot/kexec.zig");
const loopback_mod = @import("boot/loopback.zig");
const boot_probe_mod = @import("boot/probe.zig");
const iso_mod = @import("boot/iso.zig");
const cli_mod = @import("cli/root.zig");
const safety_mod = @import("system/safety.zig");
const exec_mod = @import("system/exec.zig");
const ui_app_mod = @import("ui/app.zig");
const ui_assets_mod = @import("ui/assets.zig");
const ui_dto_mod = @import("ui/dto.zig");
const ui_services_mod = @import("ui/services.zig");

const disk_test = @import("storage/disk_test.zig");
const btrfs_test = @import("storage/btrfs_test.zig");
const storage_probe_test = @import("storage/probe_test.zig");
const storage_expand_test = @import("storage/expand_test.zig");
const efi_test = @import("boot/efi_test.zig");
const kexec_test = @import("boot/kexec_test.zig");
const loopback_test = @import("boot/loopback_test.zig");
const boot_probe_test = @import("boot/probe_test.zig");
const iso_test = @import("boot/iso_test.zig");
const cli_test = @import("cli/root_test.zig");
const scan_test = @import("cli/scan_test.zig");
const expand_cli_test = @import("cli/expand_test.zig");
const boot_clean_test = @import("cli/boot_clean_test.zig");
const kexec_stage_test = @import("cli/kexec_stage_test.zig");
const loopback_gen_test = @import("cli/loopback_gen_test.zig");
const safety_test = @import("system/safety_test.zig");
const exec_test = @import("system/exec_test.zig");
const ui_app_test = @import("ui/app_test.zig");

const Io = std.Io;

pub const storage = struct {
    pub const disk = disk_mod;
    pub const btrfs = btrfs_mod;
    pub const probe = storage_probe_mod;
    pub const sfdisk = storage_sfdisk_mod;
    pub const expand = storage_expand_mod;
};

pub const boot = struct {
    pub const efi = efi_mod;
    pub const kexec = kexec_mod;
    pub const loopback = loopback_mod;
    pub const probe = boot_probe_mod;
    pub const iso = iso_mod;
};

pub const system = struct {
    pub const safety = safety_mod;
    pub const exec = exec_mod;
};

pub const cli = struct {
    pub const root = cli_mod;
};

pub const ui = struct {
    pub const app = ui_app_mod;
    pub const assets = ui_assets_mod;
    pub const dto = ui_dto_mod;
    pub const services = ui_services_mod;
};

pub fn printBanner(writer: *Io.Writer) Io.Writer.Error!void {
    try writer.print("OSCraft: Dynamic Partitioning, Boot Hygiene & Live kexec Engine\n", .{});
}

test {
    _ = storage.disk;
    _ = storage.btrfs;
    _ = storage.probe;
    _ = storage.expand;
    _ = boot.efi;
    _ = boot.kexec;
    _ = boot.loopback;
    _ = boot.probe;
    _ = boot.iso;
    _ = system.safety;
    _ = system.exec;
    _ = cli.root;
    _ = ui.app;

    _ = disk_test;
    _ = btrfs_test;
    _ = storage_probe_test;
    _ = storage_expand_test;
    _ = efi_test;
    _ = kexec_test;
    _ = loopback_test;
    _ = boot_probe_test;
    _ = iso_test;
    _ = cli_test;
    _ = scan_test;
    _ = expand_cli_test;
    _ = boot_clean_test;
    _ = kexec_stage_test;
    _ = loopback_gen_test;
    _ = safety_test;
    _ = exec_test;
    _ = ui_app_test;
}
