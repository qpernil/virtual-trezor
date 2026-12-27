# Upstream build baseline

## macOS host builds

From `virtual-trezor`, the following commands build the Trezor One and Safe 3
desktop emulators using the sibling firmware checkout.

```sh
export UV_PYTHON=3.13
make init
make check
make upstream-baseline
CFLAGS="-Wno-error=gnu-folding-constant -Wno-error=c23-extensions -Wno-error=double-promotion" make safe3-baseline
```

Both builds passed on Apple silicon with firmware `cb1d6c50d0` (Core `2.13.2`,
legacy `1.15.0`), Apple Clang 21, Python 3.13 and stable Rust 1.101.0.
Both executables reported their expected model and version. The headless
Safe 3 emulator passed the upstream ping test with a temporary profile.
The Safe 3 command keeps three Apple Clang diagnostics as warnings for
the firmware and MicroPython sources. It requires SDL3 and SDL3_image.
The legacy emulator needs SDL2 and SDL2_image. The executables are
`legacy/firmware/trezor.elf` in the firmware tree and
`build/safe3-t3b1/unix/trezor-emu-core` in the integration tree.

## Legacy dependencies

`make init` initializes these vendor submodules in the firmware checkout.

- `vendor/nanopb`
- `vendor/QR-Code-generator`
- `vendor/libopencm3`, because retained emulator `setup.c` includes an STM32
  flash header even though the worker does not link libopencm3
- `vendor/secp256k1-zkp`
- `vendor/ts-tvl`, because the monorepo's locked `uv` project declares it as an
  editable Python dependency even though it is not linked into Trezor One

Both builds obtain `protoc` 33.5 from package-managed
`grpcio-tools==1.81.0`, matching the locked Python protobuf 6.33.5 runtime.

## Host compatibility flags

Apple Clang 21 diagnoses two constructs more strictly than the Linux-oriented
upstream build. The legacy baseline script adds the following flags.

```text
-Wno-gnu-folding-constant
-Wno-error=unterminated-string-initialization
```

These are invocation-only compatibility flags. They do not alter upstream
source and are not expected to be necessary for the Raspberry Pi GCC build.

## Validation scope

Each baseline script prints the artifact SHA-256 for each run. The macOS host
emulator is not asserted to be reproducible; the reproducibility guarantee for
official releases applies to the embedded firmware build in Trezor's pinned
Linux build environment.

The linked baseline intentionally contains SDL and UDP because it proves the
official upstream target in isolation. The Raspberry Pi worker links
FunctionFS, I2C, SPI, and GPIO platform objects in place of the upstream UDP,
SDL display, and SDL button objects; its validation is recorded in
[`raspberry-pi-validation.md`](raspberry-pi-validation.md).
