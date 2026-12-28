#!/usr/bin/env python3
r"""Suspend/resume helper for the Apple Internal SD Card Reader (05ac:8406).

On MacBookAir6,2, Apple's SSDT3 (\_SB.PCI0.XHC1) skips warm-resetting USB 3.0
port 3 (SSP3) on wake and expects the OS to power-cycle it via SPWR(0)/SPWR(1),
which toggles Intel Lynx Point-LP GPIO 44 (GPIOBASE + 0x260):
  - SPWR(0): GD44 = 0, GP44 = 0  (drive low -> power off)
  - SPWR(1): GD44 = 1            (release open-drain -> power on)

Linux does not call SPWR on S3 resume, leaving 05ac:8406 disconnected until
reboot. This helper is a no-op on non-MacBookAir6,2 hardware.

Modes:
  suspend  Sync and unmount mounted partitions backed by 05ac:8406, recording
           their UUIDs in /run/macbook-sdreader-mounts.json.
  resume   Power-cycle GPIO 44 if 05ac:8406 is missing after resume, then
           remount any partitions recorded before suspend.
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time
from typing import BinaryIO

VENDOR_ID = "05ac"
PRODUCT_ID = "8406"
LPC_PCI_PATH = "/sys/bus/pci/devices/0000:00:1f.0"
LPC_VENDOR = "0x8086"
LPC_DEVICE = "0x9c43"
GPIO44_OFFSET = 0x260
GD_BIT = 0x04  # Byte +0, bit 2: GPIO_IO_SEL (0=output, 1=input/Hi-Z)
GU_BIT = 0x01  # Byte +0, bit 0: GPIO_USE_SEL (1=GPIO mode)
GP_BIT = 0x80  # Byte +3, bit 7: GPO_LVL (bit 31 of 32-bit register)
STATE_FILE = "/run/macbook-sdreader-mounts.json"
POLL_INTERVAL_SECONDS = 0.25
READER_RECOVERY_TIMEOUT_SECONDS = 5.0
REMOUNT_TIMEOUT_SECONDS = 8.0


def resolve_bin(name: str) -> str:
    return shutil.which(name) or name


def unescape_mount_path(raw: str) -> str:
    return re.sub(r"\\([0-7]{3})", lambda m: chr(int(m.group(1), 8)), raw)


def udisks_user_from_mountpoint(mountpoint: str) -> str | None:
    match = re.match(r"^/run/media/([^/]+)/", mountpoint)
    return match.group(1) if match else None


def parse_gpiobase(raw_bytes: bytes) -> int:
    if len(raw_bytes) != 4:
        raise ValueError(f"Expected 4 bytes for GPIOBASE, got {len(raw_bytes)}")
    gpiobase = struct.unpack("<I", raw_bytes)[0] & 0xFF80
    if not (0x0100 <= gpiobase <= 0xFB00):
        raise ValueError(f"Unexpected GPIOBASE value: 0x{gpiobase:04x}")
    return gpiobase


def read_text(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8") as fh:
            return fh.read().strip()
    except OSError:
        return ""


def is_supported_hardware() -> bool:
    vendor = read_text("/sys/class/dmi/id/sys_vendor")
    product = read_text("/sys/class/dmi/id/product_name")
    if not vendor.startswith("Apple") or product != "MacBookAir6,2":
        return False
    pci_vid = read_text(os.path.join(LPC_PCI_PATH, "vendor")).lower()
    pci_did = read_text(os.path.join(LPC_PCI_PATH, "device")).lower()
    return pci_vid == LPC_VENDOR and pci_did == LPC_DEVICE


def find_card_reader() -> str | None:
    for dev in sorted(glob.glob("/sys/bus/usb/devices/*")):
        vid = read_text(os.path.join(dev, "idVendor")).lower()
        pid = read_text(os.path.join(dev, "idProduct")).lower()
        if vid == VENDOR_ID and pid == PRODUCT_ID:
            return os.path.basename(dev)
    return None


def find_reader_block_devices(usb_dev: str) -> set[str]:
    usb_real = os.path.realpath(os.path.join("/sys/bus/usb/devices", usb_dev))
    prefix = usb_real + os.sep
    return {
        os.path.basename(blk)
        for blk in glob.glob("/sys/class/block/*")
        if os.path.realpath(blk).startswith(prefix)
    }


def get_mounted_devices() -> dict[str, list[str]]:
    mounts: dict[str, list[str]] = {}
    with open("/proc/self/mounts", "r", encoding="utf-8") as fh:
        for line in fh:
            parts = line.split()
            if len(parts) < 2 or not parts[0].startswith("/dev/"):
                continue
            src = os.path.realpath(parts[0])
            mounts.setdefault(src, []).append(unescape_mount_path(parts[1]))
    return mounts


def get_uuid_for_dev(dev_path: str) -> str | None:
    target = os.path.realpath(dev_path)
    for link in glob.glob("/dev/disk/by-uuid/*"):
        if os.path.realpath(link) == target:
            return os.path.basename(link)
    return None


def remove_state_file() -> None:
    try:
        os.unlink(STATE_FILE)
    except FileNotFoundError:
        pass


def unmount_partition(dev_path: str, mountpoint: str, user: str | None) -> None:
    print(f"Unmounting {dev_path} ({mountpoint}) before suspend...")

    if user:
        res = subprocess.run(
            [
                resolve_bin("udisksctl"),
                "unmount",
                "--no-user-interaction",
                "-b",
                dev_path,
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if res.returncode == 0:
            return
        print(
            f"udisksctl unmount failed ({res.stderr.strip()}); trying umount...",
            file=sys.stderr,
        )

    umount = resolve_bin("umount")
    res = subprocess.run(
        [umount, mountpoint],
        capture_output=True,
        text=True,
        check=False,
    )
    if res.returncode == 0:
        return

    print(
        f"Clean umount of {mountpoint} failed ({res.stderr.strip()}); falling back to lazy umount.",
        file=sys.stderr,
    )
    lazy = subprocess.run(
        [umount, "-l", mountpoint],
        capture_output=True,
        text=True,
        check=False,
    )
    if lazy.returncode != 0:
        print(
            f"Lazy umount of {mountpoint} failed: {lazy.stderr.strip()}",
            file=sys.stderr,
        )


def cmd_suspend() -> int:
    usb_dev = find_card_reader()
    if not usb_dev:
        remove_state_file()
        print(
            f"Apple SD Card Reader ({VENDOR_ID}:{PRODUCT_ID}) not present; nothing to unmount."
        )
        return 0

    block_devs = find_reader_block_devices(usb_dev)
    mounted = get_mounted_devices()

    entries: list[dict[str, str | None]] = []
    for name in sorted(block_devs):
        dev_path = f"/dev/{name}"
        mps = mounted.get(os.path.realpath(dev_path), [])
        if not mps:
            continue
        uuid = get_uuid_for_dev(dev_path)
        for mp in mps:
            entries.append(
                {
                    "dev": dev_path,
                    "uuid": uuid,
                    "mountpoint": mp,
                    "user": udisks_user_from_mountpoint(mp),
                }
            )

    if not entries:
        remove_state_file()
        print("No mounted SD card partitions found before suspend.")
        return 0

    fd = os.open(STATE_FILE, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        json.dump(entries, fh, indent=2)

    os.sync()
    for entry in entries:
        dev_path = entry["dev"]
        mp = entry["mountpoint"]
        if dev_path and mp:
            unmount_partition(dev_path, mp, entry["user"])

    return 0


def read_gpiobase() -> int:
    with open(os.path.join(LPC_PCI_PATH, "config"), "rb") as fh:
        fh.seek(0x48)
        return parse_gpiobase(fh.read(4))


def read_u8(fh: BinaryIO, port: int) -> int:
    fh.seek(port)
    return fh.read(1)[0]


def write_u8(fh: BinaryIO, port: int, value: int) -> None:
    fh.seek(port)
    fh.write(bytes([value]))


def power_cycle_sd_reader(gpiobase: int, off_seconds: float) -> None:
    reg = gpiobase + GPIO44_OFFSET
    with open("/dev/port", "r+b", buffering=0) as fh:
        b0 = read_u8(fh, reg)
        if (b0 & GU_BIT) == 0:
            raise RuntimeError(
                f"GPIO44 @ 0x{reg:04x} is not in GPIO mode (byte0=0x{b0:02x}); aborting."
            )

        # SPWR(0): GD44 = 0, GP44 = 0
        write_u8(fh, reg, b0 & ~GD_BIT)
        b3 = read_u8(fh, reg + 3)
        write_u8(fh, reg + 3, b3 & ~GP_BIT)

        time.sleep(off_seconds)

        # SPWR(1): GD44 = 1
        write_u8(fh, reg, read_u8(fh, reg) | GD_BIT)


def remount_entry(by_uuid: str, user: str | None, mountpoint: str | None) -> None:
    if user:
        print(f"Remounting {by_uuid} for user {user} via udisksctl...")
        res = subprocess.run(
            [
                resolve_bin("systemd-run"),
                "--wait",
                "--quiet",
                f"--machine={user}@.host",
                "--user",
                resolve_bin("udisksctl"),
                "mount",
                "--no-user-interaction",
                "-b",
                by_uuid,
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if res.returncode == 0:
            print(f"Remounted {by_uuid} via udisksctl.")
        else:
            print(
                f"Failed to remount {by_uuid} as {user}: {res.stderr.strip()}",
                file=sys.stderr,
            )
    elif mountpoint:
        print(f"Remounting {by_uuid} at {mountpoint}...")
        os.makedirs(mountpoint, exist_ok=True)
        res = subprocess.run(
            [resolve_bin("mount"), by_uuid, mountpoint],
            capture_output=True,
            text=True,
            check=False,
        )
        if res.returncode == 0:
            print(f"Remounted {by_uuid} at {mountpoint}.")
        else:
            print(
                f"Failed to mount {by_uuid} at {mountpoint}: {res.stderr.strip()}",
                file=sys.stderr,
            )


def remount_saved_partitions() -> None:
    if not os.path.exists(STATE_FILE):
        return

    try:
        with open(STATE_FILE, "r", encoding="utf-8") as fh:
            entries = json.load(fh)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"Failed to read {STATE_FILE}: {exc}", file=sys.stderr)
        remove_state_file()
        return

    remove_state_file()
    pending = [e for e in entries if e.get("uuid")]
    if not pending:
        return

    deadline = time.monotonic() + REMOUNT_TIMEOUT_SECONDS
    while pending and time.monotonic() < deadline:
        mounted = get_mounted_devices()
        next_pending = []
        for entry in pending:
            by_uuid = f"/dev/disk/by-uuid/{entry['uuid']}"
            if not os.path.exists(by_uuid):
                next_pending.append(entry)
                continue

            real_dev = os.path.realpath(by_uuid)
            if real_dev in mounted:
                print(
                    f"{by_uuid} ({real_dev}) is already mounted at {mounted[real_dev]}."
                )
                continue

            remount_entry(by_uuid, entry.get("user"), entry.get("mountpoint"))

        pending = next_pending
        if pending:
            time.sleep(POLL_INTERVAL_SECONDS)

    for entry in pending:
        print(
            f"Warning: partition UUID {entry.get('uuid')} did not reappear within {REMOUNT_TIMEOUT_SECONDS:.0f}s.",
            file=sys.stderr,
        )


def wait_for_card_reader(timeout_seconds: float) -> str | None:
    deadline = time.monotonic() + timeout_seconds
    while time.monotonic() < deadline:
        dev = find_card_reader()
        if dev:
            return dev
        time.sleep(POLL_INTERVAL_SECONDS)
    return None


def cmd_resume(force: bool, settle: float, off_time: float) -> int:
    if not force and settle > 0:
        time.sleep(settle)

    existing = find_card_reader()
    if existing and not force:
        print(
            f"Apple SD Card Reader ({VENDOR_ID}:{PRODUCT_ID}) present on {existing}; skipping power-cycle."
        )
        remount_saved_partitions()
        return 0

    gpiobase = read_gpiobase()
    print(
        f"Power-cycling Apple SD Card Reader via GPIO44 (GPIOBASE=0x{gpiobase:04x})..."
    )
    power_cycle_sd_reader(gpiobase, off_time)

    recovered = wait_for_card_reader(READER_RECOVERY_TIMEOUT_SECONDS)
    if not recovered:
        print(
            f"Warning: Apple SD Card Reader ({VENDOR_ID}:{PRODUCT_ID}) did not re-enumerate within "
            f"{READER_RECOVERY_TIMEOUT_SECONDS:.0f}s.",
            file=sys.stderr,
        )
        return 1

    print(f"Apple SD Card Reader ({VENDOR_ID}:{PRODUCT_ID}) recovered on {recovered}.")
    remount_saved_partitions()
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "action",
        nargs="?",
        choices=["suspend", "resume"],
        default="resume",
        help="Action to perform (default: resume).",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="For resume: power-cycle even if 05ac:8406 is currently detected.",
    )
    parser.add_argument(
        "--settle",
        type=float,
        default=1.5,
        help="For resume: seconds to wait before checking USB state (default: 1.5).",
    )
    parser.add_argument(
        "--off-time",
        type=float,
        default=1.0,
        help="For resume: seconds to hold SPWR(0) before SPWR(1) (default: 1.0).",
    )
    args = parser.parse_args()

    if not is_supported_hardware():
        return 0

    if args.action == "suspend":
        return cmd_suspend()
    return cmd_resume(args.force, args.settle, args.off_time)


if __name__ == "__main__":
    raise SystemExit(main())
