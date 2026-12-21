#!/usr/bin/env bash
set -euo pipefail
# Run in the disposable verification container, NOT on Mobian.
[[ -e /.dockerenv || -e /run/.containerenv ]] || exit 1
test "$(dpkg --print-architecture)" = arm64
dist=$(realpath "${1:?artifact directory required}")
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
export DEBIAN_FRONTEND=noninteractive
apt-get install -y --no-install-recommends dpkg-dev libwayland-dev wayland-protocols sway wl-clipboard dbus-daemon
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dpkg-source -x "$dist/"*.dsc "$tmp/source"
cd "$tmp"
xml="$(pkg-config --variable=pkgdatadir wayland-protocols)/staging/ext-data-control/ext-data-control-v1.xml"
wayland-scanner client-header "$xml" ext-data-control-client-protocol.h
wayland-scanner private-code "$xml" ext-data-control-protocol.c
cc -g -Wall -I"$tmp" "$root/tests/wayland-clipboard.c" \
  "$tmp/source/src/plugins/wayland/valent-wayland-clipboard.c" \
  ext-data-control-protocol.c -o check-wayland \
  $(pkg-config --cflags --libs libvalent-1 wayland-client gio-unix-2.0 libdex-1 libpeas-2)
env -u WAYLAND_DISPLAY -u WAYLAND_SOCKET ./check-wayland --inactive
useradd -m -s /bin/bash clipboard-ci
chmod 755 "$tmp"
mkdir "$tmp/runtime"
chown clipboard-ci:clipboard-ci "$tmp/runtime"
chmod 700 "$tmp/runtime"
runuser -u clipboard-ci -- env XDG_RUNTIME_DIR="$tmp/runtime" WLR_BACKENDS=headless \
  WLR_RENDERER=pixman WLR_HEADLESS_OUTPUTS=1 WLR_LIBINPUT_NO_DEVICES=1 \
  timeout 50s dbus-run-session -- bash -euc '
    printf "%s\n" "xwayland disable" > "$XDG_RUNTIME_DIR/sway.conf"
    sway --unsupported-gpu -c "$XDG_RUNTIME_DIR/sway.conf" > "$XDG_RUNTIME_DIR/sway.log" 2>&1 &
    compositor=$!
    trap "kill $compositor 2>/dev/null || true; cat \"$XDG_RUNTIME_DIR/sway.log\"" EXIT
    for _ in $(seq 1 100); do
      for sock in "$XDG_RUNTIME_DIR"/wayland-*; do
        if [[ -S "$sock" ]]; then
          export WAYLAND_DISPLAY=${sock##*/}
          break 2
        fi
      done
      sleep .1
    done
    test -n "${WAYLAND_DISPLAY:-}"
    printf "%s" "Initial Wayland clipboard" | wl-copy --type text/plain;charset=utf-8
    timeout 25s ./check-wayland
  '
