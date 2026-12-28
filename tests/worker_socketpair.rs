// SPDX-License-Identifier: GPL-3.0-or-later
//! USB transport smoke test for the packaged Linux workers in a disposable Pi OS root.
use std::{
    fs::File,
    io,
    os::{fd::OwnedFd, unix::net::UnixDatagram},
    process::Command,
};
use usb_gadget_harness::{Harness, Kind, Resource, TestDirectory, UsbBusEvent};

// A Ping and its Success response carry the same protobuf field 1 (message).
// Span two 64-byte transfers and verify the echoed bytes, including ordering.
fn ping(h: &mut Harness, byte: u8) -> io::Result<()> {
    // GET_CONFIGURATION on EP0 also confirms that the worker processed all
    // preceding bus events before traffic starts on the separate data sockets.
    let response = h.control([0x80, 8, 0, 0, 0, 0, 1, 0], &[])?;
    if response != [2, 1] {
        // RESPONSE_DATA, configuration 1
        return Err(io::Error::other("unexpected active USB configuration"));
    }
    let mut message = vec![b'#', b'#', 0, 1, 0, 0, 0, 102, 0x0a, 100];
    message.extend([byte; 100]);
    let rx = h.endpoint(0x81)?;
    let tx = h.endpoint(0x01)?;
    for chunk in message.chunks(63) {
        let mut packet = [0; 64];
        packet[0] = b'?';
        packet[1..=chunk.len()].copy_from_slice(chunk);
        tx.send(&packet)?;
    }
    message[3] = 2; // MessageType_Success
    for chunk in message.chunks(63) {
        let packet = rx.receive()?;
        if packet.len() != 64 || packet[0] != b'?' || &packet[1..=chunk.len()] != chunk {
            return Err(io::Error::other("unexpected Trezor Ping response"));
        }
    }
    Ok(())
}

fn exercise(h: &mut Harness, safe3: bool) -> io::Result<()> {
    if safe3 {
        // Safe 3 declares readiness before MicroPython opens the USB bus.
        let ready = h.receive()?;
        if ready.kind != Kind::Configure
            || ready.generation != 0
            || ready.request_id == 0
            || !ready.body.is_empty()
            || !ready.descriptors.is_empty()
        {
            return Err(io::Error::other(
                "expected initial detached Safe 3 configuration",
            ));
        }
    }
    let config = h.receive()?;
    h.accept_raw_configuration(config)?;
    h.activate()?;
    ping(h, b'A')?;
    h.bus_event(UsbBusEvent::Suspend)?;
    h.bus_event(UsbBusEvent::Resume)?;
    ping(h, b'B')?;
    h.quiesce(0)?;
    if safe3 && !h.wait_for_exit()?.success() {
        return Err(io::Error::other("Safe 3 failed to shut down"));
    }
    Ok(())
}

fn run(safe3: bool) -> io::Result<()> {
    let dir = TestDirectory::new()?;
    let (worker, display, argument) = if safe3 {
        (
            "/mnt/virtual-trezor-safe3-arm64/virtual-trezor-safe3-usb",
            "display-sh1106-i2c",
            "/mnt/virtual-trezor-safe3-arm64/core/src/main.py",
        )
    } else {
        (
            "/mnt/virtual-trezor-one-arm64/virtual-trezor-worker",
            "display-i2c",
            "--display=sh1106-i2c",
        )
    };
    let mut cmd = Command::new(worker);
    cmd.arg(argument).env("LD_PRELOAD", "/mnt/test-gpio.so");
    let display_log = dir.path().join("display");
    // Keep the peer open and idle. The input descriptors never signal edges.
    let (_peer, input) = UnixDatagram::pair()?;
    let buttons = File::from(OwnedFd::from(input));
    let resources = [
        Resource::File(display, File::create(&display_log)?),
        Resource::File("display-control", File::open("/dev/null")?),
        Resource::File("buttons", buttons.try_clone()?),
        Resource::File("reconnect-button", buttons),
    ];
    let mut h = Harness::spawn(&mut cmd, &dir, &resources)?;
    if let Err(e) = exercise(&mut h, safe3) {
        eprintln!("{worker}: {e}\n{}", h.logs());
        return Err(e);
    }
    if display_log.metadata()?.len() == 0 {
        return Err(io::Error::other("no display output"));
    }
    println!(
        "{worker}: GET_CONFIGURATION, multi-packet pings, suspend/resume, display output and quiesce passed"
    );
    Ok(())
}

fn main() -> io::Result<()> {
    // Collect diagnostics for both models even if the first one fails.
    let one = run(false);
    let safe3 = run(true);
    one.and(safe3)
}
