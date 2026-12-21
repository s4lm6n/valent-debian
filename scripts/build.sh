#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
ref=${1:-$(cat "$root/upstream-ref")}
out=${OUTPUT_DIR:-"$root/dist"}
mkdir -p "$out"
out=$(realpath "$out")

# Refuse to install anything on the caller's host. This script only builds.
[[ $(dpkg --print-architecture) == arm64 ]] || {
  echo "An ARM64 Debian sid build environment is required." >&2
  exit 1
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git init -q "$work/upstream"
git -C "$work/upstream" remote add origin https://github.com/andyholmes/valent.git
git -C "$work/upstream" fetch --depth=1 origin "$ref"
git -C "$work/upstream" checkout --detach FETCH_HEAD
git -C "$work/upstream" submodule update --init --recursive --depth=1
sha=$(git -C "$work/upstream" rev-parse HEAD)
date=$(git -C "$work/upstream" show -s --format=%cd --date=format:%Y%m%d HEAD)
epoch=$(git -C "$work/upstream" show -s --format=%ct HEAD)
export SOURCE_DATE_EPOCH="$epoch"

# This packaging is deliberately coupled to the reviewed alpha.50 API/layout.
# Fail clearly for later upstream releases instead of silently mispackaging.
version=$(sed -nE "s/^[[:space:]]*version: '([^']+)'.*/\1/p" "$work/upstream/meson.build" | head -n1)
if [[ "$version" != "1.0.0.alpha.50" ]]; then
  echo "Unreviewed upstream version: $version; update Debian packaging first." >&2
  exit 1
fi
upversion="1.0.0~alpha.50+git${date}.${sha:0:12}"
debversion="$upversion-1~mobian3"

{
  echo "Valent revision: $sha"
  git -C "$work/upstream" submodule status --recursive
  echo "Debian version: $debversion"
  echo "Architecture: $(dpkg --print-architecture)"
  dpkg-query -W -f='${Package}\t${Version}\n'
} > "$out/build-info.txt"

# Include the exact source, including the pinned GVC submodule, in the
# corresponding-source artifact. Never fetch sources from Meson itself.
src="$work/valent-$upversion"
mkdir "$src"
tar -C "$work/upstream" --exclude=.git -cf - . | tar -C "$src" -xf -
orig="$work/valent_${upversion}.orig.tar.xz"
tar --sort=name --mtime="@${SOURCE_DATE_EPOCH}" --owner=0 --group=0 --numeric-owner \
    -C "$work" -cJf "$orig" "$(basename "$src")"
cp -a "$root/debian" "$src/debian"
chmod +x "$src/debian/rules"
cat > "$src/debian/changelog" <<CHANGELOG
valent ($debversion) unstable; urgency=medium

  * Build upstream revision $sha for Mobian.
  * Add native Wayland ext-data-control clipboard adapter.

 -- Local Mobian Packaging <packaging@example.invalid>  $(LC_ALL=C date -u -R -d "@$SOURCE_DATE_EPOCH")
CHANGELOG

cd "$src"
dpkg-checkbuilddeps
dpkg-buildpackage -us -uc -jauto 2>&1 | tee "$out/build.log"
for pkg in valent libvalent-1-0 libvalent-dev gir1.2-valent-1; do
  file="$work/${pkg}_${debversion}_arm64.deb"
  test -s "$file"
  [[ $(dpkg-deb -f "$file" Architecture) == arm64 ]]
  cp "$file" "$out/"
done
cp "$work/"*.dsc "$work/"*.tar.* "$work/"*.changes "$work/"*.buildinfo "$out/"
(
  cd "$out"
  sha256sum -- *.deb *.dsc *.tar.* *.changes *.buildinfo > SHA256SUMS
)
