# OSCraft

> A modern Linux utility for live disk partitioning without reboot, UEFI boot hygiene, USB-less ISO booting, and instant OS switching via `kexec`.

[![CI](https://github.com/Judeadeniji/OSCraft/actions/workflows/ci.yml/badge.svg)](https://github.com/Judeadeniji/OSCraft/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Zig](https://img.shields.io/badge/Zig-0.17.0%2B-orange.svg)](https://ziglang.org/)

* **Author:** [Oluwaferanmi Adeniji](https://github.com/Judeadeniji)
* **Date:** November 2026
* **License:** [MIT](LICENSE)

## Overview

OSCraft unifies low-level Linux kernel features (`kexec_file_load`, `partprobe`, Btrfs dynamic multi-device pooling, and UEFI NVRAM efivars) into a fast, native application built in **Zig 0.17** with **nanoui** native widgets.

## CLI

The CLI binary is built as `zig-out/bin/OSCraft` and installed as `oscraft`.
Mutating commands default to dry-run (`--dry-run=true`); review the planned
commands, then pass `--dry-run=false` as root to execute.

```bash
oscraft scan --disk=sda
oscraft expand --disk=sda --mount=/ --size=50G
oscraft resize --device=/dev/sda2 --mount=/ --fstype=ext4 --allow-root
oscraft btrfs --action=show
oscraft btrfs --action=add --mount=/mnt/data --device=/dev/sdb1
oscraft boot-clean --esp=/boot/efi
oscraft boot-regen --esp=/boot/efi --kind=auto
oscraft kexec-stage --kernel=/boot/vmlinuz --initrd=/boot/initrd.img
oscraft iso-kexec --iso=/isos/ubuntu.iso
oscraft loopback-gen --iso=/isos/ubuntu.iso
```

Live partition/pool mutations back up the GPT header/entries to
`/var/lib/oscraft/backups/` first, block protected targets (root, `/boot`, ESP,
swap) unless explicitly allowed, and run through `SystemExecutor` with all
planners unit tested separately from OS execution. Online `resize` also scans
`/proc/<pid>/fd` for open-file blockers unless `--force` is given.

## Privileged daemon (`oscraftd`)

`oscraftd` exposes OSCraft operations to unprivileged local clients over a
Unix-domain socket (`/run/oscraftd.sock` by default). Requests are
newline-delimited JSON with a strict action/flag allowlist (see `oscraftd(1)`).
Live mutations are authorized through Polkit (`org.oscraft.mutate`) using the
peer credentials from `SO_PEERCRED`; `ping` and dry-run inspection require no
elevation. The daemon invokes `/usr/bin/oscraft` with bounded time and output.

```bash
zig17 build
sudo ./packaging/install.sh
sudo systemd-sysusers /usr/lib/sysusers.d/oscraft.conf
sudo systemctl enable --now oscraftd.service
printf '{"action":"ping"}\n' | socat - UNIX-CONNECT:/run/oscraftd.sock
```

Packaging files live under `packaging/` (systemd unit, Polkit policy, sysusers
config, install script) and manual pages under `man/` (`oscraft(1)`,
`oscraftd(1)`, `oscraft-gui(1)`). See `packaging/README.md` for details.

## Documentation

* [Architecture & Engineering Blueprint](docs/BLUEPRINT.md)
* [Agent Directives & Rules](AGENTS.md)
* [Contributing Guidelines](CONTRIBUTING.md)
* [Code of Conduct](CODE_OF_CONDUCT.md)
* [Security Policy](SECURITY.md)

## Development

Requires **Zig 0.17.0+** (run as `zig17` or `zig` depending on your environment).

Run unit and behavioral tests:

```bash
zig17 build test
# or
zig build test
```

Run the application:

```bash
zig17 build run
# or
zig build run
```

### Opt-in live integration tests

The default test suite only exercises pure parsers, planners, and dry-run command generation. Live tests skip unless explicitly enabled as root:

```bash
# Read-only host smoke tests (efibootmgr, kexec --version, staging plan,
# /proc blocker scan, ESP bootloader detection)
sudo OSCRAFT_LIVE_TESTS=1 zig17 build test

# Also run loopback-image tests (sgdisk, partprobe, mkfs.btrfs, btrfs device add)
sudo OSCRAFT_LIVE_TESTS=1 OSCRAFT_LIVE_MUTATE=1 zig17 build test
```

Loopback tests create sparse images under `/tmp/opencode/oscraft-live-*`, verify before every mutation that the target is a `/dev/loopN` device backed by that exact image, never touch mounted or non-loop devices, bound every child command with a timeout, and only unmount/detach devices whose backing file still matches. Run them on a disposable VM or test machine, not on a production host. UEFI/kexec host tests skip automatically on non-UEFI or tool-less hosts, and Polkit authorization requires a live desktop/Polkit session to exercise end-to-end.
