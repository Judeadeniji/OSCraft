# OSCraft Brand Identity Brief

## Core Identity
OScraft is a trustworthy, non-technical, calm Linux utility that delivers live disk management and zero-reboot OS switching through kexec. It is designed for average home users who need safe, simple operations without seeing shell commands or raw technical details.

## Visual Direction
Elegant, Apple-like clarity, minimal. The interface should feel intentional, consistent, and premium — like native system software — without being intimidating or overly technical. Follow Apple HIG principles with deference, depth, and system-native feel.

## Key Constraints
- **No shell commands** in UI; plain language only (e.g., "Resize storage" not "btrfs device add")
- **Linux-native only** (Zig + nanoui, no web stack)
- **WCAG AA compliance** for accessibility
- **Reduced motion preference** enabled by default
- **Existing design tokens** from OSCraft's own system (1px borders, 4px spacing grid, control/radius/surface tokens, semantic color usage)

## Brand Values to Express Visually
- Trustworthiness (through clear, predictable interactions)
- Calmness (through minimal design, restrained motion)
- Non-technical approach (hide technical details behind plain language)
- Premium quality (through precise spacing, consistent radii, and subtle shadows only on floating elements)

## Reference Inspiration
- uiarc.dev (intentional design, 1px borders, 4px grid)
- polar.sh (consistent layout, clear hierarchy, intentional composition)

## Design Principles to Enforce
1. **Plain language everywhere** — no technical terms visible to average users
2. **Progressive disclosure** — stepper wizards for mutations (expand, resize, Btrfs, boot cleanup, kexec)
3. **Safety by default** — dry-run mode default, live execution requires explicit confirmation
4. **Intentional design** — every element serves a purpose; follow 4px grid, control/radius/surface tokens
5. **Linux-native only** — no web stack, native Zig + nanoui implementation

This identity kit will be used to create the final brand guidelines PDF, logo files, and token system that formalize OSCraft's visual identity across all platforms and documentation.