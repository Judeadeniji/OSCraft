//! OSCraft — Overview Page
//! Main landing page with quick actions, system status, and recent activity.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const view_state = @import("../view_state.zig");

const ViewState = view_state.ViewState;

pub fn build(v: *ViewState, c: *ui.Context) void {
    const t = kit.tokens(c);

    // Welcome header
    buildWelcomeHeader(v, c, t);

    // Quick actions grid
    buildQuickActions(v, c, t);

    // System status cards
    buildStatusCards(v, c, t);

    // Recent activity / recent scans
    buildRecentActivity(v, c, t);
}

fn buildWelcomeHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    _ = v;
    const header = ui.div(c).column().wFull().gap(16).p(24);
    defer header.end();

    const time_of_day = getTimeOfDay();

    {
        const row = ui.div(c).row().wFull().itemsCenter().gap(16);
        defer row.end();

        const mark = ui.div(c).w(56).h(56).rounded(16).bg(t.primary.alpha(0.12)).center();
        defer mark.end();
        ui.icon(c, "internaldrive", .{ .size = 26, .weight = .semibold, .color = t.primary });

        const text = ui.div(c).column().grow().gap(4);
        defer text.end();
        ui.text(c, c.print("Good {s},", .{time_of_day}), .{ .size = 28, .weight = .semibold, .color = t.foreground });
        ui.text(c, "Welcome back to OSCraft. Your storage is ready to manage.", .{ .size = 15, .color = t.muted, .wrap = true });
    }
}

fn buildQuickActions(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "Quick actions", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const actions = [_]Action{
        .{ .icon = "plus.rectangle.on.rectangle", .title = "Expand storage", .description = "Add unallocated space to a Btrfs pool", .page = view_state.Page.expand_storage, .needs_disk = true },
        .{ .icon = "arrow.up.left.and.arrow.down.right", .title = "Resize filesystem", .description = "Grow ext4 or XFS on a mounted partition", .page = view_state.Page.resize_filesystem, .needs_disk = false },
        .{ .icon = "cylinder.split.1x2", .title = "Btrfs pool", .description = "Add, remove, or balance member devices", .page = view_state.Page.btrfs_pool, .needs_disk = false },
        .{ .icon = "externaldrive.badge.icloud", .title = "Boot & recovery", .description = "Clean boot entries, regenerate bootloader, boot ISO", .page = view_state.Page.boot_recovery, .needs_disk = false },
        .{ .icon = "cpu", .title = "Zero-reboot kernel jump", .description = "Stage and execute a kexec kernel switch", .page = view_state.Page.drives, .needs_disk = true, .deep_link = "kexec" },
    };

    const grid = ui.div(c).row().wFull().gap(16);
    defer grid.end();

    for (actions) |action| {
        const card = ui.div(c)
            .column()
            .w(280)
            .p(20)
            .gap(12)
            .rounded(t.radius)
            .bg(t.surface)
            .border(t.border)
            .control();
        const it = card.interaction();
        if (it.clicked) {
            if (action.needs_disk and v.app_state.diskCount() == 0) {
                v.app_state.setStatus("No drives available.", .{});
            } else {
                v.navigate(action.page);
                if (action.deep_link) |dl| {
                    // Could store deep link state if needed
                    _ = dl;
                }
            }
            c.changed = true;
        }
        defer card.end();

        const badge = ui.div(c).w(44).h(44).rounded(12).bg(t.primary.alpha(0.12)).center();
        defer badge.end();
        ui.icon(c, action.icon, .{ .size = 20, .weight = .medium, .color = t.primary });

        const text_col = ui.div(c).column().grow().gap(4);
        defer text_col.end();
        ui.text(c, action.title, .{ .size = 15, .weight = .semibold, .color = t.foreground });
        ui.text(c, action.description, .{ .size = 13, .color = t.muted, .wrap = true, .max_lines = 2 });
    }
}

fn buildStatusCards(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    ui.text(c, "System status", .{ .size = 18, .weight = .semibold, .color = t.foreground });

    const cards = ui.div(c).row().wFull().gap(16);
    defer cards.end();

    // Drives card
    buildStatusCard(c, t, "Drives detected", c.print("{d}", .{v.app_state.diskCount()}), "internaldrive", t.primary, .info);

    // Partitions total
    var total_parts: usize = 0;
    for (v.app_state.disks_list) |d| total_parts += d.partitions.items.len;
    buildStatusCard(c, t, "Total partitions", c.print("{d}", .{total_parts}), "square.grid.2x2", t.primary, .info);

    // Boot mode
    // Determine boot mode by checking for the EFI directory
    const boot_mode = blk: {
        var efi_dir = std.Io.Dir.openDirAbsolute(v.io, "/sys/firmware/efi", .{}) catch break :blk "BIOS";
        efi_dir.close(v.io);
        break :blk "UEFI";
    };
    buildStatusCard(c, t, "Boot mode", boot_mode, "power", t.success, .success);

    // Dry-run status
    buildStatusCard(c, t, "Execution mode", if (v.dry_run) "Dry-run (safe)" else "Live", "checkmark.circle", if (v.dry_run) t.success else t.warning, if (v.dry_run) .success else .warning);
}

fn buildStatusCard(c: *ui.Context, t: kit.Tokens, label: []const u8, value: []const u8, icon: []const u8, icon_color: ui.Color, status: kit.Status) void {
    const card = ui.div(c).column().w(200).p(18).gap(10).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    const mark = ui.div(c).w(36).h(36).rounded(10).bg(icon_color.alpha(0.12)).center();
    defer mark.end();
    ui.icon(c, icon, .{ .size = 18, .weight = .medium, .color = icon_color });

    ui.text(c, label, .{ .size = 12.5, .weight = .medium, .color = t.muted, .wrap = true });
    ui.text(c, value, .{ .size = 22, .weight = .semibold, .color = t.foreground, .tabular = true });

    kit.tag(c, if (status == .success) "OK" else "Info", .{ .status = status, .size = .xs, .pill = true });
}

fn buildRecentActivity(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const section = ui.div(c).column().wFull().gap(16).p(24);
    defer section.end();

    {
        const head = ui.div(c).row().wFull().itemsCenter().gap(12);
        defer head.end();
        ui.text(c, "Recent activity", .{ .size = 18, .weight = .semibold, .color = t.foreground });
        ui.spacer(c);
        if (kit.button(c, "View all", .{ .variant = .ghost, .size = .sm }).clicked) {
            v.navigate(view_state.Page.drives);
            c.changed = true;
        }
    }

    // For now, show last scan status or empty state
    const status = v.app_state.status();
    if (std.mem.indexOf(u8, status, "Found") != null) {
        const card = ui.div(c).row().wFull().itemsCenter().gap(14).p(16).rounded(t.radius).bg(t.surface).border(t.border);
        defer card.end();

        ui.icon(c, "checkmark.circle.fill", .{ .size = 20, .color = t.success });
        const text = ui.div(c).column().grow().gap(2);
        defer text.end();
        ui.text(c, "Last scan completed", .{ .size = 14, .weight = .medium, .color = t.foreground });
        ui.text(c, status, .{ .size = 12.5, .color = t.muted });
        ui.text(c, "Just now", .{ .size = 11.5, .color = t.muted, .tabular = true });
    } else {
        kit.empty(c, .{
            .icon = "clock",
            .title = "No recent activity",
            .description = "Scan your drives to see activity here.",
        });
    }
}

const Action = struct {
    icon: []const u8,
    title: []const u8,
    description: []const u8,
    page: view_state.Page,
    needs_disk: bool,
    deep_link: ?[]const u8 = null,
};

fn getTimeOfDay() []const u8 {
    // Simple time-of-day based on a hash for deterministic demo
    const h = 10; // Would use actual time in real impl
    if (h < 12) return "morning";
    if (h < 17) return "afternoon";
    return "evening";
}