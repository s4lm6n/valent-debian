#!/usr/bin/env bash
set -euo pipefail
 script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
test "$(dpkg --print-architecture)" = arm64
cd "${1:?artifact directory required}"
sha256sum -c SHA256SUMS
# Run only inside a disposable Debian sid container, never on the phone.
[[ -e /.dockerenv || -e /run/.containerenv ]] || {
  echo "Refusing install outside a container" >&2
  exit 1
}
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends gcc pkgconf python3-gi ./valent_*_arm64.deb ./libvalent-1-0_*_arm64.deb ./libvalent-dev_*_arm64.deb ./gir1.2-valent-1_*_arm64.deb
dpkg-query -W valent libvalent-1-0 libvalent-dev gir1.2-valent-1
pkg-config --modversion libvalent-1
test -f /usr/share/dbus-1/services/ca.andyholmes.Valent.service
test -f /usr/share/applications/ca.andyholmes.Valent.desktop
gsettings list-schemas | grep -Fx ca.andyholmes.Valent
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/check.c" <<'C'
#include <valent.h>
int main(void)
{
    return valent_device_get_type() == G_TYPE_INVALID;
}
C
# Intentional word splitting: pkg-config outputs compiler flags.
cc "$tmp/check.c" -o "$tmp/check" $(pkg-config --cflags --libs libvalent-1)
"$tmp/check"
python3 - <<'PY'
import gi
gi.require_version("Valent", "1")
from gi.repository import Valent
assert Valent.Device
PY
ldd /usr/bin/valent
if ldd /usr/bin/valent | grep -q 'not found'; then
  echo "Unresolved runtime library" >&2
  exit 1
fi

 gresource list /usr/bin/valent | grep -Fx /plugins/wayland/wayland.plugin
# Exercise the real clipboard protocol with a separate headless compositor.
bash "$script_dir/test-wayland.sh" "$(pwd)"
