# Packaging OSCraft

This directory contains installation files for a distribution package or a
manual system install:

| File | Destination | Purpose |
| --- | --- | --- |
| `install.sh` | — | Installs binaries, man pages, Polkit policy, systemd unit, and sysusers config. |
| `oscraftd.service` | `/usr/lib/systemd/system/oscraftd.service` | Runs the privileged IPC daemon as root. |
| `org.oscraft.policy` | `/usr/share/polkit-1/actions/org.oscraft.policy` | Defines the `org.oscraft.mutate` Polkit action. |
| `oscraft.sysusers` | `/usr/lib/sysusers.d/oscraft.conf` | Creates the `oscraft` socket group. |
| `../man/oscraft.1` | `/usr/share/man/man1/oscraft.1` | CLI manual page. |
| `../man/oscraftd.1` | `/usr/share/man/man1/oscraftd.1` | Daemon manual page. |
| `../man/oscraft-gui.1` | `/usr/share/man/man1/oscraft-gui.1` | GUI manual page. |

The built CLI artifact is named `OSCraft` in `zig-out/bin`; `install.sh`
installs it as `/usr/bin/oscraft`, matching `oscraftd`'s default `--cli-bin`.

## Manual install

```sh
zig17 build -Doptimize=ReleaseSafe
sudo ./packaging/install.sh
sudo systemd-sysusers /usr/lib/sysusers.d/oscraft.conf
sudo systemctl daemon-reload
sudo systemctl enable --now oscraftd.service
sudo usermod -aG oscraft "$USER"
```

Re-login after adding a user to the `oscraft` group so the new group membership
takes effect on the Unix socket. Group access only allows connecting to the
socket; live mutations still require Polkit authorization for
`org.oscraft.mutate`.

## Package build staging

```sh
DESTDIR="$PWD/deploy" SKIP_BUILD=1 ./packaging/install.sh
```

Set `PREFIX`, `POLKITDIR`, `SYSTEMDDIR`, or `SYSUSERSDIR` to override install
locations. `install.sh` expects `zig-out/bin/{OSCraft,oscraft-gui,oscraftd}`
unless it is allowed to build them with `zig17`/`zig`.

## Uninstall

Remove the installed binaries and files listed above, then remove the
`oscraft` system group and `/var/lib/oscraft/backups` if no longer needed.
