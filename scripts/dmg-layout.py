#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Write the window layout of IDEiL's disk image: the volume's `.DS_Store`.

Finder reads the look of a folder's window from the `.DS_Store` file in that folder. For the disk
image that is the file at the volume's root: where the two icons sit, the window's size with its
bars off, the icon size, the label size and the background picture. This script writes that file
from arguments, so the build makes the designed window without scripting Finder (Finder is never
scripted by IDEiL's tools). A developer and build tool; nothing of it ships inside the app.

Python because it is byte packing with `struct` and `plistlib` from the standard library, with no
build step, like `scripts/mac-icon.py`. The format is the one the MIT-licensed `ds_store` and
`mac_alias` projects read and write; no code of theirs is copied or ported. The independent reader
`scripts/dmg-layout-read.py` is what the test (`tests/build/dmg_layout_test.py`) checks this writer
with.

The file. Four bytes `00 00 00 01`, then a buddy allocator whose offsets count from byte 4:

    header      at 0, 32 bytes: 'Bud1', the root block's offset, its size, the offset again
    DSDB        block 1 at 0x20, 32 bytes: the B-tree's root node, levels, records, nodes, page size
    root block  block 0 at 0x800, 2048 bytes: the block addresses (offset | log2 size, padded to
                256 entries), the directory ('DSDB' -> block 1) and the buddy system's 32 free
                lists
    leaf        block 2 at 0x1000, 4096 bytes: the one B-tree node, every record in it

A record is the item's name (UTF-16), a four-letter code, a four-letter type and the value. Records
are sorted as Finder sorts them: by name without case, then by code. The window's own records carry
the name `.`:

    Iloc  blob   an item's icon centre in the window's content (x, y), then ff ff ff ff ff ff 00 00
    bwsp  blob   a binary property list: WindowBounds `{{x, y}, {w, h}}` and every bar off
    icvp  blob   a binary property list: the icon view's options and the background picture's alias
    icvl  type   `icnv`, the icon view
    vSrn  long   1

The background picture is referenced by a classic (version 2) alias record, the Alias Manager's
format: volume name, volume and file creation dates, the folder and file catalogue node ids (CNID,
the inode numbers HFS+ reports), the Carbon path `IDEiL:.background:` + NUL + `background.tiff`,
the path from the volume's root and the volume's mount path, field for field and tag for tag as
macOS's own Alias Manager writes them (the test compares the two on a scratch image), without the
Alias Manager's alias of the image file itself, which would record a path on the build machine. The
header's two dates are local time and the high-resolution dates UTC, as the Alias Manager writes
them. The inputs come from `os.stat` on the mounted image (the root folder's creation time is the
volume's); the mount path written is `/Volumes/<volume name>`, where the image mounts on the user's
machine, unless `--alias-mount` says otherwise. The writer refuses to write a file that contains
`/Users/`.

Usage (geometry in points; the Blueprint design's values):

    python3 -I scripts/dmg-layout.py --volume /tmp/ideil-dmgrw.XXXX --window 640x400 \\
        --icon-size 128 --text-size 14 --item IDEiL.app=170,168 --item Applications=470,168 \\
        --background .background/background.tiff
    python3 -I scripts/dmg-layout.py --out FILE ...     # no volume: a layout without a background

Importing. The file name has a hyphen, so load it by path (`importlib.util.spec_from_file_location`)
with `sys.dont_write_bytecode = True`, as the test does.
"""

import argparse
import dataclasses
import os
import plistlib
import stat
import struct
import sys
import time

# Seconds from 1904-01-01 (the HFS epoch) to 1970-01-01.
HFS_EPOCH = 2082844800
# The B-tree's page size, which is also the size of the leaf block.
PAGE = 0x1000
# The buddy allocator's address space is 2^31 bytes.
SPACE_LOG = 31
# Blocks: (block id, offset, log2 size). Block 0 is the root block itself.
ROOT_BLOCK = (0, 0x800, 11)
DSDB_BLOCK = (1, 0x20, 5)
LEAF_BLOCK = (2, 0x1000, 12)
HEADER_SPAN = (0, 5)
# The alias's disk type and volume attributes as macOS's own Alias Manager (FSNewAliasFromPath)
# records them for a file on an attached HFS+ image: 5, an ejectable disk; attributes 0x0D02.
DISK_EJECTABLE = 5
VOLUME_ATTRIBUTES = 0x0D02
# Alias tags (the Alias Manager's extra-info codes).
TAG_FOLDER_NAME, TAG_CNID_PATH, TAG_CARBON_PATH = 0, 1, 2
TAG_UNICODE_NAME, TAG_UNICODE_VOLUME = 14, 15
TAG_HIRES_VOLUME_DATE, TAG_HIRES_DATE = 16, 17
TAG_POSIX_PATH, TAG_MOUNT_PATH, TAG_END = 18, 19, 0xFFFF
FORBIDDEN = b"/Users/"


class LayoutError(Exception):
    """A layout this writer will not write (bad geometry, a name too long, a home path)."""


@dataclasses.dataclass
class AliasTarget:
    """What the background picture's alias records: names, dates (Unix seconds) and CNIDs."""

    volume_name: str
    volume_created: float
    folder_name: str
    parent_cnid: int
    file_name: str
    file_cnid: int
    file_created: float
    posix_path: str
    mount_path: str
    folder_cnids: list


@dataclasses.dataclass
class Layout:
    """The window: content size, screen origin, icon and label sizes, items and background."""

    window: tuple
    origin: tuple
    icon_size: int
    text_size: int
    items: list
    background: AliasTarget = None


def alias_target(volume, relpath, volume_name, mount_path=None):
    """The alias inputs of `relpath` (from the volume's root) on the volume mounted at `volume`.

    Every date and CNID comes from `os.stat` on the mounted image; `mount_path` (default
    `/Volumes/<volume_name>`) is what the alias records as the volume's mount point."""
    if not os.path.ismount(volume):
        raise LayoutError(f"{volume}: not a mount point")
    parts = [p for p in relpath.split("/") if p]
    if not parts or any(p in (".", "..") for p in parts):
        raise LayoutError(f"{relpath}: not a plain path from the volume's root")
    full = os.path.join(volume, *parts)
    st = os.lstat(full)
    if not stat.S_ISREG(st.st_mode):
        raise LayoutError(f"{full}: not a regular file")
    folders = []  # the CNIDs of the enclosing folders, nearest first, the root left out
    for k in range(len(parts) - 1, 0, -1):
        fst = os.lstat(os.path.join(volume, *parts[:k]))
        if not stat.S_ISDIR(fst.st_mode):
            raise LayoutError(f"{'/'.join(parts[:k])}: not a folder")
        folders.append(fst.st_ino)
    parent = os.lstat(os.path.dirname(full))
    return AliasTarget(
        volume_name=volume_name, volume_created=os.stat(volume).st_birthtime,
        folder_name=parts[-2] if len(parts) > 1 else volume_name, parent_cnid=parent.st_ino,
        file_name=parts[-1], file_cnid=st.st_ino, file_created=st.st_birthtime,
        posix_path="/" + "/".join(parts), mount_path=mount_path or f"/Volumes/{volume_name}",
        folder_cnids=folders)


def hfs_local_seconds(t):
    """Unix seconds as the alias header's date: HFS seconds (since 1904) in local time, as the
    Alias Manager writes them, clamped to an unsigned 32-bit field."""
    local = int(t) + time.localtime(int(t)).tm_gmtoff
    return max(0, min(0xFFFFFFFF, local + HFS_EPOCH))


def hfs_hires(t):
    """Unix seconds as the alias's high-resolution date: HFS seconds (UTC) in 1/65536 s units."""
    return max(0, min(2**64 - 1, int(round((t + HFS_EPOCH) * 65536))))


def mac_roman(s, what):
    """`s` in Mac Roman, the encoding of the alias's Pascal strings and Carbon path."""
    try:
        return s.encode("mac_roman")
    except UnicodeEncodeError:
        raise LayoutError(f"{what} {s!r} is not representable in Mac Roman") from None


def pascal(s, size, what):
    """A Pascal string (length byte, then the bytes) padded with zeros to `size` bytes."""
    b = mac_roman(s, what)
    if len(b) > size - 1:
        raise LayoutError(f"{what} {s!r} is longer than {size - 1} bytes")
    return bytes([len(b)]) + b + bytes(size - 1 - len(b))


def tag(code, data):
    """One alias tag: code, length, the data and a zero byte when the length is odd."""
    if len(data) > 0xFFFF:
        raise LayoutError(f"alias tag {code} is too long")
    return struct.pack(">HH", code, len(data)) + data + (b"\0" if len(data) % 2 else b"")


def utf16_counted(s):
    """A UTF-16 string as the alias's Unicode tags hold it: count of code units, then UTF-16BE."""
    u = s.encode("utf-16-be")
    return struct.pack(">H", len(u) // 2) + u


def alias_record(t):
    """The classic version-2 alias record of the background picture described by `t`."""
    # The Carbon path as the Alias Manager writes it: `Volume:folder:` and a zero byte before each
    # further name (`IDEiL:.background:\0background.tiff`); a colon in a name becomes a slash.
    names = [p.replace(":", "/") for p in t.posix_path.split("/") if p]
    carbon = t.volume_name + ":" + ":\0".join(names)
    body = struct.pack(">HH", 2, 0)  # version 2; kind 0 is a file
    body += pascal(t.volume_name, 28, "volume name")
    body += struct.pack(">I", hfs_local_seconds(t.volume_created)) + b"H+"
    body += struct.pack(">HI", DISK_EJECTABLE, t.parent_cnid)
    body += pascal(t.file_name, 64, "file name")
    body += struct.pack(">II", t.file_cnid, hfs_local_seconds(t.file_created))
    body += bytes(8)  # file type and creator
    body += struct.pack(">hhIH", -1, -1, VOLUME_ATTRIBUTES, 0) + bytes(10)  # levels, attrs, fs id
    tags = tag(TAG_FOLDER_NAME, mac_roman(t.folder_name, "folder name"))
    tags += tag(TAG_HIRES_VOLUME_DATE, struct.pack(">Q", hfs_hires(t.volume_created)))
    tags += tag(TAG_HIRES_DATE, struct.pack(">Q", hfs_hires(t.file_created)))
    tags += tag(TAG_CNID_PATH, b"".join(struct.pack(">I", c) for c in t.folder_cnids))
    tags += tag(TAG_CARBON_PATH, mac_roman(carbon, "Carbon path"))
    tags += tag(TAG_UNICODE_NAME, utf16_counted(t.file_name))
    tags += tag(TAG_UNICODE_VOLUME, utf16_counted(t.volume_name))
    tags += tag(TAG_POSIX_PATH, t.posix_path.encode("utf-8"))
    tags += tag(TAG_MOUNT_PATH, t.mount_path.encode("utf-8"))
    tags += struct.pack(">HH", TAG_END, 0)
    size = 4 + 2 + len(body) + len(tags)  # application info, the length field itself
    return bytes(4) + struct.pack(">H", size) + body + tags


def bplist(d):
    """A dictionary as a binary property list, keys sorted (the same input gives the same bytes)."""
    return plistlib.dumps(d, fmt=plistlib.FMT_BINARY, sort_keys=True)


def window_records(lay):
    """The records of the window itself (name `.`): bwsp, icvl, icvp, vSrn."""
    (w, h), (x, y) = lay.window, lay.origin
    bwsp = {"WindowBounds": f"{{{{{x}, {y}}}, {{{w}, {h}}}}}", "ShowToolbar": False,
            "ShowSidebar": False, "ShowStatusBar": False, "ShowPathbar": False,
            "ShowTabView": False, "ContainerShowSidebar": False, "PreviewPaneVisibility": False}
    icvp = {"viewOptionsVersion": 1, "iconSize": float(lay.icon_size),
            "textSize": float(lay.text_size), "labelOnBottom": True, "arrangeBy": "none",
            "showIconPreview": True, "showItemInfo": False, "gridSpacing": 100.0,
            "gridOffsetX": 0.0, "gridOffsetY": 0.0, "scrollPositionX": 0.0,
            "scrollPositionY": 0.0, "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0,
            "backgroundColorBlue": 1.0, "backgroundType": 0}
    if lay.background is not None:
        icvp["backgroundType"] = 2
        icvp["backgroundImageAlias"] = alias_record(lay.background)
    return [(".", b"bwsp", b"blob", bplist(bwsp)), (".", b"icvl", b"type", b"icnv"),
            (".", b"icvp", b"blob", bplist(icvp)), (".", b"vSrn", b"long", 1)]


def check_layout(lay):
    """Refuse geometry Finder could not show: sizes out of range, icons outside the window."""
    w, h = lay.window
    if not (100 <= w <= 8192 and 100 <= h <= 8192):
        raise LayoutError(f"window {w}x{h} is outside 100..8192 points")
    if not (16 <= lay.icon_size <= 512):
        raise LayoutError(f"icon size {lay.icon_size} is outside 16..512")
    if not (10 <= lay.text_size <= 16):
        raise LayoutError(f"label size {lay.text_size} is outside Finder's 10..16")
    if not all(0 <= v <= 16384 for v in lay.origin):
        raise LayoutError(f"window origin {lay.origin} is outside 0..16384")
    names = [n.lower() for n, _, _ in lay.items]
    if len(set(names)) != len(names):
        raise LayoutError("two items share a name (Finder compares names without case)")
    for name, x, y in lay.items:
        if not name or name in (".", "..") or "/" in name or "\0" in name or len(name) > 255:
            raise LayoutError(f"item name {name!r} is not a plain file name")
        if not (0 <= x <= w and 0 <= y <= h):
            raise LayoutError(f"{name} at ({x},{y}) is outside the {w}x{h} window")


def records(lay):
    """Every record of the layout, sorted as Finder sorts them: name without case, then code."""
    check_layout(lay)
    recs = window_records(lay)
    for name, x, y in lay.items:
        recs.append((name, b"Iloc", b"blob", struct.pack(">IIII", x, y, 0xFFFFFFFF, 0xFFFF0000)))
    return sorted(recs, key=lambda r: (r[0].lower(), r[1]))


def encode_record(rec):
    """One B-tree record: the name (count of UTF-16 units, UTF-16BE), code, type and value."""
    name, code, kind, value = rec
    u = name.encode("utf-16-be")
    head = struct.pack(">I", len(u) // 2) + u + code + kind
    if kind == b"blob":
        return head + struct.pack(">I", len(value)) + value
    if kind == b"long":
        return head + struct.pack(">I", value)
    if kind == b"type":
        return head + value
    raise LayoutError(f"no encoding for type {kind!r}")


def free_blocks(used, off=0, log=SPACE_LOG):
    """The buddy system's free blocks (offset, log2 size) when the blocks in `used` are taken."""
    if (off, log) in used:
        return []
    end = off + (1 << log)
    if not any(o < end and off < o + (1 << lg) for o, lg in used):
        return [(off, log)]
    half = 1 << (log - 1)
    return free_blocks(used, off, log - 1) + free_blocks(used, off + half, log - 1)


def ds_store(lay):
    """The bytes of the `.DS_Store` file for the layout `lay`."""
    recs = records(lay)
    leaf = struct.pack(">II", 0, len(recs)) + b"".join(encode_record(r) for r in recs)
    if len(leaf) > PAGE:
        raise LayoutError(f"the records take {len(leaf)} bytes, more than one {PAGE}-byte leaf")
    blocks = sorted([ROOT_BLOCK, DSDB_BLOCK, LEAF_BLOCK])
    dsdb = struct.pack(">IIIII", LEAF_BLOCK[0], 0, len(recs), 1, PAGE)
    root = struct.pack(">II", len(blocks), 0)
    addrs = [off | log for _, off, log in blocks]
    root += b"".join(struct.pack(">I", a) for a in addrs + [0] * (256 - len(addrs)))
    root += struct.pack(">I", 1) + bytes([4]) + b"DSDB" + struct.pack(">I", DSDB_BLOCK[0])
    used = {HEADER_SPAN} | {(off, log) for _, off, log in blocks}
    free = free_blocks(used)
    for log in range(32):
        offs = sorted(o for o, lg in free if lg == log)
        root += struct.pack(">I", len(offs)) + b"".join(struct.pack(">I", o) for o in offs)
    body = bytearray(LEAF_BLOCK[1] + (1 << LEAF_BLOCK[2]))
    _, roff, rlog = ROOT_BLOCK
    body[0:32] = b"Bud1" + struct.pack(">III", roff, 1 << rlog, roff) + bytes(16)
    for (off, log), data in (((roff, rlog), root), (DSDB_BLOCK[1:], dsdb), (LEAF_BLOCK[1:], leaf)):
        if len(data) > (1 << log):
            raise LayoutError(f"block at {off:#x} overflows its {1 << log} bytes")
        body[off:off + len(data)] = data
    out = struct.pack(">I", 1) + bytes(body)
    if FORBIDDEN in out or FORBIDDEN.decode().encode("utf-16-be") in out:
        raise LayoutError("the layout would record a path under /Users/")
    return out


def write_file(path, data):
    """Write `data` to `path` without following a symbolic link there."""
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o644)
    with os.fdopen(fd, "wb") as f:
        f.write(data)


def pair(text, sep, what):
    """Two integers from `text` split at `sep` (`640x400`, `170,168`)."""
    try:
        a, b = text.split(sep)
        return int(a), int(b)
    except ValueError:
        raise argparse.ArgumentTypeError(f"{what} {text!r}: expected two integers") from None


def item(text):
    """An `--item NAME=X,Y` argument as (name, x, y)."""
    name, eq, xy = text.rpartition("=")
    if not eq:
        raise argparse.ArgumentTypeError(f"item {text!r}: expected NAME=X,Y")
    return (name,) + pair(xy, ",", "item position")


def main(argv=None):
    """The command line: write the layout to the mounted volume (or `--out`)."""
    ap = argparse.ArgumentParser(description="Write the disk image's .DS_Store window layout.")
    ap.add_argument("--volume", help="the mounted image's root (inputs of the background alias)")
    ap.add_argument("--out", help="the file to write (default VOLUME/.DS_Store)")
    ap.add_argument("--name", default="IDEiL", help="the volume name (default IDEiL)")
    ap.add_argument("--window", required=True, type=lambda s: pair(s, "x", "window"),
                    help="the window's content size WxH in points")
    ap.add_argument("--origin", default=(200, 120), type=lambda s: pair(s, ",", "origin"),
                    help="the window's top-left corner X,Y on the screen (default 200,120)")
    ap.add_argument("--icon-size", type=int, required=True)
    ap.add_argument("--text-size", type=int, required=True)
    ap.add_argument("--item", action="append", type=item, default=[], required=True,
                    help="NAME=X,Y: an item's icon centre in the window (repeat)")
    ap.add_argument("--background", help="the picture's path from the volume's root")
    ap.add_argument("--alias-mount",
                    help="the mount path the alias records (default /Volumes/NAME)")
    a = ap.parse_args(argv)
    try:
        if a.background and not a.volume:
            raise LayoutError("--background needs --volume (the alias's inputs come from it)")
        if not (a.out or a.volume):
            raise LayoutError("give --volume or --out")
        bg = alias_target(a.volume, a.background, a.name, a.alias_mount) if a.background else None
        lay = Layout(window=a.window, origin=a.origin, icon_size=a.icon_size,
                     text_size=a.text_size, items=a.item, background=bg)
        out = a.out or os.path.join(a.volume, ".DS_Store")
        data = ds_store(lay)
        write_file(out, data)
    except (LayoutError, OSError) as e:
        print(f"dmg-layout: {e}", file=sys.stderr)
        return 1
    print(f"dmg-layout: wrote {out} ({len(data)} bytes, {len(records(lay))} records)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
