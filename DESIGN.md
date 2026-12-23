---
name: OSCraft
description: Native Linux live disk manager with zero-reboot kexec, USB-less ISO booting, and Btrfs pooling, built with Zig 0.17 and nanoui.
colors:
  background: "#fcfcfc"
  surface: "#ffffff"
  surface-raised: "#f6f6f6"
  surface-muted: "#f6f6f6"
  foreground: "#171717"
  text-secondary: "#525252"
  text-muted: "#696969"
  border: "#ececec"
  border-subtle: "#f4f4f4"
  border-strong: "#d9d9d9"
  accent: "#0f67e0"
  accent-strong: "#0f67e0"
  accent-subtle: "#eef4fe"
  accent-foreground: "#ffffff"
  success: "#00812e"
  warning: "#af6200"
  danger: "#cd1526"
  shadow: "rgba(0,0,0,0.08)"
dark_colors:
  background: "#0e0e0f"
  surface: "#151516"
  surface-raised: "#19191a"
  surface-muted: "#1e1e1f"
  foreground: "#ebebeb"
  text-secondary: "#b4b4b4"
  text-muted: "#959595"
  border: "#252526"
  border-subtle: "#1d1d1e"
  border-strong: "#353536"
  accent: "#297cef"
  accent-strong: "#297cef"
  accent-subtle: "#1d3d72"
  accent-foreground: "#ffffff"
  success: "#52d678"
  warning: "#ffbc36"
  danger: "#ff6e6e"
typography:
  face: "Inter/Geist-like system sans"
  weights: [400, 500]
  scale:
    xs: 12
    sm: 13
    base: 15
    lg: 17
    xl: 20
    2xl: 22
    3xl: 28
surfaces:
  border: 1
  radius-control: 14
  radius-panel: 20
  radius-surface: 24
  radius-pill: 9999
spacing:
  scale: [4, 8, 12, 16, 24, 32, 48, 64]
  control-height-sm: 32
  control-height-md: 38
  control-height-lg: 42
  page-padding: 24-32
motion:
  spring-smooth: 0.24s
  spring-snappy: 0.16s
  spring-morph: 0.24s
  press-scale: 0.97
accessibility:
  keyboard-only: focus ring
  pointer-only: no focus ring
  escape-closes-overlays: true
  announce-on-action: true
---

# OSCraft Design System

## Direction contract

### THESIS
OSCraft is a task-focused operating surface for live disk management and instant OS switching. It refuses the category default of toolbars-with-modals and dashboard cards; instead it runs as one page container, sidebar devices left, summary/topology/kexec right, with no nested rounded cards and no decorative icons inside tiles.

### OWN-WORLD
Familiar native (uiarc.dev ported into native nanoui): neutral backgrounds (`#fcfcfc` light / `#0e0e0f` dark), white surfaces, 1px borders (`#ececec` light / `#252526` dark), one blue accent (`#0f67e0` light / `#297cef` dark), Inter/Geist-like system sans at 12–28pt, 4px spacing grid, control radius 14 / panel 20 / surface 24 / pill 9999, concentric nested corners (inner = outer − padding), shadows only on floating layers, sentence-case copy, verb+object buttons, spring.smooth 0.24s press scale ~0.97, subtle keyboard focus ring (never pointer-only).

### STORY
The visitor sees their drives listed by name in the sidebar, picks one, and immediately sees the partition topology below — EFI System at `/boot/efi`, BOOT labels, sizes in GiB/MiB/KiB — plus a kexec panel where dry-run is the safe default and live execution is a named confirmation: “Execute kexec -e”. Empty states explain why and offer one next step (“Scan again”). Errors stay inline; success is confirmed in place; state is never color-only.

### FIRST VIEWPORT
Window opens at 1120×760. Left pane (312pt): “STORAGE DEVICES” heading, device list, safety guardrails note. Right pane: “OSCraft” header with live/dry-run tag and Refresh disks, then Summary card (device node + model + usage progress), “Partition topology” card with partition rows and a Selected partition inspector, then “Zero-reboot kernel jump” card with mode radio group (Dry run / Live kexec), Run dry-run / Execute live kexec buttons, outcome alert, and optional live-jump confirmation dialog. Primary action sits top-right of the header (Refresh disks) and bottom-left of the kexec card (Run dry-run).

### FORM
Operate mode (task-focused app UI), single-page layout, sidebar + main content. Direction is user-pinned “Familiar native” standing exit; no concept tournament. Surface brief for `src/ui/view.zig` is the layout contract above.

## Arc rules applied to native nanoui

- **Semantic roles only:** background, surface, surface-raised, surface-muted, foreground, text-secondary, text-muted, border, border-subtle, border-strong, accent, accent-strong, accent-subtle, accent-foreground, statuses, selection `control-*`.
- **Accent only:** active/selected/progress/one data series/links. Status only for real status, always labeled. Shadows only on floating layers; cards rest on a 1px border.
- **Radii:** control 14pt, panel 20pt, surface 24pt, pill 9999pt; nested corners concentric (inner = outer − padding).
- **Spacing:** 4px grid: 4, 8, 12, 16, 24, 32, 48, 64; control heights sm 32 / md 38 / lg 42pt; page padding 24–32pt.
- **Type:** weights 400/500 only; system sans; scale xs 12 / sm 13 / base 15 / lg 17 / xl 20 / 2xl 22 / 3xl 28pt; tabular numbers; sentence case; no uppercase transforms, no eyebrows, no em dashes; verb+object buttons.
- **Motion:** spring.smooth 0.24s bounce 0; spring.snappy 0.16s bounce 0; spring.morph 0.24s; press scale ~0.97; reduced-motion branch settles immediately.
- **Accessibility:** no pointer focus ring, subtle keyboard focus only; every clickable focusable + Enter/Space; overlays trap/return focus, Escape closes; state never color-only; announce on action.

## Notes for maintainers
All token values above are durable system rules. Exact implementation tokens in `src/ui/design/tokens/` mirror this file. When the build settles a new token, update this file. New regions should not add colors outside the semantic table.