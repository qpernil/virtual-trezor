# Implementation provenance

Virtual Trezor combines a fork of the official Trezor firmware
with an independently written Raspberry Pi platform layer.

The platform layer was developed with OpenAI Codex under Per Nilsson's
direction in August 2026. It was implemented from the public upstream emulator
interfaces, Linux FunctionFS, I2C, SPI and GPIO APIs, public display-controller
documentation, and black-box interoperability tests. No private Trezor source,
documentation, signing material, or other confidential information was used.

The `virtual-trezor` branch of [qpernil/trezor-firmware](https://github.com/qpernil/trezor-firmware/tree/virtual-trezor)
provides the firmware sources. Its `VIRTUAL_TREZOR.md` describes the official
release base, hardware hooks, OS randomness and compiler compatibility.
The original licensing is retained. The integration builds from a sibling
working tree and supplies platform objects and build options without applying
patches. For a given build, identify the firmware by its checkout revision
and any local edits. The [Pi validation record](docs/raspberry-pi-validation.md)
identifies the source used for the hardware tests.

The SH1106 backend uses functional command values from public controller
documentation and was checked against publicly available hardware examples.
No Waveshare source file is included in this repository.

Compatibility was tested through normal Trezor protocol exchanges using
public host tools and Trezor Suite. Production Suite correctly identifies the
worker as unauthenticated emulator/debug firmware and may refuse transaction
operations. That restriction is intentionally documented and is not bypassed
by this project.
