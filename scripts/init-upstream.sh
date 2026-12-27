#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$PROJECT_ROOT/scripts/check-upstream.sh"

git -C "$TREZOR_FIRMWARE_DIR" submodule update --init --recursive -- \
  vendor/nanopb \
  vendor/QR-Code-generator \
  vendor/libopencm3 \
  vendor/secp256k1-zkp \
  vendor/ts-tvl
