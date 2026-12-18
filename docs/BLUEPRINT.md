# OSCraft — Architecture & Engineering Blueprint

> **A high-performance, native Linux system utility for live partition management, zero-reboot OS switching via `kexec`, and USB-less live booting.**

* **Author:** [Oluwaferanmi Adeniji](https://github.com/Judeadeniji)
* **Date:** November 2026 (refreshed December 2026)
* **License:** MIT

---

## 1. Executive Summary & Vision

Traditional Linux disk and OS management utilities (GParted, fdisk, Ventoy) often require full system reboots, external USB installation media, or complex command-line sequences when dealing with multi-boot environments, leftover OS partitions, corrupted bootloader entries, or orphaned EFI binaries.

**OSCraft** unifies three low-level Linux kernel capabilities into a native application built with **Zig 0.17**, **zli** (CLI), and **nanoui** (embedded webview GUI):

1. **Live Dynamic Storage Engine:** Partition topology and unallocated-gap discovery, 1 MiB-aligned allocation planning, and live filesystem expansion (e.g. Btrfs pooling via `btrfs device add`) without rebooting.
2. **UEFI & Bootloader Sanitizer:** Parsing NVRAM boot entries (`efibootmgr`), scanning ESP directories (`/boot/efi/EFI/`), detecting orphaned boot directories, and safety-checked cleanup.
3. **Zero-Reboot OS Switching (`kexec`) & USB-less ISO Booter:** Staging a kernel/initrd and jumping directly into it with `kexec`, inspecting ISO9660 headers to resolve distro-specific kernel/initrd paths, and generating GRUB loopback entries for persistent disk-based ISO booting.

---

## 2. High-Level Architecture

OSCraft ships as two native binaries backed by a shared Zig module (`OSCraft`, rooted at `src/root.zig`):

* **`OSCraft` (CLI):** `zli`-based command tree with dry-run-by-default operations.
* **`oscraft-gui` (GUI):** `nanoui` desktop host that embeds the Vite-built frontend bundle and exposes typed IPC services.

```mermaid
flowchart TD
    subgraph Frontends ["Frontends"]
        CLI["oscraft CLI (Zig + zli)\nsrc/main.zig"]
        GUI["oscraft-gui (Zig + nanoui)\nsrc/gui_main.zig"]
        WEB["Embedded React UI\nTanStack Router + Tailwind v4 + shadcn/ui"]
    end

    subgraph Core ["Core Module (src/root.zig)"]
        STORAGE["storage/*\nTopology, probe, sfdisk, btrfs, expand"]
        BOOT["boot/*\nefi, probe, kexec, iso, loopback"]
        SYSTEM["system/*\nSystemExecutor (dry-run/live)\nSafety guardrails"]
        UIMOD["ui/*\nApp orchestrator, assets, DTOs, IPC services"]
    end

    subgraph Host ["Linux Host Interfaces"]
        SYSFS["/sys/block & /sys/firmware/efi"]
        DISKTOOLS["sfdisk / sgdisk / partprobe / btrfs"]
        BOOTTOOLS["efibootmgr / kexec"]
        KERNEL["Kernel partition table, filesystems, kexec_file_load"]
    end

    CLI --> STORAGE
    CLI --> BOOT
    CLI --> SYSTEM
    GUI --> UIMOD
    UIMOD --> STORAGE
    UIMOD --> SYSTEM
    WEB <-->|"nanoui IPC\nstorage / kernel namespaces"| UIMOD
    STORAGE --> SYSFS
    STORAGE --> DISKTOOLS
    BOOT --> BOOTTOOLS
    SYSTEM --> DISKTOOLS
    SYSTEM --> KERNEL
```

> **Current privilege model:** The CLI and GUI run with the privileges of the invoking process; destructive operations are gated by default `--dry-run` flags and `SystemExecutor` separation. A privileged daemon (`oscraftd`), Unix-domain socket IPC, and Polkit elevation are **planned** (see §6) and are not yet implemented.

---

## 3. Core Engine Specifications

### 3.1. Pillar I: Live Storage & Partition Engine

* **Goal:** Modify, remove, and expand partitions on a live system with **zero downtime and no reboots**.
* **Capabilities:**
  * **Topological Disk Analysis (`src/storage/disk.zig`):** Sorts partitions by physical start sector and calculates unallocated gaps down to the byte, respecting the first usable LBA and backup GPT header.
  * **1 MiB Sector Alignment:** Enforces multiples of 2048 sectors (for 512-byte logical sectors) when planning partitions.
  * **Disk Probing (`src/storage/probe.zig`):** Reads `/sys/block` directly (no root required) via `probeFromSysfs` / `probeAllDisks`, filtering out loopback, ram, zram, device-mapper, and optical devices.
  * **sfdisk Dump Parsing (`src/storage/sfdisk.zig`):** Parses `sfdisk -d` output as a fallback when sysfs probing is unavailable.
  * **Btrfs Live Expansion (`src/storage/expand.zig`, `src/storage/btrfs.zig`):** Plans allocation in the largest unallocated gap (minimum 1 GiB), formats `sgdisk` create arguments and `btrfs device add -f` arguments, and supports human-readable size parsing. The `expand` command orchestrates `sgdisk` → `partprobe` → `btrfs device add` through `SystemExecutor` in live mode, and prints the command sequence in dry-run mode (default).
  * **Safety & Backup Planning (`src/system/safety.zig`):** Parses `/proc/mounts` and guards protected mountpoints (`/`, `/boot`, `/boot/efi`, `/efi`, swap). Includes a deterministic GPT backup filename and `dd` backup argument builder (`if=<disk> of=<backup> bs=512 count=34`).
  * **Current scope note:** `safety.assertNotProtected` and the GPT backup plan are available library components but are not yet wired into every mutation path; traditional ext4/XFS online resize helpers are not yet implemented.

### 3.2. Pillar II: UEFI & Bootloader Sanitizer

* **Goal:** Eradicate ghost boot options and sync bootloader menus.
* **Capabilities:**
  * **NVRAM Entry Management (`src/boot/efi.zig`):** Parses `efibootmgr` output into `BootManager` entries, boot order, timeout, and current boot entry. Builds safe `efibootmgr -b <XXXX> -B` delete arguments and refuses to delete the current boot entry unless explicitly forced; builds `efibootmgr -o ...` reorder arguments.
  * **ESP Orphan Scanner (`src/boot/probe.zig`):** Scans `/boot/efi/EFI/` subdirectories and filters hidden/non-directory entries. `detectOrphanEfiDirectories` cross-references directories against NVRAM titles and device paths while whitelisting `BOOT`, `Microsoft`, `systemd`, and `System Volume Information`.
  * **Cleanup Execution (`src/cli/boot_clean.zig`):** `oscraft boot-clean` inspects NVRAM + ESP, reports orphans, and in live mode (`--dry-run=false`) dispatches `rm -rf` via `SystemExecutor`; the path builder rejects traversal and sensitive names. Dry-run mode (default) prints and records the removal commands without executing them.
  * **Current scope note:** Automated bootloader detection/regeneration (GRUB, systemd-boot, Limine, rEFInd) is planned, not yet implemented.

### 3.3. Pillar III: USB-Less ISO Booter & `kexec` Engine

* **Goal:** Boot an operating system or ISO directly from the internal drive without burning a physical USB thumb drive, and without hardware reboot delays.
* **Two Operating Modes:**
  1. **Mode A — Instant `kexec` Live Boot (Zero Hardware Reboot):**
     * `src/boot/kexec.zig` defines `KexecStagePlan`, validates kernel/initrd/cmdline and requires a live/RAM boot indicator (`toram`, `copytoram`, `rd.live.ram`, or `root=`), and builds `kexec -l`, `kexec -e`, and `kexec -u` arguments.
     * `oscraft kexec-stage <kernel> <initrd>` stages the kernel with `--dry-run` defaulting to true. In live mode (`--dry-run=false`) it dispatches `kexec -l`; passing `--execute` additionally dispatches `kexec -e`.
     * `src/boot/iso.zig` inspects ISO9660 Primary Volume Descriptor headers (offset 32768) and auto-detects distro flavors (Ubuntu/Casper, Arch, Fedora/Dracut, generic) with their kernel/initrd paths and default command lines.
     * `src/ui/services.zig` exposes the same jump through the `kernel` IPC namespace (`executeKexec`, dry-run option).
  2. **Mode B — Persistent GRUB Loopback Entry:**
     * `src/boot/loopback.zig` and `oscraft loopback-gen <iso>` generate a GRUB 2 `menuentry` using `search`, `loopback loop`, `linux (loop)/...`, and `initrd (loop)/...`, with flavor auto-detection or explicit override.

---

## 4. UI/UX Design (Powered by `nanoui`)

Using **`nanoui`** in Zig with an embedded web frontend ensures:

* A small native binary that can run in lightweight rescue environments.
* Hardware-accelerated webview rendering over static embedded assets.

**Current implementation (`src/ui/`):**

* `app.zig` — entry orchestrator; creates `nanoui.App`, binds services, and opens the main window.
* `assets.zig` — embeds built frontend files (`index.html`, `assets/index.css`, `assets/index.js`, `assets/routes.js`) from `src/ui/dist/` (gitignored; built by `zig17 build ui` / `zig17 build gui`).
* `dto.zig` — JSON-serializable `DiskDto` / `PartitionDto`, `isBootPartition` detection, and arena-backed disk serialization.
* `services.zig` — shared `AppState` and two IPC services:
  * `StorageService` (namespace `storage`, method `probeDisks`): refreshes sysfs probing and returns disk DTOs.
  * `KernelService` (namespace `kernel`, method `executeKexec`): validates/dispatches `kexec -e` in dry-run or live mode.

**Frontend stack (`frontend/`):**

* React 19, TanStack Router (hash history for desktop embedding), Tailwind CSS v4 (CSS-first tokens in `src/index.css`), Vite 8, TypeScript.
* shadcn/ui `new-york` primitives (Radix/base-ui based) under `frontend/src/components/ui/`, configured via `components.json`, `src/lib/utils.ts`, and `src/hooks/use-mobile.ts`.
* The old dashboard widgets, sidebar/header shell, kexec/settings routes, and storage loader/types were removed during the reset to a starter shell; `src/routes/index.tsx` currently renders a minimal placeholder while the real disk-management UI is rebuilt.

**Build steps (`build.zig`):**

* `zig17 build ui` — runs `bun run build` in `frontend/` and emits assets into `src/ui/dist/`.
* `zig17 build` / `zig17 build run` — CLI binary.
* `zig17 build gui` — builds frontend assets and runs the native GUI binary.
* `zig17 build test` — runs the shared module and executable test suites.

---

## 5. Security & Safety Model

1. **Transaction Dry-Run Mode:**
   * Destructive CLI commands (`expand`, `boot-clean`, `kexec-stage`) default to dry-run. `SystemExecutor` records every command invocation in `history` and only executes via `std.process.run` in `.live` mode, failing on non-zero exit codes.
2. **GPT Header Backup:**
   * `safety.GptBackupPlan` defines the `/var/lib/oscraft/backups/gpt_backup_<disk>_<timestamp>.bin` convention and `dd bs=512 count=34` backup arguments for primary/backup GPT headers. Wiring this into mutation flows is planned.
3. **Protected Partition Guardrails:**
   * `safety.assertNotProtected` blocks targeting root, `/boot`, ESP, or swap devices based on `/proc/mounts`. Orphan cleanup rejects path traversal and protected EFI directories (`BOOT`, `Microsoft`), and NVRAM deletion refuses the current boot entry by default.
4. **Privilege Boundary (Planned):**
   * Long-term design keeps the UI unprivileged and delegates mutations to a privileged `oscraftd` over a Unix socket or via Polkit (`pkexec`). Today both binaries operate in-process with ambient privileges, so live operations must be invoked explicitly by an authorized user.

---

## 6. Implementation Roadmap

### Phase 1: Storage Scanner & Live Partition Engine — Core Complete

- [x] Disk topology and unallocated gap detector (`src/storage/disk.zig`).
- [x] 1 MiB sector alignment and partition allocation planning.
- [x] Behavioral and topological test suite (`src/storage/disk_test.zig`, `expand_test.zig`, `probe_test.zig`).
- [x] Sysfs disk prober and `sfdisk -d` parser (`src/storage/probe.zig`, `src/storage/sfdisk.zig`).
- [x] Live Btrfs pooling command generation and `expand` command execution path.
- [x] Automated `partprobe` kernel table reload.
- [ ] Online ext4/XFS resize support and process/handle blocker detection.
- [ ] Wire GPT backup and protected-partition checks into all mutation commands.

### Phase 2: UEFI & Bootloader Sanitation — Core Complete

- [x] `efibootmgr` output parser and NVRAM boot manager model (`src/boot/efi.zig`).
- [x] Orphan EFI directory scanner (`src/boot/probe.zig`, `/boot/efi/EFI/*`).
- [x] Safe entry deletion/reorder argument builders and orphan cleanup with dry-run/live dispatch.
- [ ] Automated bootloader detection and regeneration (`update-grub`, systemd-boot, Limine, rEFInd).

### Phase 3: USB-Less ISO & `kexec` Engine — Core Complete

- [x] ISO9660 header inspection and distro flavor detection (`src/boot/iso.zig`).
- [x] GRUB loopback stanza generator and `loopback-gen` command (`src/boot/loopback.zig`).
- [x] `kexec` staging/validation and dry-run/live execution (`src/boot/kexec.zig`, `src/cli/kexec_stage.zig`).
- [ ] ISO extraction of kernel/initrd into memory and integrated one-command ISO → kexec flow.

### Phase 4: `nanoui` Native Frontend — Shell & Primitives In Place

- [x] Split webview host into orchestrator, embedded assets, DTO mapping, and IPC services (`src/ui/`).
- [x] `storage.probeDisks` and `kernel.executeKexec` IPC namespaces with unit tests.
- [x] Modern frontend toolchain (React 19, TanStack Router, Tailwind CSS v4, Vite) and shadcn/ui primitive library.
- [x] Native GUI binary (`oscraft-gui`) embedding built assets via `nanoui`.
- [ ] Rebuild disk management views (partition topology bar, action panel, confirmation modal with dry-run diff, kexec/ISO workflows) on top of the starter shell.

### Phase 5: Privilege Separation & Packaging — Planned

- [ ] `oscraftd` privileged daemon with Unix-domain socket IPC and Polkit authorization.
- [ ] Installer/packaging, man pages, and end-to-end hardware integration tests.
