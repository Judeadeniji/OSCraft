//! OSCraft — Native nanoui View (Multipage Shell)
//!
//! Draws the OSCraft desktop interface with nanoui's native widgets and kit:
//! a multipage shell with sidebar navigation, page-specific content, disk
//! inventory, partition topology, boot indicators, kexec controls, and a
//! confirmed live-jump dialog. All work is driven by ViewState.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const view_state = @import("view_state.zig");

pub const ViewState = view_state.ViewState;
pub const KexecOutcome = view_state.KexecOutcome;

const overview = @import("pages/overview.zig");
const drives = @import("pages/drives.zig");
const expand_storage = @import("pages/expand_storage.zig");
const resize_filesystem = @import("pages/resize_filesystem.zig");
const btrfs_pool = @import("pages/btrfs_pool.zig");
const boot_recovery = @import("pages/boot_recovery.zig");
const settings = @import("pages/settings.zig");

/// Entry point for the native window's `ui.View`.
pub fn build(v: *ViewState, c: *ui.Context) void {
    const t = kit.tokens(c);
    const root = ui.div(c).column().sizeFull().bg(t.background);
    const root_index = root.index;

    buildHeader(v, c, t);
    _ = c.leaf(.{ .width = .fill, .height = .{ .px = 1 }, .background = t.border }, .none, null);
    buildBody(v, c, t);

    root.end();
    if (v.confirm_live) ui.access.hide(c, root_index);
    buildConfirmDialog(v, c);
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(14).px(24).py(14).bg(t.surface);
    defer header.end();

    {
        const mark = ui.div(c).w(40).h(40).rounded(11).bg(t.primary.alpha(0.14)).center();
        defer mark.end();
        ui.icon(c, "internaldrive", .{ .size = 21, .weight = .semibold, .color = t.primary });
    }

    {
        const title = ui.div(c).column().gap(2);
        defer title.end();
        ui.text(c, "OSCraft", .{ .size = 19, .weight = .bold, .color = t.foreground });
        ui.text(c, "Live Disk Manager · Zero-Reboot Kernel Engine", .{ .size = 12, .color = t.muted });
    }

    ui.spacer(c);

    kit.tag(c, if (v.dry_run) "Dry run" else "Live mode", .{
        .status = if (v.dry_run) .info else .warning,
        .icon = if (v.dry_run) "checkmark.circle.fill" else "exclamationmark.triangle.fill",
        .size = .sm,
        .pill = true,
    });

    if (kit.button(c, "Refresh disks", .{
        .variant = .secondary,
        .size = .sm,
        .icon = "arrow.clockwise",
        .disabled = v.confirm_live,
        .tooltip = "Re-probe /sys/block for physical drives",
    }).clicked) {
        v.refreshDisks();
        c.changed = true;
    }
}

fn buildBody(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const body = ui.div(c).row().wFull().grow().gap(0);
    defer body.end();

    // Sidebar navigation
    {
        const sidebar = ui.div(c).w(260).hFull().column().p(18).gap(8).bg(t.surface);
        defer sidebar.end();
        buildSidebar(v, c, t);
    }

    _ = c.leaf(.{ .width = .{ .px = 1 }, .height = .fill, .background = t.border }, .none, null);

    // Main content
    {
        const main = ui.div(c).column().grow().hFull().scrollY().scrollbar(.{ .overlay = t.border });
        defer main.end();

        switch (v.current_page) {
            .overview => overview.build(v, c),
            .drives => drives.build(v, c),
            .expand_storage => expand_storage.build(v, c),
            .resize_filesystem => resize_filesystem.build(v, c),
            .btrfs_pool => btrfs_pool.build(v, c),
            .boot_recovery => boot_recovery.build(v, c),
            .settings => settings.build(v, c),
        }
    }
}

fn buildSidebar(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const nav_items = [_]NavItem{
        .{ .page = .overview, .icon = "rectangle.grid.1x2", .title = "Overview" },
        .{ .page = .drives, .icon = "internaldrive", .title = "Drives" },
        .{ .page = .expand_storage, .icon = "plus.rectangle.on.rectangle", .title = "Expand storage" },
        .{ .page = .resize_filesystem, .icon = "arrow.up.left.and.arrow.down.right", .title = "Resize filesystem" },
        .{ .page = .btrfs_pool, .icon = "cylinder.split.1x2", .title = "Btrfs pool" },
        .{ .page = .boot_recovery, .icon = "externaldrive.badge.icloud", .title = "Boot & recovery" },
        .{ .page = .settings, .icon = "gearshape", .title = "Settings" },
    };

    {
        const head = ui.div(c).row().wFull().itemsCenter().gap(8).p(4);
        defer head.end();
        ui.text(c, "Navigation", .{ .size = 11, .weight = .semibold, .color = t.muted, .tracking = 0.4 });
    }

    const list = ui.div(c).column().wFull().gap(4);
    defer list.end();

    for (nav_items) |item| {
        ui.key(c, c.print("nav-{s}", .{@tagName(item.page)}));
        const is_current = item.page == v.current_page;
        const item_div = ui.div(c)
            .row()
            .wFull()
            .itemsCenter()
            .gap(10)
            .p(10)
            .rounded(10)
            .bg(if (is_current) t.primary.alpha(if (c.theme.dark) 0.20 else 0.10) else t.background)
            .border(if (is_current) t.primary.alpha(0.7) else t.border)
            .control();
        const it = item_div.interaction();
        if (it.clicked and !v.confirm_live) {
            v.navigate(item.page);
            c.changed = true;
        }
        defer item_div.end();

        ui.icon(c, item.icon, .{ .size = 18, .color = if (is_current) t.primary else t.muted });

        ui.text(c, item.title, .{ .size = 14, .weight = if (is_current) .semibold else .medium, .color = if (is_current) t.foreground else t.foreground });
    }

    // Safety note
    ui.spacer(c);
    {
        const note = ui.div(c).column().wFull().p(14).gap(8).rounded(t.radius).bg(t.background).border(t.border);
        defer note.end();
        {
            const head = ui.div(c).row().itemsCenter().gap(7);
            defer head.end();
            ui.icon(c, "lock.fill", .{ .size = 14, .color = t.muted });
            ui.text(c, "Safety guardrails", .{ .size = 13, .weight = .semibold, .color = t.foreground });
        }
        ui.text(c, "Disk topology is read-only. Kernel jumps default to dry-run; live execution always asks for confirmation.", .{
            .size = 12.5,
            .color = t.muted,
            .wrap = true,
        });
    }
}

const NavItem = struct {
    page: view_state.Page,
    icon: []const u8,
    title: []const u8,
};

fn buildConfirmDialog(v: *ViewState, c: *ui.Context) void {
    if (kit.dialog(c, "confirm-live-kexec", &v.confirm_live, .{
        .title = "Execute live kexec jump?",
        .description = "This runs a kernel jump on the live system and switches to the already staged kernel without a normal reboot.",
        .ok = "Execute kexec -e",
        .cancel = "Cancel",
        .ok_variant = .danger,
        .width = 470,
    })) |dialog| {
        const t = kit.tokens(c);
        _ = kit.alert(c, .{
            .status = .warning,
            .title = "This affects the running machine",
            .description = "Continue only if the kernel and initrd were staged and validated successfully.",
        });
        {
            const preview = ui.div(c).row().wFull().itemsCenter().gap(8).p(12).rounded(8).bg(t.background).border(t.border);
            defer preview.end();
            ui.icon(c, "terminal", .{ .size = 13, .color = t.muted });
            ui.text(c, "kexec -e", .{ .size = 13, .mono = true, .color = t.foreground });
        }
        const result = dialog.end();
        if (result == .ok) {
            v.runKexec(false, true);
            c.changed = true;
        }
    }
}