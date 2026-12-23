#!/bin/sh
# OSCraft installer — installs binaries, man pages, and system integration files.
#
# Environment:
#   PREFIX      Installation prefix (default: /usr)
#   DESTDIR     Staging directory for package builds (default: empty)
#   POLKITDIR   Polkit action directory (default: $PREFIX/share/polkit-1/actions)
#   SYSTEMDDIR  Systemd unit directory (default: $PREFIX/lib/systemd/system)
#   SYSUSERSDIR Sysusers config directory (default: $PREFIX/lib/sysusers.d)
#   SKIP_BUILD  Set to 1 to skip running `zig build` when binaries are missing.
set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
PREFIX=${PREFIX:-/usr}
DESTDIR=${DESTDIR:-}
POLKITDIR=${POLKITDIR:-"$PREFIX/share/polkit-1/actions"}
SYSTEMDDIR=${SYSTEMDDIR:-"$PREFIX/lib/systemd/system"}
SYSUSERSDIR=${SYSUSERSDIR:-"$PREFIX/lib/sysusers.d"}

BIN_DIR="$DESTDIR$PREFIX/bin"
MAN1_DIR="$DESTDIR$PREFIX/share/man/man1"
POLICY_PATH="$DESTDIR$POLKITDIR/org.oscraft.policy"
SERVICE_PATH="$DESTDIR$SYSTEMDDIR/oscraftd.service"
SYSUSERS_PATH="$DESTDIR$SYSUSERSDIR/oscraft.conf"

need_build=0
for bin in OSCraft oscraft-gui oscraftd; do
    if [ ! -x "$ROOT_DIR/zig-out/bin/$bin" ]; then
        need_build=1
    fi
done

if [ "$need_build" -eq 1 ]; then
    if [ "${SKIP_BUILD:-0}" = "1" ]; then
        echo "Error: built binaries are missing under $ROOT_DIR/zig-out/bin" >&2
        exit 1
    fi
    ZIG=${ZIG:-}
    if [ -z "$ZIG" ]; then
        if command -v zig17 >/dev/null 2>&1; then
            ZIG=zig17
        elif command -v zig >/dev/null 2>&1; then
            ZIG=zig
        else
            echo "Error: zig17 or zig is required to build OSCraft" >&2
            exit 1
        fi
    fi
    echo "Building OSCraft with $ZIG..."
    (cd "$ROOT_DIR" && "$ZIG" build -Doptimize=ReleaseSafe)
fi

install -Dm755 "$ROOT_DIR/zig-out/bin/OSCraft" "$BIN_DIR/oscraft"
install -Dm755 "$ROOT_DIR/zig-out/bin/oscraft-gui" "$BIN_DIR/oscraft-gui"
install -Dm755 "$ROOT_DIR/zig-out/bin/oscraftd" "$BIN_DIR/oscraftd"

install -Dm644 "$ROOT_DIR/man/oscraft.1" "$MAN1_DIR/oscraft.1"
install -Dm644 "$ROOT_DIR/man/oscraftd.1" "$MAN1_DIR/oscraftd.1"
install -Dm644 "$ROOT_DIR/man/oscraft-gui.1" "$MAN1_DIR/oscraft-gui.1"

install -Dm644 "$ROOT_DIR/packaging/org.oscraft.policy" "$POLICY_PATH"
install -Dm644 "$ROOT_DIR/packaging/oscraftd.service" "$SERVICE_PATH"
install -Dm644 "$ROOT_DIR/packaging/oscraft.sysusers" "$SYSUSERS_PATH"

echo "Installed OSCraft into $DESTDIR$PREFIX"
echo "Enable the daemon with: systemctl enable --now oscraftd.service"
echo "Add authorized users to the oscraft group: usermod -aG oscraft <user>"
