#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Package only the outputs of the two CI builds and tracked runtime inputs.
set -euo pipefail
cd "$(dirname "$0")/.."
firmware=../trezor-firmware
safe_build=build/safe3-t3b1-usb
test "$(cat "$safe_build/upstream-revision")" = "$(git -C "$firmware" rev-parse HEAD)"

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p build/artifacts
one=virtual-trezor-one-arm64
safe=virtual-trezor-safe3-arm64
for bundle in "$one" "$safe"; do
  mkdir -p "$stage/$bundle/profiles"
done
install -m 0755 build/virtual-trezor-worker "$stage/$one/"
install -m 0755 "$safe_build"/{virtual-trezor-safe3-usb,libdisplay_backends.so,libusb_gadget_worker.so} "$stage/$safe/"
cp profiles/virtual-trezor{,-i2c,-st7789}.toml "$stage/$one/profiles/"
cp profiles/virtual-trezor-safe3*.toml "$stage/$safe/profiles/"
git -C "$firmware" archive HEAD core/src | tar -x -C "$stage/$safe"
test -s "$stage/$safe/core/src/main.py"

# Record all five checkouts and the initialized firmware submodules.
for repo in virtual-trezor trezor-firmware display-backends usb-gadget-supervisor raspberry-pi-i2c-target; do
  revision=$(git -C "../$repo" rev-parse HEAD)
  printf 'https://github.com/qpernil/%s/tree/%s\n' "$repo" "$revision"
done > "$stage/SOURCES"
git -C "$firmware" submodule foreach --quiet --recursive \
  'printf "trezor-firmware/%s %s\n" "$displaypath" "$(git rev-parse HEAD)"' >> "$stage/SOURCES"

for bundle in "$one" "$safe"; do
  dest="$stage/$bundle"
  cp "$stage/SOURCES" LICENSE THIRD_PARTY_NOTICES.md docs/deployment.md "$dest/"
  git -C "$firmware" archive --prefix=licenses/trezor-firmware/ HEAD \
    LICENSE.md COPYING core/COPYING common/COPYING legacy/COPYING storage/COPYING crypto/LICENSE |
    tar -x -C "$dest"
  for repo in display-backends usb-gadget-supervisor raspberry-pi-i2c-target; do
    mkdir -p "$dest/licenses/$repo"
    cp "../$repo"/LICENSE-{APACHE,MIT} "$dest/licenses/$repo/"
  done
  (
    cd "$dest"
    find . -type f ! -name SHA256SUMS -print0 | LC_ALL=C sort -z | xargs -0 sha256sum > SHA256SUMS
  )
  tar -C "$stage" -czf "build/artifacts/$bundle.tar.gz" "$bundle"
done
