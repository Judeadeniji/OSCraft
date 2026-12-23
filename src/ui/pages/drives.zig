//! OSCraft — Drives Page
//! Shows all physical drives with their partition topology and details.
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT

const std = @import("std");
const nanoui = @import("nanoui");
const ui = nanoui.ui;
const kit = nanoui.kit;
const disk = @import("../../storage/disk.zig");
const boot_partition = @import("../boot_partition.zig");
const view_state = @import("../view_state.zig");

const ViewState = view_state.ViewState;

pub fn build(v: *ViewState, c: *ui.Context) void {
    const t = kit.tokens(c);

    buildHeader(v, c, t);

    if (v.app_state.diskCount() == 0) {
        buildEmptyState(v, c, t);
        return;
    }

    // Force select first disk if none
    if (v.app_state.selected_disk < 0) {
        v.app_state.selected_disk = 0;
    }

    buildDiskList(v, c, t);
    if (v.app_state.selectedDisk()) |d| {
        buildDiskDetail(v, c, t, d);
    }
}

fn buildHeader(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const header = ui.div(c).row().wFull().itemsCenter().gap(12).px(24).py(16);
    defer header.end();

    ui.text(c, "Drives", .{ .size = 20, .weight = .semibold, .color = t.foreground });
    ui.text(c, "Physical drives and their partitions", .{ .size = 14, .color = t.muted });
    ui.spacer(c);

    kit.tag(c, c.print("{d} drive(s)", .{v.app_state.diskCount()}), .{ .size = .sm, .pill = true });

    if (kit.button(c, "Refresh disks", .{
        .variant = .secondary,
        .size = .sm,
        .icon = "arrow.clockwise",
        .tooltip = "Re-probe /sys/block for physical drives",
    }).clicked) {
        v.refreshDisks();
        c.changed = true;
    }
}

fn buildEmptyState(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const empty_box = ui.div(c).column().wFull().grow().center().p(32).gap(16).rounded(t.radius).bg(t.surface).border(t.border);
    defer empty_box.end();

    kit.empty(c, .{
        .icon = "internaldrive",
        .title = "No physical drives detected",
        .description = "OSCraft reads live block devices from /sys/block.",
    });

    if (kit.button(c, "Scan again", .{
        .variant = .primary,
        .icon = "arrow.clockwise",
        .disabled = v.confirm_live,
    }).clicked) {
        v.refreshDisks();
        c.changed = true;
    }
}

fn buildDiskList(v: *ViewState, c: *ui.Context, t: kit.Tokens) void {
    const main = ui.div(c).row().wFull().grow().gap(24).p(24);
    defer main.end();

    // Left: disk list
    {
        const col = ui.div(c).column().w(340).gap(16);
        defer col.end();

        ui.text(c, "All drives", .{ .size = 15, .weight = .semibold, .color = t.foreground });

        const list = ui.div(c).column().wFull().grow().gap(12).scrollY().scrollbar(.{ .overlay = t.border });
        defer list.end();

        const selected_index: ?usize = if (v.app_state.selected_disk >= 0 and v.app_state.selected_disk < v.app_state.diskCount())
            @intCast(v.app_state.selected_disk)
        else
            null;

        for (v.app_state.disks_list, 0..) |*d, i| {
            const is_selected = selected_index != null and selected_index.? == i;
            const card = ui.div(c)
                .column()
                .wFull()
                .p(16)
                .gap(10)
                .rounded(t.radius)
                .bg(if (is_selected) t.primary.alpha(if (c.theme.dark) 0.18 else 0.09) else t.surface)
                .border(if (is_selected) t.primary.alpha(0.7) else t.border)
                .control();
            const it = card.interaction();
            if (it.clicked) {
                v.selectDisk(i);
                c.changed = true;
            }
            defer card.end();

            {
                const top = ui.div(c).row().wFull().itemsCenter().gap(10);
                defer top.end();
                ui.icon(c, "internaldrive", .{ .size = 19, .color = if (is_selected) t.primary else t.muted });
                const info = ui.div(c).column().grow().gap(2);
                defer info.end();
                ui.text(c, d.node, .{ .size = 15, .weight = .semibold, .color = t.foreground });
                ui.text(c, d.model, .{ .size = 12, .color = t.muted, .max_lines = 1 });
            }

            {
                const meta = ui.div(c).row().wFull().itemsCenter().gap(8);
                defer meta.end();
                kit.tag(c, @tagName(d.table_type), .{ .size = .xs, .outline = true });
                kit.tag(c, c.print("{d} partitions", .{d.partitions.items.len}), .{ .size = .xs });
                ui.spacer(c);
                ui.text(c, fmtBytes(c, d.size_bytes), .{ .size = 12, .color = t.muted, .tabular = true });
            }
        }
    }

    // Right: selected drive detail
    if (v.app_state.selectedDisk()) |d| {
        buildDiskDetail(v, c, t, d);
    }
}

fn buildDiskDetail(v: *ViewState, c: *ui.Context, t: kit.Tokens, d: *const disk.Disk) void {
    const col = ui.div(c).column().grow().gap(20);
    defer col.end();

    // Summary card
    buildSummary(c, t, d);

    // Status alert
    _ = kit.alert(c, .{
        .status = .info,
        .title = "Probe status",
        .description = v.app_state.status(),
    });

    // Partition topology
    buildTopology(v, c, t, d);
}

fn buildSummary(c: *ui.Context, t: kit.Tokens, d: *const disk.Disk) void {
    const card = ui.div(c).column().wFull().gap(16).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    {
        const top = ui.div(c).row().wFull().itemsCenter().gap(14);
        defer top.end();

        {
            const mark = ui.div(c).w(48).h(48).rounded(13).bg(t.primary.alpha(0.13)).center();
            defer mark.end();
            ui.icon(c, "internaldrive", .{ .size = 24, .weight = .medium, .color = t.primary });
        }

        {
            const info = ui.div(c).column().grow().gap(3);
            defer info.end();
            ui.text(c, d.node, .{ .size = 20, .weight = .semibold, .color = t.foreground });
            ui.text(c, d.model, .{ .size = 13, .color = t.muted, .max_lines = 1 });
        }

        {
            const tags = ui.div(c).row().gap(8).itemsCenter();
            defer tags.end();
            kit.tag(c, @tagName(d.table_type), .{ .status = .info, .size = .sm, .pill = true });
            kit.tag(c, c.print("{d} partitions", .{d.partitions.items.len}), .{ .status = .neutral, .size = .sm, .pill = true });
        }
    }

    // Usage
    var used_bytes: u64 = 0;
    for (d.partitions.items) |p| used_bytes +|= p.size_bytes;
    const used_fraction: f32 = if (d.size_bytes > 0)
        @floatCast(@min(1.0, @as(f64, @floatFromInt(used_bytes)) / @as(f64, @floatFromInt(d.size_bytes))))
    else
        0;

    {
        const usage = ui.div(c).column().wFull().gap(6);
        defer usage.end();
        {
            const row = ui.div(c).row().wFull().itemsCenter();
            defer row.end();
            ui.text(c, "Space allocated to partitions", .{ .size = 13, .weight = .medium, .color = t.muted });
            ui.spacer(c);
            ui.text(c, c.print("{s} of {s} · {d:.0}%", .{ fmtBytes(c, used_bytes), fmtBytes(c, d.size_bytes), used_fraction * 100 }), .{
                .size = 13,
                .color = t.muted,
                .tabular = true,
            });
        }
        kit.progress(c, used_fraction, .{ .status = .info, .height = 8 });
    }
}

fn buildTopology(v: *ViewState, c: *ui.Context, t: kit.Tokens, d: *const disk.Disk) void {
    const card = ui.div(c).column().wFull().gap(14).p(20).rounded(t.radius).bg(t.surface).border(t.border);
    defer card.end();

    {
        const head = ui.div(c).row().wFull().itemsCenter().gap(10);
        defer head.end();
        ui.icon(c, "square.grid.2x2", .{ .size = 18, .color = t.primary });
        ui.text(c, "Partition topology", .{ .size = 17, .weight = .semibold, .color = t.foreground });
        ui.spacer(c);
        kit.tag(c, c.print("{d} found", .{d.partitions.items.len}), .{ .size = .sm, .pill = true });
    }

    if (d.partitions.items.len == 0) {
        kit.empty(c, .{
            .icon = "square.grid.2x2",
            .title = "No partitions found",
            .description = "This drive has no detected partitions in the current scan.",
        });
        return;
    }

    for (d.partitions.items, 0..) |p, i| {
        const selected = if (v.selected_partition) |sel| sel == i else false;
        const boot = boot_partition.isBootPartition(p);

        const row = ui.div(c)
            .row()
            .wFull()
            .itemsCenter()
            .gap(14)
            .p(14)
            .rounded(11)
            .bg(if (selected) t.primary.alpha(0.10) else t.background)
            .border(if (selected) t.primary.alpha(0.65) else t.border)
            .control();
        const it = row.interaction();
        if (it.clicked) {
            v.togglePartition(i);
            c.changed = true;
        }
        defer row.end();

        {
            const badge = ui.div(c).w(36).h(36).rounded(10).bg(if (boot) t.success.alpha(0.14) else t.surface_hover).center();
            defer badge.end();
            ui.icon(c, if (boot) "checkmark.circle.fill" else "internaldrive", .{
                .size = 16,
                .color = if (boot) t.success else t.muted,
            });
        }

        {
            const info = ui.div(c).column().grow().gap(6);
            defer info.end();

            {
                const line = ui.div(c).row().gap(8).itemsCenter();
                defer line.end();
                ui.text(c, p.node, .{ .size = 15, .weight = .semibold, .color = t.foreground });
                if (p.label) |label| {
                    if (!std.mem.eql(u8, label, p.node)) {
                        kit.tag(c, label, .{ .size = .xs });
                    }
                }
                if (boot) kit.tag(c, "BOOT", .{ .status = .success, .size = .xs, .icon = "checkmark.circle.fill" });
            }

            {
                const line = ui.div(c).row().gap(10).itemsCenter();
                defer line.end();
                kit.tag(c, p.fstype orelse "unknown", .{ .size = .xs, .outline = true });
                ui.icon(c, if (p.mountpoint != null) "folder" else "circle.dotted", .{ .size = 13, .color = t.muted });
                ui.text(c, p.mountpoint orelse "Not mounted", .{ .size = 12.5, .color = t.muted });
            }
        }

        {
            const right = ui.div(c).column().gap(4).itemsEnd();
            defer right.end();
            ui.text(c, fmtBytes(c, p.size_bytes), .{ .size = 14, .weight = .medium, .color = t.foreground, .tabular = true });
            ui.text(c, c.print("Partition {d}", .{p.part_num}), .{ .size = 11.5, .color = t.muted });
        }
    }

    if (v.selected_partition) |selected| {
        if (selected < d.partitions.items.len) buildPartitionInspector(c, t, d.partitions.items[selected]);
    }
}

fn buildPartitionInspector(c: *ui.Context, t: kit.Tokens, p: disk.Partition) void {
    const boot = boot_partition.isBootPartition(p);
    const box = ui.div(c).column().wFull().gap(12).p(18).rounded(13).bg(t.background).border(t.primary.alpha(0.35));
    defer box.end();

    {
        const head = ui.div(c).row().wFull().itemsCenter().gap(10);
        defer head.end();
        ui.icon(c, "info.circle", .{ .size = 16, .color = t.primary });
        ui.text(c, "Selected partition", .{ .size = 15, .weight = .semibold, .color = t.foreground });
        ui.spacer(c);
        kit.tag(c, if (boot) "Boot partition" else "Data partition", .{
            .status = if (boot) .success else .neutral,
            .size = .xs,
            .pill = true,
        });
    }

    {
        const row = ui.div(c).row().wFull().gap(20).itemsStart();
        defer row.end();
        inspectorField(c, t, "Device", p.node, true);
        inspectorField(c, t, "Filesystem", p.fstype orelse "unknown", false);
        inspectorField(c, t, "Mount point", p.mountpoint orelse "—", true);
    }

    {
        const row = ui.div(c).row().wFull().gap(20).itemsStart();
        defer row.end();
        inspectorField(c, t, "Label", p.label orelse "—", false);
        inspectorField(c, t, "Start sector", c.print("{d}", .{p.start_sector}), true);
        inspectorField(c, t, "Size", fmtBytes(c, p.size_bytes), true);
    }
}

fn inspectorField(c: *ui.Context, t: kit.Tokens, label: []const u8, value: []const u8, mono: bool) void {
    const col = ui.div(c).column().grow().gap(2);
    defer col.end();
    ui.text(c, label, .{ .size = 11.5, .weight = .medium, .color = t.muted });
    ui.text(c, value, .{
        .size = 14,
        .color = t.foreground,
        .mono = mono,
        .wrap = true,
        .max_lines = 1,
        .truncate = .ellipsis,
    });
}

/// Formats a byte count into a compact, human-readable string. The returned
/// slice is owned by the current frame (`c.print`).
fn fmtBytes(c: *ui.Context, bytes: u64) []const u8 {
    const gib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0 * 1024.0);
    if (gib >= 1.0) return c.print("{d:.2} GiB", .{gib});
    const mib = @as(f64, @floatFromInt(bytes)) / (1024.0 * 1024.0);
    if (mib >= 1.0) return c.print("{d:.1} MiB", .{mib});
    const kib = @as(f64, @floatFromInt(bytes)) / 1024.0;
    if (kib >= 1.0) return c.print("{d:.0} KiB", .{kib});
    return c.print("{d} B", .{bytes});
}