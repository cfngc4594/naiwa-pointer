#!/usr/bin/env python3
"""Write the Finder layout on the mounted HFS+ volume destined for the DMG."""

import argparse
import ctypes
import os
from pathlib import Path
import plistlib
import stat
import struct
import sys
import tempfile


BACKGROUND = Path(".background/background.png")
MAC_EPOCH_OFFSET = 2_082_844_800  # Seconds between 1904 and 1970.


def hfs_volume_info(mount):
    """Read the volume's name and creation time through Darwin's getattrlist."""
    # With ATTR_VOL_INFO, ATTR_CMN_CRTIME describes the volume itself.
    attr_cmn_crtime = 0x00000200
    attr_vol_info = 0x80000000
    attr_vol_name = 0x00002000
    attr_vol_signature = 0x00000002
    attributes = ctypes.create_string_buffer(struct.pack(
        "=HH5I", 5, 0, attr_cmn_crtime, attr_vol_info | attr_vol_name | attr_vol_signature, 0, 0, 0,
    ))
    result = ctypes.create_string_buffer(4096)
    getattrlist = ctypes.CDLL("/usr/lib/libSystem.B.dylib", use_errno=True).getattrlist
    getattrlist.argtypes = (ctypes.c_char_p, ctypes.c_void_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_ulong)
    if getattrlist(os.fsencode(mount), attributes, result, len(result), 0) != 0:
        error = ctypes.get_errno()
        raise OSError(error, os.strerror(error), mount)

    # Darwin packs a 32-bit length, a 64-bit timespec, a signature, and an attrreference.
    length, created, _, signature, name_offset, name_length = struct.unpack_from("=IqqIiI", result)
    if signature != int.from_bytes(b"H+", "big"):
        raise ValueError(f"Expected an HFS+ volume at {mount}")
    name_start = struct.calcsize("=IqqI") + name_offset  # Relative to the attrreference.
    name_end = name_start + name_length
    if not (32 <= name_start < name_end <= length <= len(result)) or result[name_end - 1] != b"\0":
        raise ValueError(f"Could not read the HFS+ volume name at {mount}")
    return result[name_start:name_end - 1].decode("utf-8"), created


def background_alias(volume_name, volume_birth, parent_cnid, file_cnid, file_birth):
    """Encode a version 2 Alias record for the background on this HFS+ volume."""
    # Field and tag layout: https://mac-alias.readthedocs.io/en/latest/alias_fmt.html
    volume_date = volume_birth + MAC_EPOCH_OFFSET
    file_date = file_birth + MAC_EPOCH_OFFSET
    parent_name = BACKGROUND.parent.name
    file_name = BACKGROUND.name
    extras = [
        (0, parent_name.encode("mac_roman")),
        (16, struct.pack(">Q", volume_date << 16)),  # High-resolution volume date.
        (17, struct.pack(">Q", file_date << 16)),
        (1, struct.pack(">I", parent_cnid)),  # Parent CNIDs from leaf to root.
        (2, f"{volume_name}:{parent_name}:\0{file_name}".encode("utf-8")),
    ]
    for tag, name in ((14, file_name), (15, volume_name)):
        encoded = name.encode("utf-16be")
        extras.append((tag, struct.pack(">H", len(encoded) // 2) + encoded))
    extras.extend([
        (18, f"/{BACKGROUND.as_posix()}".encode("utf-8")),  # Relative to the volume root.
        (19, f"/Volumes/{volume_name}".encode("utf-8")),
        (-1, b""),
    ])
    tail = b"".join(struct.pack(">hH", tag, len(data)) + data + bytes(len(data) % 2) for tag, data in extras)
    # The fixed part contains the HFS+ signature and dates, disk type 5 (ejectable),
    # both catalog IDs, and the legacy Pascal-string names.
    header = struct.Struct(">4xHHH28pI2sHI64pII8xhh16x")
    return header.pack(
        header.size + len(tail), 2, 0, volume_name.encode("mac_roman", errors="replace"),
        volume_date, b"H+", 5, parent_cnid, file_name.encode("mac_roman"), file_cnid, file_date, -1, -1,
    ) + tail


def layout_bytes(alias):
    window = {
        "WindowBounds": "{{200, 120}, {600, 380}}",
        "ShowToolbar": False,
        "ShowSidebar": False,
        "ContainerShowSidebar": False,
        "ShowStatusBar": False,
        "ShowPathbar": False,
        "ShowTabView": False,
    }
    icon_view = {
        "viewOptionsVersion": 1,
        "backgroundType": 2,
        "backgroundImageAlias": alias,
        "backgroundColorRed": 1.0,
        "backgroundColorGreen": 1.0,
        "backgroundColorBlue": 1.0,
        "arrangeBy": "none",
        "iconSize": 84.0,
        "textSize": 12.0,
        "gridSpacing": 100.0,
        "gridOffsetX": 0.0,
        "gridOffsetY": 0.0,
        "scrollPositionX": 0.0,
        "scrollPositionY": 0.0,
        "labelOnBottom": True,
        "showIconPreview": False,
        "showItemInfo": False,
    }
    positions = {"NaiwaPointer.app": (120, 198), "Applications": (480, 198)}
    for name in (".background", ".DS_Store", ".VolumeIcon.icns", ".fseventsd", ".Trashes"):
        positions[name] = (1000, 1000)

    records = [
        (".", b"bwsp", b"blob", plistlib.dumps(window, fmt=plistlib.FMT_BINARY)),
        (".", b"icvl", b"type", b"icnv"),
        (".", b"icvp", b"blob", plistlib.dumps(icon_view, fmt=plistlib.FMT_BINARY)),
        (".", b"vSrn", b"long", struct.pack(">I", 1)),
    ]
    for name, (x, y) in positions.items():
        records.append((name, b"Iloc", b"blob", struct.pack(">4I", x, y, 0xFFFFFFFF, 0xFFFF0000)))

    # Bud1 allocations use offsets relative to byte 4. This layout fits a single
    # DSDB leaf, so the header, B-tree master, allocator and leaf have fixed blocks.
    # https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod
    master_offset, allocator_offset, leaf_offset = 32, 2048, 4096
    allocator_size, page_size = 2048, 4096
    leaf = bytearray(struct.pack(">II", 0, len(records)))
    for name, code, kind, value in sorted(records, key=lambda record: (record[0].lower(), record[1])):
        utf16 = name.encode("utf-16be")
        leaf.extend(struct.pack(">I", len(utf16) // 2) + utf16 + code + kind)
        if kind == b"blob":
            leaf.extend(struct.pack(">I", len(value)))
        leaf.extend(value)
    if len(leaf) > page_size:
        raise ValueError("Finder layout exceeds one DSDB page")

    header = struct.pack(">I4sIII16x", 1, b"Bud1", allocator_offset, allocator_size, allocator_offset)
    master = struct.pack(">5I", 2, 0, len(records), 1, page_size)
    # The low five bits of each address give log2(block size). The address table
    # is padded to 256 entries, followed by the DSDB TOC and one free list per size.
    allocator = struct.pack(">5I", 3, 0, allocator_offset | 11, master_offset | 5, leaf_offset | 12)
    allocator += bytes(253 * 4) + struct.pack(">IB4sI", 1, 4, b"DSDB", 1)
    for width in range(32):
        if 6 <= width <= 10 or 13 <= width <= 30:
            allocator += struct.pack(">II", 1, 1 << width)
        else:
            allocator += struct.pack(">I", 0)

    return (header + master.ljust(allocator_offset - master_offset, b"\0")
            + allocator.ljust(allocator_size, b"\0") + leaf.ljust(page_size, b"\0"))


def write_layout(mount):
    if not mount.is_mount():
        raise ValueError(f"Expected a mounted volume at {mount}")
    volume_name, volume_birth = hfs_volume_info(mount)
    background = mount / BACKGROUND
    parent = background.parent.lstat()
    picture = background.lstat()
    if (not stat.S_ISDIR(parent.st_mode) or not stat.S_ISREG(picture.st_mode)
            or not mount.stat().st_dev == parent.st_dev == picture.st_dev):
        raise ValueError(f"Expected {BACKGROUND} to be a regular file on {mount}")

    alias = background_alias(volume_name, volume_birth, parent.st_ino, picture.st_ino, int(picture.st_birthtime))
    data = layout_bytes(alias)
    # The signer uses a restrictive umask. Finder on the recipient's Mac needs read access.
    with tempfile.NamedTemporaryFile(dir=mount, prefix=".DS_Store.", delete=False) as stream:
        temporary = Path(stream.name)
        try:
            stream.write(data)
            os.fchmod(stream.fileno(), 0o644)
            stream.flush()
            temporary.replace(mount / ".DS_Store")
        finally:
            temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mount", type=Path)
    args = parser.parse_args()
    if sys.platform != "darwin":
        parser.error("A mounted HFS+ volume on macOS is required")
    try:
        write_layout(args.mount.resolve())
    except (OSError, ValueError) as error:
        parser.exit(1, f"Could not write Finder layout: {error}\n")


if __name__ == "__main__":
    main()
