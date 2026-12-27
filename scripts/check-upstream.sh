#!/usr/bin/env bash
set -euo pipefail

# Also sourced by the build scripts so standalone invocations use the same tree.
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TREZOR_FIRMWARE_DIR="${TREZOR_FIRMWARE_DIR:-$PROJECT_ROOT/../trezor-firmware}"

if [[ ! -e "$TREZOR_FIRMWARE_DIR/.git" || ! -f "$TREZOR_FIRMWARE_DIR/legacy/firmware/Makefile" ]] ||
   ! grep -q VIRTUAL_TREZOR_OS_RNG "$TREZOR_FIRMWARE_DIR/core/embed/sys/rng/build.rs"; then
  echo "Expected the qpernil/trezor-firmware checkout with Virtual Trezor hooks at $TREZOR_FIRMWARE_DIR" >&2
  echo "Clone the virtual-trezor branch beside virtual-trezor or set TREZOR_FIRMWARE_DIR." >&2
  exit 1
fi

TREZOR_FIRMWARE_DIR="$(cd "$TREZOR_FIRMWARE_DIR" && pwd)"
revision="$(git -C "$TREZOR_FIRMWARE_DIR" rev-parse --short HEAD)"
changes="$(git -C "$TREZOR_FIRMWARE_DIR" status --porcelain)"
echo "Firmware: $TREZOR_FIRMWARE_DIR ($revision${changes:+, local changes})"
