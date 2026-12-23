# OSCraft

Agent guidelines for working in this repository. Also see [AGENTS.md](AGENTS.md) for mandatory coding rules (Zig 0.17, inline-import ban, module headers, test registration).

## Design Context

### Users
Average home users who need safe, simple live disk management without technical overhead. They want to get things done — resize partitions, expand storage, switch operating systems — without seeing shell commands, raw sector math, or filesystem internals.

### Brand Personality
Trustworthy, non-technical, calm, Apple mindset. The interface should feel intentional, consistent, and premium — like native system software — without being intimidating or overly technical.

### Aesthetic Direction
Elegant, Apple‑like clarity, minimal. Inspired by uiarc.dev and polar.sh for intentional design consistency. No AI slop; every pixel should feel deliberate. Light and dark modes; semantic colors used meaningfully only for status and selection; 1px borders; cards rest on borders rather than shadows; floating layers (dialogs, sheets, popovers) carry shadows only. Design‑taste craft rules applied: no gradients, no glows on things at rest, no decorative shapes, no icon‑topped feature card rows, no stock dashboard grids; one dominant element per screen; two or three type sizes do the visible work; full content beats thin sections.

### Design Principles
1. **Plain language everywhere** — no shell commands, no technical paths, no raw sector counts unless optionally disclosed behind a disclosure control.
2. **Progressive disclosure** — stepper wizards for mutations (expand, resize, Btrfs, boot cleanup, kexec); browsing pages for inspection; only one primary action at a time.
3. **Safety by default** — dry-run is the safe default; live execution requires an explicit confirmation gate; destructive actions are never communicated by color alone.
4. **Intentional design** — every element serves a purpose; follow the 4px spacing grid, control/radius/surface tokens, WCAG AA contrast, and reduced‑motion support.
5. **Linux‑native only** — native Zig + nanoui, single codebase, no web stack, Linux platform only.

### UI/UX plan decisions
- All 9 CLI capabilities get GUI coverage (scan, expand, resize, btrfs, boot-clean, boot-regen, kexec-stage, iso-kexec, loopback-gen).
- Multipage, Apple-like experience; left sidebar navigation; stepper wizards (Plan → Review → Confirm → Execute) for every mutation.
- No shell commands anywhere in the UI; plain-language outcomes only.
- WCAG AA, reduced-motion preference, color-blind-safe status communication (state never color-only).
- Linux only. Native nanoui widgets; no web stack.
