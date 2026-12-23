# OSCraft — Architecture & Engineering Blueprint

> **A high-performance, native Linux system utility for live partition management, zero-reboot OS switching via `kexec`, and USB-less live booting.**

* **Author:** [Oluwaferanmi Adeniji](https://github.com/Judeadeniji)
* **Date:** November 2026 (refreshed December 2026)
* **License:** MIT

---

## 1. Executive Summary & Vision

Traditional Linux disk and OS management utilities (GParted, fdisk, Ventoy) often require full system reboots, external USB installation media, or complex command-line sequences when dealing with multi-boot environments, leftover OS partitions, corrupted bootloader entries, or orphaned EFI binaries.

**OSCraft** unifies three low-level Linux kernel capabilities into a native application built with **Zig 0.17**, **zli** (CLI), and **nanoui** (native-widget GUI):

1. **Live Dynamic Storage Engine:** Partition topology and unallocated-gap discovery, 1 MiB-aligned allocation planning, and live filesystem expansion (e.g. Btrfs pooling via `btrfs device add`) without rebooting.
2. **UEFI & Bootloader Sanitizer:** Parsing NVRAM boot entries (`efibootmgr`), scanning ESP directories (`/boot/efi/EFI/`), detecting orphaned boot directories, and safety-checked cleanup.
3. **Zero-Reboot OS Switching (`kexec`) & USB-less ISO Booter:** Staging a kernel/initrd and jumping directly into it with `kexec`, inspecting ISO9660 headers to resolve distro-specific kernel/initrd paths, and generating GRUB loopback entries for persistent disk-based ISO booting.

---

## 2. High-Level Architecture

OSCraft ships as three native binaries backed by a shared Zig module (`OSCraft`, rooted at `src/root.zig`):

* **`OSCraft` (CLI, installed as `oscraft`):** `zli`-based command tree with dry-run-by-default operations.
* **`oscraft-gui` (GUI):** `nanoui` desktop host that renders a native-widget view over `AppState` and `ViewState`.
* **`oscraftd` (privileged daemon):** root-run Unix-domain socket IPC service with strict action/flag allowlisting and Polkit authorization for live mutations.

```mermaid
flowchart TD
    subgraph EntryPoints ["Entry points"]
        CLI["oscraft CLI (Zig + zli)\nsrc/main.zig"]
        GUI["oscraft-gui (Zig + nanoui)\nsrc/gui_main.zig"]
        DAEMON["oscraftd daemon\nUnix socket + Polkit\nsrc/oscraftd_main.zig"]
    end

    subgraph Core ["Core Module (src/root.zig)"]
        STORAGE["storage/*\nTopology, probe, sfdisk, btrfs, expand, resize"]
        BOOT["boot/*\nefi, probe, kexec, iso, iso_extract, loopback, bootloader"]
        SYSTEM["system/*\nSystemExecutor (dry-run/live)\nSafety guardrails"]
        UIMOD["ui/*\nApp orchestrator, state, native view, design kit"]
    end

    subgraph Host ["Linux Host Interfaces"]
        SYSFS["/sys/block & /sys/firmware/efi"]
        DISKTOOLS["sfdisk / sgdisk / partprobe / btrfs / resize2fs / xfs_growfs"]
        BOOTTOOLS["efibootmgr / kexec / bootloader tools"]
        KERNEL["Kernel partition table, filesystems, kexec_file_load"]
    end

    CLI --> STORAGE
    CLI --> BOOT
    CLI --> SYSTEM
    DAEMON --> CLI
    GUI --> UIMOD
    UIMOD --> STORAGE
    UIMOD --> SYSTEM
    STORAGE --> SYSFS
    STORAGE --> DISKTOOLS
    BOOT --> BOOTTOOLS
    SYSTEM --> DISKTOOLS
    SYSTEM --> KERNEL
```

> **Current privilege model:** The CLI and GUI run with the privileges of the invoking process; destructive operations are gated by default `--dry-run` flags, protected-target checks, GPT backups, and `SystemExecutor` separation. A privileged daemon (`oscraftd`, `src/daemon/`) listens on a Unix-domain socket (`/run/oscraftd.sock` by default), authenticates peers via `SO_PEERCRED`, and requires Polkit authorization (`org.oscraft.mutate` via `pkcheck`) for live mutations.

---

## 3. Core Engine Specifications

### 3.1. Pillar I: Live Storage & Partition Engine

* **Goal:** Modify, remove, and expand partitions on a live system with **zero downtime and no reboots**.
* **Capabilities:**
  * **Topological Disk Analysis (`src/storage/disk.zig`):** Sorts partitions by physical start sector and calculates unallocated gaps down to the byte, respecting the first usable LBA and backup GPT header.
  * **1 MiB Sector Alignment:** Enforces multiples of 2048 sectors (for 512-byte logical sectors) when planning partitions.
  * **Disk Probing (`src/storage/probe.zig`):** Reads `/sys/block` directly (no root required) via `probeFromSysfs` / `probeAllDisks`, filtering out loopback, ram, zram, device-mapper, and optical devices. `probeWithMetadata` / `probeAllDisksWithMetadata` enrich the topology from `lsblk -P` with partition-table type, filesystem, label, and mountpoint (falling back to sysfs-only data when `lsblk` is missing).
  * **Btrfs Inspection & Management (`src/storage/btrfs.zig`, `src/cli/btrfs.zig`):** Parses `btrfs filesystem show` and `btrfs filesystem usage -b` into device/profile models, and exposes `oscraft btrfs --action=show|usage|add|remove|balance` with dry-run defaults for mutating actions and mount safety checks in live mode.
  * **sfdisk Dump Parsing (`src/storage/sfdisk.zig`):** Parses `sfdisk -d` output as a fallback when sysfs probing is unavailable.
  * **Btrfs Live Expansion (`src/storage/expand.zig`, `src/storage/btrfs.zig`):** Plans allocation in the largest unallocated gap (minimum 1 GiB), formats `sgdisk` create arguments and `btrfs device add -f` arguments, and supports human-readable size parsing. The `expand` command orchestrates `sgdisk` → `partprobe` → `btrfs device add` through `SystemExecutor` in live mode, and prints the command sequence in dry-run mode (default).
  * **Online Filesystem Resize (`src/storage/resize.zig`, `src/cli/resize.zig`):** Plans `resize2fs <device>` (ext4) and `xfs_growfs <mountpoint>` (XFS) growth, validates the mount table and protected targets, and scans `/proc/<pid>/fd` for processes holding open files under the target mountpoint. `oscraft resize` refuses to run with active blockers unless `--force` is supplied and requires `--allow-root` for `/`.
  * **Safety & Backup Wiring (`src/system/safety.zig`):** Parses `/proc/mounts`, resolves partition devices, and guards protected mountpoints (`/`, `/boot`, `/boot/efi`, `/efi`, swap) through `assertNotProtectedAllowRoot`. `expand`, `resize`, `btrfs add/remove/balance`, `boot-clean`, `boot-regen`, `kexec-stage`, and `iso-kexec` use these guards where applicable. GPT header/entry backups (`dd` of the first 34 sectors) are recorded in dry runs and dispatched to `/var/lib/oscraft/backups/` before live mutations.

### 3.2. Pillar II: UEFI & Bootloader Sanitizer

* **Goal:** Eradicate ghost boot options and sync bootloader menus.
* **Capabilities:**
  * **NVRAM Entry Management (`src/boot/efi.zig`):** Parses `efibootmgr` output into `BootManager` entries, boot order, timeout, and current boot entry. Builds safe `efibootmgr -b <XXXX> -B` delete arguments and refuses to delete the current boot entry unless explicitly forced; builds `efibootmgr -o ...` reorder arguments. `boot-clean --order=0001,0002` applies an explicit boot order in dry-run (default) or live mode.
  * **ESP Orphan Scanner (`src/boot/probe.zig`):** Scans `/boot/efi/EFI/` subdirectories and filters hidden/non-directory entries. `detectOrphanEfiDirectories` cross-references directories against NVRAM titles and device paths while whitelisting `BOOT`, `Microsoft`, `systemd`, and `System Volume Information`.
  * **Cleanup Execution (`src/cli/boot_clean.zig`):** `oscraft boot-clean` inspects NVRAM + ESP, reports orphans, and in live mode (`--dry-run=false`) dispatches `rm -rf` via `SystemExecutor`; the path builder rejects traversal and sensitive names. Dry-run mode (default) prints and records the removal commands without executing them.
  * **Bootloader Detection & Regeneration (`src/boot/bootloader.zig`, `src/cli/boot_regen.zig`):** `oscraft boot-regen` scans ESP entries (or accepts an explicit `--kind`), detects GRUB, systemd-boot, Limine, and rEFInd, requires absolute ESP and GRUB config paths, and builds guarded regeneration commands (`update-grub` or `grub-mkconfig -o`, `bootctl --esp-path=... update`, `limine-update`, `refind-install`). Dry-run is the default; live mode dispatches through `SystemExecutor`.

### 3.3. Pillar III: USB-Less ISO Booter & `kexec` Engine

* **Goal:** Boot an operating system or ISO directly from the internal drive without burning a physical USB thumb drive, and without hardware reboot delays.
* **Two Operating Modes:**
  1. **Mode A — Instant `kexec` Live Boot (Zero Hardware Reboot):**
     * `src/boot/kexec.zig` defines `KexecStagePlan`, validates kernel/initrd/cmdline and requires a live/RAM boot indicator (`toram`, `copytoram`, `rd.live.ram`, or `root=`), and builds `kexec -l`, `kexec -e`, and `kexec -u` arguments.
     * `oscraft kexec-stage <kernel> <initrd>` stages the kernel with `--dry-run` defaulting to true. In live mode (`--dry-run=false`) it dispatches `kexec -l`; passing `--execute` additionally dispatches `kexec -e`.
     * `src/boot/iso.zig` inspects ISO9660 Primary Volume Descriptor headers (offset 32768) and auto-detects distro flavors (Ubuntu/Casper, Arch, Fedora/Dracut, generic) with their kernel/initrd paths and default command lines. Both `iso.zig` and `kexec.zig` render command lines from the shared `kexec.CmdlineTemplates`, so Fedora uses `root=live:CDLABEL=<volume_id>` consistently (falling back to `root=live:<iso_path>` when no label is supplied).
     * `src/boot/iso_extract.zig` walks ISO9660/Rock Ridge directory records, rejects traversal, file-as-directory traversal, oversized files, and directory targets, and extracts kernel/initrd into memory.
     * `src/cli/iso_kexec.zig` implements `oscraft iso-kexec <iso>`: inspect ISO, extract kernel/initrd, stage them under `/run/oscraft/kexec`, and build `kexec -l`/`kexec -e` commands in dry-run (default) or live mode.
     * `src/ui/services.zig` exposes the same jump to the native GUI (`executeKexecWith`, dry-run option, default dry-run).
  2. **Mode B — Persistent GRUB Loopback Entry:**
     * `src/boot/loopback.zig` and `oscraft loopback-gen <iso>` generate a GRUB 2 `menuentry` using `search`, `loopback loop`, `linux (loop)/...`, and `initrd (loop)/...`, with flavor auto-detection or explicit override.

---

## 4. UI/UX Design (Powered by `nanoui`)

Using **`nanoui`** in Zig with native widgets ensures:

* A small native binary that can run in lightweight rescue environments.
* A single Zig codebase with no external asset pipeline or runtime dependencies beyond `nanoui`.

**Current implementation (`src/ui/`):**

* `app.zig` — entry orchestrator; creates `nanoui.App`, mounts the native `ui.View`, and opens the main window.
* `view.zig` — native `nanoui` view drawing disk inventory, partition topology, boot indicators, kexec controls, and the explicit live-jump confirmation dialog.
* `view_state.zig` — interaction state layered over `AppState`: disk/partition selection, dry-run/live kexec mode, confirmation gate, and injectable executor for tests.
* `services.zig` — shared `AppState` (sysfs probing, selection, status messages) and `executeKexecWith` dry-run/live dispatch.
* `boot_partition.zig` — boot mountpoint classification and `isBootPartition` heuristics.
* `design/` — native design kit wrappers and semantic tokens built on `nanoui.kit`.

**Build steps (`build.zig`):**

* `zig17 build` — builds and installs the CLI, native GUI, and daemon binaries.
* `zig17 build run` — runs the CLI binary.
* `zig17 build gui` — runs the native GUI binary.
* `zig17 build test` — runs the shared module, CLI, daemon, and native view test suites.

---

## 5. Security & Safety Model

1. **Transaction Dry-Run Mode:**
   * Destructive CLI commands (`expand`, `resize`, `btrfs`, `boot-clean`, `boot-regen`, `kexec-stage`, `iso-kexec`) default to dry-run. `SystemExecutor` records every command invocation in `history` and only executes via `std.process.run` in `.live` mode, failing on non-zero exit codes. Planners and safety checks are kept pure and separate from OS execution.
2. **GPT Header Backup:**
   * `safety.GptBackupPlan` defines the `/var/lib/oscraft/backups/gpt_backup_<disk>_<timestamp>.bin` convention and `dd bs=512 count=34` backup arguments for primary/backup GPT headers. `dispatchGptBackup` records the backup command in dry-run mode and executes it before live partition/pool mutations (`expand`, `resize`, mutating `btrfs` actions).
3. **Protected Partition Guardrails:**
   * `safety.assertNotProtected` / `assertNotProtectedAllowRoot` block targeting root, `/boot`, ESP, or swap devices based on `/proc/mounts`; root overrides require explicit `--allow-root`. `resize`, `expand`, and `btrfs` refuse active mount blockers or unsafe devices. Orphan cleanup rejects path traversal and protected EFI directories (`BOOT`, `Microsoft`), and NVRAM deletion refuses the current boot entry by default.
4. **Privilege Boundary (`oscraftd`):**
   * The UI/CLI remain unprivileged by default and may delegate live operations to `oscraftd` over `/run/oscraftd.sock`. The daemon restricts requests to allowlisted actions/flags, reads peer credentials with `SO_PEERCRED`, and requires Polkit (`org.oscraft.mutate`) for every live mutation; `ping` and dry-run validation require no elevation. The socket is mode `0660`, owned by root and the `oscraft` system group when present. Subprocess execution is bounded by a 600 s timeout and 1 MiB stream limits, and fails closed when peer credentials or `pkcheck` are unavailable.

---

## 6. Implementation Roadmap

### Phase 1: Storage Scanner & Live Partition Engine — Core Complete

- [x] Disk topology and unallocated gap detector (`src/storage/disk.zig`).
- [x] 1 MiB sector alignment and partition allocation planning.
- [x] Behavioral and topological test suite (`src/storage/disk_test.zig`, `expand_test.zig`, `probe_test.zig`).
- [x] Sysfs disk prober and `sfdisk -d` parser (`src/storage/probe.zig`, `src/storage/sfdisk.zig`).
- [x] Live Btrfs pooling command generation and `expand` command execution path.
- [x] Automated `partprobe` kernel table reload.
- [x] `lsblk` metadata enrichment for partition-table type, filesystem, label, and mountpoint.
- [x] `oscraft btrfs` inspection/management (`show`, `usage`, `add`, `remove`, `balance`) with dry-run defaults.
- [x] Online ext4/XFS resize support and process/handle blocker detection (`src/storage/resize.zig`, `src/cli/resize.zig`).
- [x] Wire GPT backup and protected-partition checks into all mutation commands (`expand`, `resize`, `btrfs`, `boot-clean`, `boot-regen`, `kexec-stage`, `iso-kexec`).

### Phase 2: UEFI & Bootloader Sanitation — Core Complete

- [x] `efibootmgr` output parser and NVRAM boot manager model (`src/boot/efi.zig`).
- [x] Orphan EFI directory scanner (`src/boot/probe.zig`, `/boot/efi/EFI/*`).
- [x] Safe entry deletion/reorder argument builders and orphan cleanup with dry-run/live dispatch.
- [x] `boot-clean --order` NVRAM reorder wiring.
- [x] Automated bootloader detection and regeneration (`update-grub`, systemd-boot, Limine, rEFInd) via `oscraft boot-regen`.

### Phase 3: USB-Less ISO & `kexec` Engine — Core Complete

- [x] ISO9660 header inspection and distro flavor detection (`src/boot/iso.zig`).
- [x] GRUB loopback stanza generator and `loopback-gen` command (`src/boot/loopback.zig`).
- [x] `kexec` staging/validation and dry-run/live execution (`src/boot/kexec.zig`, `src/cli/kexec_stage.zig`).
- [x] ISO extraction of kernel/initrd into memory and integrated one-command ISO → kexec flow (`src/boot/iso_extract.zig`, `src/cli/iso_kexec.zig`).

### Phase 4: `nanoui` Native GUI

- [x] Native GUI host and view orchestration (`src/ui/app.zig`, `view.zig`, `view_state.zig`, `services.zig`) with unit and headless view tests.
- [x] Disk inventory, partition topology, boot indicators, kexec dry-run/live controls, and explicit live-jump confirmation dialog rendered with native `nanoui` widgets.
- [x] `oscraft-gui` builds with only the Zig toolchain and renders native `nanoui` widgets.
- [ ] Expand the native views to cover the remaining interactive mutation workflows (expand, resize, Btrfs, boot-clean, boot-regen, ISO workflows).

### Phase 5: Privilege Separation, Packaging & Live Verification — Complete (hardware runs pending)

- [x] Opt-in live integration harness (`src/integration/live_test.zig`): loopback `sgdisk`/`partprobe`/`mkfs.btrfs`/`btrfs device add` tests plus read-only `efibootmgr`/`kexec`/blocker-scan/ESP-bootloader-detection host smoke tests, gated by `OSCRAFT_LIVE_TESTS=1` and `OSCRAFT_LIVE_MUTATE=1`, with loop-backing verification and bounded timeouts.
- [x] `oscraftd` privileged daemon (`src/daemon/`, `src/oscraftd_main.zig`) with Unix-domain socket IPC, strict protocol allowlist, `SO_PEERCRED`, and Polkit authorization (`org.oscraft.mutate`).
- [x] Installer/packaging (`packaging/install.sh`, systemd unit, Polkit policy, sysusers config) and man pages (`man/oscraft.1`, `man/oscraftd.1`, `man/oscraft-gui.1`).
- [ ] Hardware-qualified UEFI/kexec smoke runs (and live loopback mutation runs) executed on a disposable root-capable host or VM; these require real root, UEFI, `sgdisk`, and `kexec` and cannot be validated in an unprivileged build environment.
