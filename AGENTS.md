# AGENTS.md — Agent Guidelines & Repository Directives

Welcome to **OSCraft**. This document contains mandatory rules, architectural guidelines, and workflow conventions for AI coding agents and autonomous contributors working in this repository.

<!-- intent-skills:start -->
## Skill Loading

Use the repository’s installed Intent. If it is unavailable, report the missing dependency instead of downloading a replacement.
Before editing files for a substantial task:
- Run `bunx --no-install --package @tanstack/intent intent list` from the workspace root to see available local skills.
- If a listed skill matches the task, run `bunx --no-install --package @tanstack/intent intent load <package>#<skill>` before changing files.
- Use the loaded `SKILL.md` guidance while making the change.
- Monorepos: when working across packages, run the skill check from the workspace root and prefer the local skill for the package being changed.
- Multiple matches: prefer the most specific local skill for the package or concern you are changing; load additional skills only when the task spans multiple packages or concerns.
<!-- intent-skills:end -->

---

## 1. Toolchain & Environment

- **Zig Version**: This project strictly targets **Zig 0.17.0+**.
- **Executable Path**: The Zig 0.17 binary on this environment is located at `~/.zvm/bin/zig` (or invoked as `zig`). Do not use system `zig` if it points to an older version (e.g. Zig 0.15).
- **Test Command**:
  ```bash
  zig build test
  ```
- **Build / Run Command**:
  ```bash
  zig build run
  ```

---

## 2. Strict Coding Directives

### 🚫 ABSOLUTE BAN ON INLINE IMPORTS
- **Inline `@import(...)` is strictly banned across this repository.**
- Never use `@import(...)` inside function bodies, method signatures, `test` blocks, or local expressions.
- **Rule**: Every single `@import` statement MUST be declared as a `const` at the top level of the file before any logic or functions.

```zig
// ❌ WRONG (BANNED):
test "example" {
    const helper = @import("helper.zig");
    _ = helper;
}

// ✅ CORRECT:
const std = @import("std");
const helper = @import("helper.zig");

test "example" {
    _ = helper;
}
```

### Module Header Standards
Every new or modified Zig source file in `src/` must retain or include the canonical module header:

```zig
//! OSCraft — <Module Title>
//!
//! Author:  Oluwaferanmi Adeniji <https://github.com/Judeadeniji>
//! Date:    November 2026
//! License: MIT
```

### Data Safety & Kernel Guardrails
- OSCraft operates on live disks, partition tables (GPT/MBR), Btrfs volumes, and Linux kernel interfaces (`kexec_file_load`, UEFI NVRAM).
- Never write destructive commands without verification, alignment validation, and safety assertions.
- Separate command generation/topology calculation from actual OS execution so dry-run simulations can be thoroughly tested.

### Memory & Idioms
- Always pass `std.mem.Allocator` explicitly when an operation allocates.
- Use explicit error unions (`error{...}!T`) over panics.
- Clean up resources with `defer` or `errdefer`.

---

## 3. Testing & Verification

- Every domain module (e.g., `src/storage/disk.zig`) must have companion tests (e.g., `src/storage/disk_test.zig`).
- Register all tests in `src/root.zig` via top-level imports referenced in the `test` block.
- Always run `zig17 build test` to verify your changes compile and pass cleanly before committing.
- Run `zig17 fmt` to maintain consistent formatting.

---

## 4. Git & Commit Guidelines

- Follow Conventional Commits:
  - `feat(<subsystem>): ...`
  - `fix(<subsystem>): ...`
  - `refactor(<subsystem>): ...`
  - `test(<subsystem>): ...`
  - `docs: ...`
  - `chore: ...`
- Do not introduce unrelated file changes.
- Do not add `Co-authored-by` trailers. The `.githooks/commit-msg` hook strips them. To enable hooks after clone: `git config core.hooksPath .githooks`

---

## Product blueprint

Read [`docs/BLUEPRINT.md`](docs/BLUEPRINT.md) for product scope, architecture, safety model, and roadmap.

---

## Git commits

Do not add `Co-authored-by` trailers. The `.githooks/commit-msg` hook strips them. To enable hooks after clone: `git config core.hooksPath .githooks`
