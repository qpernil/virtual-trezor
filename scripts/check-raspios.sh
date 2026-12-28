#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Exercise the actual archives with Raspberry Pi OS user space on a native ARM64 runner.
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -m)" = aarch64
work=$(mktemp -d "$RUNNER_TEMP/pi-check.XXXXXXXX")
root="$work/root"
mkdir "$root" "$work/packages"
for model in one safe3; do
  name="virtual-trezor-$model-arm64"
  tar -xzf "build/artifacts/$name.tar.gz" -C "$work/packages"
  (cd "$work/packages/$name" && sha256sum -c --quiet SHA256SUMS)
done

# Build the test tools separately, after both release archives are sealed.
cargo build --locked --release --manifest-path tests/Cargo.toml --target-dir "$work/target"
cp "$work/target/release/socketpair-test" "$work/packages/"
cc -Wall -Wextra -Werror -shared -fPIC tests/worker_gpio.c -o "$work/packages/test-gpio.so"

# Raspberry Pi OS Lite 64-bit, Debian 13. Verify even on a cache hit.
image="$RUNNER_TEMP/raspios-lite-arm64.img.xz"
digest=32c714792587ada27dc9fb56fce9fe6f5232705d2321635ee6866078427e8e34
if [[ ! -f "$image" ]]; then
  curl --fail --show-error --location --retry 3 --output "$image" \
    https://downloads.raspberrypi.com/raspios_lite_arm64/images/raspios_lite_arm64-2026-12-24/2026-12-24-raspios-trixie-arm64-lite.img.xz
fi
printf '%s  %s\n' "$digest" "$image" | sha256sum -c -
xz -dc "$image" > "$work/pi.img"
start=$(partx -g -n 2 -o START "$work/pi.img")
cleanup() {
  if mountpoint -q "$root/mnt"; then sudo umount "$root/mnt"; fi
  if mountpoint -q "$root"; then sudo umount "$root"; fi
}
trap cleanup EXIT
sudo mount -t ext4 -o "loop,ro,noload,offset=$((start * 512))" "$work/pi.img" "$root"
sudo mount --bind "$work/packages" "$root/mnt"
sudo mount -o remount,bind,ro "$root/mnt"

# No supervisor, USB devices or persistent wallet state. Resolve symbols eagerly.
# The Linux loader resolves Safe 3's $ORIGIN via /proc/self/exe. Give
# the test its own process namespace and procfs for the lifetime of chroot.
sudo unshare --mount --pid --fork --net --mount-proc="$root/proc" bash -eu -s -- "$root" <<'MOUNTS'
root=$1
mount -t tmpfs -o mode=1777 tmpfs "$root/tmp"
mount -t tmpfs -o mode=0755 tmpfs "$root/dev"
for device in null urandom; do
  touch "$root/dev/$device"
  mount --bind "/dev/$device" "$root/dev/$device"
done
chroot --userspec=65534:65534 --groups=65534 "$root" /bin/sh -eu <<'CHECK'
cat /etc/os-release
getconf GNU_LIBC_VERSION
test -L /proc/self/exe
export LD_BIND_NOW=1 LC_ALL=C STATE_DIRECTORY=/tmp

# Both workers must reach recvmsg on the supervisor socket. Close fd 3
# explicitly and require the specific startup error, not just a nonzero exit.
check_worker() {
  status=0
  output=$("$@" 3<&- 2>&1) || status=$?
  echo "$output"
  test "$status" = 1
  echo "$output" | grep -Fq 'receive supervisor record: Bad file descriptor'
}
cd /mnt/virtual-trezor-one-arm64
check_worker ./virtual-trezor-worker
cd /mnt/virtual-trezor-safe3-arm64
test -r core/src/main.py
check_worker ./virtual-trezor-safe3-usb "$PWD/core/src/main.py"

# Keep the unmodified loader checks above. Only these child processes use
# the test adapter for the GPIO and I2C operations missing from the runner.
timeout 60 /mnt/socketpair-test
CHECK
MOUNTS
