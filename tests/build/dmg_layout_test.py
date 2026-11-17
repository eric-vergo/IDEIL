#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The disk image's window layout: `scripts/dmg-layout.py` writes it, `scripts/dmg-layout-read.py`
reads it back.

The writer's output is written to a scratch folder under /tmp and read back by the independent
reader, which must find the magic numbers, the matching root-block offsets, an allocator space
tiled exactly, the records in Finder's order, each icon position, the window's size and bars, the
icon view's options and the background alias's fields, and no `/Users/` anywhere. Planted faults
(a moved icon, a wrong size, records out of order, a wrong alias) must each be reported; the writer
must refuse bad geometry and a home path. Hostile input (every truncation, an oversized file,
crafted counts and cycles, thousands of seeded random mutations) must be rejected with the reader's
own error, never another exception. Last, on macOS, a small scratch HFS+ image is created and
attached under /tmp with `-nobrowse -noautoopen` (no Finder window opens, nothing is scripted), the
writer runs against it, the reader checks the alias's CNIDs against the mounted files, and the
image is detached and deleted.

Python because the writer and reader are Python; a test tool, nothing of it ships.

Usage: python3 -I tests/build/dmg_layout_test.py [--no-image]
"""

import contextlib
import importlib.util
import io
import os
import plistlib
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WRITER = os.path.join(ROOT, "scripts", "dmg-layout.py")
READER = os.path.join(ROOT, "scripts", "dmg-layout-read.py")


def load(name, path):
    """Load a script whose file name has a hyphen as a module."""
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


W = load("dmg_layout", WRITER)
R = load("dmg_layout_read", READER)
ITEMS = [("IDEiL.app", 170, 168), ("Applications", 470, 168)]
BG = ".background/background.tiff"
CASES = []


def case(fn):
    """Register a test case (run in the order defined)."""
    CASES.append(fn)
    return fn


def target(**kw):
    """A background alias target with fixed, plausible values (no image needed)."""
    d = dict(volume_name="IDEiL", volume_created=1763000000.0, folder_name=".background",
             parent_cnid=18, file_name="background.tiff", file_cnid=19,
             file_created=1763000100.5, posix_path="/" + BG, mount_path="/Volumes/IDEiL",
             folder_cnids=[18])
    d.update(kw)
    return W.AliasTarget(**d)


def layout(**kw):
    """The Blueprint design's layout (content 640x400, icons 128, labels 14), with overrides."""
    d = dict(window=(640, 400), origin=(200, 120), icon_size=128, text_size=14, items=ITEMS,
             background=target())
    d.update(kw)
    return W.Layout(**d)


def expect(**kw):
    """The reader's expectations for the Blueprint layout, with overrides."""
    d = dict(window=(640, 400), origin=(200, 120), items=ITEMS, icon_size=128, text_size=14,
             background=BG, name="IDEiL", volume=None)
    d.update(kw)
    return d


def check(cond, what):
    """Fail the current case with `what` unless `cond`."""
    if not cond:
        raise AssertionError(what)


@case
def readback():
    """The Blueprint layout reads back with every field as written."""
    data = W.ds_store(layout())
    scratch = tempfile.mkdtemp(prefix="dmg-layout-test-", dir="/tmp")
    try:
        path = os.path.join(scratch, ".DS_Store")
        W.write_file(path, data)
        with open(path, "rb") as f:
            data = f.read()
    finally:
        shutil.rmtree(scratch)
    check(data[:8] == b"\0\0\0\1Bud1", f"magic {data[:8]!r}")
    off1, size, off2 = struct.unpack(">III", data[8:20])
    check(off1 == off2 == 0x800 and size == 0x800, f"root offsets {off1:#x} {size} {off2:#x}")
    check(len(data) == 4 + 0x2000, f"file size {len(data)}")
    s = R.read_store(data)
    check(s["alloc"]["blocks"][0] == (off1, 11), "block 0 is not the root block")
    check(s["alloc"]["toc"] == {"DSDB": 1}, f"directory {s['alloc']['toc']}")
    check(R.tiling_problems(s["alloc"]) == [], f"tiling {R.tiling_problems(s['alloc'])}")
    check(s["dsdb"] == {"root": 2, "levels": 0, "records": 6, "nodes": 1, "page": 0x1000},
          f"DSDB {s['dsdb']}")
    order = [(n, c.decode()) for n, c, _, _ in s["records"]]
    check(order == [(".", "bwsp"), (".", "icvl"), (".", "icvp"), (".", "vSrn"),
                    ("Applications", "Iloc"), ("IDEiL.app", "Iloc")], f"order {order}")
    check({n: v[:2] for n, v in s["iloc"].items()} == {"IDEiL.app": (170, 168),
                                                      "Applications": (470, 168)}, "Iloc")
    bwsp, icvp = s["window"]["bwsp"], s["window"]["icvp"]
    check(bwsp["WindowBounds"] == "{{200, 120}, {640, 400}}", bwsp["WindowBounds"])
    for k in ("ShowToolbar", "ShowSidebar", "ShowStatusBar", "ShowPathbar"):
        check(bwsp[k] is False, f"{k} {bwsp[k]!r}")
    want = {"iconSize": 128.0, "textSize": 14.0, "labelOnBottom": True, "arrangeBy": "none",
            "backgroundType": 2, "viewOptionsVersion": 1}
    check(all(icvp[k] == v for k, v in want.items()), f"icvp {icvp}")
    check(s["window"]["icvl"] == ("type", b"icnv") and s["window"]["vSrn"] == ("long", b"\0\0\0\1"),
          "icvl / vSrn")
    a = s["alias"]
    check((a["version"], a["kind"], a["volume"], a["fs"], a["file"]) ==
          (2, 0, "IDEiL", b"H+", "background.tiff"), f"alias head {a}")
    check((a["parent_cnid"], a["file_cnid"]) == (18, 19), "alias CNIDs")
    local = time.localtime(1763000000).tm_gmtoff
    check(a["volume_date"] == 1763000000 + local + W.HFS_EPOCH, "alias volume date")
    check(a["file_date"] == 1763000100 + local + W.HFS_EPOCH, "alias file date")
    check(a["disk"] == 5, "alias disk type")
    t = a["tags"]
    check(t[2] == b"IDEiL:.background:\0background.tiff", f"Carbon path {t[2]!r}")
    check(t[18] == b"/.background/background.tiff" and t[19] == b"/Volumes/IDEiL", "POSIX paths")
    check(t[0] == b".background" and t[1] == struct.pack(">I", 18), "folder name / CNID path")
    check(R.utf16_tag(t[14]) == "background.tiff" and R.utf16_tag(t[15]) == "IDEiL", "Unicode")
    check(struct.unpack(">Q", t[17])[0] == round((1763000100.5 + W.HFS_EPOCH) * 65536), "hi-res")
    check(b"/Users/" not in data and "/Users/".encode("utf-16-be") not in data, "/Users/")
    check(R.problems(data, expect()) == [], f"problems {R.problems(data, expect())}")


@case
def deterministic():
    """The same layout gives the same bytes."""
    check(W.ds_store(layout()) == W.ds_store(layout()), "two writes differ")


@case
def no_background():
    """Without a picture: no alias, background type 0, and the checks still pass."""
    data = W.ds_store(layout(background=None))
    s = R.read_store(data)
    check("alias" not in s and s["window"]["icvp"]["backgroundType"] == 0, "background")
    check(R.problems(data, expect(background=None)) == [], "problems")


@case
def finder_order():
    """Names sort without case, then by code; the reader catches records out of order."""
    items = [("zeta", 10, 10), ("Alpha", 20, 20), ("beta.app", 30, 30), ("ALPHA2", 40, 40),
             ("_x", 50, 50)]
    data = W.ds_store(layout(items=items))
    names = [n for n, c, _, _ in R.read_store(data)["records"] if c == b"Iloc"]
    check(names == ["_x", "Alpha", "ALPHA2", "beta.app", "zeta"], f"order {names}")
    check(R.problems(data, expect(items=items)) == [], "problems")
    sort = W.records
    W.records = lambda lay: list(reversed(sort(lay)))
    try:
        bad = W.ds_store(layout())
    finally:
        W.records = sort
    check(any("order" in p for p in R.problems(bad, expect())), "unsorted records not reported")


@case
def planted_faults():
    """A moved icon, another size, other label size or another alias is reported."""
    data = W.ds_store(layout())
    plants = {
        "icon moved": expect(items=[("IDEiL.app", 171, 168), ("Applications", 470, 168)]),
        "window size": expect(window=(640, 428)),
        "window origin": expect(origin=(0, 0)),
        "label size": expect(text_size=13),
        "icon size": expect(icon_size=96),
        "volume name": expect(name="Other"),
        "picture path": expect(background=".background/background.png"),
    }
    for what, exp in plants.items():
        check(R.problems(data, exp) != [], f"{what} not reported")
    other = W.ds_store(layout(background=target(volume_name="Other")))
    check(R.problems(other, expect()) != [], "alias volume not reported")
    home = data.replace(b"/Volumes/IDEiL", b"/Users/abc/xyz")
    found = R.problems(home, expect())
    check(any("/Users/" in p for p in found), f"home path not reported: {found}")


@case
def writer_refuses():
    """The writer refuses a home path, icons outside the window and out-of-range sizes."""
    bad = {
        "home mount": layout(background=target(mount_path="/Users/someone/mnt")),
        "outside": layout(items=[("IDEiL.app", 700, 168)]),
        "label size": layout(text_size=20),
        "icon size": layout(icon_size=8),
        "same name": layout(items=[("a.app", 1, 1), ("A.app", 2, 2)]),
        "slash": layout(items=[("a/b", 1, 1)]),
        "long volume": layout(background=target(volume_name="V" * 28)),
        "not Mac Roman": layout(background=target(file_name="一.tiff")),
    }
    for what, lay in bad.items():
        try:
            W.ds_store(lay)
        except W.LayoutError:
            continue
        raise AssertionError(f"{what}: written")


def rejects(data, what):
    """`data` is rejected with StoreError (any other exception fails the case)."""
    try:
        R.problems(data, expect())
    except R.StoreError:
        return
    raise AssertionError(f"{what}: accepted")


@case
def truncated():
    """Every truncation of a good file is rejected with the reader's error."""
    data = W.ds_store(layout())
    for n in range(len(data)):
        rejects(data[:n], f"{n} bytes")


@case
def oversized():
    """A file over 1 MiB is rejected, by the library and by the command line (exit 2)."""
    data = W.ds_store(layout())
    rejects(data + bytes(R.MAX_BYTES), "oversized")
    scratch = tempfile.mkdtemp(prefix="dmg-layout-big-", dir="/tmp")
    try:
        path = os.path.join(scratch, "big")
        with open(path, "wb") as f:
            f.write(data + bytes(R.MAX_BYTES))
        p = subprocess.run([sys.executable, "-I", "-B", READER, path, "--window", "640x400"],
                           capture_output=True, text=True)
        check(p.returncode == 2 and "Traceback" not in p.stderr, f"exit {p.returncode} {p.stderr}")
    finally:
        shutil.rmtree(scratch)


def patched(data, off, fmt, *values):
    """`data` with struct `fmt` values written at file offset `off`."""
    b = bytearray(data)
    struct.pack_into(">" + fmt, b, off, *values)
    return bytes(b)


def store_of(recs):
    """The writer's file holding exactly the records `recs` (name, code, type, value), in that
    order and of any shape: the writer's own encoding, with its record list replaced."""
    orig = W.records
    W.records = lambda lay: recs
    try:
        return W.ds_store(layout())
    finally:
        W.records = orig


def bytes_key_plist():
    """A binary property list whose one dictionary key is bytes (plistlib reads it back so),
    made by renaming the key's string object in a list's encoding."""
    data = bytearray(plistlib.dumps({"KEYK": "v"}, fmt=plistlib.FMT_BINARY))
    at = data.find(b"\x54KEYK")  # an ASCII string of four characters: marker 0x54
    data[at] = 0x44  # the same four bytes as data
    return bytes(data)


SCRATCH = tempfile.mkdtemp(prefix="dmg-layout-status-", dir="/tmp")


def status(data, checked=True):
    """The reader's command-line exit status on `data` (with the Blueprint checks, or printing the
    digest), run in this process so that any other exception surfaces as a failure of the case;
    its output is swallowed. The promise: 0, 1 or 2 and nothing else."""
    path = os.path.join(SCRATCH, "store")
    with open(path, "wb") as f:
        f.write(data)
    args = [path]
    if checked:
        args += ["--window", "640x400", "--origin", "200,120", "--item", "IDEiL.app=170,168",
                 "--item", "Applications=470,168", "--background", BG]
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        code = R.main(args)
    check(code in (0, 1, 2), f"exit status {code}")
    return code


@case
def wrong_shapes():
    """Records and property-list values of the wrong type end in the reader's own statuses: the
    window's records of a type other than blob are unreadable (2, the reviewer's file: `vSrn long`
    renamed `icvp`), odd values inside the property lists are problems (1), never a traceback."""
    good = W.records(layout())
    bwsp = W.bplist({"WindowBounds": "{{200, 120}, {640, 400}}", "ShowToolbar": False})
    shapes = {
        "icvp long": ([(".", b"icvp", b"long", 1)], 2),
        "bwsp type": ([(".", b"bwsp", b"type", b"icnv")], 2),
        "icvp renamed from vSrn": ([r if r[1] != b"vSrn" else (".", b"icvp", b"long", 1)
                                    for r in good if r[1] != b"icvp"], 2),
        "WindowBounds a number": ([(".", b"bwsp", b"blob", W.bplist({"WindowBounds": 5}))], 1),
        "WindowBounds bytes": ([(".", b"bwsp", b"blob", W.bplist({"WindowBounds": b"x"}))], 1),
        "WindowBounds a list": ([(".", b"bwsp", b"blob", W.bplist({"WindowBounds": [1]}))], 1),
        "alias a string": ([(".", b"bwsp", b"blob", bwsp), (".", b"icvp", b"blob",
                            W.bplist({"backgroundImageAlias": "x", "iconSize": "big"}))], 1),
        "icvp an array": ([(".", b"icvp", b"blob",
                            plistlib.dumps([1, 2], fmt=plistlib.FMT_BINARY))], 2),
        "bwsp a bytes key": ([(".", b"bwsp", b"blob", bytes_key_plist())], 2),
    }
    for what, (recs, want) in shapes.items():
        data = store_of(recs)
        got = status(data)
        check(got == want, f"{what}: exit {got}, expected {want}")
        check(status(data, checked=False) in (0, 2), f"{what}: digest")
    # the reviewer's file through a separate interpreter: exit 2 and no traceback
    path = os.path.join(SCRATCH, "renamed")
    with open(path, "wb") as f:
        f.write(store_of(shapes["icvp renamed from vSrn"][0]))
    p = subprocess.run([sys.executable, "-I", "-B", READER, path, "--window", "640x400"],
                       capture_output=True, text=True)
    check(p.returncode == 2 and "Traceback" not in p.stderr, f"exit {p.returncode} {p.stderr}")


@case
def crafted():
    """Crafted counts, offsets, cycles and lengths are rejected."""
    data = W.ds_store(layout())
    root, dsdb, leaf = 4 + 0x800, 4 + 0x20, 4 + 0x1000
    plants = {
        "bad magic": patched(data, 4, "4s", b"Bud2"),
        "offsets differ": patched(data, 16, "I", 0x1000),
        "root past end": patched(data, 8, "III", 0x7FFFF000, 0x800, 0x7FFFF000),
        "block count": patched(data, root, "I", 0xFFFFFFFF),
        "block past end": patched(data, root + 16, "I", 0x7FFFF00C),
        "directory count": patched(data, root + 8 + 1024, "I", 0x7FFFFFFF),
        "no DSDB": patched(data, root + 8 + 1024 + 5, "4s", b"XXXX"),
        "node cycle": patched(patched(data, dsdb + 4, "I", 1), leaf, "I", 2),
        "levels": patched(data, dsdb + 4, "I", 1000),
        "record count": patched(data, leaf + 4, "I", 0x7FFFFFFF),
        "DSDB count": patched(data, dsdb + 8, "I", 7),
        "name length": patched(data, leaf + 8, "I", 0x7FFFFFFF),
        "blob length": patched(data, leaf + 8 + 4 + 2 + 8, "I", 0x7FFFFFFF),
        "type": patched(data, leaf + 8 + 4 + 2 + 4, "4s", b"zzzz"),
    }
    for what, bad in plants.items():
        rejects(bad, what)
        check(status(bad) == 2, f"{what}: exit status")
    alias_at = data.find(b"IDEiL") - 4 - 2 - 2 - 2 - 1  # the alias record's start
    check(alias_at > 0, "alias not found")
    rejects(patched(data, alias_at + 4, "H", 9999), "alias length")
    # a window record retyped in place: the vSrn record's code made icvp (its long stays)
    at = data.find(b"vSrnlong")
    check(at > 0, "vSrn not found")
    retyped = patched(data, at, "4s", b"icvp")
    rejects(retyped, "icvp of type long")
    check(status(retyped) == 2, "icvp of type long: exit status")


def record_fields(data):
    """The file offsets of each record's code and type in the writer's single leaf."""
    c, out = 4 + 0x1000 + 8, []
    for _ in range(struct.unpack_from(">I", data, 4 + 0x1000 + 4)[0]):
        units = struct.unpack_from(">I", data, c)[0]
        code_at = c + 4 + 2 * units
        kind = data[code_at + 4:code_at + 8]
        out.append((code_at, code_at + 4))
        c = code_at + 8 + (4 + struct.unpack_from(">I", data, code_at + 8)[0]
                           if kind == b"blob" else R.FIXED_SIZES.get(kind, 0))
    return out


CODES = [b"bwsp", b"icvp", b"vSrn", b"icvl", b"Iloc", b"zzzz"]
KINDS = [b"blob", b"long", b"type", b"bool", b"shor", b"comp", b"dutc", b"ustr", b"zzzz"]


@case
def fuzz():
    """Thousands of seeded random mutations: problems or the reader's error, nothing else."""
    data = W.ds_store(layout())
    hot = [(0, 36), (4 + 0x20, 4 + 0x40), (4 + 0x800, 4 + 0x800 + 1300),
           (4 + 0x1000, 4 + 0x1000 + 1200)]
    fields = record_fields(data)
    rng = random.Random(20261113)
    for i in range(4000):
        b = bytearray(data)
        for _ in range(rng.randint(1, 6)):
            lo, hi = rng.choice(hot)
            b[rng.randrange(lo, hi)] = rng.randrange(256)
        if i % 3 == 0:
            # a record renamed or retyped: the window's records under another type, and others
            code_at, kind_at = rng.choice(fields)
            if rng.randrange(2):
                b[code_at:code_at + 4] = rng.choice(CODES)
            if rng.randrange(2):
                b[kind_at:kind_at + 4] = rng.choice(KINDS)
        if i % 5 == 0:
            b = b[:rng.randrange(len(b))]
        try:
            R.problems(bytes(b), expect())
            R.summary(R.read_store(bytes(b)))
        except R.StoreError:
            pass
        if i % 4 == 0:  # the command line's statuses: 0, 1 or 2, never a traceback
            status(bytes(b))
            status(bytes(b), checked=False)


def os_alias(path):
    """macOS's own alias record of `path` (the Alias Manager's FSNewAliasFromPath, through
    ctypes; no Finder involved), or None where the call is missing."""
    import ctypes
    try:
        cs = ctypes.CDLL("/System/Library/Frameworks/CoreServices.framework/CoreServices")
        new, size, dispose = cs.FSNewAliasFromPath, cs.GetHandleSize, cs.DisposeHandle
    except (OSError, AttributeError):
        return None
    handle, isdir = ctypes.c_void_p(), ctypes.c_ubyte()
    new.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint32,
                    ctypes.POINTER(ctypes.c_void_p), ctypes.POINTER(ctypes.c_ubyte)]
    size.argtypes, size.restype = [ctypes.c_void_p], ctypes.c_long
    dispose.argtypes = [ctypes.c_void_p]
    if new(None, path.encode(), 0, ctypes.byref(handle), ctypes.byref(isdir)) != 0:
        return None
    try:
        ptr = ctypes.cast(handle, ctypes.POINTER(ctypes.c_void_p))[0]
        return ctypes.string_at(ptr, size(handle))
    finally:
        dispose(handle)


def same_as_macos(ours, theirs, mnt):
    """Our alias matches macOS's field for field and tag for tag, but for the mount path (ours
    `/Volumes/IDEiL`) and the alias of the image file itself, which ours leaves out."""
    check(ours[6:150] == theirs[6:150],
          f"header differs: {ours[6:150].hex()} {theirs[6:150].hex()}")
    a, b = R.read_alias(ours)["tags"], R.read_alias(theirs)["tags"]
    check(list(a) == [k for k in b if k != 20], f"tag order {list(a)} vs {list(b)}")
    for k in a:
        if k != 19:
            check(a[k] == b[k], f"tag {k}: {a[k]!r} vs {b[k]!r}")
    check(a[19] == b"/Volumes/IDEiL" and b[19] == os.path.realpath(mnt).encode(), "mount paths")


def hdiutil(*args):
    """Run hdiutil quietly; the CompletedProcess."""
    return subprocess.run(["/usr/bin/hdiutil", *args], capture_output=True, text=True)


@case
def image():
    """On a scratch HFS+ image mounted under /tmp (never in Finder): write, then check the CNIDs."""
    if "--no-image" in sys.argv or not os.path.exists("/usr/bin/hdiutil"):
        print("   (skipped: no image)")
        return
    work = tempfile.mkdtemp(prefix="dmg-layout-img-", dir="/tmp")
    img, mnt = os.path.join(work, "scratch.dmg"), os.path.join(work, "mnt")
    os.mkdir(mnt)
    p = hdiutil("create", "-quiet", "-size", "4m", "-fs", "HFS+", "-volname", "IDEiL", img)
    check(p.returncode == 0, f"hdiutil create: {p.stderr}")
    p = hdiutil("attach", "-quiet", "-nobrowse", "-noautoopen", "-noverify",
                "-mountpoint", mnt, img)
    check(p.returncode == 0, f"hdiutil attach: {p.stderr}")
    try:
        os.mkdir(os.path.join(mnt, ".background"))
        with open(os.path.join(mnt, BG), "wb") as f:
            f.write(b"II*\0" + bytes(60))
        os.symlink("/Applications", os.path.join(mnt, "Applications"))
        args = ["--window", "640x400", "--icon-size", "128", "--text-size", "14",
                "--item", "IDEiL.app=170,168", "--item", "Applications=470,168",
                "--background", BG]
        p = subprocess.run([sys.executable, "-I", "-B", WRITER, "--volume", mnt, *args],
                           capture_output=True, text=True)
        check(p.returncode == 0, f"writer: {p.stdout}{p.stderr}")
        p = subprocess.run([sys.executable, "-I", "-B", READER, os.path.join(mnt, ".DS_Store"),
                            "--volume", mnt, "--origin", "200,120", *args],
                           capture_output=True, text=True)
        check(p.returncode == 0 and "PASS" in p.stdout, f"reader: {p.stdout}{p.stderr}")
        with open(os.path.join(mnt, ".DS_Store"), "rb") as f:
            data = f.read()
        check(mnt.encode() not in data and b"/Users/" not in data, "a machine path in the file")
        a = R.read_store(data)["alias"]
        check(a["volume_date"] == W.hfs_local_seconds(os.stat(mnt).st_birthtime), "volume date")
        check(a["file_cnid"] == os.stat(os.path.join(mnt, BG)).st_ino, "file CNID")
        ours = R.read_store(data)["window"]["icvp"]["backgroundImageAlias"]
        theirs = os_alias(os.path.join(mnt, BG))
        if theirs is None:
            print("   (no comparison: FSNewAliasFromPath is not available)")
        else:
            same_as_macos(ours, theirs, mnt)
    finally:
        p = hdiutil("detach", "-quiet", mnt)
        if p.returncode != 0:
            p = hdiutil("detach", "-quiet", "-force", mnt)
        if p.returncode == 0:
            shutil.rmtree(work)
        else:
            print(f"   left mounted, detach failed: {mnt}: {p.stderr}")


def main():
    """Run every case; exit 1 when any fails."""
    failed = 0
    for fn in CASES:
        try:
            fn()
            print(f"ok   {fn.__name__}")
        except Exception as e:  # report every failure kind, then go on
            failed += 1
            print(f"FAIL: {fn.__name__}: {type(e).__name__}: {e}")
    shutil.rmtree(SCRATCH, ignore_errors=True)
    print(f"dmg-layout test: {len(CASES) - failed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
