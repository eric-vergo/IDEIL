#!/usr/bin/env python3
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
"""The release's trusted handling of untrusted bytes: phase A's output tree, the strings read from
the repository, the bundle's description and the signature policy (docs/design/proofs-package.md,
"The release in three phases"). Run as `/usr/bin/python3 -I -S`; it reads no environment variable.

    release-data.py take SRC DEST MANIFEST     phase A's output SRC into the private copy DEST
    release-data.py check DIR MANIFEST         DIR is exactly what MANIFEST lists
    release-data.py digest MANIFEST PATH KIND  the sha256 (KIND sha256) or normalised (normal) digest
    release-data.py final APP --seal SEAL --manifest M --sign IDENTITY [--editor FILE]
    release-data.py identity-html FILE|DIR ID [--manifest M --prefix P]
    release-data.py srclinks MANUAL REF [--manifest M --prefix P]
    release-data.py version FILE | toolchain FILE | identity TEXT
    release-data.py sealed-version VERSION-FILE VERSION
    release-data.py plist COMMITTED OUT --version V --identity ID
    release-data.py entitlements PROGRAM OUT
    release-data.py tools TRUSTED-BASE SCRIPT...
    release-data.py remove ROOT NAME           ROOT/NAME removed through folder descriptors
    release-data.py selftest

Every value that comes from the repository or from phase A is hostile bytes here: a name, a file's
contents, a count, a size, a path. None reaches a shell, a `sed` or `perl` program text, an option
position or a path join without a containment check.

* `take` walks SRC through folder descriptors (`openat` with `O_NOFOLLOW | O_DIRECTORY`, so no
  symbolic link is followed even if one is swapped in during the walk) and accepts only a tree in
  which every entry is a regular file or a folder (no link, FIFO, socket or device), no entry has
  the setuid, setgid or sticky bit, no file has more than one hard link, every name is made of
  `NAME_CHARS` (ASCII letters, digits, `.`, `_`, `-`, `@` and `,`: the honest manual, the
  Reference, the icon set and the fonts need no other; a name may start with `-` or `.`, as the
  manual's `-verso-data` and the Reference's `.fingerprint` do, and no path from this tree ever
  reaches an option position: every consumer joins it under an absolute folder), no name is `.`
  or `..` or longer than 200 bytes, no path is longer than 1024 bytes or deeper than 32 folders,
  and the totals stay under `MAX_ENTRIES` entries and `MAX_BYTES` bytes. It copies each file's
  bytes into DEST (new files, `O_EXCL | O_NOFOLLOW`, mode 0644 or 0755 by the file's user execute bit;
  no extended attribute is copied, so the copy carries none), hashing the bytes it copies, and
  writes MANIFEST: JSON with every folder and, for every file, its SHA-256, its size, its execute
  bit and, for a Mach-O file, its normalised SHA-256 (`build-manifest.py`'s `file_entry`). Then it
  walks SRC again and fails when SRC no longer matches (an entry added or changed during the copy).
* `check` walks DIR the same way and requires exactly MANIFEST's folders and files, each with its
  digest and execute bit.
* `final` is the comparison of the final verification on a bundle: every Mach-O file of APP (and
  the editor beside it) against SEAL's normalised digest of its sealed file (`PROGRAMS`; the
  generator against MANIFEST's), any other Mach-O file a fault; each program's signature in its
  exact form (`SIGNING`: the code directory's flags and the entitlements, for the signing identity
  IDENTITY); the files copied unchanged from phase A (`logo.png`, `file-icons.bin`, the Reference,
  the fonts) against MANIFEST; no symbolic link anywhere in APP.
* `identity-html` and `srclinks` rewrite, by exact byte replacement, one FILE, or the `.html`
  files under DIR: with `--manifest`, only the files the phase-A manifest lists under the prefix
  P, each addressed by its manifest path under DIR; without, every `.html` file of DIR's tree,
  which must have the form `take` requires (a published site's copy); never a file under the
  manual's `Proved-Properties/` (in any letter case), which the release writes itself. They replace the
  identity between `<!--ideil-identity-->` and `<!--/ideil-identity-->`, and the manual's Source
  address `<repository>/blob/main` (from its `ideil-source-url` meta tag, which must have the form
  `SOURCE_URL`) followed by `"`, `/` or `#`, which becomes `<repository>/blob/<commit>`.
* `version`, `toolchain` and `identity` print a value only when it has its exact form (`VERSION`,
  `TOOLCHAIN`, `IDENTITY`); `sealed-version` prints the version the sealed build compiled (its
  verdict's `version.txt`) only when it equals VERSION, the literal `version` read; `plist` writes the bundle's `Info.plist` from `INFO_PLIST`, a fixed key
  set, with the two version keys and `IDEiLBuildIdentity` filled in, after checking that the
  committed `mac/Info.plist` holds exactly that key set (so no launch setting such as
  `LSEnvironment` can come from the commit); `entitlements` writes the entitlements a program is
  signed with.
* `remove` removes ROOT/NAME (phase A's tree, the private copy, the self-check's copy: the
  release's clean-up) through folder descriptors (`remove_entry`): no link is followed, no entry
  on another device is entered, each folder's user flags and mode are changed only through its
  own descriptor, and an entry that cannot be removed is named and left.
* `tools` lists the commands that the given phase-C scripts run (a bash script's command words; a
  Python script's `subprocess.run([...])` and `run([...])` programs) and fails on one named without
  an absolute path or not on the trusted base's tool list (its `#tool <path>` lines), and on every
  form that `form_problems`, `shell_state_problems`, `arith_problems`, `anchor_problems`,
  `git_problems`, `awk_problems` and `python_problems` refuse. It is a pattern check over the
  scripts' own forms, not a parser of bash or Python: a form it does not know can pass it (its
  self-test lists such forms); what a release runs is fixed by the trusted-base digest and review.

Exit status: 0 when all is well, 1 on a problem (each printed), 2 on bad usage.
Python, not Lean: it runs in the release's trusted phases, before any IDEiL program of the release
may run, as the system's Python with no site packages and no environment.
"""
import ctypes
import hashlib
import importlib.util
import json
import os
import plistlib
import re
import stat
import struct
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = "ideil-phase-a/2"
NAME_CHARS = frozenset("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-@,")
MAX_NAME, MAX_PATH, MAX_DEPTH = 200, 1024, 32
MAX_ENTRIES, MAX_BYTES = 100_000, 4 << 30
VERSION = re.compile(r"[0-9]+(\.[0-9]+){1,3}(-[0-9A-Za-z.]+)?\Z")
MAX_VERSION = 40
TOOLCHAIN = re.compile(r"leanprover/lean4:v([0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?)\Z")
IDENTITY = re.compile(r"(?P<version>[^ ]+) \(commit [0-9a-f]{12}(-dirty)?, source [0-9a-f]{12}"
                      r"(, inputs [0-9a-f]{12})?, Lean [0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?, "
                      r"[0-9]{4}-[0-9]{2}-[0-9]{2}\)\Z")
SOURCE_URL = re.compile(r"https://github\.com/[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}/blob/main\Z")
MARK_OPEN, MARK_CLOSE = b"<!--ideil-identity-->", b"<!--/ideil-identity-->"
CHAPTER = "Proved-Properties"
# The programs of the bundle and the sealed file each is (compared with SEAL's normalised digest).
PROGRAMS = {"Contents/MacOS/IDEiL": ".lake/build/bin/ideil-gui-product",
            "Contents/MacOS/ideil-engine": ".lake/build/bin/ideil-engine",
            "Contents/MacOS/ideil-engine-rt": ".lake/build/bin/ideil-engine-rt",
            "Contents/Frameworks/libideil_engine.dylib": ".lake/build/lib/libideil_engine.dylib"}
EDITOR = ".lake/build/bin/ideil-product"
GENERATOR = "Contents/Frameworks/libideil_vbp.dylib"
# The signature each program carries (the release's signing step and the final verification):
# the code directory's flags besides `adhoc` (which an ad hoc signature adds), and the
# entitlements. The executables run with the hardened runtime, so the dynamic loader ignores every
# DYLD_* variable; the engine, its shared-runtime launcher and the terminal editor (which holds the
# engine) load the Lean toolchain's libraries, IDEiL's engine library, the generator library and
# Lake's plugins, none signed by a team of IDEiL's, so library validation is off for them; the GUI
# loads only system frameworks and keeps it. No program may be debugged (no get-task-allow), take
# DYLD_* variables or map writable code.
RUNTIME = 0x10000
NO_LV = {"com.apple.security.cs.disable-library-validation": True}
SIGNING = {"Contents/MacOS/IDEiL": (RUNTIME, {}),
           "Contents/MacOS/ideil-engine": (RUNTIME, NO_LV),
           "Contents/MacOS/ideil-engine-rt": (RUNTIME, NO_LV),
           "Contents/Frameworks/libideil_engine.dylib": (0, {}),
           GENERATOR: (0, {}),
           "ideil": (RUNTIME, NO_LV)}
# The bundle's Info.plist: every key IDEiL.app has, and nothing from the commit but the version
# (checked by VERSION) and the build identity (checked by IDENTITY).
INFO_PLIST = {
    "CFBundleName": "IDEiL", "CFBundleDisplayName": "IDEiL",
    "CFBundleIdentifier": "io.github.eric-vergo.ideil",
    "CFBundleVersion": "@VERSION@", "CFBundleShortVersionString": "@VERSION@",
    "CFBundlePackageType": "APPL", "CFBundleSignature": "????", "CFBundleExecutable": "IDEiL",
    "CFBundleIconFile": "IDEiL.icns", "CFBundleInfoDictionaryVersion": "6.0",
    "CFBundleDevelopmentRegion": "en", "LSMinimumSystemVersion": "26.0",
    "LSArchitecturePriority": ["arm64"],
    "LSApplicationCategoryType": "public.app-category.developer-tools",
    "NSPrincipalClass": "NSApplication", "NSHighResolutionCapable": True,
    "NSSupportsAutomaticGraphicsSwitching": True,
    "NSHumanReadableCopyright": "Released under the Apache License 2.0",
    "CFBundleDocumentTypes": [
        {"CFBundleTypeName": "Lean source file", "CFBundleTypeRole": "Editor",
         "LSHandlerRank": "Alternate", "LSItemContentTypes": ["org.leanprover.lean-source"]},
        {"CFBundleTypeName": "Folder", "CFBundleTypeRole": "Viewer",
         "LSHandlerRank": "Alternate", "LSItemContentTypes": ["public.folder"]}],
    "UTExportedTypeDeclarations": [
        {"UTTypeIdentifier": "org.leanprover.lean-source",
         "UTTypeDescription": "Lean source file", "UTTypeConformsTo": ["public.source-code"],
         "UTTypeTagSpecification": {"public.filename-extension": ["lean"]}}],
    "NSAppTransportSecurity": {"NSAllowsLocalNetworking": True}}
# The shell's builtins and keywords that the `tools` check does not take for programs.
SHELL_WORDS = frozenset("""
. : [ [[ ]] alias bg break builtin case cd command continue declare do done echo elif else esac
exec exit export false fg fi for function getopts hash if in local printf pwd read readonly
return select set shift source test then time trap true type typeset ulimit umask unalias unset
until wait while { } ! ( ) mapfile let caller compgen complete disown enable help history jobs
kill logout popd pushd shopt suspend times dirs
""".split())


def _bm():
    """build-manifest.py, loaded from its path beside this script (no search path is read)."""
    spec = importlib.util.spec_from_file_location("build_manifest", os.path.join(HERE, "build-manifest.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


BM = _bm()


class Refused(Exception):
    """A tree, a value or a file that the release refuses; the message says why."""


def name_fault(name):
    """Why a name of phase A's tree is refused (None when it is accepted)."""
    if name in (".", ".."):
        return "the name . or .."
    if len(name.encode("utf-8", "surrogateescape")) > MAX_NAME:
        return f"a name longer than {MAX_NAME} bytes"
    bad = sorted({c for c in name if c not in NAME_CHARS})
    if bad:
        return "a name with the characters " + ", ".join(repr(c) for c in bad[:5])
    return None


def walk(root, visit_file, visit_dir=None):
    """Walk the tree at root through folder descriptors; refuse it (Refused) unless it has the form
    the module docstring states. visit_file(rel, dir_fd, name, st) and visit_dir(rel) are called
    for each accepted entry, in sorted order; visit_file opens the file itself (relative to
    dir_fd, O_NOFOLLOW). Returns (entries, bytes)."""
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    count, total = 0, 0
    stack = [("", fd, 0)]
    try:
        while stack:
            rel, dfd, depth = stack.pop()
            try:
                names = sorted(os.listdir(dfd))
                subdirs = []
                for name in names:
                    path = f"{rel}{name}"
                    why = name_fault(name)
                    if why:
                        raise Refused(f"{path!r}: {why}")
                    if len(path.encode()) > MAX_PATH:
                        raise Refused(f"{path[:80]!r}...: a path longer than {MAX_PATH} bytes")
                    count += 1
                    if count > MAX_ENTRIES:
                        raise Refused(f"more than {MAX_ENTRIES} entries")
                    st = os.stat(name, dir_fd=dfd, follow_symlinks=False)
                    if st.st_mode & 0o7000:
                        raise Refused(f"{path}: a setuid, setgid or sticky bit")
                    if stat.S_ISDIR(st.st_mode):
                        if depth + 1 > MAX_DEPTH:
                            raise Refused(f"{path}: deeper than {MAX_DEPTH} folders")
                        subdirs.append((path, name, st))
                    elif stat.S_ISREG(st.st_mode):
                        if st.st_nlink != 1:
                            raise Refused(f"{path}: {st.st_nlink} hard links")
                        total += st.st_size
                        if total > MAX_BYTES:
                            raise Refused(f"more than {MAX_BYTES} bytes")
                        visit_file(path, dfd, name, st)
                    else:
                        kind = ("a symbolic link" if stat.S_ISLNK(st.st_mode) else "a FIFO"
                                if stat.S_ISFIFO(st.st_mode) else "a socket" if stat.S_ISSOCK(st.st_mode)
                                else "a device")
                        raise Refused(f"{path}: {kind}, not a file or a folder")
                for path, name, st in reversed(subdirs):
                    cfd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=dfd)
                    cst = os.fstat(cfd)
                    if (cst.st_ino, cst.st_dev) != (st.st_ino, st.st_dev):
                        os.close(cfd)
                        raise Refused(f"{path}: changed while it was read")
                    if visit_dir:
                        visit_dir(path)
                    stack.append((path + "/", cfd, depth + 1))
            finally:
                os.close(dfd)
    except BaseException:
        for _, d, _ in stack:
            try:
                os.close(d)
            except OSError:
                pass
        raise
    return count, total


def read_file(dfd, name, st, path):
    """The bytes of the regular file name in folder dfd, opened without following a link; the file
    must be the one st describes and have its size."""
    fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW, dir_fd=dfd)
    try:
        fst = os.fstat(fd)
        if (fst.st_ino, fst.st_dev) != (st.st_ino, st.st_dev) or not stat.S_ISREG(fst.st_mode):
            raise Refused(f"{path}: changed while it was read")
        chunks, n = [], 0
        while True:
            b = os.read(fd, 1 << 20)
            if not b:
                break
            n += len(b)
            if n > st.st_size:
                raise Refused(f"{path}: grew while it was read")
            chunks.append(b)
        if n != st.st_size:
            raise Refused(f"{path}: changed size while it was read")
        return b"".join(chunks)
    finally:
        os.close(fd)


def entry_of(data, st):
    """The manifest's entry for a file with bytes data and status st."""
    e = {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data),
         "exec": bool(st.st_mode & 0o100), "normal": None}
    try:
        is_macho = BM.macho_load_commands(data) is not None
    except ValueError as err:
        raise Refused(f"a Mach-O file the release does not take: {err}") from None
    if is_macho:
        e["normal"] = BM.file_entry_bytes(data)["sha256"]
    return e


def scan(root):
    """The manifest document of the tree at root (walk's form; nothing is copied)."""
    files, dirs = {}, []

    def visit(path, dfd, name, st):
        """Record one file."""
        try:
            files[path] = entry_of(read_file(dfd, name, st, path), st)
        except Refused as e:
            raise Refused(f"{path}: {e}") from None
    walk(root, visit, dirs.append)
    return {"schema": SCHEMA, "dirs": sorted(dirs, key=str.encode),
            "files": {k: files[k] for k in sorted(files, key=str.encode)}}


def write_new(dest_fd, path, data, executable):
    """data into a new file at path under the folder descriptor dest_fd: each folder on the way is
    made there (mkdirat) and opened without following a link; the file is created new."""
    parts = path.split("/")
    fd = os.dup(dest_fd)
    try:
        for part in parts[:-1]:
            try:
                os.mkdir(part, 0o755, dir_fd=fd)
            except FileExistsError:
                pass
            nfd = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = nfd
        out = os.open(parts[-1], os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW,
                      0o755 if executable else 0o644, dir_fd=fd)
        with os.fdopen(out, "wb") as f:
            f.write(data)
    finally:
        os.close(fd)


def take(src, dest, manifest):
    """The `take` command: copy phase A's tree src into the new folder dest, write the manifest."""
    if os.path.lexists(dest):
        raise Refused(f"{dest} exists")
    os.mkdir(dest, 0o700)
    dfd = os.open(dest, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    files, dirs = {}, []
    try:
        def visit(path, sfd, name, st):
            """Copy one file, hashing the bytes copied."""
            data = read_file(sfd, name, st, path)
            try:
                files[path] = entry_of(data, st)
            except Refused as e:
                raise Refused(f"{path}: {e}") from None
            write_new(dfd, path, data, files[path]["exec"])

        def visit_dir(path):
            """Record and make one folder."""
            dirs.append(path)
            write_dir(dfd, path)
        count, total = walk(src, visit, visit_dir)
    finally:
        os.close(dfd)
    doc = {"schema": SCHEMA, "dirs": sorted(dirs, key=str.encode),
           "files": {k: files[k] for k in sorted(files, key=str.encode)}}
    with open(manifest, "x", encoding="ascii") as f:
        f.write(json.dumps(doc, indent=1, sort_keys=True, ensure_ascii=True) + "\n")
    again = compare(scan(src), doc)
    if again:
        raise Refused("phase A's tree changed while it was copied: " + "; ".join(again[:5]))
    return count, total


def write_dir(dest_fd, path):
    """Make the folder path under dest_fd (its parents first), following no link."""
    fd = os.dup(dest_fd)
    try:
        for part in path.split("/"):
            try:
                os.mkdir(part, 0o755, dir_fd=fd)
            except FileExistsError:
                pass
            nfd = os.open(part, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=fd)
            os.close(fd)
            fd = nfd
    finally:
        os.close(fd)


USER_FLAGS = 0x0000FFFF


def clear_user_flags(fd, st):
    """Clear the user flags (`uchg`, `uappnd`, ...) of the entry open at fd (st its status) with
    fchflags(2) on the descriptor, so no path is followed; the system flags stay."""
    if st.st_flags & USER_FLAGS:
        libc = ctypes.CDLL(None, use_errno=True)
        if libc.fchflags(fd, ctypes.c_uint(st.st_flags & ~USER_FLAGS)) != 0:
            raise OSError(ctypes.get_errno(), "fchflags")


def remove_entry(parent_fd, name, dev, probs, rel):
    """Remove the entry name of the folder open at parent_fd, through folder descriptors only: a
    folder is opened with `O_NOFOLLOW | O_DIRECTORY`, checked to be the entry that was looked at and
    on the device dev, its user flags cleared and its mode made 0700 by its descriptor
    (fchflags, fchmod), its entries removed first (unlinkat, never following a link: a link is
    unlinked itself), then removed (rmdir relative to its parent). An entry on another device or
    one that changes while it is removed is left, and each such entry or failed removal is a line
    of probs (rel names it); nothing is retried another way."""
    try:
        st = os.stat(name, dir_fd=parent_fd, follow_symlinks=False)
    except FileNotFoundError:
        return
    if st.st_dev != dev:
        probs.append(f"{rel}: on another device; left")
        return
    if stat.S_ISDIR(st.st_mode):
        try:
            fd = os.open(name, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW, dir_fd=parent_fd)
        except OSError as e:
            probs.append(f"{rel}: not opened as a folder ({e.strerror}); left")
            return
        try:
            fst = os.fstat(fd)
            if (fst.st_dev, fst.st_ino) != (st.st_dev, st.st_ino):
                probs.append(f"{rel}: changed while it was removed; left")
                return
            clear_user_flags(fd, fst)
            os.fchmod(fd, 0o700)
            for n in os.listdir(fd):
                remove_entry(fd, n, dev, probs, f"{rel}/{n}")
        except OSError as e:
            probs.append(f"{rel}: {e.strerror or e}; left")
            return
        finally:
            os.close(fd)
        try:
            os.rmdir(name, dir_fd=parent_fd)
        except OSError as e:
            probs.append(f"{rel}: not removed ({e.strerror}); left")
        return
    try:
        os.unlink(name, dir_fd=parent_fd)
        return
    except PermissionError:
        pass
    except OSError as e:
        probs.append(f"{rel}: not removed ({e.strerror}); left")
        return
    if not (stat.S_ISREG(st.st_mode) or stat.S_ISFIFO(st.st_mode)):
        probs.append(f"{rel}: not removed (its flags); left")
        return
    try:
        fd = os.open(name, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=parent_fd)
        try:
            fst = os.fstat(fd)
            if (fst.st_dev, fst.st_ino) == (st.st_dev, st.st_ino):
                clear_user_flags(fd, fst)
        finally:
            os.close(fd)
        os.unlink(name, dir_fd=parent_fd)
    except OSError as e:
        probs.append(f"{rel}: not removed ({e.strerror}); left")


def remove(root, name):
    """The `remove` command: remove ROOT/NAME (`remove_entry`, staying on ROOT's device); the
    problems, none when it is gone."""
    probs = []
    if "/" in name or name in ("", ".", ".."):
        return [f"{name!r}: not one name"]
    rfd = os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        remove_entry(rfd, name, os.fstat(rfd).st_dev, probs, name)
    finally:
        os.close(rfd)
    return probs


def load_manifest(path):
    """The phase-A manifest at path, checked for its form (Refused otherwise)."""
    with open(path, encoding="ascii") as f:
        doc = json.load(f)
    if not isinstance(doc, dict) or doc.get("schema") != SCHEMA or not isinstance(doc.get("files"), dict) \
            or not isinstance(doc.get("dirs"), list):
        raise Refused(f"{path}: not a phase-A manifest")
    for p in list(doc["files"]) + doc["dirs"]:
        if not isinstance(p, str) or any(name_fault(n) for n in p.split("/")):
            raise Refused(f"{path}: a path of another form: {p!r}")
    return doc


def compare(now, want):
    """Lines for each difference between two manifest documents (none when equal)."""
    out = []
    for d in sorted(set(now["dirs"]) ^ set(want["dirs"]), key=str.encode):
        out.append(("not in the phase-A manifest: " if d in now["dirs"] else "missing: ") + d + "/")
    for p in sorted(set(now["files"]) | set(want["files"]), key=str.encode):
        a, b = now["files"].get(p), want["files"].get(p)
        if b is None:
            out.append(f"not in the phase-A manifest: {p}")
        elif a is None:
            out.append(f"missing: {p}")
        elif (a["sha256"], a["exec"]) != (b["sha256"], b["exec"]):
            out.append(f"not the phase-A digest: {p}")
    return out


def read_seal(path):
    """SEAL's `file` and `normal` lines as {(kind, path): digest}; a path listed twice for one kind
    is refused."""
    out = {}
    with open(path, "rb") as f:
        for line in f.read().split(b"\n"):
            parts = line.split(b" ")
            if len(parts) < 3 or parts[0] not in (b"file", b"normal"):
                continue
            key = (parts[0].decode(), b" ".join(parts[2:]).decode("utf-8", "surrogateescape").lstrip(" "))
            if key in out:
                raise Refused(f"SEAL lists {key[1]!r} twice")
            out[key] = parts[1].decode("ascii", "replace")
    return out


def signing_policy(sign, rel):
    """(flags, entitlements) a program at bundle path rel must carry when signed with identity sign
    (`-`: ad hoc, which adds the adhoc flag)."""
    flags, ents = SIGNING[rel]
    return flags | (0x2 if sign == "-" else 0), ents


def signature_problems(data, sign, rel):
    """What is wrong with the signature of the program rel (bytes data) for SIGNING."""
    try:
        flags, ents = BM.signature_info(data)
    except ValueError as e:
        return [f"{rel}: its signature: {e}"]
    want_flags, want_ents = signing_policy(sign, rel)
    out = []
    if flags != want_flags:
        out.append(f"{rel}: signed with the flags {BM.flag_names(flags)}, not {BM.flag_names(want_flags)}")
    if ents != want_ents:
        out.append(f"{rel}: signed with the entitlements {sorted(ents)}, not {sorted(want_ents)}")
    return out


def final(app, seal, manifest, sign, editor):
    """The `final` command's problems (see the module docstring)."""
    sealed = read_seal(seal)
    man = load_manifest(manifest)
    out = []
    for d, ds, fs in os.walk(app):
        for n in ds + fs:
            p = os.path.join(d, n)
            rel = os.path.relpath(p, app)
            st = os.lstat(p)
            if stat.S_ISLNK(st.st_mode) or not (stat.S_ISREG(st.st_mode) or stat.S_ISDIR(st.st_mode)):
                out.append(f"{rel}: not a file or a folder")
                continue
            if not stat.S_ISREG(st.st_mode):
                continue
            with open(p, "rb") as f:
                head = f.read(4)
            magic = struct.unpack(">I", head)[0] if len(head) == 4 else 0
            if magic not in (0xCFFAEDFE, 0xCEFAEDFE, 0xFEEDFACF, 0xFEEDFACE) + BM.FAT_MAGICS:
                continue
            with open(p, "rb") as f:
                data = f.read()
            if rel in PROGRAMS:
                want = sealed.get(("normal", PROGRAMS[rel]))
            elif rel == GENERATOR:
                want = (man["files"].get("libideil_vbp.dylib") or {}).get("normal")
            else:
                out.append(f"{rel}: a Mach-O file the bundle may not hold")
                continue
            try:
                got = BM.file_entry_bytes(data)["sha256"]
            except ValueError as e:
                out.append(f"{rel}: {e}")
                continue
            if not want or got != want:
                out.append(f"{rel}: not the checked program (normalised digest)")
            out += signature_problems(data, sign, rel)
    for rel in PROGRAMS:
        if not os.path.isfile(os.path.join(app, rel)):
            out.append(f"{rel}: missing")
    if editor:
        with open(editor, "rb") as f:
            data = f.read()
        try:
            got = BM.file_entry_bytes(data)["sha256"]
        except ValueError as e:
            got = None
            out.append(f"{os.path.basename(editor)}: {e}")
        if got is not None and got != sealed.get(("normal", EDITOR)):
            out.append(f"{os.path.basename(editor)}: not the checked terminal editor (normalised digest)")
        out += signature_problems(data, sign, "ideil")
    res = os.path.join(app, "Contents", "Resources")
    for rel, e in man["files"].items():
        if rel in ("logo.png", "file-icons.bin") or rel.startswith(("books/", "fonts/")):
            p = os.path.join(res, rel)
            if not os.path.isfile(p) or os.path.islink(p) or BM.sha256_file(p) != e["sha256"]:
                out.append(f"Resources/{rel}: not as the phase-A manifest lists it")
    return out


def rewrite_listed(top, manifest, prefix, fn):
    """Apply fn(bytes) -> bytes to each .html file under top: with a manifest, only the manifest's
    files under prefix, each at top/<path without prefix>; without one (None), every .html file
    of top's tree, which must have walk's form. Files are read and written without following a
    link; returns the number of files changed."""
    if manifest:
        rels = [r[len(prefix):] for r in load_manifest(manifest)["files"] if r.startswith(prefix)]
    else:
        rels = list(scan(top)["files"])
    # the Proved Properties chapter is written by the release itself (scripts/proved-pages.py),
    # never one of phase A's pages, and nothing is put into it
    rels = [r for r in rels if r.split("/", 1)[0].lower() != CHAPTER.lower()]
    return sum(rewrite_file(os.path.join(top, r), fn) for r in rels if r.endswith(".html"))


def rewrite_file(p, fn):
    """Apply fn to the bytes of the regular file p (opened without following a link) and write the
    result back when it differs; 1 when it changed, else 0."""
    fd = os.open(p, os.O_RDWR | os.O_NOFOLLOW)
    with os.fdopen(fd, "r+b") as f:
        if not stat.S_ISREG(os.fstat(f.fileno()).st_mode):
            raise Refused(f"{p}: not a file")
        data = f.read()
        new = fn(data)
        if new == data:
            return 0
        f.seek(0)
        f.write(new)
        f.truncate()
    return 1


def stamp_identity(data, ident):
    """data with the text between each identity marker pair replaced by ident (exact bytes)."""
    out, i = [], 0
    while True:
        a = data.find(MARK_OPEN, i)
        if a < 0:
            break
        b = data.find(MARK_CLOSE, a + len(MARK_OPEN))
        if b < 0:
            break
        out += [data[i:a + len(MARK_OPEN)], ident]
        i = b
    out.append(data[i:])
    return b"".join(out)


def source_url(manual):
    """The manual's Source address (its `ideil-source-url` meta tag), checked for SOURCE_URL; ''
    when the tag is absent."""
    p = os.path.join(manual, "index.html")
    fd = os.open(p, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        text = f.read(1 << 22).decode("utf-8", "replace")
    m = re.search(r'<meta name="ideil-source-url" content="([^"<>]{0,300})"', text)
    if not m:
        return ""
    if not SOURCE_URL.match(m.group(1)):
        raise Refused(f"the manual's Source address {m.group(1)!r} is not of the form {SOURCE_URL.pattern}")
    return m.group(1)


def srclinks(manual, manifest, prefix, ref):
    """The `srclinks` command: point the Source links of the manual at manual (files as
    rewrite_listed selects them) at ref (`blob/<commit>`, or `dirty`, which changes nothing); the
    output line."""
    url = source_url(manual)
    if not url:
        return "none"
    if ref == "dirty":
        return "blob/main (dirty tree)"
    if not re.fullmatch(r"blob/[0-9a-f]{40}", ref):
        raise Refused(f"the link target {ref!r} is not blob/<commit>")
    frm, to = url.encode(), (url[:-len("main")] + ref[len("blob/"):]).encode()
    pat = re.compile(re.escape(frm) + rb'(?=["/#])')
    rewrite_listed(manual, manifest, prefix, lambda d: pat.sub(lambda _m: to, d))
    return ref


def check_version(text):
    """The version of Ideil/Core/Version.lean's text, checked for VERSION (Refused otherwise)."""
    found = re.findall(r'^def version : String := "([^"\n]*)"$', text, re.M)
    if len(found) != 1:
        raise Refused(f"Ideil/Core/Version.lean defines the version {len(found)} times")
    v = found[0]
    if len(v) > MAX_VERSION or not VERSION.match(v):
        raise Refused(f"the version {v[:60]!r} is not of the form {VERSION.pattern}")
    return v


def sealed_version(path, checked):
    """The version the sealed build compiled (its verdict's `version.txt`: one line, the value of
    `Ideil.version` read from the sealed `.olean`), when it has the form VERSION and equals checked,
    the literal `version` read from Ideil/Core/Version.lean; Refused otherwise."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as f:
        data = f.read(MAX_VERSION + 2)
    v = data.decode("ascii", "replace")
    if not v.endswith("\n") or "\n" in v[:-1]:
        raise Refused(f"{path}: not one line")
    v = v[:-1]
    if len(v) > MAX_VERSION or not VERSION.match(v):
        raise Refused(f"the sealed build's version {v[:60]!r} is not of the form {VERSION.pattern}")
    if v != checked:
        raise Refused(f"the sealed build compiled the version {v!r}, not {checked!r} (the literal of "
                      "Ideil/Core/Version.lean that the form check read)")
    return v


def check_toolchain(text):
    """The toolchain name of lean-toolchain's text and its Lean version, checked for TOOLCHAIN."""
    name = text.strip()
    m = TOOLCHAIN.match(name)
    if not m or text not in (name, name + "\n"):
        raise Refused(f"lean-toolchain {text[:60]!r} is not of the form {TOOLCHAIN.pattern}")
    return name, m.group(1)


def check_identity(text, version=None):
    """text when it is a build identity (IDENTITY) of version (when given)."""
    m = IDENTITY.match(text)
    if not m or not VERSION.match(m.group("version")) or (version and m.group("version") != version):
        raise Refused(f"the identity {text[:80]!r} is not of the form the release writes")
    return text


def plist_doc(version, ident):
    """The bundle's Info.plist document for a checked version and identity."""
    doc = json.loads(json.dumps(INFO_PLIST))
    doc["CFBundleVersion"] = doc["CFBundleShortVersionString"] = check_version(
        f'def version : String := "{version}"')
    doc["IDEiLBuildIdentity"] = check_identity(ident, version)
    return doc


def make_plist(committed, out, version, ident):
    """The `plist` command."""
    with open(committed, "rb") as f:
        try:
            have = plistlib.load(f)
        except Exception as e:  # noqa: BLE001 (any parse failure refuses the file)
            raise Refused(f"{committed}: not a property list: {e}") from None
    if have != INFO_PLIST:
        keys = sorted(set(have) ^ set(INFO_PLIST)) if isinstance(have, dict) else ["(not a dictionary)"]
        diff = keys or sorted(k for k in INFO_PLIST if have.get(k) != INFO_PLIST[k])
        raise Refused(f"{committed} is not the bundle description this script writes (keys {diff[:6]})")
    with open(out, "xb") as f:
        plistlib.dump(plist_doc(version, ident), f, fmt=plistlib.FMT_XML, sort_keys=True)


def make_entitlements(program, out):
    """The `entitlements` command: the entitlements plist of a program (by its bundle path)."""
    with open(out, "xb") as f:
        plistlib.dump(SIGNING[program][1], f, fmt=plistlib.FMT_XML, sort_keys=True)


def trusted_tools(base):
    """The `#tool <path>` lines of scripts/trusted-base.txt."""
    out = set()
    with open(base, encoding="utf-8") as f:
        for line in f:
            if line.startswith("#tool "):
                out.add(line.split()[1])
    return out


SEP = re.compile(r"\|\||&&|;;|[|;&{}`()]|\bthen\b|\bdo\b|\belse\b|\bif\b|\belif\b|\bwhile\b|"
                 r"\buntil\b|!|\btime\b")


def segment_command(line, a, b, base, no, out, prefixes=None):
    """The command words of the segment line[a:b] (after its assignments, and after `exec`,
    `command`, `builtin`, `env` and `xargs` with their options) appended to out as (line number,
    word, offset); returns the segment's words. With prefixes (a list), the name of each assignment
    word in front of a command word, and of each `NAME=` argument of `env`, is appended to it as
    (line number, name)."""
    words = [(m.group(), m.start()) for m in re.finditer(r"\S+", line[a:b])]
    lead = []
    while words and re.match(r"[A-Za-z_][A-Za-z0-9_]*(\[[^]]*\])?\+?=", words[0][0]):
        lead.append(re.match(r"[A-Za-z_][A-Za-z0-9_]*", words[0][0]).group())
        words = words[1:]
    if prefixes is not None and words:
        prefixes += [(no, n) for n in lead]
    while words and words[0][0] in ("exec", "command", "builtin", "env", "xargs",
                                    "/usr/bin/env", "/usr/bin/xargs"):
        if words[0][0] not in ("exec", "command", "builtin"):
            out.append((no, words[0][0], base + a + words[0][1]))
        head, words = words[0][0], words[1:]
        while words and (words[0][0].startswith("-") or "=" in words[0][0]):
            takes = (head.endswith("xargs") and words[0][0] in ("-P", "-n", "-I", "-L", "-s", "-E", "-J", "-R")) \
                or (head.endswith("env") and words[0][0] in ("-u", "-P", "-S"))
            m = re.match(r"[A-Za-z_][A-Za-z0-9_]*(?==)", words[0][0])
            if prefixes is not None and head.endswith("env") and m:
                prefixes.append((no, m.group()))
            words = words[2:] if takes else words[1:]
    if words:
        out.append((no, words[0][0], base + a + words[0][1]))
    return words


def substitutions(line, base, no, out, prefixes=None):
    """line with each command substitution or process substitution (`$(...)`, `<(...)`, `>(...)`)
    whose `)` is on the line replaced by one word `$` + `\\x01`s (an argument where it stands, a
    computed command in command position), its own commands appended to out (recursively); an
    unclosed one becomes ` ;` (its commands continue on the next lines)."""
    i = 0
    while True:
        m = re.compile(r"[$<>]\(").search(line, i)
        if not m:
            return line
        k, depth, j = m.start(), 0, m.start() + 1
        close = -1
        while j < len(line):
            if line[j] == "(":
                depth += 1
            elif line[j] == ")":
                depth -= 1
                if depth == 0:
                    close = j
                    break
            j += 1
        if close < 0:
            line = line[:k] + " ;" + line[k + 2:]
            i = k + 2
            continue
        inner = substitutions(line[k + 2:close], base + k + 2, no, out, prefixes)
        cuts = [0] + [p for s in SEP.finditer(inner) for p in (s.start(), s.end())] + [len(inner)]
        for a, b in zip(cuts[0::2], cuts[1::2]):
            segment_command(inner, a, b, base + k + 2, no, out, prefixes)
        line = line[:k] + "$" + "\x01" * (close - k) + line[close + 1:]
        i = close + 1


def shell_commands(text, prefixes=None):
    """(line number, word, offset) for each command word of a bash script: the first word of each
    simple command after assignments and redirections, at the start of a line, after `|`, `;`,
    `&&`, `||`, `(`, `{`, `!`, a backquote, a keyword that starts a command list, inside `$(...)`,
    after the pattern of a `case` arm (also on the line of `case ... in` and after `;;`), and after
    `exec`, `command`, `env` and `xargs` with their options (a line that ends with a backslash
    continues on the next line, as one command). A `$(...)` in command position is the word `$...`
    (a computed command); quoted text stays inside its word (`\\x01`). Comments, heredoc bodies,
    arithmetic (`arith_problems` reads it) and `case` patterns are skipped; the names of functions
    are left to the caller. offset is the word's position in text. With prefixes (a list), the
    names of the assignments in front of a command, and of `env`'s, are appended to it
    (`segment_command`)."""
    out, in_case, base = [], 0, 0
    # a line that ends with a backslash continues on the next one: one logical line, the offsets kept
    code = strip_text(text).replace("\\\n", "  ")
    for line in code.split("\n"):
        no = text.count("\n", 0, base) + 1
        line = re.sub(r"[0-9]*(>>|>&|<&|&>|>|<)(?!\()\s*[^\s;|&()]*", lambda m: " " * len(m.group()), line)
        line = re.sub(r"(\bcase\b.*?\bin\b)([^()]*\))", lambda m: m.group(1) + " " * len(m.group(2)), line)
        # the pattern of an arm after `;;`, `;&` or `;;&` on the same line (alternatives joined by `|`)
        line = re.sub(r"(;;&?|;&)(\s*\(?[^\s();|&]+(?:\s*\|\s*[^\s();|&]+)*\))",
                      lambda m: m.group(1) + " " * len(m.group(2)), line)
        line = re.sub(r"=~.*?\]\]", lambda m: " " * (len(m.group()) - 2) + "]]", line.replace("{}", "__"))
        # a parameter expansion `${...}` is one word whatever it holds (its braces are no group)
        line = re.sub(r"\$\{[^}\n]*\}", lambda m: "$" + "\x01" * (len(m.group()) - 1), line)
        line = substitutions(line, base, no, out, prefixes)
        line = re.sub(r"(\s-(exec|execdir|ok)\s)", lambda m: " ;" + " " * (len(m.group()) - 2), line)
        if in_case and re.match(r"^\s*\(?[^\s()]+\)", line):
            k = line.index(")") + 1
            line = " " * k + line[k:]
        cuts = [0] + [p for m in SEP.finditer(line) for p in (m.start(), m.end())] + [len(line)]
        for a, b in zip(cuts[0::2], cuts[1::2]):
            head = line[a:b].split()[:1]
            if head == ["case"]:
                in_case += 1
                m = re.search(r"\bin\b", line[a:b])
                if m:  # the command of the first arm, on the line of `case ... in`
                    segment_command(line, a + m.end(), b, base, no, out, prefixes)
                continue
            if head == ["esac"]:
                in_case = max(0, in_case - 1)
                continue
            segment_command(line, a, b, base, no, out, prefixes)
        base += len(line) + 1
    return out


def strip_text(text, raw=False, heredocs=None):
    """text with comments, heredoc bodies, arithmetic and the elements of array assignments
    (`name=(...)`) blanked (each removed character becomes a space) and the characters of quoted
    text replaced by `\\x01` (so a quoted part stays inside its word); newlines stay, so lines
    and offsets are those of text; a `$(...)` inside double quotes stays code. With raw, only
    comments, heredoc bodies and single-quoted text are blanked or filled: double-quoted text,
    arithmetic and array elements stay as written (what `arith_problems` reads). With heredocs (a
    list), each here-document is appended to it as (offset of its `<<`, its tag, whether the tag is
    quoted, its body)."""
    out, i, stack, depth = [], 0, [None], [0]
    pending, n = [], len(text)

    def blank(a, b):
        """The blanked form of text[a:b] (newlines kept)."""
        return "".join("\n" if ch == "\n" else " " for ch in text[a:b])

    def fill(a, b):
        """The form of quoted text[a:b]: each character a `\\x01` (newlines kept), so a quoted
        part stays inside its word (`X="$t" bash` runs bash; `"${NAME[@]}"` is one word)."""
        return "".join("\n" if ch == "\n" else "\x01" for ch in text[a:b])
    while i < n:
        c, q = text[i], stack[-1]
        if c == "\n" and q != "'":
            out.append("\n")
            i += 1
            while pending:
                tag, dash, quoted, at = pending.pop(0)
                lines = []
                while i < n:
                    j = text.find("\n", i)
                    j = n if j < 0 else j
                    body = text[i:j]
                    out.append(blank(i, j) + ("\n" if j < n else ""))
                    i = j + 1
                    if (body.lstrip("\t") if dash else body) == tag:
                        break
                    lines.append(body)
                if heredocs is not None:
                    heredocs.append((at, tag, quoted, "\n".join(lines)))
            continue
        if q == "'":
            if c == "'":
                stack.pop()
                depth.pop()
            out.append("'" if c == "'" else fill(i, i + 1))
            i += 1
            continue
        if q == '"':
            if c == "\\":
                out.append(text[i:i + 2] if raw else fill(i, i + 2))
                i += 2
                continue
            if c == '"':
                stack.pop()
                depth.pop()
                out.append('"')
            elif text.startswith("$(", i) and not text.startswith("$((", i):
                out.append("$(")
                stack.append(None)
                depth.append(0)
                i += 2
                continue
            else:
                out.append(text[i] if raw else fill(i, i + 1))
            i += 1
            continue
        if raw and text.startswith("$((", i):
            j, d = i + 3, 2
            while j < n and d:
                d += {"(": 1, ")": -1}.get(text[j], 0)
                j += 1
            out.append(text[i:j])
            i = j
            continue
        if text.startswith("$((", i):
            # arithmetic: blanked, except the command substitutions inside it, which stay code
            j, d = i + 3, 2
            while j < n and d:
                d += {"(": 1, ")": -1}.get(text[j], 0)
                j += 1
            out.append("0")
            k = i + 1
            while k < j:
                if text.startswith("$(", k) and not text.startswith("$((", k):
                    e, d2 = k + 2, 1
                    while e < j and d2:
                        d2 += {"(": 1, ")": -1}.get(text[e], 0)
                        e += 1
                    out.append("$(" + strip_text(text[k + 2:e - 1]) + ")")
                    k = e
                else:
                    out.append("\n" if text[k] == "\n" else "\x01")  # one word with the rest
                    k += 1
            i = j
            continue
        if text.startswith("<<", i) and not text.startswith("<<<", i):
            m = re.match(r"<<(-?)\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\2", text[i:])
            if m:
                pending.append((m.group(3), bool(m.group(1)), bool(m.group(2)), i))
                out.append(blank(i, i + m.end()))
                i += m.end()
                continue
        if c == "\\":
            out.append(text[i:i + 2])
            i += 2
            continue
        if c == "'":
            stack.append("'")
            depth.append(0)
            out.append("'")
        elif c == '"':
            stack.append('"')
            depth.append(0)
            out.append('"')
        elif c == "(":
            depth[-1] += 1
            out.append(c)
        elif c == ")":
            if depth[-1] == 0 and len(stack) > 1:
                stack.pop()
                depth.pop()
            else:
                depth[-1] -= 1
            out.append(c)
        elif c == "#" and (i == 0 or text[i - 1] in " \t;(\n"):
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(blank(i, j))
            i = j
            continue
        else:
            out.append(c)
        i += 1
    code = "".join(out)
    if raw:
        return code
    for m in reversed(list(re.finditer(r"[A-Za-z0-9_\]]\+?=\(", code))):
        a, d = m.end(), 1
        for j in range(a, len(code)):
            d += {"(": 1, ")": -1}.get(code[j], 0)
            if d == 0:
                code = code[:a - 1] + "".join("\n" if ch == "\n" else " " for ch in code[a - 1:j + 1]) + code[j + 1:]
                break
    return code


def orig_token(text, off):
    """The shell word of text that starts at offset off, as written: quoted parts (`"..."`, `'...'`),
    `$(...)` and `${...}` kept whole, up to unquoted white space or `;`, `|`, `&`, `<`, `>`, `(` or
    `)` outside them."""
    i, n, depth, q = off, len(text), 0, None
    while i < n:
        c = text[i]
        if q == "'":
            q = None if c == "'" else q
        elif q == '"':
            if c == "\\":
                i += 1
            elif c == '"' and depth == 0:
                q = None
            elif text.startswith("$(", i) or text.startswith("${", i):
                depth += 1
                i += 1
            elif c in ")}" and depth:
                depth -= 1
        elif depth:
            if text.startswith("$(", i) or text.startswith("${", i):
                depth += 1
                i += 1
            elif c in ")}":
                depth -= 1
        elif c in "'\"":
            q = c
        elif text.startswith("$(", i) or text.startswith("${", i):
            depth += 1
            i += 1
        elif c == "\\":
            i += 1
        elif c.isspace() or c in ";|&<>()":
            break
        i += 1
    return text[off:i]


COMMAND_VAR = re.compile(r'"?\$\{?([A-Za-z_][A-Za-z0-9_]*)(\[@\])?\}?"?\Z')
# The places whose programs a script of phases B and C starts, by the variable that names the place
# in the scripts: the pinned toolchain (`tc`, from the user database), the sealed directory (`S`:
# the checker it built and its engine) and the copy of the bundle the product's self-check runs in
# (`V`). A word `"$tc/bin/lake"` is the program `<toolchain>/bin/lake`, which must be on the tool list.
PLACES = {"tc": "<toolchain>", "S": "<sealed>", "V": "<self-check>"}
# The functions that start the program given as an argument ("$@"), with the index of that argument:
# the program each call names is judged as a command word.
WRAPPERS = {"sealed_env": 0, "run": 2, "rl_sandboxed": 8}


# The functions of a phase-B/C script that no release runs, besides the self-tests: product-check.sh's
# launch of a bundle and the guards it sources for it (its `launch` mode, a GUI test; the release
# runs its `static` mode only).
OUTSIDE_RELEASE = {"product-check.sh": ("launch_probe", "launch_isolate", "launch_mode")}


def without_selftests(text, script=""):
    """text with the bodies of its functions named `selftest` or `<word>_selftest`, and of the
    script's `OUTSIDE_RELEASE` functions, blanked (newlines kept): they never run in a release."""
    def blank(m):
        """The blanked form of one function."""
        return "".join("\n" if c == "\n" else " " for c in m.group())
    names = "|".join(re.escape(n) for n in OUTSIDE_RELEASE.get(script, ()))
    pat = r"^(([A-Za-z_][A-Za-z0-9_]*_)?selftest" + (f"|{names}" if names else "") + r")\(\) \{.*?^\}$"
    return re.sub(pat, blank, text, flags=re.M | re.S)


def call_tokens(text, off):
    """The words of the simple command whose first word is at offset off of text, as written
    (`orig_token`), across line continuations, up to an unquoted `;`, `|`, `&`, `)` or newline."""
    toks, i, n = [], off, len(text)
    while i < n:
        while i < n and text[i] in " \t":
            i += 1
        if text.startswith("\\\n", i):
            i += 2
            continue
        if i >= n or text[i] in ";|&)\n":
            break
        tok = orig_token(text, i)
        if not tok:
            break
        toks.append(tok)
        i += len(tok)
    return toks


def command_vars(text, allowed, seen=None):
    """{name: problems} of the bash script text's command variables: each `NAME=(...)` assignment
    whose value starts with an absolute path or with `"${OTHER[@]}"` of another command variable. A variable is a command variable (no problems) when it is assigned
    exactly once and every program its value runs (`shell_commands` of the value: after `env` and
    `xargs` and their options) is an absolute path on the tool list."""
    out = {}
    for m in re.finditer(r"(?:^|(?<=[;\s]))([A-Za-z_][A-Za-z0-9_]*)=\(([^()]*)\)", text, re.M):
        name, value = m.group(1), m.group(2)
        first = value.split()[0] if value.split() else ""
        if not (first.startswith("/") or COMMAND_VAR.match(first)):
            continue
        probs = []
        if len(re.findall(r"(?<![A-Za-z0-9_])" + re.escape(name) + r"\+?=", text)) != 1:
            probs.append(f"{name} is assigned more than once")
        sub = COMMAND_VAR.match(first)
        if sub and sub.group(1) not in out:
            continue  # an array of data (it starts with another array that runs nothing)
        if sub and out[sub.group(1)]:
            probs.append(f"{name} starts with {first}, which is not a command variable of the file")
        for _, w, off in shell_commands(value):
            w = orig_token(value, off) if w[:1] in ('"', "'", "$") else w
            if w.strip("\"'\x01") and not COMMAND_VAR.match(w) and (not w.startswith("/") or w not in allowed):
                probs.append(f"{name} runs {w}, not an absolute path on the tool list")
            elif w.startswith("/") and seen is not None:
                seen.add(w)
        out[name] = probs
    return out


def in_case_pattern(text, off):
    """Whether offset off of text is inside a `case` pattern (a word before `)` on a line of a
    `case ... in` block): a glob there is a pattern, not a command."""
    line_start = text.rfind("\n", 0, off) + 1
    line_end = text.find("\n", off)
    line = text[line_start:line_end if line_end >= 0 else len(text)]
    return bool(re.match(r"\s*\(?[^\s()]+\)", line[off - line_start:])) and "case " in text[max(0, off - 400):off]


def toolchain_program(node):
    """`<toolchain>/bin/NAME` when the ast node is `os.path.join(tc, "bin/NAME")` (the pinned
    toolchain's program, `tc` the toolchain folder build-manifest.py finds), else None."""
    import ast
    if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == "join" \
            and ast.unparse(node.func) == "os.path.join" and len(node.args) == 2 \
            and isinstance(node.args[0], ast.Name) and node.args[0].id == "tc" \
            and isinstance(node.args[1], ast.Constant) and isinstance(node.args[1].value, str) \
            and re.fullmatch(r"bin/[A-Za-z0-9_.+-]+", node.args[1].value):
        return "<toolchain>/" + node.args[1].value
    return None


def python_problems(name, text, allowed, seen):
    """The problems of a Python script of phases B and C: every call that starts a process
    (`subprocess.run`, `Popen`, `call`, `check_call`, `check_output`, `os.system`, `os.popen`, the
    `os.exec*`, `os.spawn*` and `os.posix_spawn*` functions, `pty.spawn`) must start a program named
    by an absolute literal on the tool list (or the pinned toolchain's `os.path.join(tc, "bin/X")`):
    its first argument a list literal whose first element is that literal, or a name that is the
    enclosing function's parameter (a wrapper: then each call of the wrapper in the file passes such
    a list) or that the enclosing function assigns once from such a list. `shell=True`,
    `os.system`, `os.popen` and every other form are problems."""
    import ast
    try:
        tree = ast.parse(text)
    except (SyntaxError, ValueError) as e:
        return [f"{name}: a Python program the check cannot parse ({type(e).__name__})"]
    probs = []
    starters = {"subprocess.run", "subprocess.Popen", "subprocess.call", "subprocess.check_call",
                "subprocess.check_output", "pty.spawn"}
    refused = {"os.system", "os.popen"}

    def program(node, no):
        """Check the program a list literal node starts; record it in seen."""
        if not isinstance(node, (ast.List, ast.Tuple)) or not node.elts:
            probs.append(f"{name}:{no}: a process started from {ast.unparse(node)[:60]}, not a list literal")
            return
        first = node.elts[0]
        w = toolchain_program(first)
        if w is None and isinstance(first, ast.Constant) and isinstance(first.value, str):
            w = first.value
        if w is None:
            probs.append(f"{name}:{no}: a process started from {ast.unparse(first)[:60]}, not a literal path")
            return
        seen.add(w)
        if not (w.startswith("/") or w.startswith("<toolchain>/")):
            probs.append(f"{name}:{no}: {w} is run without an absolute path")
        elif w not in allowed:
            probs.append(f"{name}:{no}: {w} is not on the trusted base's tool list")
        # what the list starts through a shell, Python or env: no program text (`-c`), and env's
        # program on the list too
        base = os.path.basename(w)
        consts = [e.value if isinstance(e, ast.Constant) and isinstance(e.value, str) else None for e in node.elts[1:]]
        if (base in SHELLS or base == "python3") and "-c" in consts:
            probs.append(f"{name}:{no}: {base} -c runs a string as code")
        if base == "env":
            k = 0
            while k < len(consts) and consts[k] is not None and (consts[k].startswith("-") or "=" in consts[k]):
                k += 1
            if k < len(consts):
                if consts[k] is None:
                    probs.append(f"{name}:{no}: env starts a program that is not a literal path")
                else:
                    seen.add(consts[k])
                    if consts[k] not in allowed:
                        probs.append(f"{name}:{no}: env starts {consts[k][:40]}, not a program on the tool list")
        # git in the list: each `-c` value of GIT_CONFIG_OK, and a literal subcommand one of
        # GIT_SUBCOMMANDS (a subcommand passed through a wrapper's starred argument is read in review)
        elts = node.elts
        at = next((k for k, e in enumerate(elts) if isinstance(e, ast.Constant) and e.value == "/usr/bin/git"), None)
        k = at + 1 if at is not None else len(elts)
        while k < len(elts):
            e = elts[k]
            v = e.value if isinstance(e, ast.Constant) else None
            if v == "-c":
                c = elts[k + 1] if k + 1 < len(elts) else None
                if not (isinstance(c, ast.Constant) and c.value in GIT_CONFIG_OK):
                    probs.append(f"{name}:{no}: git -c {ast.unparse(c)[:40] if c else ''} is not a configuration "
                                 "value the check takes")
                k += 2
            elif v == "-C":
                k += 2
            elif isinstance(v, str) and v.startswith("-") and v != "--version":
                probs.append(f"{name}:{no}: git {v[:30]} is not a global option the check takes")
                break
            else:
                if isinstance(v, str) and v != "--version" and v not in GIT_SUBCOMMANDS:
                    probs.append(f"{name}:{no}: git {v[:30]} is not a subcommand the check takes")
                break
    funcs = {f.name: f for f in ast.walk(tree) if isinstance(f, ast.FunctionDef)}
    parents = {}
    for f in funcs.values():
        for sub in ast.walk(f):
            parents.setdefault(id(sub), f)
    wrappers = set()
    # the forms that hide a start from the rules below: another name for os, subprocess or pty (an
    # alias, a name imported from them), a call of a name built at run time (getattr on them), and
    # the builtins that run a string as code
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for a in node.names:
                if a.name in ("os", "subprocess", "pty") and a.asname:
                    probs.append(f"{name}:{node.lineno}: import {a.name} as {a.asname}: another name for a "
                                 "module that starts processes")
        elif isinstance(node, ast.ImportFrom) and node.module in ("os", "subprocess", "pty"):
            for a in node.names:
                if a.name == "*" or a.name in ("system", "popen", "run", "Popen", "call", "check_call",
                                               "check_output", "spawn") or re.match(r"(exec|spawn|posix_spawn)", a.name):
                    probs.append(f"{name}:{node.lineno}: from {node.module} import {a.name}: another name for a "
                                 "function that starts processes")
        elif isinstance(node, ast.Call) and isinstance(node.func, ast.Name):
            if node.func.id in ("exec", "eval", "compile", "__import__"):
                probs.append(f"{name}:{node.lineno}: {node.func.id} runs a string as code or imports a module by "
                             "a computed name")
            elif node.func.id == "getattr" and node.args and isinstance(node.args[0], ast.Name) \
                    and node.args[0].id in ("os", "subprocess", "pty"):
                probs.append(f"{name}:{node.lineno}: getattr on {node.args[0].id}: a function chosen at run time")
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        callee = ast.unparse(node.func)
        no = node.lineno
        if callee in refused or (callee.startswith("os.") and re.fullmatch(
                r"os\.(exec|spawn|posix_spawn)[a-z]*", callee)):
            probs.append(f"{name}:{no}: {callee} is refused (a shell or an unchecked start)")
            continue
        if callee not in starters:
            continue
        if any(k.arg == "shell" for k in node.keywords):
            probs.append(f"{name}:{no}: shell= is refused")
        if not node.args:
            probs.append(f"{name}:{no}: {callee} without a program")
            continue
        a = node.args[0]
        if isinstance(a, ast.Name):
            f = parents.get(id(node))
            params = [x.arg for x in f.args.args] if f else []
            assigns = [s for s in ast.walk(f) if isinstance(s, ast.Assign)
                       and any(isinstance(tg, ast.Name) and tg.id == a.id for tg in s.targets)] if f else []
            if f and a.id in params and not assigns:
                wrappers.add(f.name)
                continue
            if len(assigns) == 1:
                program(assigns[0].value, no)
                continue
            probs.append(f"{name}:{no}: a process started from the name {a.id}, neither a wrapper's "
                         "parameter nor assigned once from a list")
            continue
        program(a, no)
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Name) and node.func.id in wrappers:
            if node.args:
                program(node.args[0], node.lineno)
            else:
                probs.append(f"{name}:{node.lineno}: {node.func.id} without a program")
    return probs


SHELLS = frozenset(("bash", "sh", "zsh", "dash", "ksh", "csh", "tcsh", "fish"))
# The one way a trusted script names another trusted script it runs, sources or hands to Python:
# the folder of the scripts as one of these words, then a plain file name that the trusted base
# lists as `scripts/<name>` (`trusted_names`). No `..`, no other variable, no path computed at run
# time.
TRUSTED_PATH = re.compile(r'\$(?:here|sc)/([A-Za-z0-9_-]+\.(?:sh|py))'
                          r'|\$(?:root|ck|dest)/scripts/([A-Za-z0-9_-]+\.(?:sh|py))'
                          r'|scripts/([A-Za-z0-9_-]+\.(?:sh|py))')
# The programs on the tool list that run another program named in their arguments, with the parse
# of their options: the operand that follows is judged as a command word of its own, by every rule
# (the tool list, the forms). A tool of the list that is none of these, no interpreter (`SHELLS`,
# `python3`, `awk`, `sed`) and not in `LEAF_TOOLS` is a fault: every tool is classified.
LAUNCHERS = {
    "env": ({"-i", "-0", "--"}, {"-u", "-P"}),
    "sandbox-exec": (set(), {"-f", "-n", "-p", "-D"}),
    "xargs": ({"-0", "-r", "-t", "-x", "-o"}, {"-P", "-n", "-L", "-I", "-J", "-s", "-E", "-R", "-S"}),
    "nohup": (set(), set()), "nice": (set(), {"-n"}), "time": ({"-p", "-l"}, set()),
    "caffeinate": ({"-d", "-i", "-m", "-s", "-u"}, {"-t", "-w"}), "timeout": (set(), set()),
    "exec": ({"-c", "-l"}, {"-a"}), "command": ({"-p"}, set()), "builtin": (set(), set()),
    "sudo": (set(), set()), "arch": (set(), set()), "script": ({"-q"}, set()),
    "xcrun": (set(), set()),
}
# The options of xcrun that start no program (they print a path or a version); with any other
# option xcrun is a launcher with an option the check does not read.
XCRUN_QUERIES = frozenset(("--show-sdk-path", "--show-sdk-version", "--version", "-f", "--find"))
# The compilers of the list and the only options a trusted script may give them: a compiler loads
# code through other options (`-fplugin=`, `-Xclang -load`, `-B`), so their options are closed.
COMPILER_OPTIONS = {"cc": frozenset(("-c", "-o", "--version")), "clang": frozenset(("-c", "-o", "--version"))}
# The tools of the list whose arguments the check does not read as a command word. This is a
# classification, not a guarantee: several of them run a program or load code through an option, a
# file or their environment (`lake` and `lean` build and run Lean code, `git` runs what its
# configuration names, `ld` loads plug-ins); what a release passes them is fixed by the trusted-base
# digest and by review. git's options are held to closed sets (`git_problems`). `find` is here
# because its `-exec` and `-ok` start a new command word that the check judges by every rule
# (`shell_commands`).
LEAF_TOOLS = frozenset("""
lake lean leanexport ld64.lld ideil-proofs-check ideil-engine ideil cat chmod cp date ln ls
mkdir mv ps pwd rm rmdir sleep sync basename chflags cmp codesign comm cpio cut diff dirname ditto
dscl du find getconf git grep hdiutil head iconutil id ld mktemp nm openssl otool paste pgrep
readlink seq shasum sort stat sw_vers tail tiffutil touch tr uname uniq wc xattr diskutil
lsof sysctl tee true
""".split())
SED_OPTIONS = frozenset(("-n", "-E", "-e"))
SED_ADDR = r"(?:[0-9]+|\$|/(?:[^/\\]|\\.)*/)"


def sed_program_ok(prog):
    """Whether the sed program prog (the text of one single-quoted literal) is in the closed
    grammar: commands separated by `;` or new lines, each an optional address or address range
    (a line number, `$`, `/regex/`), then `s` with any delimiter and the flags `g`, `p`, `I` or a
    number, or `d`, `p`, `q` or `=`. No other command: `w`, `W`, `r`, `R` (files), `e` (a command),
    `a`, `i`, `c`, `y` and the flags `w` and `e` are outside it."""
    i, n = 0, len(prog)
    while i < n:
        while i < n and prog[i] in " \t\n;":
            i += 1
        if i >= n:
            return True
        m = re.match(SED_ADDR + r"(?:," + SED_ADDR + r")?", prog[i:])
        if m:
            i += m.end()
        while i < n and prog[i] in " \t":
            i += 1
        if i >= n:
            return False
        c = prog[i]
        if c in "dpq=":
            i += 1
        elif c == "s" and i + 1 < n and prog[i + 1] not in "\\\n ":
            d, i, parts = prog[i + 1], i + 2, 0
            while i < n and parts < 2:
                if prog[i] == "\\":
                    i += 2
                    continue
                if prog[i] == d:
                    parts += 1
                i += 1
            if parts < 2:
                return False
            while i < n and (prog[i] in "gpI" or prog[i].isdigit()):
                i += 1
        else:
            return False
        while i < n and prog[i] in " \t":
            i += 1
        if i < n and prog[i] not in ";\n":
            return False
    return True


def shell_option_words(args):
    """The option words of a command's args before its first operand (`--` ends them; `-` is an
    operand, standard input)."""
    out = []
    for a in args:
        if a in ("--", "-") or not a.startswith("-"):
            break
        out.append(a)
    return out


def literal(word):
    """The text of word when it is a literal: one single-quoted text, or a word with no quote,
    expansion, escape or glob character; else None (a word with any expansion is never a literal)."""
    if len(word) >= 2 and word[0] == word[-1] == "'" and "'" not in word[1:-1]:
        return word[1:-1]
    return word if word and not any(c in word for c in "$`\"'\\*?[") else None


def trusted_path(word, names):
    """Whether word names a trusted script in the one allowed way (`TRUSTED_PATH`, a name of
    names)."""
    w = word[1:-1] if len(word) >= 2 and word[0] == word[-1] == '"' else word
    m = TRUSTED_PATH.fullmatch(w)
    return bool(m) and next(g for g in m.groups() if g) in names


def launched(base, args):
    """The command word and arguments that the launcher base (`LAUNCHERS`) starts from its arguments
    args, or None when it starts none (`command -v`) or its options are not ones the check reads."""
    flags, valued = LAUNCHERS[base]
    i = 0
    if base == "timeout":
        i = 1
    if base == "command" and args[:1] in (["-v"], ["-V"]):
        return None
    if base == "xcrun" and args[:1] and args[0] in XCRUN_QUERIES:
        return None
    while i < len(args):
        a = args[i]
        if base == "env" and re.match(r"[A-Za-z_][A-Za-z0-9_]*=", a):
            i += 1
        elif a in flags:
            i += 1
        elif a in valued:
            i += 2
        elif a.startswith("-") and a != "-":
            return ("<unread option>", [a])
        else:
            return (a, args[i + 1:])
    return None


def form_problems(name, text, cvars_text, funcs, names=frozenset()):
    """The problems of the forms that run a string as code or a file named at run time, in the bash
    script text (its self-tests already blanked), as far as this pattern check reads them (it is not
    a parser of bash: a form it does not know is not named), each command judged through the
    launchers it is started by (`launched`: `env`, `sandbox-exec`, `xargs`, `nohup`, ...):

    * a `trap` whose action is not a function of the scripts, `-` or empty;
    * a shell (`SHELLS`) other than `<shell> <trusted script> ARGS` with no option word: the script
      named in the one allowed way (`TRUSTED_PATH`, a name of names, or `"$0"`, the script itself);
      the one exception is the phase-A runner `pa_run`, whose every call passes its script as one
      single-quoted literal, run in the sandbox with `-c "$script"`;
    * `python3` other than with the options `-I` and `-S` (and `-B`) only, then `-` (a quoted
      here-document) or a trusted script, or `--version`;
    * an `awk` program that is not a literal (`literal`), from a file (`-f`), or holding
      `system(`, `getline`, `close(`, `fflush(`, a `|` that is not `||` or a `>` that is not `>=`
      (an output redirection);
    * a `sed` program that is not a literal (`literal`) in the closed grammar of
      `sed_program_ok`, or an option other than `-n`, `-E` and `-e`;
    * a `.` or `source` of anything but a trusted script (`TRUSTED_PATH`), and an assignment of
      `here` or `root` other than the forms of `ANCHORS`.

    A Python program in a quoted here-document (`<<'PY'`) is held to `python_problems` by the
    caller. cvars_text is the text the command variables are read from."""
    probs = []
    arrays = {m.group(1): m.group(2).split() for m in re.finditer(
        r"(?:^|(?<=[;\s]))([A-Za-z_][A-Za-z0-9_]*)=\(([^()]*)\)", cvars_text, re.M)}
    pa_body = re.search(r"^pa_run\(\) \{.*?^\}$", text, re.M | re.S)
    pa_calls_literal = all(len(t) > 2 and t[2].startswith("'") and t[2].endswith("'")
                           for t in (call_tokens(text, m.start()) for m in
                                     re.finditer(r"^\s*pa_run [a-z-]+", text, re.M))
                           for _ in [0] if len(t) > 2) if pa_body else False
    git_wrappers = {}
    for f in re.finditer(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\(\) \{[ \t]*\n(.*?)^\}$|^\s*([A-Za-z_][A-Za-z0-9_]*)\(\) \{([^\n]*)\}$",
                         text, re.M | re.S):
        body_at = f.start(2) if f.group(1) else f.start(4)
        for g in re.finditer(r"/usr/bin/git\b", f.group(2) or f.group(4)):
            gargs = call_tokens(text, body_at + g.start())[1:]
            if gargs[-1:] == ['"$@"']:
                git_wrappers[f.group(1) or f.group(3)] = gargs[:-1]
    for no, w, off in shell_commands(text):
        tok = orig_token(text, off) if (w[:1] in ("$", '"', "'") or
                                        (w[:1] != "\x01" and any(c in w for c in "\\'\"\x01"))) else w
        u = unquoted(tok)
        tok = u if u is not None else tok
        args = call_tokens(text, off)[1:]
        if tok in git_wrappers and not text.startswith(tok + "()", off):
            probs += git_problems(f"{name}:{no}", git_wrappers[tok] + args)
        cm = COMMAND_VAR.match(tok)
        if cm and cm.group(1) in arrays:
            words = [x.strip('"') for x in arrays[cm.group(1)]]
            if words and COMMAND_VAR.match(words[0]) and COMMAND_VAR.match(words[0]).group(1) in arrays:
                words = [x.strip('"') for x in arrays[COMMAND_VAR.match(words[0]).group(1)]] + words[1:]
            tok, args = (words[0], words[1:] + args) if words else (tok, args)
        where = f"{name}:{no}"
        for _ in range(6):  # the command, then what each launcher starts
            base = os.path.basename(tok.strip('"'))
            nxt = None
            if tok == "<unread option>":
                probs.append(f"{where}: a launcher with an option the check does not read ({args[0][:20]})")
            elif base in LAUNCHERS:
                nxt = launched(base, args)
                if base == "env":
                    for a in args:
                        m = re.match(r"([A-Za-z_][A-Za-z0-9_]*)=", a)
                        if m and (m.group(1) not in PREFIX_NAMES or CODE_NAMES.match(m.group(1))):
                            probs.append(f"{where}: env sets {m.group(1)}, not a name of the closed set")
                        elif not m and not a.startswith("-"):
                            break
            elif base == "git":
                if args[-1:] != ['"$@"']:
                    probs += git_problems(where, args)
            elif tok == "trap":
                act = args[0] if args else ""
                if not (act in funcs or act in ("-", "''", '""')):
                    probs.append(f"{where}: trap runs the string {act[:40]} as code")
            elif base in SHELLS:
                inside = pa_body and pa_body.start() <= off < pa_body.end()
                pa_ok = inside and pa_calls_literal and args[-1:] == ['"$script"'] and \
                    all(a.startswith("-") for a in args[:-1])
                if not pa_ok and not (args and (args[0] == '"$0"' or trusted_path(args[0], names))):
                    probs.append(f"{where}: {base} {' '.join(args[:2])[:40]} is not a trusted script run "
                                 "without options (no -c, no option word, no file named at run time)")
            elif base == "python3":
                opts = shell_option_words(args)
                rest = args[len(opts):]
                if opts in (["--version"], ["-V"]) and all(re.fullmatch(r"[0-9]?", r) for r in rest):
                    pass
                elif not (set(opts) <= {"-I", "-S", "-B", "-IS", "-SI"} and "I" in "".join(opts)
                          and "S" in "".join(opts)) or "-" in opts:
                    probs.append(f"{where}: python3 {' '.join(opts)[:30]}: only -I and -S (and -B) are taken")
                elif not rest or not (rest[0] == "-" or trusted_path(rest[0], names)):
                    probs.append(f"{where}: python3 runs {(rest[0] if rest else 'standard input')[:40]}, not "
                                 "a here-document or a trusted script")
                elif rest[0] == "-":
                    end, k = off, off
                    while True:
                        end = text.find("\n", k)
                        end = len(text) if end < 0 else end
                        if text[end - 1:end] != "\\":
                            break
                        k = end + 1
                    line_start = text.rfind("\n", 0, off) + 1
                    if not re.search(r"<<-?'PY'(?:\s|$)", text[off:end]) or "<<<" in text[off:end] or \
                            len(re.findall(r"<<", text[off:end])) != 1 or \
                            re.search(r"\|\s*$", text[line_start:off]):
                        probs.append(f"{where}: python3 reads a program that is not a here-document quoted as "
                                     "<<'PY' (an unquoted one expands variables and commands into the program)")
            elif base == "awk":
                i, prog = 0, None
                while i < len(args):
                    a = args[i]
                    if a in ("-v", "-F"):
                        i += 2
                    elif a.startswith(("-v", "-F")) and len(a) > 2:
                        i += 1
                    elif a.startswith("-f"):
                        probs.append(f"{where}: awk runs a program from a file")
                        break
                    elif a == "--":
                        i += 1
                    else:
                        prog = a
                        break
                if prog is not None:
                    body = literal(prog)
                    if body is None:
                        probs.append(f"{where}: an awk program that is not a literal")
                    else:
                        probs += awk_problems(where, body)
            elif base == "sed":
                i, progs = 0, []
                while i < len(args):
                    a = args[i]
                    if a == "-e" and i + 1 < len(args):
                        progs.append(args[i + 1])
                        i += 2
                    elif a.startswith("-"):
                        if a not in SED_OPTIONS:
                            probs.append(f"{where}: sed {a[:10]} is not an option the check takes")
                        i += 1
                    else:
                        if not progs:
                            progs.append(a)
                        break
                for prog in progs:
                    body = literal(prog)
                    if body is None or not sed_program_ok(body):
                        probs.append(f"{where}: a sed program outside the closed grammar ({prog[:40]})")
            elif base in COMPILER_OPTIONS:
                for a in args:
                    if a.startswith("-") and a not in COMPILER_OPTIONS[base]:
                        probs.append(f"{where}: {base} {a[:30]} is not an option the check takes (a compiler "
                                     "option can load code)")
            elif tok in ("source", "."):
                if not (args and trusted_path(args[0], names) and args[0].strip('"').endswith(".sh")):
                    probs.append(f"{where}: {tok} of {(args[0] if args else '')[:50]}, not a trusted script "
                                 "named as \"$here/<name>\"")
            if nxt is None:
                break
            tok, args = nxt
            tok = tok.strip()
    return probs

def unquoted(word):
    r"""The value of the shell word word after quote removal, when it holds no expansion (no `$`, no
    backquote) and no unclosed quote; else None. `\eval`, `"eval"`, `ev''al` and `e\val` are all
    `eval`."""
    if any(c in word for c in "$`"):
        return None
    out, i, q = [], 0, None
    while i < len(word):
        c = word[i]
        if q == "'":
            if c == "'":
                q = None
            else:
                out.append(c)
        elif q == '"':
            if c == '"':
                q = None
            elif c == "\\" and i + 1 < len(word) and word[i + 1] in '"\\$`':
                i += 1
                out.append(word[i])
            else:
                out.append(c)
        elif c in "'\"":
            q = c
        elif c == "\\":
            i += 1
            if i < len(word):
                out.append(word[i])
        else:
            out.append(c)
        i += 1
    return None if q else "".join(out)


# The builtins that run a string or a file as code, load code, or change what a later word means,
# refused as commands in any quoting: none is a form the trusted scripts need.
REFUSED_BUILTINS = frozenset((
    "eval", "let", "enable", "mapfile", "readarray", "alias", "unalias", "hash", "coproc", "compgen",
    "complete", "fc", "bind"))
# The names whose value the shell or a started program runs or reads as code or as a search path;
# an assignment of one, alone, in front of a command or as an argument of `env`, is refused.
CODE_NAMES = re.compile(r"(BASH_ENV|ENV|PROMPT_COMMAND|PS[0-4]|SHELLOPTS|BASHOPTS|BASH_XTRACEFD|"
                        r"BASH_LOADABLES_PATH|BASH_COMPAT|CDPATH|GLOBIGNORE|EXECIGNORE|FUNCNEST|"
                        r"HISTFILE|INPUTRC|TMOUT|LD_[A-Z_]*|DYLD_[A-Z_]*|PYTHON[A-Z_]*|PERL5?[A-Z_]*|"
                        r"RUBY[A-Z_]*|NODE_[A-Z_]*|GIT_(?!CONFIG_GLOBAL\b|CONFIG_NOSYSTEM\b|ATTR_NOSYSTEM\b|"
                        r"ALLOW_PROTOCOL\b|TERMINAL_PROMPT\b|NO_LAZY_FETCH\b|LITERAL_PATHSPECS\b|"
                        r"COMMITTER_NAME\b|COMMITTER_EMAIL\b|COMMITTER_DATE\b|AUTHOR_NAME\b|AUTHOR_EMAIL\b|"
                        r"AUTHOR_DATE\b|NO_REPLACE_OBJECTS\b|GRAFT_FILE\b)[A-Z_]*)\Z")
# The names a command may be given an assignment of in front of it (`NAME=value cmd`), or as an
# argument of `env`: a closed set, each of which only sets data for the program it starts.
PREFIX_NAMES = frozenset("""
LC_ALL LANG TZ PATH HOME TMPDIR IFS SOURCE_DATE_EPOCH LEAN_PATH LEAN_SRC_PATH LEAN_SYSROOT LEAN_NUM_THREADS
ELAN_HOME CFFIXED_USER_HOME USER LOGNAME SHELL TERM IDEIL_REAL_HOME IDEIL_CONFIG IDEIL_SEALED_HOME
IDEIL_SEALED_CLEAN IDEIL_RELEASE_CLEAN IDEIL_SUITE_TOOLCHAIN_DIR IDEIL_PHASE_A IDEIL_BOOKS_DIR
IDEIL_GENERATOR_SOURCES IDEIL_SEALED_ROOT IDEIL_SIGN LAKE_NO_CACHE LAKE_ARTIFACT_CACHE RL_TREES GIT_CONFIG_GLOBAL
GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ALLOW_PROTOCOL GIT_TERMINAL_PROMPT GIT_NO_LAZY_FETCH
GIT_LITERAL_PATHSPECS GIT_NO_REPLACE_OBJECTS GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL GIT_COMMITTER_DATE
GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_AUTHOR_DATE GIT_GRAFT_FILE
""".split())
# The names of the closed set that name a file a program reads, with the one value each may take
# (`GIT_GRAFT_FILE`: git reads replacement parents from it; /dev/null turns grafts off).
FIXED_VALUES = {"GIT_GRAFT_FILE": "/dev/null"}
# The configuration values a trusted script may give git with `-c`, and its subcommands and their
# options as the scripts use them (an option word is compared up to its `=`; the options of
# `OPTION_VALUES` take the next word as their value). Every other `-c`, every other global option
# (`--exec-path`, `--git-dir`, `--config-env`, `-p`, ...), every other subcommand (an alias among
# them) and every other option is refused: each of these can make git run a program.
GIT_CONFIG_OK = frozenset(("core.hooksPath=/dev/null", "core.fsmonitor=false", "advice.detachedHead=false",
                           "core.attributesFile=/dev/null", "core.untrackedCache=false", "commit.gpgsign=false",
                           "core.autocrlf=false", "core.fileMode=true", "core.symlinks=true",
                           "core.precomposeUnicode=false", "core.quotepath=off", "gc.auto=0",
                           "maintenance.auto=false", "advice.graftFileDeprecated=false",
                           # each of these turns off a program git could start for a fetch
                           "credential.helper=", "core.askPass=", "core.sshCommand=",
                           "core.alternateRefsCommand=", "fetch.recurseSubmodules=false",
                           "submodule.recurse=false"))
GIT_SUBCOMMANDS = {
    "init": {"-q", "--template", "-b"}, "add": {"-A", "-f"}, "commit": {"-q", "--no-verify", "-m"},
    "rev-parse": {"--short", "--verify", "--end-of-options"}, "ls-files": {"-z", "-o", "--others", "--cached",
    "--exclude-standard"}, "ls-tree": {"-r", "--name-only", "-z", "--full-tree"},
    "check-ignore": {"--no-index", "--stdin"}, "diff": {"--quiet"}, "status": {"--porcelain"},
    "log": {"-1", "--format"}, "cat-file": {"-t", "--batch"}, "fsck": {"--no-progress", "--strict", "--no-dangling"},
    "checkout": {"-q", "--detach"}, "remote": set(),
}
GIT_OPTION_VALUES = frozenset(("-b", "-m"))
# The one trusted script that fetches (scripts/fetch-packages.sh, which a reader runs before the
# proofs check) and the subcommands it alone may give git besides `GIT_SUBCOMMANDS`: `fetch` with
# the options it uses (no `--upload-pack`, no other option), and `config` only as `config --get`
# (a read). Every other script that fetches or writes a setting is refused.
GIT_FETCH_SCRIPTS = frozenset(("fetch-packages.sh",))
GIT_FETCH_SUBCOMMANDS = {"fetch": {"-q", "--no-tags", "--no-filter", "--refetch"}, "config": {"--get"}}
# The assignments that may give the variables a trusted path starts from (`TRUSTED_PATH`) their
# value: each assignment of such a variable in a file that names a trusted script through it must
# be one of these, whatever its form (`name=`, `local name=`); `read`, `for`, `printf -v`,
# `declare -n` and every other way to set it are refused. `here` and `root` are assigned once.
ANCHOR_FORMS = {
    "here": frozenset(('"$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"',
                       '"$(cd "$(/usr/bin/dirname "$0")" && /bin/pwd -P)"')),
    "root": frozenset(('"$(cd "$here/.." && pwd -P)"', '"$(cd "$here/.." && /bin/pwd -P)"',
                       '"$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)"',
                       '"$(cd "$(/usr/bin/dirname "$0")/.." && pwd)"',
                       '"$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")/.." && pwd)"')),
    "ck": frozenset(('"$root"', '"$dest"')),
    "dest": frozenset(('""', '"$1"', '"$(cd "$dest" && pwd -P)"')),
    "sc": frozenset(('"$3"',)),
}
ANCHOR_ONCE = frozenset(("here", "root"))
# The functions that take a folder of the trusted scripts as an argument (`sc` above), with its
# position, and the words a call may pass there.
ANCHOR_PARAMS = {"rl_proofs_stage": (3, frozenset(('"$ck/scripts"', '"$root/scripts"')))}
# The forms whose output a variable used in arithmetic may hold, or that may stand inside it: each
# prints only digits (bash evaluates a variable's value in arithmetic as an expression, and an array
# subscript there runs a command substitution).
ARITH_SOURCES = (
    re.compile(r"[0-9]+\Z"),
    re.compile(r'"?\$\(\((?:[^()]|\([^()]*\))*\)\)"?\Z'),
    re.compile(r'"?\$\(/bin/date \+%s\)"?\Z'),
    re.compile(r'"?\$\(/usr/bin/stat -f %(?:Lp|f|z|u) "\$[A-Za-z_0-9]+"\)"?\Z'),
    re.compile(r'"?\$\(/usr/bin/du -sk "\$[A-Za-z_][A-Za-z0-9_]*" \| /usr/bin/head -n 1 \| /usr/bin/cut -f1\)"?\Z'),
)
# The awk functions and keywords that a program may call or use before `(`.
AWK_CALLS = frozenset("""
if while for print printf return in length substr index split sub gsub match sprintf tolower toupper
int sqrt exp log sin cos atan2 and or not
""".split())


def assignments(raw, code, name):
    """(offset, right-hand side as written, how) of each way a bash script sets the variable name,
    from its raw form raw (`strip_text(..., raw=True)`) and its code (`strip_text`): an assignment
    word (`name=...`, also after `local`, `export`, `declare` or `readonly`, its right-hand side as
    written), and `read`, `for`, `printf -v`, `getopts`, `mapfile`/`readarray` and
    `declare`/`local`/`typeset` with `-n` outside quoted text, which are reported with an empty
    right-hand side and how set to the form."""
    out = []
    for m in re.finditer(r"(?<![A-Za-z0-9_$\[{#/.-])" + re.escape(name) + r"\+?=", raw):
        k = m.end() + (1 if raw.startswith('"$((', m.end()) else 0)
        if raw.startswith("$((", k):
            j, d = k + 3, 2
            while j < len(raw) and d:
                d += {"(": 1, ")": -1}.get(raw[j], 0)
                j += 1
            out.append((m.start(), raw[m.end():j + (1 if k > m.end() else 0)], "assign"))
            continue
        out.append((m.start(), orig_token(raw, m.end()), "assign"))
    for form, pat in (("read", r"\bread\b[^;&|\n]*\b"), ("for", r"\bfor\s+"), ("printf -v", r"\bprintf\s+-v\s*"),
                      ("getopts", r"\bgetopts\b[^;&|\n]*\b"), ("mapfile", r"\b(?:mapfile|readarray)\b[^;&|\n]*\b"),
                      ("nameref", r"\b(?:declare|local|typeset)\s+-[A-Za-z]*n[A-Za-z]*\s+")):
        for m in re.finditer(pat + re.escape(name) + r"\b", code):
            out.append((m.start(), "", form))
    return out


def arith_problems(name, text, raw, funcs):
    """The problems of the arithmetic of the bash script text (raw its `strip_text(text, True)`):
    `let`, `((...))`, `$[...]`, the integer and nameref attributes, and the arithmetic comparisons of
    `[[` are refused; an array subscript is `@`, `*` or digits; and in each `$((...))`, a command
    substitution is one of `ARITH_SOURCES` and every variable (by name, `$name` or `${name}`) is set
    only from those forms (a decimal literal, another arithmetic expansion, the output of a closed
    set of commands that print digits) and never by `read`, `for` and the like, nor from the
    environment."""
    probs = []

    def at(off):
        """The line of offset off."""
        return f"{name}:{text.count(chr(10), 0, off) + 1}"
    code = strip_text(text)
    for m in re.finditer(r"(?:^|(?<=[\s;&|(!{]))\(\(", code):
        probs.append(f"{at(m.start())}: an arithmetic command ((...)) evaluates its variables as code")
    for m in re.finditer(r"\$\[", raw):
        probs.append(f"{at(m.start())}: $[...] arithmetic is refused")
    for m in re.finditer(r"\[\[[^\n]*?\s-(eq|ne|lt|le|gt|ge)\s", raw):
        probs.append(f"{at(m.start())}: [[ ... -{m.group(1)} ... ]] evaluates its operands as arithmetic")
    for m in re.finditer(r"(?:^|(?<=[\s;&|(]))(?:declare|typeset|local|readonly|export)((?:\s+-[A-Za-z]+)+)", code):
        if re.search(r"[inf]", "".join(m.group(1).split()).replace("-", "")):
            probs.append(f"{at(m.start())}: the integer, nameref or function attribute (-i, -n, -f) is refused")
    for m in re.finditer(r"\$\{[!#]?([A-Za-z_][A-Za-z0-9_]*)\[([^\]]*)\]", raw):
        if not re.fullmatch(r"[@*]|[0-9]+", m.group(2)):
            probs.append(f"{at(m.start())}: the subscript [{m.group(2)[:20]}] of {m.group(1)} is arithmetic")
    for m in re.finditer(r"(?<![A-Za-z0-9_$])([A-Za-z_][A-Za-z0-9_]*)\[([^\]]*)\]\+?=", code):
        if not re.fullmatch(r"[0-9]+", m.group(2)):
            probs.append(f"{at(m.start())}: the subscript [{m.group(2)[:20]}] of {m.group(1)} is arithmetic")
    safe, judged = {}, set()

    def var_ok(v):
        """Whether every way raw sets v is one of `ARITH_SOURCES` (and at least one sets it)."""
        if v not in safe:
            sets = assignments(raw, code, v)
            safe[v] = bool(sets) and all(how == "assign" and any(f.match(rhs) for f in ARITH_SOURCES)
                                         for _, rhs, how in sets)
        return safe[v]
    for m in re.finditer(r"\$\(\(", raw):
        j, d = m.end(), 2
        while j < len(raw) and d:
            d += {"(": 1, ")": -1}.get(raw[j], 0)
            j += 1
        expr = raw[m.end():j - 2]
        for sub in re.finditer(r"\$\((?!\()((?:[^()]|\([^()]*\))*)\)", expr):
            if not any(f.match(sub.group()) for f in ARITH_SOURCES):
                probs.append(f"{at(m.start())}: the output of $({sub.group(1)[:30]}) is evaluated as arithmetic; "
                             "only commands that print digits may stand there")
        expr = re.sub(r"\$\((?!\()((?:[^()]|\([^()]*\))*)\)", " 0 ", expr)
        names = set(re.findall(r"\b[0-9]+#\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?", expr))
        expr = re.sub(r"\b[0-9]+#\$\{?[A-Za-z_][A-Za-z0-9_]*\}?", " 0 ", expr)
        names |= set(re.findall(r"\$\{#?([A-Za-z_][A-Za-z0-9_]*)\}", expr)) | \
            set(re.findall(r"\$([A-Za-z_][A-Za-z0-9_]*)", expr))
        rest = re.sub(r"\$\{#?[A-Za-z_][A-Za-z0-9_]*\}|\$[A-Za-z_][A-Za-z0-9_]*", " 0 ", expr)
        rest = re.sub(r"\b[0-9]+#[0-9A-Za-z@_]+|\b0[xX][0-9A-Fa-f]+|\b[0-9]+", " ", rest)
        names |= set(re.findall(r"[A-Za-z_][A-Za-z0-9_]*", rest))
        rest = re.sub(r"[A-Za-z_][A-Za-z0-9_]*", " ", rest)
        if not re.fullmatch(r"[\s+\-*/%&|^~!<>=?:,()]*", rest):
            probs.append(f"{at(m.start())}: arithmetic with a form the check does not read ({expr.strip()[:30]})")
        for v in sorted(names):
            if (m.start(), v) not in judged and not var_ok(v):
                judged.add((m.start(), v))
                probs.append(f"{at(m.start())}: {v} is used in arithmetic but is not set only from a literal, "
                             "arithmetic or a command that prints digits")
    return probs


def anchor_problems(name, text, raw, names):
    """The problems of the variables a trusted path starts from (`TRUSTED_PATH`: `here`, `root`,
    `ck`, `dest`, `sc`) in the bash script text (raw its raw form): for each one the file names a
    trusted script through, every way it is set must be an assignment of `ANCHOR_FORMS` (`here` and
    `root` exactly once), and each call of an `ANCHOR_PARAMS` function passes one of its words."""
    probs = []
    used = set()
    for m in re.finditer(r'\$(here|sc|root|ck|dest)/(?:scripts/)?([A-Za-z0-9_-]+\.(?:sh|py))', raw):
        if m.group(2) in names:
            used.add(m.group(1))
    code = strip_text(text)
    for v in sorted(used):
        sets = assignments(raw, code, v)
        for off, rhs, how in sets:
            line = f"{name}:{text.count(chr(10), 0, off) + 1}"
            if how != "assign":
                probs.append(f"{line}: {v} is set by {how}; a trusted path starts only from a fixed assignment")
            elif rhs not in ANCHOR_FORMS[v]:
                probs.append(f"{line}: {v}={rhs[:60]} is not a fixed form of the scripts' folder")
        if v in ANCHOR_ONCE and len(sets) != 1:
            off = sets[1][0] if len(sets) > 1 else raw.find("$" + v + "/")
            probs.append(f"{name}:{text.count(chr(10), 0, max(off, 0)) + 1}: {v} is set {len(sets)} times; a "
                         "trusted path starts from one assignment")
    for fn, (k, ok) in ANCHOR_PARAMS.items():
        for m in re.finditer(r"(?:^|(?<=[\s;&|(]))" + re.escape(fn) + r"\s", strip_text(text)):
            if text.startswith(fn + "()", m.start()):
                continue
            args = call_tokens(text, m.start())[1:]
            if len(args) < k or args[k - 1] not in ok:
                probs.append(f"{name}:{text.count(chr(10), 0, m.start()) + 1}: {fn} is given the scripts' folder "
                             f"{(args[k - 1] if len(args) >= k else '')[:40]}, not one of its fixed forms")
    return probs


def git_problems(where, args):
    """The problems of a git command with the arguments args (as written): its `-c` values in
    `GIT_CONFIG_OK`, `-C` and `--version` the only other global options, its subcommand and each
    option word in `GIT_SUBCOMMANDS`. A word that is not a literal stands only as an operand after
    the subcommand."""
    probs, i = [], 0
    while i < len(args):
        a = unquoted(args[i])
        if a == "-c" and i + 1 < len(args):
            v = unquoted(args[i + 1])
            if v not in GIT_CONFIG_OK:
                probs.append(f"{where}: git -c {args[i + 1][:40]} is not a configuration value the check takes")
            i += 2
        elif a == "-C" and i + 1 < len(args):
            i += 2
        elif a == "--version" and i == 0:
            return probs
        elif a is not None and a.startswith("-"):
            return probs + [f"{where}: git {a[:30]} is not a global option the check takes"]
        else:
            break
    if i >= len(args):
        return probs + [f"{where}: git without a subcommand the check reads"]
    sub = unquoted(args[i])
    subs = GIT_SUBCOMMANDS
    if re.split(r"[:@]", where)[0] in GIT_FETCH_SCRIPTS:
        subs = {**GIT_SUBCOMMANDS, **GIT_FETCH_SUBCOMMANDS}
    if sub not in subs:
        return probs + [f"{where}: git {args[i][:30]} is not a subcommand the check takes"]
    rest, j = args[i + 1:], 0
    if sub == "config" and (not rest or unquoted(rest[0]) != "--get"):
        probs.append(f"{where}: git config without --get first (it may write a setting)")
    while j < len(rest):
        a = unquoted(rest[j])
        if a == "--":
            break
        if a is not None and a.startswith("-") and a != "-":
            if a.split("=")[0] not in subs[sub]:
                probs.append(f"{where}: git {sub} {a[:30]} is not an option the check takes")
            if a in GIT_OPTION_VALUES:
                j += 1
        elif a is None and rest[j].lstrip('"').startswith("-"):
            probs.append(f"{where}: git {sub} {rest[j][:30]}: an option from a variable")
        j += 1
    return probs


def awk_problems(where, body):
    """The problems of the awk program body (a literal): no `system`, `getline`, `close`, `fflush`,
    `function`, no pipe, no output redirection (`>` in a `print` or `printf`, or any `>` that is not
    `>=`), and a call only of `AWK_CALLS`."""
    probs = []
    code = re.sub(r'"(?:[^"\\]|\\.)*"', '""', body)
    if re.search(r"\b(system|getline|close|fflush|function|func)\b", code) or \
            re.search(r"(?<!\|)\|(?!\|)", code) or re.search(r">(?!=)", code) or \
            re.search(r"\bprintf?\b[^;}\n]*>", code):
        probs.append(f"{where}: an awk program that runs a command, reads a file or writes one (system, getline, "
                     "a pipe, an output redirection)")
    for c in re.finditer(r"([A-Za-z_][A-Za-z0-9_]*)\s*\(", code):
        if c.group(1) not in AWK_CALLS:
            probs.append(f"{where}: the awk program calls {c.group(1)}, not a function of the closed list")
    return probs



def defined_functions(full, script=""):
    """The names of the functions a bash script defines where the check reads it: a definition
    `name() {` at a command position of the code (`strip_text`: no here-document body, no quoted
    text, no comment), outside the functions `without_selftests` blanks; and the names of those
    blanked functions themselves."""
    code = strip_text(without_selftests(full, script))
    names = set(re.findall(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{", code, re.M))
    blanked = "|".join(re.escape(n) for n in OUTSIDE_RELEASE.get(script, ()))
    names |= set(re.findall(r"^((?:[A-Za-z_][A-Za-z0-9_]*_)?selftest" + (f"|{blanked}" if blanked else "")
                            + r")\(\) \{", full, re.M))
    return names


def shell_state_problems(name, text, funcs):
    """The problems of the forms that change what the shell runs later, in the bash script text
    (its self-tests blanked): a here-document whose tag is not quoted and whose body holds `$(` or
    a backquote (the shell runs the command when it reads the document); `set -a` or `set -o
    allexport` (every later assignment of any form, `read` and `printf -v` among them, is then
    exported, `BASH_ENV` too); and `unset -f` or an `unset` of a function name (a later call then
    runs a program of that name)."""
    probs = []

    def at(off):
        """The line of offset off."""
        return f"{name}:{text.count(chr(10), 0, off) + 1}"
    docs = []
    code = strip_text(text, heredocs=docs)
    for off, tag, quoted, body in docs:
        if not quoted and ("$(" in body or "`" in body):
            probs.append(f"{at(off)}: the here-document {tag} is not quoted and holds a command substitution, "
                         "which the shell runs")
    for m in re.finditer(r"(?:^|(?<=[\s;&|(]))set\s+((?:[-+]o\s+[a-z]+\s*|[-+][A-Za-z]+\s*)+)", code):
        flags = m.group(1)
        if re.search(r"(?:^|\s)-[A-Za-z]*a", flags) or re.search(r"-o\s+allexport", flags):
            probs.append(f"{at(m.start())}: set -a (allexport) exports every later assignment, of any form")
    for m in re.finditer(r"(?:^|(?<=[\s;&|(]))unset\b([^;&|\n]*)", code):
        words = m.group(1).split()
        if any(w.startswith("-") and "f" in w for w in words) or any(w in funcs for w in words):
            probs.append(f"{at(m.start())}: unset of a function: a later call runs a program of that name")
    return probs


def trusted_names(base):
    """The plain names of the trusted base's scripts: each line `scripts/<name>` of the list."""
    out = set()
    with open(base, encoding="utf-8") as f:
        for line in f:
            m = re.fullmatch(r"scripts/([A-Za-z0-9_-]+\.(?:sh|py))", line.strip())
            if m:
                out.add(m.group(1))
    return out


def tool_problems(base, scripts):
    """The `tools` command's problems, and the tools seen: in a bash script, every command word is
    a builtin, a function of the scripts, an absolute path on the tool list, a command variable of
    the same file (`command_vars`) used as `"${NAME[@]}"` or `"$NAME"`, or a program of one of the
    `PLACES` on the tool list (`"$tc/bin/X"`, or a variable assigned only that); the program a call
    of a `WRAPPERS` function names is judged the same way. `eval`, a positional argument, a word
    from any other variable and a computed word (`$(...)` in command position) are problems. The
    bodies of the self-tests are not read (`without_selftests`). A Python script is checked by
    `python_problems`."""
    allowed = trusted_tools(base)
    names = trusted_names(base)
    seen, out = set(), []
    for t in sorted(allowed):
        b = os.path.basename(t)
        if b not in LEAF_TOOLS and b not in LAUNCHERS and b not in SHELLS and b not in COMPILER_OPTIONS \
                and b not in ("python3", "awk", "sed"):
            out.append(f"{os.path.basename(base)}: the tool {t} is none of the kinds the check knows (a leaf "
                       "tool, a launcher, an interpreter): classify it in release-data.py")
    texts = {s: open(s, encoding="utf-8").read() for s in scripts}
    funcs = set()
    for s, text in texts.items():
        if not s.endswith(".py"):
            funcs |= defined_functions(text, os.path.basename(s))
    for script, full in texts.items():
        base_name = os.path.basename(script)
        # a name of FIXED_VALUES given another value, in any quoting, in a shell or a Python script
        # (outside the self-tests: a shell script's as `without_selftests` blanks them, a Python
        # script's function `selftest`)
        if script.endswith(".py"):
            import ast
            try:
                skip = [(f.lineno, f.end_lineno) for f in ast.walk(ast.parse(full))
                        if isinstance(f, ast.FunctionDef) and f.name == "selftest"]
            except SyntaxError:
                skip = []
            scan_text = "\n".join("" if any(a <= k <= b for a, b in skip) else line
                                  for k, line in enumerate(full.split("\n"), 1))
        else:
            scan_text = without_selftests(full, base_name)
        for name, want in FIXED_VALUES.items():
            for m in re.finditer(re.escape(name) + r"""(?:=|["']\s*:\s*)["']?([^\s"';)]*)""", scan_text):
                if m.group(1) != want:
                    out.append(f"{base_name}:{scan_text.count(chr(10), 0, m.start()) + 1}: {name} is given "
                               f"{m.group(1)[:40]!r}; only {want} is taken")
        if script.endswith(".py"):
            out += python_problems(base_name, full, allowed, seen)
            continue
        text = without_selftests(full, base_name)
        out += form_problems(base_name, text, text, funcs, names)
        # a Python program in a quoted here-document: held to the rules of a Python script
        for m in re.finditer(r"<<-?\s*'PY'[^\n]*\n(.*?)\nPY$", text, re.M | re.S):
            out += python_problems(f"{base_name}@{text.count(chr(10), 0, m.start(1)) + 1}", m.group(1),
                                   allowed, seen)
        out += shell_state_problems(base_name, text, funcs)
        cvars = command_vars(text, allowed, seen)
        for v, probs in cvars.items():
            out += [f"{base_name}: {p}" for p in probs]
        places = {}
        for m in re.finditer(r"(?<![A-Za-z0-9_])([A-Za-z_][A-Za-z0-9_]*)=\"\$([A-Za-z_]+)(/[A-Za-z0-9_./+-]+)\"", text):
            if m.group(2) in PLACES:
                places.setdefault(m.group(1), set()).add(PLACES[m.group(2)] + m.group(3))
        for name in list(places):
            if len(places[name]) != 1 or len(re.findall(r"(?<![A-Za-z0-9_])" + re.escape(name) + r"\+?=", text)) \
                    != len(re.findall(r"(?<![A-Za-z0-9_])" + re.escape(name) + r'="\$', text)):
                del places[name]

        def judge(no, tok):
            """The problem with the command word tok (None when it is one the rules allow)."""
            u = unquoted(tok)
            tok = u if u is not None else tok
            if tok == "eval":
                return f"{base_name}:{no}: eval is refused"
            if tok in REFUSED_BUILTINS:
                return f"{base_name}:{no}: {tok} is refused (it runs or loads code, or changes what a word means)"
            m = COMMAND_VAR.match(tok)
            if m and m.group(1) in cvars and not cvars[m.group(1)]:
                return None
            if m and not m.group(2) and m.group(1) in places:
                tok = next(iter(places[m.group(1)]))
            pm = re.fullmatch(r'"\$([A-Za-z_]+)(/[A-Za-z0-9_./+-]+)"', tok)
            if pm and pm.group(1) in PLACES:
                tok = PLACES[pm.group(1)] + pm.group(2)
            lit = re.fullmatch(r'"(/[A-Za-z0-9_./+-]+)"', tok)
            if lit:
                tok = lit.group(1)
            if tok.startswith("<"):
                seen.add(tok)
                return None if tok in allowed else f"{base_name}:{no}: {tok} is not on the trusted base's tool list"
            if tok[:1] in ("$", '"', "'"):
                if re.fullmatch(r'"?\$\{?[0-9@*#?$!-]\}?"?', tok):
                    return f"{base_name}:{no}: {tok} runs a positional argument as a command"
                return f"{base_name}:{no}: {tok[:60]} runs a command from a variable or a computed word"
            if not tok or tok in SHELL_WORDS or tok in funcs or tok.startswith(("-", "\\", "<", ">")) \
                    or re.fullmatch(r"[0-9]*[<>].*|[*)(]+|.*\)", tok) or not re.search(r"[A-Za-z0-9]", tok):
                return None
            if tok.startswith("/"):
                seen.add(tok)
                return None if tok in allowed else f"{base_name}:{no}: {tok} is not on the trusted base's tool list"
            if re.fullmatch(r"[A-Za-z0-9_.+-]+", tok):
                return f"{base_name}:{no}: {tok} is run without an absolute path"
            return f"{base_name}:{no}: {tok[:60]} is not a command word the check reads"
        pa_body = re.search(r"^pa_run\(\) \{.*?^\}$", text, re.M | re.S)
        wrapper_body = {}
        for name in WRAPPERS:
            m = re.search(r"^" + re.escape(name) + r"\(\) \{([^\n]*\}$|.*?^\}$)", text, re.M | re.S)
            if m:
                wrapper_body[name] = (m.start(), m.end())
        prefixes = []
        words = shell_commands(text, prefixes)
        for no, v in prefixes:
            if v not in PREFIX_NAMES or CODE_NAMES.match(v):
                out.append(f"{base_name}:{no}: {v}=... in front of a command: not a name of the closed set")
        code = strip_text(text)
        for m in re.finditer(r"(?:^|(?<=[\s;&|(]))([A-Za-z_][A-Za-z0-9_]*)\+?=", code):
            if CODE_NAMES.match(m.group(1)):
                out.append(f"{base_name}:{text.count(chr(10), 0, m.start()) + 1}: {m.group(1)} is set; the shell "
                           "or a program it starts runs or searches its value")
        for m in re.finditer(r"(?:^|(?<=[\s;&|(]))(?:export|declare|typeset|readonly|local)\b[^;&|\n]*", code):
            for v in re.findall(r"[A-Za-z_][A-Za-z0-9_]*", m.group()):
                if CODE_NAMES.match(v):
                    out.append(f"{base_name}:{text.count(chr(10), 0, m.start()) + 1}: {v} is exported or declared; "
                               "the shell or a program it starts runs or searches its value")
        raw = strip_text(text, raw=True)
        out += arith_problems(base_name, text, raw, funcs)
        out += anchor_problems(base_name, text, raw, names)
        for no, w, off in words:
            if w in ('"', "'") or not w.strip("\x01"):
                continue  # the end of a quoted text that began on an earlier line, or its middle
            if "*" in w and "/" in w and in_case_pattern(text, off):
                continue
            tok = orig_token(text, off) if (w[:1] in ("$", '"', "'") or
                                            (w[:1] != "\x01" and any(c in w for c in "\\'\"\x01"))) else w
            if tok in ('"$@"', "$@") and any(a <= off < b for a, b in wrapper_body.values()):
                continue  # a wrapper's own start of its argument: each call is judged below
            p = judge(no, tok)
            if p:
                out.append(p)
            if w in WRAPPERS and w in funcs and not text.startswith(w + "()", off):
                args = call_tokens(text, off)[1:]
                k = WRAPPERS[w]
                rest = args[k:]
                if rest[:1] == ["--"]:
                    rest = rest[1:]
                while rest and re.match(r"[A-Za-z_][A-Za-z0-9_]*=", rest[0]):
                    rest = rest[1:]
                if not rest:
                    out.append(f"{base_name}:{no}: {w} without a program")
                    continue
                if rest[0] in ("/usr/bin/env",):
                    seen.add(rest[0])
                    rest = rest[1:]
                    while rest and (rest[0].startswith("-") or re.match(r"[A-Za-z_][A-Za-z0-9_]*=", rest[0])):
                        rest = rest[2:] if rest[0] in ("-u", "-P", "-S") else rest[1:]
                    if not rest:
                        continue
                if rest[0] in ('"$@"', "$@") and any(a <= off < b for a, b in wrapper_body.values()):
                    continue  # one wrapper handing its argument to another
                p = judge(no, rest[0])
                if p:
                    out.append(p + f" (the program of {w})")
                # the command the wrapper starts, held to the forms as if it stood alone (the phase-A
                # runner's own start of its literal script is the one exception, `form_problems`)
                if not (pa_body and pa_body.start() <= off < pa_body.end()):
                    out += [f"{base_name}:{no}:" + q.split(":", 2)[2] + f" (the program of {w})"
                            for q in form_problems(base_name, " ".join(rest) + "\n", "", funcs, names)]
    return out, seen


def selftest():
    """Plants for every rule: names and entries refused, the manifest, the copy, the late change,
    the rewriting of listed files only, the version, identity and Info.plist forms, the signature
    policy and the tool check. Returns the exit status."""
    bad = []

    def expect(name, cond):
        """Print one result line; remember a failure."""
        print(("  ok   " if cond else "  FAIL ") + name)
        if not cond:
            bad.append(name)

    def refused(fn):
        """Whether fn() raises Refused."""
        try:
            fn()
        except Refused:
            return True
        return False
    with tempfile.TemporaryDirectory(prefix="release-data-selftest.") as t:
        def tree(name, extra):
            """A small honest tree at t/name, with extra(root) applied."""
            r = os.path.join(t, name)
            os.makedirs(os.path.join(r, "html-multi", "-verso-data"))
            with open(os.path.join(r, "html-multi", "index.html"), "wb") as f:
                f.write(b'<meta name="ideil-source-url" content="https://github.com/o/r/blob/main">'
                        b'<!--ideil-identity-->x<!--/ideil-identity--> <a href="https://github.com/o/r/blob/main/a">')
            with open(os.path.join(r, "logo.png"), "wb") as f:
                f.write(b"png")
            extra(r)
            return r
        honest = tree("honest", lambda r: None)
        n, _ = take(honest, os.path.join(t, "copy"), os.path.join(t, "m.json"))
        expect("an honest tree is taken", n == 4 and os.path.isfile(os.path.join(t, "copy", "logo.png")))
        expect("the copy equals the manifest", compare(scan(os.path.join(t, "copy")),
                                                      load_manifest(os.path.join(t, "m.json"))) == [])

        def plant(name, fn):
            """take() of an honest tree with fn applied refuses it, and writes nothing outside."""
            r = tree(name, fn)
            ok = refused(lambda: take(r, os.path.join(t, name + "-copy"), os.path.join(t, name + ".json")))
            expect(f"refused: {name}", ok and not os.path.exists(os.path.join(t, "victim.html")))
        victim_dir = os.path.join(t, "victimdir")
        os.makedirs(victim_dir)
        plant("newline name", lambda r: os.makedirs(os.path.join(r, "q\n" + victim_dir)))
        plant("tab name", lambda r: open(os.path.join(r, "a\tb.html"), "w").close())
        plant("long name", lambda r: open(os.path.join(r, "x" * 250 + ".html"), "w").close())
        plant("10,000-character path", lambda r: deep(r, ["d" * 200] * 50))
        plant("a path of 1,206 bytes in 6 folders", lambda r: deep(r, ["d" * 200] * 6))
        plant("blank, quote and $( name", lambda r: open(os.path.join(r, "a $(touch x)'.html"), "w").close())
        plant("non-ASCII name", lambda r: open(os.path.join(r, "é.html"), "w").close())
        plant("bidi name", lambda r: open(os.path.join(r, "a‮gnp.html"), "w").close())
        plant("symbolic link", lambda r: os.symlink(victim_dir, os.path.join(r, "html-multi", "l")))
        plant("FIFO", lambda r: os.mkfifo(os.path.join(r, "f")))
        plant("hard link", lambda r: os.link(os.path.join(r, "logo.png"), os.path.join(r, "logo2.png")))
        plant("setuid bit", lambda r: os.chmod(os.path.join(r, "logo.png"), 0o4755))
        plant("fat Mach-O", lambda r: open(os.path.join(r, "fat"), "wb").write(
            struct.pack(">II", 0xCAFEBABE, 1) + bytes(64)))
        expect("a leading dash is accepted (the manual's -verso-data)", name_fault("-verso-data") is None)
        expect("'..' is refused", name_fault("..") is not None)
        # a late change: SRC changes after the copy (the second walk)
        late = tree("late", lambda r: None)
        orig = scan
        globals()["scan"] = lambda root: (open(os.path.join(late, "added"), "w").close(), orig(root))[1]
        try:
            expect("an entry added during the copy is refused",
                   refused(lambda: take(late, os.path.join(t, "late-copy"), os.path.join(t, "late.json"))))
        finally:
            globals()["scan"] = orig
        # check: a changed, an added and a removed file
        c = os.path.join(t, "copy")
        m = os.path.join(t, "m.json")
        with open(os.path.join(c, "extra"), "w") as f:
            f.write("x")
        expect("check names an added file", compare(scan(c), load_manifest(m)) == ["not in the phase-A manifest: extra"])
        os.remove(os.path.join(c, "extra"))
        with open(os.path.join(c, "logo.png"), "wb") as f:
            f.write(b"PNG")
        expect("check names a changed file", compare(scan(c), load_manifest(m)) == ["not the phase-A digest: logo.png"])
        os.symlink(victim_dir, os.path.join(c, "link"))
        expect("check refuses a symbolic link", refused(lambda: scan(c)))
        os.remove(os.path.join(c, "link"))
        # rewriting: only listed files, addressed under the given folder
        res = os.path.join(t, "res")
        os.makedirs(os.path.join(res, "html-multi"))
        with open(os.path.join(res, "html-multi", "index.html"), "wb") as f:
            f.write(b'<meta name="ideil-source-url" content="https://github.com/o/r/blob/main">'
                    b'<!--ideil-identity-->x<!--/ideil-identity--> "https://github.com/o/r/blob/main/a"')
        with open(os.path.join(res, "html-multi", "unlisted.html"), "wb") as f:
            f.write(b"<!--ideil-identity-->x<!--/ideil-identity-->")
        with open(os.path.join(victim_dir, "victim.html"), "wb") as f:
            f.write(b"<!--ideil-identity-->x<!--/ideil-identity-->")
        rewrite_listed(os.path.join(res, "html-multi"), m, "html-multi/", lambda d: stamp_identity(d, b"ID"))
        with open(os.path.join(res, "html-multi", "index.html"), "rb") as f:
            stamped = f.read()
        with open(os.path.join(res, "html-multi", "unlisted.html"), "rb") as f:
            unlisted = f.read()
        with open(os.path.join(victim_dir, "victim.html"), "rb") as f:
            victim = f.read()
        expect("the identity goes into a listed page", b"<!--ideil-identity-->ID<!--/" in stamped)
        expect("an unlisted page and a victim elsewhere are untouched",
               b">x<" in unlisted and b">x<" in victim)
        ref = "blob/" + "a" * 40
        expect("the Source links point at the commit",
               srclinks(os.path.join(res, "html-multi"), m, "html-multi/", ref) == ref
               and b"/blob/" + b"a" * 40 + b"/a" in open(os.path.join(res, "html-multi", "index.html"), "rb").read())
        expect("a rewrite through a symbolic link is refused",
               (os.symlink(os.path.join(victim_dir, "victim.html"), os.path.join(t, "l.html")) or True)
               and raises_os(lambda: rewrite_file(os.path.join(t, "l.html"), lambda d: d + b"!")))
        with open(os.path.join(res, "html-multi", "index.html"), "wb") as f:
            f.write(b'<meta name="ideil-source-url" content="https://evil/$(x)/blob/main">')
        expect("a Source address of another form is refused", refused(lambda: source_url(os.path.join(res, "html-multi"))))
        # values from the repository
        expect("the version 0.1.0 is taken", check_version('def version : String := "0.1.0"\n') == "0.1.0")
        for v in ("0.1/w /tmp/x", "0.1 x", "0.1\";x", "1", "0.1.0-" + "a" * 50, "$(id)"):
            expect(f"the version {v[:20]!r} is refused", refused(lambda v=v: check_version(f'def version : String := "{v}"')))
        expect("two version lines are refused", refused(lambda: check_version(
            'def version : String := "1.0"\ndef version : String := "2.0"\n')))
        expect("the toolchain name is taken", check_toolchain("leanprover/lean4:v4.36.0\n")[1] == "4.36.0")
        expect("a toolchain name with .. is refused", refused(lambda: check_toolchain("leanprover/lean4:v4.36.0/../..\n")))
        good_id = "0.1.0 (commit 0123456789ab, source 0123456789ab, inputs 0123456789ab, Lean 4.36.0, 1970-01-01)"
        expect("an identity of the release's form is taken", check_identity(good_id, "0.1.0") == good_id)
        expect("an identity with another version is refused", refused(lambda: check_identity(good_id, "0.2.0")))
        # Info.plist
        com = os.path.join(t, "Info.plist")
        with open(com, "wb") as f:
            plistlib.dump(INFO_PLIST, f)
        make_plist(com, os.path.join(t, "out.plist"), "0.1.0", good_id)
        with open(os.path.join(t, "out.plist"), "rb") as f:
            got = plistlib.load(f)
        expect("Info.plist is written from the fixed key set", got["CFBundleVersion"] == "0.1.0"
               and got["IDEiLBuildIdentity"] == good_id and set(got) == set(INFO_PLIST) | {"IDEiLBuildIdentity"})
        for key, val in (("LSEnvironment", {"DYLD_INSERT_LIBRARIES": "/tmp/x.dylib"}),
                         ("CFBundleURLTypes", [{"CFBundleURLSchemes": ["x"]}]),
                         ("NSPrincipalClass", "Other")):
            d = dict(INFO_PLIST)
            d[key] = val
            with open(com, "wb") as f:
                plistlib.dump(d, f)
            expect(f"a committed Info.plist with {key} is refused",
                   refused(lambda: make_plist(com, os.path.join(t, key + ".plist"), "0.1.0", good_id)))
        # the signature policy
        expect("an ad hoc GUI must carry adhoc and runtime", signing_policy("-", "Contents/MacOS/IDEiL") == (0x10002, {}))
        expect("the engine launcher may load the toolchain's libraries",
               signing_policy("-", "Contents/MacOS/ideil-engine-rt")[1] == NO_LV)
        # the tool check
        s = os.path.join(t, "s.sh")
        with open(s, "w") as f:
            f.write("f() { :; }\nf; /usr/bin/true | /usr/bin/perl -e 1\nsed -n p x # sed in a comment\n"
                    "echo 'perl in a string'; x=\"$(/bin/ls)\"\n")
        b = os.path.join(t, "tb.txt")
        with open(b, "w") as f:
            f.write("#tool /usr/bin/true\n#tool /bin/ls\n")
        probs, seen = tool_problems(b, [s])
        expect("the tool check names an unlisted tool and a bare name only",
               sorted(p.split(": ", 1)[1] for p in probs) == ["/usr/bin/perl is not on the trusted base's tool list",
                                                               "sed is run without an absolute path"]
               and seen == {"/usr/bin/true", "/usr/bin/perl", "/bin/ls"})
        # every form that hides a command or runs one from a variable is named, line by line
        hidden_forms = ['id="$(X="$t" bash scripts/identity.sh)"', "y=$(A=1 perl -e 1)", 'eval "curl http://x"',
                        "cmd=sed; $cmd -n p", "f() { :; }; f; awk 1 </dev/null", '"$(echo /usr/local/bin/evil)"',
                        "time  perl -e 1", "nice perl", "sudo perl", "/usr/bin/env -i FOO=1 perl -e 1", "coproc perl",
                        "$(echo /usr/local/bin/evil) -x", '"$1" -x', 'p="$tc/bin/perl"; "$p" build',
                        '/usr/bin/true \\\n  && perl -e 1', 'sealed_env() { /usr/bin/env -i "$@"; }',
                        'sealed_env "$lake" x']
        with open(s, "w") as f:
            f.write("\n".join(hidden_forms) + "\n")
        with open(b, "w") as f:
            f.write("#tool /usr/bin/true\n#tool /usr/bin/env\n")
        probs, _ = tool_problems(b, [s])
        lines = {int(p.split(":")[1]) for p in probs}
        want = set(range(1, 16)) | {17, 18}  # line 15 continues on 16; 17 defines the wrapper
        expect("every hidden or computed command form is named on its line",
               want - {17} <= lines and 17 not in lines and "s.sh:3: eval is refused" in probs)
        with open(s, "w") as f:
            f.write('PY=(/usr/bin/true -x)\nRD=("${PY[@]}" "$here/x.py")\n"${RD[@]}" a\n"${PY[@]}" b\n'
                    'lake="$tc/bin/lake"\n"$lake" build\n"$tc/bin/lean" --version\n')
        with open(b, "w") as f:
            f.write("#tool /usr/bin/true\n#tool <toolchain>/bin/lake\n#tool <toolchain>/bin/lean\n")
        probs, seen = tool_problems(b, [s])
        expect("command variables from absolute literals and the toolchain's programs pass",
               probs == [] and {"<toolchain>/bin/lake", "<toolchain>/bin/lean", "/usr/bin/true"} <= seen)
        py = os.path.join(t, "s.py")
        with open(py, "w") as f:
            f.write("import os, subprocess\ndef ok():\n    subprocess.run(['/usr/bin/true'])\n"
                    "def bad(tc, x):\n    subprocess.run([os.path.join(x, 'bin/perl')])\n"
                    "    subprocess.run(['/usr/bin/true'], shell=True)\n    os.system('perl')\n"
                    "    c = x\n    subprocess.run(c)\n    subprocess.Popen([x])\n"
                    "def wrap(cmd):\n    return subprocess.run(cmd)\nwrap(['perl'])\nwrap(['/usr/bin/true'])\n")
        with open(b, "w") as f:
            f.write("#tool /usr/bin/true\n")
        probs, _ = tool_problems(b, [py])
        lines = sorted({int(p.split(":")[1]) for p in probs})
        expect("Python: a computed program, shell=, os.system, a name and a wrapper's bare name are named",
               lines == [5, 6, 7, 9, 10, 13])
        # the forms that run a string as code or a file named at run time (each line one plant), and
        # the accepted forms beside them
        forms = ["trap 'perl -e 1' EXIT", 'bash -c "perl -e 1"', "/bin/sh -ec 'x'",
                 "/usr/bin/python3 -I -S -c \"import os; os.system('x')\"", "/usr/bin/python3 -m json.tool",
                 "/usr/bin/python3 x.py", """/usr/bin/awk 'BEGIN{system("x")}'""",
                 """/usr/bin/awk '{ print | "sh" }'""", """/usr/bin/awk 'BEGIN { "date" | getline d }'""",
                 "/usr/bin/awk -f prog.awk x", ". /tmp/computed", 'source "$x/thing"',
                 'here="$(/usr/bin/mktemp -d)"; source "$here/x.sh"', 'PY=(/usr/bin/python3 -c)',
                 '"${PY[@]}" "print(1)"']
        accepted = ["f() { :; }", "trap f EXIT", "trap - INT", '/usr/bin/python3 -I -S "$here/tree-export.py"',
                    "/usr/bin/python3 --version",
                    "/usr/bin/awk -v k=1 '$1 == k || $2 == k { print $2 }' x",
                    'here="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"', 'source "$here/release-lib.sh"']
        with open(s, "w") as f:
            f.write("\n".join(forms + accepted) + "\n")
        with open(b, "w") as f:
            f.write("#tool /usr/bin/python3\n#tool /usr/bin/awk\n#tool /bin/sh\nscripts/tree-export.py\nscripts/release-lib.sh\n")
        probs, _ = tool_problems(b, [s])
        flines = {int(p.split(":")[1]) for p in probs if not p.endswith("tool list") and "without an absolute" not in p}
        # (line 14 defines the array that line 15 runs; the accepted forms' own assignment of `here` is its
        # second one in the file, after the planted one on line 13)
        expect("every form that runs a string as code or a file named at run time is named on its line, "
               "and only those", flines == (set(range(1, len(forms) + 1)) - {14}) | {15, len(forms) + 7})
        # the refused forms: what a launcher starts is judged too, a shell or Python runs only a trusted
        # script, sed and awk programs are literals of their closed grammar, a command inside arithmetic
        # is a command, a source names a trusted script (each line one plant)
        closed = ["echo $(( $(/usr/bin/id -u) + 1 ))", "y=$(( $(/usr/bin/id -u) + 1 ))",
                  "[ $(( $(/usr/bin/whoami) )) ]", "/bin/bash -o errexit -c 'x'", "/bin/bash --norc -c 'x'",
                  "/bin/bash /tmp/x.sh", "/usr/bin/sandbox-exec -p '(version 1)' /bin/sh -c 'x'",
                  "/usr/bin/sandbox-exec -f p.sb /bin/bash -c x", "/usr/bin/nohup sh -c x", "/usr/bin/nohup /bin/sh -c x",
                  'source "$here/../x.sh"', 'source "$here/other.sh"', "/usr/bin/python3 -I -S /tmp/evil.py",
                  "/usr/bin/python3 -I -S -- x.py", "/usr/bin/python3 -IS x.py",
                  "/usr/bin/python3 -I -S -X importtime \"$here/tree-export.py\"",
                  "/usr/bin/python3 -I -S -E \"$here/tree-export.py\"", "/usr/bin/python3 -S \"$here/tree-export.py\"",
                  "/usr/bin/sed 'w;p' x", "/usr/bin/sed -e 'e date' x",
                  "/usr/bin/sed 'w /tmp/out' x", "/usr/bin/sed 's/a/b/w /tmp/out' x", "/usr/bin/sed -i '' 's/a/b/' x",
                  '/usr/bin/sed "s|^|$f|" x', "/usr/bin/awk 'BEGIN { print \"x\" > \"/tmp/out\" }'",
                  "/usr/bin/awk -v x=1 'BEGIN { while ((getline l < \"/tmp/f\") > 0) print l }'",
                  '/usr/bin/awk "{ print $1 }" x', "/usr/bin/env -i HOME=/x /bin/bash -c x",
                  "/usr/bin/xargs -0 /bin/sh -c x", "exec /bin/sh -c 'x'", "command -p /bin/sh -c 'x'",
                  "/usr/bin/env -S 'sh -c x'", "/bin/bash"]
        fine = ['here="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"', 'root="$(cd "$here/.." && pwd -P)"',
                '/bin/bash "$here/release-lib.sh" a', "/bin/bash scripts/release-lib.sh", '/bin/bash "$root/scripts/release-lib.sh"',
                "/usr/bin/python3 -I -S - <<'PY'\nx = 1\nPY", "/usr/bin/sed -n '1s/^# id: //p' m",
                "/usr/bin/sed 's|/|--|g; s|:|---|g' m", "/usr/bin/sed -n '/^a/,/b$/p' m", "/usr/bin/sed '/^$/d' m",
                "/usr/bin/awk '$1 >= 2 { print $1 }' m", 't=$(( $(/bin/date +%s) - 1 ))',
                '/usr/bin/env -i HOME=/x /usr/bin/python3 -I -S "$here/tree-export.py"']
        with open(s, "w") as f:
            f.write("\n".join(closed + fine) + "\n")
        with open(b, "w") as f:
            f.write("#tool /usr/bin/python3\n#tool /usr/bin/awk\n#tool /bin/sh\n#tool /bin/bash\n#tool /usr/bin/env\n"
                    "#tool /usr/bin/xargs\n#tool /usr/bin/sed\n#tool /usr/bin/sandbox-exec\n#tool /usr/bin/nohup\n"
                    "#tool /bin/date\n#tool /usr/bin/perl\n#tool /usr/bin/dirname\nscripts/tree-export.py\n"
                    "scripts/release-lib.sh\n")
        probs, _ = tool_problems(b, [s])
        clines = {int(p.split(":")[1]) for p in probs if p.startswith("s.sh:")}
        expect("every closed-form plant is named on its line (launchers, shells, Python, sed, awk, arithmetic, "
               "source), and no accepted form", clines == set(range(1, len(closed) + 1))
               and [p for p in probs if p.startswith("tb.txt:")] ==
               ["tb.txt: the tool /usr/bin/perl is none of the kinds the check knows (a leaf tool, a launcher, an "
                "interpreter): classify it in release-data.py"])
        # each form that once hid a program from this check, alone in a script, is named, with the rule
        # that names it (the arithmetic of a variable's value, a case arm, an assignment in front of a
        # command or for env, the builtins that run code, git's configuration and subcommands, Python
        # from a here-document that is not quoted, the variables a trusted path starts from, awk's calls)
        sq = "'"
        evasions = [
            ("a command in a variable's value used in arithmetic", "a=(); i=" + sq + "x[$(/tmp/evil)]" + sq +
             "; echo $(( i ))", "i is used in arithmetic"),
            ("let", "let " + sq + "x[$(/tmp/evil)]=1" + sq, "let is refused"),
            ("an awk print with >=", "/usr/bin/awk " + sq + '{print >= "/tmp/x"}' + sq, "an output redirection"),
            ("an awk call of a function outside the list", "/usr/bin/awk " + sq + '{ sy" "stem("x") }' + sq,
             "calls stem"),
            ("BASH_ENV in front of a trusted script", 'BASH_ENV=/tmp/evil /bin/bash "$here/release-lib.sh"',
             "BASH_ENV=... in front of a command"),
            ("a trusted script run with -c after it", '/bin/bash "$here/release-lib.sh" -c x', "here is set 0 times"),
            ("a program in a case arm", "case x in x) /tmp/evil ;; esac", "/tmp/evil is not on"),
            ("enable -f", "enable -f /tmp/evil.dylib evil", "enable is refused"),
            ("BASH_ENV given by env", '/usr/bin/env BASH_ENV=/tmp/evil /bin/bash "$here/release-lib.sh"',
             "env sets BASH_ENV"),
            ("an escaped eval", "\\eval /bin/echo", "eval is refused"),
            ("export -f", "export -f f", "function attribute"),
            ("git -c alias", "/usr/bin/git -c alias.x=" + sq + "!sh -c y" + sq + " x", "git -c alias.x"),
            ("git -c core.pager", "/usr/bin/git -c core.pager=" + sq + "sh -c x" + sq + " log", "git -c core.pager"),
            ("git -c diff.external", "/usr/bin/git -c diff.external=/tmp/evil diff", "git -c diff.external"),
            ("git -c core.hooksPath", "/usr/bin/git -c core.hooksPath=/tmp/h commit -m x", "git -c core.hooksPath"),
            ("here set to another folder", 'here=/tmp/evil\n/bin/bash "$here/release-lib.sh"', "here=/tmp/evil"),
            ("here set to another folder for Python", 'here=/tmp/evil\n/usr/bin/python3 -I -S "$here/release-data.py" x',
             "here=/tmp/evil"),
            ("mapfile -C", "mapfile -C " + sq + "/bin/sh -c x" + sq + " -c 1 a < f", "mapfile is refused"),
            ("PROMPT_COMMAND", "PROMPT_COMMAND=" + sq + "/bin/echo x" + sq, "PROMPT_COMMAND is set"),
            ("Python from an unquoted here-document", "/usr/bin/python3 -I -S - <<PY\nimport os; os.system('$x')\nPY",
             "not a here-document quoted"),
            ("root taken from the working folder", 'cd /tmp/evil\nroot=$PWD\n/bin/bash "$root/scripts/release-lib.sh"',
             "root=$PWD"),
            ("awk's system with a blank before its parenthesis", "/usr/bin/awk " + sq + '{ system ("/tmp/evil") }' + sq,
             "calls system"),
            ("a quoted git", '"/usr/bin/git" -c core.pager=/tmp/evil log', "git -c core.pager"),
            ("eval with an escaped letter", "e\\val /bin/echo x", "eval is refused"),
            ("a subscript assigned from a command", "x[$(/tmp/evil)]=1", "the subscript"),
            ("a subscript inside a quoted expansion", 'a=(1); /bin/echo "${a[$(/tmp/evil)]}"', "the subscript"),
            ("Python from a here-document with another tag", "/usr/bin/python3 -I -S - <<" + sq + "EOF" + sq +
             "\nimport os\nEOF", "not a here-document quoted"),
            ("git -c core.sshCommand", "/usr/bin/git -c core.sshCommand=/tmp/evil status", "git -c core.sshCommand"),
            ("git --exec-path", "/usr/bin/git --exec-path=/tmp/evil status", "git --exec-path"),
            ("a program in the second arm of a one-line case", "case x in a) : ;; b|c) /tmp/evil ;; esac",
             "/tmp/evil is not on"),
            ("a nameref for here", 'declare -n here=x; x=/tmp/evil; /bin/bash "$here/release-lib.sh"', "nameref"),
            ("here read from a file", 'here="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"\n'
             'read -r here < /tmp/f\n/bin/bash "$here/release-lib.sh"', "here is set by read"),
            ("an arithmetic command", "x=" + sq + "a[$(/tmp/evil)]" + sq + "; (( x ))", "an arithmetic command"),
            ("[[ -eq ]]", "x=" + sq + "a[$(/tmp/evil)]" + sq + "; [[ $x -eq 1 ]]", "evaluates its operands"),
            ("PYTHONSTARTUP given by env",
             '/usr/bin/env PYTHONSTARTUP=/tmp/evil.py /usr/bin/python3 -I -S "$here/release-data.py" x',
             "env sets PYTHONSTARTUP"),
            ("root set by printf -v", 'printf -v root %s /tmp/evil; /bin/bash "$root/scripts/release-lib.sh"',
             "root is set by printf -v"),
            ("git -c alias of a subcommand", "/usr/bin/git -c alias.status=" + sq + "!/tmp/evil" + sq + " status",
             "git -c alias.status"),
            ("a file's text used in arithmetic", 't="$(/bin/cat /tmp/f)"; /bin/echo $(( t + 1 ))',
             "t is used in arithmetic"),
            ("Python fed by a pipe", "/bin/cat /tmp/p.py | /usr/bin/python3 -I -S - <<" + sq + "PY" + sq + "\nPY",
             "not a here-document quoted"),
            ("a loader variable in front of a command", "DYLD_INSERT_LIBRARIES=/tmp/evil.dylib /bin/date",
             "DYLD_INSERT_LIBRARIES=... in front"),
            ("an escaped trap", "\\trap " + sq + "/tmp/evil" + sq + " EXIT", "trap runs the string"),
            ("git clone", "/usr/bin/git -C x clone --upload-pack=/tmp/evil a b", "git clone is not"),
            ("$[...] arithmetic", "x=" + sq + "a[$(/tmp/evil)]" + sq + "; /bin/echo $[ x ]", "$[...]"),
            ("a command substitution in an unquoted here-document", "/bin/cat >/dev/null <<TXT\n$(/tmp/evil)\nTXT",
             "the here-document TXT is not quoted"),
            ("a backquote in an unquoted here-document", "/bin/cat >/dev/null <<TXT\n`/tmp/evil`\nTXT",
             "the here-document TXT is not quoted"),
            ("two here-documents on the line of python3",
             "/usr/bin/python3 -I -S - <<PY 3<<" + sq + "PY" + sq + "\nprint(1)\nPY\nx\nPY", "not a here-document quoted"),
            ("BASH_ENV set by read under set -a", 'set -a\nread -r BASH_ENV <<< /tmp/evil\n/bin/bash "$here/identity.sh"',
             "set -a"),
            ("BASH_ENV set by printf -v under set -o allexport",
             'set -o allexport\nprintf -v BASH_ENV %s /tmp/evil\n/bin/bash "$here/identity.sh"', "set -a"),
            ("BASH_ENV set by a default expansion under set -a",
             'set -ea\n: "${BASH_ENV:=/tmp/evil}"\n/bin/bash "$here/identity.sh"', "set -a"),
            ("a function name read from a here-document", "/bin/cat >/dev/null <<" + sq + "TXT" + sq +
             "\nperl() {\nTXT\nperl -e x", "perl is run without an absolute path"),
            ("a function defined only inside a self-test", "x_selftest() {\n  perl() { :; }\n}\nperl -e x",
             "perl is run without an absolute path"),
            ("unset -f of a function", "perl() { :; }\nunset -f perl\nperl -e x", "unset of a function"),
            ("unset of a function name", "perl() { :; }\nunset perl\nperl -e x", "unset of a function"),
            ("a compiler plug-in", "/usr/bin/cc -fplugin=/tmp/evil.dylib -c -x c /dev/null", "cc -fplugin"),
            ("xcrun starting python3 -c", "/usr/bin/xcrun python3 -c x", "python3 -c"),
            ("a wrapper starting bash -c", "run() { shift 2; \"$@\"; }\nrun a b /bin/bash -c x", "bash -c x"),
            ("a wrapper starting awk's system", "run() { shift 2; \"$@\"; }\nrun a b /usr/bin/awk " + sq +
             'BEGIN{system("x")}' + sq, "an awk program that runs a command"),
            ("a wrapper starting sed's e", "run() { shift 2; \"$@\"; }\nrun a b /usr/bin/sed -n " + sq + "1e x" + sq +
             " f", "a sed program outside"),
            ("a wrapper starting python3 -c", "sealed_env() { /usr/bin/env -i \"$@\"; }\n"
             "sealed_env /usr/bin/python3 -c x", "python3 -c"),
            ("Python: bash -c in a list", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport subprocess\nsubprocess.run(['/bin/bash', '-c', 'x'])\nPY", "bash -c runs a string"),
            ("Python: env starting a program off the list", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport subprocess\nsubprocess.run(['/usr/bin/env', '/usr/bin/perl', '-e', 'x'])\nPY",
             "env starts /usr/bin/perl"),
            ("Python: __import__", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\n__import__('os').system('x')\nPY", "__import__ runs"),
            ("Python: exec", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq + "\nexec('x')\nPY", "exec runs"),
            ("Python: eval of compile", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\neval(compile('x', 'x', 'exec'))\nPY", "eval runs"),
            ("Python: a name imported from subprocess", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nfrom subprocess import run\nrun(['/tmp/evil'])\nPY", "from subprocess import run"),
            ("Python: a name imported from os", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nfrom os import execv\nexecv('/bin/sh', ['sh'])\nPY", "from os import execv"),
            ("Python: getattr on os", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport os\ngetattr(os, 'sys' + 'tem')('x')\nPY", "getattr on os"),
            ("Python: subprocess under another name", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport subprocess as sp\nsp.run(['/tmp/evil'])\nPY", "import subprocess as sp"),
            ("Python: os under another name", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport os as o\no.posix_spawn('/bin/sh', ['sh'], {})\nPY", "import os as o"),
            ("git fetch outside the fetching script", "/usr/bin/git -C x fetch -q --no-tags origin r",
             "git fetch is not a subcommand"),
            ("git config outside the fetching script", "/usr/bin/git -C x config --get remote.origin.url",
             "git config is not a subcommand"),
            ("a graft file other than /dev/null", "GIT_GRAFT_FILE=/tmp/g /usr/bin/git -C x status --porcelain",
             "GIT_GRAFT_FILE is given '/tmp/g'"),
            ("a graft file given by env", "/usr/bin/env GIT_GRAFT_FILE=/tmp/g /usr/bin/git -C x status --porcelain",
             "GIT_GRAFT_FILE is given '/tmp/g'"),
        ]
        missed = []
        for what, body, rule in evasions:
            with open(s, "w") as f:
                f.write("#!/bin/bash\n" + body + "\n")
            probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [s])
            if not any(rule in p for p in probs):
                missed.append(f"{what}: {probs[:2]}")
        expect(f"each of the {len(evasions)} forms that once hid a program is named by its rule"
               + (f" (missed: {missed})" if missed else ""), not missed)
        # the forms the check does not know: each passes it and runs code. The check is a pattern
        # check over the scripts' own forms, not a parser of bash or Python; what a release runs is
        # fixed by the trusted-base digest and by review (docs/design/proofs-package.md, "What the
        # tool check reads"). A form closed later moves to the list above.
        known_pass = [
            ("a relative trusted path after a cd elsewhere", 'cd /tmp/evil && /bin/bash scripts/identity.sh'),
            ("a trusted script appended to through a redirection",
             'exec 3>>"$here/identity.sh"\nprintf x >&3\n/bin/bash "$here/identity.sh"'),
            ("a function defined after its call", "perl -e x\nperl() { :; }"),
            ("a function defined in a branch that never runs", "if false; then\n  perl() { :; }\nfi\nperl -e x"),
            ("HOME in front of git (its configuration file)", 'HOME=/tmp/evil /usr/bin/git -C x status --porcelain'),
            ("Python: asyncio's shell", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport asyncio\nasyncio.run(asyncio.create_subprocess_shell('x'))\nPY"),
            ("Python: ctypes' system", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport ctypes\nctypes.CDLL(None).system(b'x')\nPY"),
            ("Python: ctypes loading a library", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport ctypes\nctypes.CDLL('/tmp/evil.dylib')\nPY"),
            ("Python: git's options in a starred list", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport subprocess\na = ['-c', 'alias.x=!/tmp/evil']\nsubprocess.run(['/usr/bin/git', *a, 'x'])\nPY"),
            ("Python: importlib", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport importlib\nimportlib.import_module('subprocess').run(['/tmp/evil'])\nPY"),
            ("Python: a trusted script appended to, then run", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport subprocess\nopen('/tmp/s/identity.sh', 'a').write('x')\n"
             "subprocess.run(['/bin/bash', '/tmp/s/identity.sh'])\nPY"),
            ("Python: pickle", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport pickle\npickle.loads(b'x')\nPY"),
            ("Python: a module from a changed search path", "/usr/bin/python3 -I -S - <<" + sq + "PY" + sq +
             "\nimport sys\nsys.path.insert(0, '/tmp/evil')\nimport evilmod\nPY"),
        ]
        caught = []
        for what, body in known_pass:
            with open(s, "w") as f:
                f.write("#!/bin/bash\nhere=\"$(cd \"$(/usr/bin/dirname \"${BASH_SOURCE[0]}\")\" && pwd -P)\"\n"
                        + body + "\n")
            probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [s])
            if probs:
                caught.append(f"{what}: {probs[:1]}")
        expect(f"each of the {len(known_pass)} forms the check does not know passes it (held by the "
               "trusted-base digest and review; move a form it now names to the list above)"
               + (f" (named: {caught})" if caught else ""), not caught)
        with open(py, "w") as f:
            f.write("import subprocess\ndef f(x):\n    subprocess.run(['/usr/bin/git', '-c', 'core.pager=/tmp/evil', 'log'])\n"
                    "    subprocess.run(['/usr/bin/git', 'clone', x])\n"
                    "    subprocess.run(['/usr/bin/git', '-c', 'core.hooksPath=/dev/null', 'rev-parse', 'HEAD'])\n")
        probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [py])
        expect("Python: git's -c values and literal subcommands are held to the same closed sets",
               sorted(int(p.split(":")[1]) for p in probs) == [3, 4])
        # and the forms the release's scripts use for these are accepted
        with open(s, "w") as f:
            f.write('#!/bin/bash\nhere="$(cd "$(/usr/bin/dirname "${BASH_SOURCE[0]}")" && pwd -P)"\n'
                    'root="$(cd "$here/.." && pwd -P)"\nt=$(/bin/date +%s); i=0; i=$((i + 1))\n'
                    'echo "$(( $(/bin/date +%s) - t )) s $i"\n'
                    'case "$x" in a) /bin/date ;; b|c) /bin/date ;; esac\n'
                    'LC_ALL=C /usr/bin/sort x; /usr/bin/env -i PATH=/usr/bin:/bin HOME="$root" /bin/date\n'
                    '/usr/bin/git -c core.hooksPath=/dev/null -C "$root" ls-files -z --others -- x\n'
                    '/bin/bash "$here/release-lib.sh" a; /bin/bash "$root/scripts/release-lib.sh"\n'
                    "/usr/bin/python3 -I -S - x <<'PY'\nimport sys\nPY\n"
                    "/usr/bin/awk '$1 >= 2 { print substr($1, 1, 3) }' x\n")
        probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [s])
        expect("the accepted forms of these rules pass", probs == [] or print(probs))
        # the fetching script alone may fetch and read a setting; even there a write of a setting and
        # a fetch option that names a program are refused, and grafts are turned off only by /dev/null
        fp = os.path.join(t, "fetch-packages.sh")
        with open(fp, "w") as f:
            f.write('#!/bin/bash\n/usr/bin/git -C x fetch -q --no-tags --no-filter --refetch origin r\n'
                    '/usr/bin/git -C x config --get remote.origin.url\n'
                    'GIT_GRAFT_FILE=/dev/null GIT_NO_REPLACE_OBJECTS=1 /usr/bin/git -C x status --porcelain\n'
                    '/usr/bin/git -c credential.helper= -c core.askPass= -C x fetch -q origin r\n')
        probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [fp])
        expect("the fetching script's fetch, its read of a setting and grafts turned off pass", probs == [] or print(probs))
        with open(fp, "w") as f:
            f.write('#!/bin/bash\n/usr/bin/git -C x config remote.origin.url /tmp/x\n'
                    '/usr/bin/git -C x fetch --upload-pack=/tmp/evil origin r\n'
                    '/usr/bin/git -C x config --add core.sshCommand /tmp/evil\n'
                    '/usr/bin/git -c credential.helper=/tmp/evil -C x fetch -q origin r\n')
        probs, _ = tool_problems(os.path.join(HERE, "trusted-base.txt"), [fp])
        expect("in the fetching script, a write of a setting, a fetch option outside its list and a helper are named",
               sorted({int(p.split(":")[1]) for p in probs}) == [2, 3, 4, 5])
        # a Python program in a quoted here-document is held to the Python rules
        with open(s, "w") as f:
            f.write("/usr/bin/python3 -I -S - <<'PY'\nimport subprocess\nsubprocess.run(['perl'])\nPY\n")
        probs, _ = tool_problems(b, [s])
        expect("a here-document's Python program that starts an unlisted program is named",
               any("s.sh@2" in p and "perl" in p for p in probs))
        # a trusted Python script run as the release runs it (`-I -S`) never imports a module of its
        # own folder: stand-ins for the standard library beside a copy of this script write a marker
        # when imported, and none may be written
        import subprocess
        shadow = os.path.join(t, "shadow")
        os.makedirs(shadow)
        mark = os.path.join(t, "shadow-imported")
        for mod in ("json", "plistlib", "hashlib", "os", "re", "stat", "subprocess", "sitecustomize",
                    "usercustomize", "importlib", "tempfile", "struct"):
            with open(os.path.join(shadow, mod + ".py"), "w") as f:
                f.write(f"open({mark!r}, 'a').write({mod!r})\n")
        with open(os.path.join(shadow, "evil.pth"), "w") as f:
            f.write(f"import os; open({mark!r}, 'a').write('pth')\n")
        os.makedirs(os.path.join(shadow, "__pycache__"))
        with open(os.path.abspath(__file__), "rb") as src, open(os.path.join(shadow, "release-data.py"), "wb") as dst:
            dst.write(src.read())
        subprocess.run(["/usr/bin/python3", "-I", "-S", os.path.join(shadow, "release-data.py"), "version",
                        os.path.join(shadow, "missing.lean")], cwd=shadow, capture_output=True,
                       env={"PYTHONPATH": shadow, "PYTHONSTARTUP": os.path.join(shadow, "os.py")})
        expect("a trusted script run with -I -S imports no module beside it (stand-ins for json, plistlib, "
               "hashlib, sitecustomize, a .pth file)", not os.path.exists(mark))
        # the version the sealed build compiled must be the form-checked literal
        vf = os.path.join(t, "version.txt")
        with open(vf, "w") as f:
            f.write("0.1.0\n")
        expect("the sealed build's version equal to the literal is taken", sealed_version(vf, "0.1.0") == "0.1.0")
        decoy = 'namespace Decoy\ndef version : String := "9.9.9"\nend Decoy\n'
        expect("a decoy literal (another namespace's `def version`) is refused against the compiled one",
               check_version(decoy) == "9.9.9" and refused(lambda: sealed_version(vf, check_version(decoy))))
        with open(vf, "w") as f:
            f.write("0.1.0\n0.2.0\n")
        expect("a version file of two lines is refused", refused(lambda: sealed_version(vf, "0.1.0")))
        # the final verification refuses a symbolic link anywhere in the bundle
        app = os.path.join(t, "app")
        os.makedirs(os.path.join(app, "Contents", "Resources"))
        os.symlink(victim_dir, os.path.join(app, "Contents", "Resources", "link"))
        fseal = os.path.join(t, "SEAL")
        open(fseal, "w").close()
        expect("final refuses a symbolic link in the bundle",
               "Contents/Resources/link: not a file or a folder" in final(app, fseal, m, "-", None))
        # identity-html and srclinks never touch the Proved Properties chapter, in any letter case
        chap = os.path.join(t, "chap")
        os.makedirs(os.path.join(chap, "html-multi", "proved-properties"))
        with open(os.path.join(chap, "html-multi", "proved-properties", "index.html"), "wb") as f:
            f.write(b"<!--ideil-identity-->x<!--/ideil-identity-->")
        n = rewrite_listed(os.path.join(chap, "html-multi"), None, "", lambda d: stamp_identity(d, b"ID"))
        expect("the release rewrites no page of the chapter", n == 0)
        # the removal: no link followed, a read-only folder and an immutable file removed, the victim
        # outside untouched (its mode and its files)
        rt = os.path.join(t, "rmtree")
        os.makedirs(os.path.join(rt, "a", "ro", "deep"))
        with open(os.path.join(rt, "a", "ro", "deep", "f"), "w") as f:
            f.write("x")
        os.symlink(victim_dir, os.path.join(rt, "a", "to-victim"))
        os.mkfifo(os.path.join(rt, "a", "fifo"))
        with open(os.path.join(rt, "a", "locked"), "w") as f:
            f.write("x")
        os.chflags(os.path.join(rt, "a", "locked"), stat.UF_IMMUTABLE)
        os.chmod(os.path.join(rt, "a", "ro", "deep"), 0o500)
        os.chmod(os.path.join(rt, "a", "ro"), 0o500)
        os.chmod(victim_dir, 0o751)
        before = sorted(os.listdir(victim_dir))
        expect("remove takes a tree with read-only folders, an immutable file, a FIFO and a link",
               remove(rt, "a") == [] and not os.path.lexists(os.path.join(rt, "a")))
        expect("remove follows no link: the victim's mode and files are unchanged",
               stat.S_IMODE(os.stat(victim_dir).st_mode) == 0o751 and sorted(os.listdir(victim_dir)) == before)
        expect("remove refuses a path as the name", remove(t, "rmtree/x") != [])
        # a folder swapped for a link to the victim between the look and the open (a process of
        # phase A still running): nothing of the victim changes, the link is left or unlinked
        os.makedirs(os.path.join(rt, "b", "swap"))
        os.chmod(os.path.join(rt, "b", "swap"), 0o500)
        real_stat = os.stat

        def racing_stat(path, *a, **k):
            """os.stat that swaps `swap` for a link to the victim right after looking at it."""
            st = real_stat(path, *a, **k)
            if path == "swap" and not os.path.islink(os.path.join(rt, "b", "swap")):
                os.chmod(os.path.join(rt, "b", "swap"), 0o700)
                os.rename(os.path.join(rt, "b", "swap"), os.path.join(rt, "b", "moved"))
                os.symlink(victim_dir, os.path.join(rt, "b", "swap"))
            return st
        os.stat = racing_stat
        try:
            probs_b = remove(rt, "b")
        finally:
            os.stat = real_stat
        expect("remove raced by a link swapped in: the victim's mode and files are unchanged",
               stat.S_IMODE(os.stat(victim_dir).st_mode) == 0o751 and sorted(os.listdir(victim_dir)) == before
               and any("swap" in x for x in probs_b))
        remove(rt, "b")
    print("release-data selftest: " + ("FAIL" if bad else "PASS"))
    return 1 if bad else 0


def deep(root, names):
    """Make the folders names, each inside the last, under root (through folder descriptors, so the
    path may be longer than the system's limit for one path)."""
    fd = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
    for n in names:
        os.mkdir(n, dir_fd=fd)
        nfd = os.open(n, os.O_RDONLY | os.O_DIRECTORY, dir_fd=fd)
        os.close(fd)
        fd = nfd
    os.close(fd)


def raises_os(fn):
    """Whether fn() raises OSError (a refused open)."""
    try:
        fn()
    except OSError:
        return True
    return False


def main(argv):
    """Parse argv and run the command; returns the exit status."""
    try:
        return run(argv)
    except Refused as e:
        print(f"release-data: {e}")
        return 1
    except (OSError, ValueError, KeyError) as e:
        print(f"release-data: {type(e).__name__}: {e}")
        return 1


def run(argv):
    """The commands (see the module docstring)."""
    cmd, rest = (argv[0], argv[1:]) if argv else ("", [])
    if cmd == "take" and len(rest) == 3:
        n, total = take(*rest)
        print(f"release-data: {n} entries, {total} bytes taken from phase A")
        return 0
    if cmd == "check" and len(rest) == 2:
        probs = compare(scan(rest[0]), load_manifest(rest[1]))
        for p in probs:
            print(p)
        return 1 if probs else 0
    if cmd == "digest" and len(rest) == 3 and rest[2] in ("sha256", "normal"):
        e = load_manifest(rest[0])["files"].get(rest[1])
        if not e or not e[rest[2]]:
            return 1
        print(e[rest[2]])
        return 0
    if cmd == "final" and rest:
        opts = dict(zip(rest[1::2], rest[2::2]))
        if set(opts) - {"--seal", "--manifest", "--sign", "--editor"} or len(rest) % 2 != 1 \
                or not {"--seal", "--manifest", "--sign"} <= set(opts):
            return usage()
        probs = final(rest[0], opts["--seal"], opts["--manifest"], opts["--sign"], opts.get("--editor"))
        for p in probs:
            print(p)
        return 1 if probs else 0
    if cmd in ("identity-html", "srclinks") and len(rest) in (2, 6):
        opts = dict(zip(rest[2::2], rest[3::2]))
        if len(rest) == 6 and set(opts) != {"--manifest", "--prefix"}:
            return usage()
        if cmd == "srclinks":
            print(srclinks(rest[0], opts.get("--manifest"), opts.get("--prefix", ""), rest[1]))
            return 0
        ident = check_identity(rest[1]).encode()
        if os.path.isfile(rest[0]) and not opts:
            n = rewrite_file(rest[0], lambda d: stamp_identity(d, ident))
        else:
            n = rewrite_listed(rest[0], opts.get("--manifest"), opts.get("--prefix", ""),
                               lambda d: stamp_identity(d, ident))
        print(f"release-data: the identity in {n} pages")
        return 0
    if cmd in ("version", "toolchain") and len(rest) == 1:
        with open(rest[0], encoding="utf-8") as f:
            text = f.read(1 << 16)
        print(check_version(text) if cmd == "version" else " ".join(check_toolchain(text)))
        return 0
    if cmd == "sealed-version" and len(rest) == 2:
        print(sealed_version(rest[0], check_version(f'def version : String := "{rest[1]}"')))
        return 0
    if cmd == "identity" and len(rest) == 1:
        print(check_identity(rest[0]))
        return 0
    if cmd == "plist" and len(rest) == 6 and rest[2] == "--version" and rest[4] == "--identity":
        make_plist(rest[0], rest[1], rest[3], rest[5])
        return 0
    if cmd == "entitlements" and len(rest) == 2 and rest[0] in SIGNING:
        make_entitlements(rest[0], rest[1])
        return 0
    if cmd == "tools" and len(rest) >= 2:
        probs, seen = tool_problems(rest[0], rest[1:])
        for p in probs:
            print(p)
        if not probs:
            print(f"release-data: {len(seen)} programs, each by its absolute path or its place, and on the list")
        return 1 if probs else 0
    if cmd == "remove" and len(rest) == 2:
        probs = remove(rest[0], rest[1])
        for p in probs:
            print(p)
        return 1 if probs else 0
    if cmd == "selftest" and not rest:
        return selftest()
    return usage()


def usage():
    """Print the usage lines; exit status 2."""
    print(__doc__.split("\n\n")[1], file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
