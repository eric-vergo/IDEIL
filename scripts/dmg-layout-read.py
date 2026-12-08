#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""Read a disk image's `.DS_Store` window layout back and check it against the expected design.

The independent reader of what `scripts/dmg-layout.py` writes: it shares no code with the writer,
parses the file from its bytes (the buddy allocator, the directory, the B-tree with any depth, the
records, the binary property lists, the classic alias of the background picture) and reports what
it finds. Every read is bounds-checked: a file that is truncated, oversized (more than 1 MiB) or
inconsistent is rejected with `StoreError`, never with another exception. A test and build tool;
nothing of it ships inside the app.

Python because it is byte parsing with `struct` and `plistlib` from the standard library, with no
build step; the writer and its test (`tests/build/dmg_layout_test.py`) are Python too.

The checks (`problems`): the magic numbers, the header's two root-block offsets and the size
matching the root block's address, the directory entry `DSDB`, the free lists and the taken blocks
tiling the allocator's 2^31 bytes exactly, the record count, the records in Finder's order (name
without case, then code), each icon position, the window's size and bars, the icon view's options,
the alias's fields (and, with `--volume`, its CNIDs against the mounted image), and no `/Users/`
anywhere in the file.

Usage:

    /usr/bin/python3 -I -S scripts/dmg-layout-read.py FILE                    # print what the file holds
    /usr/bin/python3 -I -S scripts/dmg-layout-read.py FILE --window 640x400 --icon-size 128 --text-size 14 \\
        --item IDEiL.app=170,168 --item Applications=470,168 \\
        --background .background/background.tiff [--volume MOUNT]  # check; exit 1 on a problem

Exit status: 0 the file reads (and passes the checks given), 1 a check failed, 2 unreadable.
"""

import argparse
import json
import os
import plistlib
import re
import struct
import sys

MAX_BYTES = 1 << 20
MAX_BLOCKS = 4096
MAX_RECORDS = 65536
MAX_DEPTH = 16
FORBIDDEN = "/Users/"
FIXED_SIZES = {b"bool": 1, b"long": 4, b"shor": 4, b"type": 4, b"comp": 8, b"dutc": 8}


class StoreError(Exception):
    """The bytes are not a readable `.DS_Store` (truncated, oversized, out of range, cyclic)."""


class Bytes:
    """A bounds-checked big-endian view of a byte string from a start offset."""

    def __init__(self, data, pos=0, end=None):
        """A view of `data` from `pos` to `end` (default its end)."""
        self.data, self.pos = data, pos
        self.end = len(data) if end is None else end
        if not 0 <= pos <= self.end <= len(data):
            raise StoreError(f"range {pos}..{self.end} is outside the {len(data)} bytes")

    def take(self, n):
        """The next `n` bytes; StoreError when fewer remain."""
        if n < 0 or self.pos + n > self.end:
            raise StoreError(f"{n} bytes wanted at {self.pos}, only {self.end - self.pos} left")
        b = self.data[self.pos:self.pos + n]
        self.pos += n
        return b

    def unpack(self, fmt):
        """The next values of struct format `fmt` (big-endian)."""
        return struct.unpack(">" + fmt, self.take(struct.calcsize(">" + fmt)))

    def u32(self):
        """The next unsigned 32-bit integer."""
        return self.unpack("I")[0]


def read_allocator(data):
    """The header, the block addresses, the directory and the free lists of the buddy allocator."""
    if len(data) > MAX_BYTES:
        raise StoreError(f"{len(data)} bytes is more than the {MAX_BYTES} a layout file may have")
    c = Bytes(data)
    lead, magic, off1, size, off2 = c.unpack("I4sIII")
    if lead != 1 or magic != b"Bud1":
        raise StoreError(f"bad magic {lead:#x} {magic!r}")
    if off1 != off2:
        raise StoreError(f"the header's root offsets differ: {off1:#x} and {off2:#x}")
    r = Bytes(data, 4 + off1, 4 + off1 + size) if 4 + off1 + size <= len(data) else None
    if r is None:
        raise StoreError(f"root block {off1:#x}+{size} is past the end ({len(data)} bytes)")
    count, _ = r.unpack("II")
    if count > MAX_BLOCKS:
        raise StoreError(f"{count} blocks is more than {MAX_BLOCKS}")
    slots = (count + 255) // 256 * 256
    addrs = [r.u32() for _ in range(slots)][:count]
    toc = {}
    entries = r.u32()
    if entries > MAX_BLOCKS:
        raise StoreError(f"{entries} directory entries")
    for _ in range(entries):
        n = r.unpack("B")[0]
        key = r.take(n).decode("latin-1")  # before the value: Python evaluates the right side first
        toc[key] = r.u32()
    free = {}
    for lg in range(32):
        n = r.u32()
        if n > MAX_BLOCKS:
            raise StoreError(f"free list {lg} has {n} entries")
        free[lg] = [r.u32() for _ in range(n)]
    blocks = [(a & ~0x1F, a & 0x1F) for a in addrs]
    return {"root": (off1, size), "blocks": blocks, "toc": toc, "free": free}


def block(data, alloc, i):
    """The bytes of block number `i` (a view bounded by the block and the file)."""
    if not 0 <= i < len(alloc["blocks"]):
        raise StoreError(f"block {i} does not exist ({len(alloc['blocks'])} blocks)")
    off, lg = alloc["blocks"][i]
    end = 4 + off + (1 << lg)
    if end > len(data):
        raise StoreError(f"block {i} at {off:#x} (2^{lg} bytes) is past the end of the file")
    return Bytes(data, 4 + off, end)


def read_record(c):
    """One B-tree record (name, code, type, raw value) from the view `c`."""
    units = c.u32()
    if units > 1024:
        raise StoreError(f"a record name of {units} UTF-16 units")
    try:
        name = c.take(2 * units).decode("utf-16-be")
    except UnicodeDecodeError:
        raise StoreError("a record name is not UTF-16") from None
    code, kind = c.take(4), c.take(4)
    if kind in FIXED_SIZES:
        value = c.take(FIXED_SIZES[kind])
    elif kind == b"blob":
        value = c.take(c.u32())
    elif kind == b"ustr":
        value = c.take(2 * c.u32())
    else:
        raise StoreError(f"record {name!r} {code!r} has unknown type {kind!r}")
    return name, code, kind, value


def read_tree(data, alloc):
    """The DSDB header and every record in the B-tree's order (in-order over any depth)."""
    if "DSDB" not in alloc["toc"]:
        raise StoreError("no DSDB entry in the directory")
    root, levels, nrec, nodes, page = block(data, alloc, alloc["toc"]["DSDB"]).unpack("IIIII")
    if levels > MAX_DEPTH:
        raise StoreError(f"{levels} B-tree levels")
    out, seen = [], set()

    def node(i, depth):
        """Append the records of node `i` and its children to `out`, guarding depth and cycles."""
        if i in seen or depth > levels:
            raise StoreError(f"node {i} repeats or lies deeper than the {levels} levels")
        seen.add(i)
        c = block(data, alloc, i)
        last, count = c.unpack("II")
        if count > MAX_RECORDS or len(out) + count > MAX_RECORDS:
            raise StoreError(f"node {i} claims {count} records")
        for _ in range(count):
            if last:
                node(c.u32(), depth + 1)
            out.append(read_record(c))
        if last:
            node(last, depth + 1)

    node(root, 0)
    if len(out) != nrec or len(seen) != nodes:
        raise StoreError(f"DSDB says {nrec} records in {nodes} nodes; the tree has "
                         f"{len(out)} in {len(seen)}")
    return {"root": root, "levels": levels, "records": nrec, "nodes": nodes, "page": page}, out


def read_alias(raw):
    """The fields of a classic version-2 alias record, with its tags by number."""
    c = Bytes(raw)
    _, length, version, kind = c.unpack("4sHHH")
    if length != len(raw):
        raise StoreError(f"alias length field {length}, record {len(raw)} bytes")
    vlen = c.unpack("B")[0]
    vol = c.take(27)[:vlen]
    vdate, fs, disk, parent = c.unpack("I2sHI")
    flen = c.unpack("B")[0]
    fname = c.take(63)[:flen]
    cnid, fdate, ftype, creator, lfrom, lto, attrs, fsid = c.unpack("II4s4shhIH")
    c.take(10)
    tags = {}
    while True:
        code, n = c.unpack("HH")
        if code == 0xFFFF:
            break
        tags[code] = c.take(n)
        c.take(n % 2)
    if c.pos != len(raw):
        raise StoreError("bytes after the alias's end tag")
    return {"version": version, "kind": kind, "volume": vol.decode("mac_roman"),
            "volume_date": vdate, "fs": fs, "disk": disk, "parent_cnid": parent,
            "file": fname.decode("mac_roman"), "file_cnid": cnid, "file_date": fdate,
            "levels": (lfrom, lto), "tags": tags}


def utf16_tag(b):
    """A Unicode alias tag (count of UTF-16 units, then UTF-16BE) as a string."""
    c = Bytes(b)
    n = c.unpack("H")[0]
    try:
        return c.take(2 * n).decode("utf-16-be")
    except UnicodeDecodeError:
        raise StoreError("an alias Unicode tag is not UTF-16") from None


def plist(raw, what):
    """A binary property list as a dictionary; StoreError when it does not parse."""
    try:
        d = plistlib.loads(raw)
    except Exception as e:  # plistlib raises several types on malformed input
        raise StoreError(f"{what}: not a property list ({type(e).__name__})") from None
    if not isinstance(d, dict):
        raise StoreError(f"{what}: not a dictionary")
    if not all(isinstance(k, str) for k in d):
        raise StoreError(f"{what}: a key that is not a string")
    return d


def jsonable(v, depth=0):
    """A property-list value as JSON can hold it: bytes as hex, keys as strings, other values that
    JSON has no form for as their text; nesting deeper than `MAX_DEPTH` is cut."""
    if depth > MAX_DEPTH:
        return "..."
    if isinstance(v, dict):
        return {str(k): jsonable(x, depth + 1) for k, x in v.items()}
    if isinstance(v, (list, tuple)):
        return [jsonable(x, depth + 1) for x in v]
    if isinstance(v, bytes):
        return v.hex()
    if v is None or isinstance(v, (bool, int, float, str)):
        return v
    return str(v)


def read_store(data):
    """Everything the file holds: allocator, DSDB, records, decoded window and alias."""
    alloc = read_allocator(data)
    dsdb, recs = read_tree(data, alloc)
    store = {"alloc": alloc, "dsdb": dsdb, "records": recs, "iloc": {}, "window": {}}
    for name, code, kind, value in recs:
        if code == b"Iloc" and kind == b"blob" and len(value) == 16:
            store["iloc"][name] = struct.unpack(">II8s", value)
        elif name == "." and code in (b"bwsp", b"icvp"):
            # the window's two property lists: a blob each, any other type is a damaged file
            if kind != b"blob":
                raise StoreError(f"record . {code!r} has type {kind!r}, not blob")
            store["window"][code.decode("latin-1")] = plist(value, code.decode("latin-1"))
        elif name == ".":
            store["window"][code.decode("latin-1")] = (kind.decode("latin-1"), value)
    icvp = store["window"].get("icvp", {})
    if isinstance(icvp.get("backgroundImageAlias"), bytes):
        store["alias"] = read_alias(icvp["backgroundImageAlias"])
    return store


def tiling_problems(alloc):
    """The taken blocks, the header and the free blocks must tile the 2^31-byte space exactly."""
    spans = [(0, 5)] + list(alloc["blocks"])
    spans += [(o, lg) for lg, offs in alloc["free"].items() for o in offs]
    out, pos = [], 0
    for off, lg in sorted(spans):
        if off % (1 << lg):
            out.append(f"block {off:#x} is not aligned to its 2^{lg} bytes")
        if off != pos:
            out.append(f"allocator space {'overlaps' if off < pos else 'has a gap'} at {off:#x}")
        pos = max(pos, off + (1 << lg))
    if pos != 1 << 31:
        out.append(f"allocator space ends at {pos:#x}, not 2^31")
    root_off, root_size = alloc["root"]
    if not alloc["blocks"] or alloc["blocks"][0] != (root_off, root_size.bit_length() - 1) \
            or root_size & (root_size - 1):
        out.append("block 0 is not the root block the header names")
    return out


def bounds(text):
    """WindowBounds `{{x, y}, {w, h}}` as four integers, or None (also for a value that is not
    a string: the property list is the file's, any type may stand there)."""
    if not isinstance(text, str):
        return None
    m = re.fullmatch(r"\{\{(-?\d+), (-?\d+)\}, \{(\d+), (\d+)\}\}", text)
    return tuple(int(g) for g in m.groups()) if m else None


def alias_problems(alias, exp):
    """The alias's fields against the expected volume name, picture path and mounted volume."""
    out, t = [], alias["tags"]
    rel = "/" + exp["background"].strip("/")
    parts = [p for p in rel.split("/") if p]
    want = {"version": 2, "kind": 0, "volume": exp["name"], "fs": b"H+", "file": parts[-1],
            "levels": (-1, -1)}
    out += [f"alias {k} is {alias[k]!r}, expected {v!r}" for k, v in want.items() if alias[k] != v]
    texts = {2: exp["name"] + ":" + ":\0".join(parts), 18: rel}
    for code, v in texts.items():
        if t.get(code, b"").decode("mac_roman") != v:
            out.append(f"alias tag {code} is {t.get(code)!r}, expected {v!r}")
    for code, v in ((14, parts[-1]), (15, exp["name"])):
        if code not in t or utf16_tag(t[code]) != v:
            out.append(f"alias Unicode tag {code} is not {v!r}")
    mount = t.get(19, b"").decode("utf-8", "replace")
    if not mount.startswith("/") or FORBIDDEN in mount + "/":
        out.append(f"alias mount path {mount!r} is not a plain non-home path")
    if not alias["volume_date"] or not alias["file_date"]:
        out.append("alias dates are zero")
    if exp.get("volume"):
        full = os.path.join(exp["volume"], *parts)
        chain = [os.stat(os.path.join(exp["volume"], *parts[:k])).st_ino
                 for k in range(len(parts) - 1, 0, -1)]
        path = t.get(1, b"")
        got = [int.from_bytes(path[i:i + 4], "big") for i in range(0, len(path) - 3, 4)]
        if alias["file_cnid"] != os.stat(full).st_ino:
            out.append(f"alias file CNID {alias['file_cnid']} is not the picture's")
        if alias["parent_cnid"] != os.stat(os.path.dirname(full)).st_ino:
            out.append("alias parent CNID is not the picture's folder")
        if got != chain:
            out.append(f"alias CNID path {got} is not the folders' {chain}")
    return out


def same(a, b):
    """Equal values of the same kind (`True` is not taken for 1, nor 1 for `True`)."""
    return a == b and isinstance(a, bool) == isinstance(b, bool)


def problems(data, exp):
    """Every way `data` differs from the expected layout `exp` (an empty list when it matches)."""
    store = read_store(data)
    out = tiling_problems(store["alloc"])
    if FORBIDDEN.encode() in data or FORBIDDEN.encode("utf-16-be") in data:
        out.append("the file contains /Users/")
    keys = [(n.casefold(), c) for n, c, _, _ in store["records"]]
    out += [f"records out of Finder's order at {keys[i]}" for i in range(1, len(keys))
            if not keys[i - 1] < keys[i]]
    if store["dsdb"]["page"] != 0x1000:
        out.append(f"page size {store['dsdb']['page']:#x}")
    if exp.get("items") is not None:
        want = {n: (x, y) for n, x, y in exp["items"]}
        got = {n: v[:2] for n, v in store["iloc"].items()}
        if got != want:
            out.append(f"icon positions {got}, expected {want}")
        out += [f"Iloc {n} tail {v[2].hex()}" for n, v in store["iloc"].items()
                if v[2] != b"\xff" * 6 + b"\0\0"]
    w = store["window"]
    if exp.get("window"):
        bwsp = w.get("bwsp", {})
        b = bounds(bwsp.get("WindowBounds"))
        if not b or b[2:] != tuple(exp["window"]) or (exp.get("origin") and b[:2] != exp["origin"]):
            out.append(f"WindowBounds {bwsp.get('WindowBounds')!r}")
        out += [f"{k} is not off" for k in ("ShowToolbar", "ShowSidebar", "ShowStatusBar",
                                             "ShowPathbar") if bwsp.get(k) is not False]
        if w.get("icvl") != ("type", b"icnv"):
            out.append(f"icvl is {w.get('icvl')!r}")
        if w.get("vSrn") != ("long", struct.pack(">I", 1)):
            out.append(f"vSrn is {w.get('vSrn')!r}")
        icvp = w.get("icvp", {})
        want = {"viewOptionsVersion": 1, "iconSize": exp["icon_size"],
                "textSize": exp["text_size"], "labelOnBottom": True, "arrangeBy": "none",
                "backgroundType": 2 if exp.get("background") else 0}
        out += [f"icvp {k} is {icvp.get(k)!r}, expected {v!r}" for k, v in want.items()
                if not same(icvp.get(k), v)]
    if exp.get("background"):
        if "alias" not in store:
            out.append("no background alias")
        else:
            out += alias_problems(store["alias"], exp)
    return out


def summary(store):
    """A JSON-friendly digest of what the file holds."""
    alias = store.get("alias")
    if alias:
        alias = dict(alias, fs=alias["fs"].decode("latin-1"),
                     tags={k: v.hex() for k, v in alias["tags"].items()})
    window = {k: jsonable(v) for k, v in store["window"].items()}
    return {"blocks": store["alloc"]["blocks"], "dsdb": store["dsdb"],
            "records": [[n, c.decode("latin-1"), k.decode("latin-1")]
                        for n, c, k, _ in store["records"]],
            "iloc": {n: list(v[:2]) for n, v in store["iloc"].items()}, "window": window,
            "alias": alias}


def pair(text, sep):
    """Two integers from `text` split at `sep`."""
    try:
        a, b = text.split(sep)
        return int(a), int(b)
    except ValueError:
        raise argparse.ArgumentTypeError(f"{text!r}: expected two integers") from None


def item(text):
    """An `--item NAME=X,Y` argument as (name, x, y)."""
    name, eq, xy = text.rpartition("=")
    if not eq:
        raise argparse.ArgumentTypeError(f"{text!r}: expected NAME=X,Y")
    return (name,) + pair(xy, ",")


def main(argv=None):
    """The command line: print the file's digest, or check it against the expected layout."""
    ap = argparse.ArgumentParser(description="Read back and check a disk image's .DS_Store.")
    ap.add_argument("file")
    ap.add_argument("--window", type=lambda s: pair(s, "x"))
    ap.add_argument("--origin", type=lambda s: pair(s, ","))
    ap.add_argument("--icon-size", type=int, default=128)
    ap.add_argument("--text-size", type=int, default=14)
    ap.add_argument("--item", action="append", type=item)
    ap.add_argument("--background")
    ap.add_argument("--name", default="IDEiL")
    ap.add_argument("--volume", help="the mounted image (checks the alias's CNIDs)")
    a = ap.parse_args(argv)
    try:
        with open(a.file, "rb") as f:
            data = f.read(MAX_BYTES + 1)
        if not (a.window or a.item or a.background):
            print(json.dumps(summary(read_store(data)), indent=1, default=str))
            return 0
        found = problems(data, {"window": a.window, "origin": a.origin, "items": a.item,
                                "icon_size": a.icon_size, "text_size": a.text_size,
                                "background": a.background, "name": a.name, "volume": a.volume})
    except (StoreError, OSError) as e:
        print(f"dmg-layout-read: {a.file}: unreadable: {e}", file=sys.stderr)
        return 2
    for p in found:
        print(f"dmg-layout-read: FAIL {p}")
    print(f"dmg-layout-read: {a.file}: {'PASS' if not found else f'{len(found)} problems'}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
