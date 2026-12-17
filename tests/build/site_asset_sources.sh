#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
# The record of the manual's style sheets and scripts against the pinned packages' own files
# (docs/design/release-site-assets.md, "The trusted source"): a help for the person who reads a
# change of scripts/site-assets.txt, outside the trusted base.
#   bash tests/build/site_asset_sources.sh [--selftest | --required]
# Every line `file <path>` of the record is of one of three lists of this script:
# - a file of Verso or of PILean, copied byte for byte (`from_packages`: the site's path, the package
#   and the package's path): the record's SHA-256 must be that of the file at the revision that
#   manual/lake-manifest.json pins, read from the git objects of manual/.lake/packages/<package>
#   (`git cat-file`), not from its working copy;
# - a file of this repository (`from_tree`): the record's SHA-256 must be that of the file here;
# - a file that Lean code of Verso or of the manual writes (`written`): its bytes are read as text
#   when the record changes, and this script only names it.
# A line of no list fails, so a new file of the site is put into one of them.
# It fetches nothing. Without the packages' folders it prints why and
# ends with 0 (a checkout before its first build of the manual); scripts/docs-build.sh runs it
# with --required after a build. A missing commit in a present package always fails.
# --selftest: a record with one changed digest of each kind of source, and one with a line of no
# list, fail.
# Exit status: 0 when every line agrees (or the package is not there), 1 otherwise.
# Shell, not Lean: it compares digests of files of a git repository.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
pkgs=manual/.lake/packages

# from_packages: `<the site's path> <package> <the path in it>` a line; the fonts are added below
from_packages() {
  cat <<'EOF'
-verso-data/katex/katex.css verso vendored-js/katex/katex.min.css
-verso-data/katex/katex.js verso vendored-js/katex/katex.min.js
-verso-data/katex/math.js verso static-web/math.js
-verso-data/popper.min.js verso vendored-js/popper/popper.min.js
-verso-data/popper.min.js.map verso vendored-js/popper/popper.min.js.map
-verso-data/tippy-border.css verso vendored-js/tippy/border.css
-verso-data/tippy.css verso vendored-js/tippy/tippy.css
-verso-data/tippy.umd.min.js verso vendored-js/tippy/tippy.umd.min.js
-verso-data/tippy.umd.min.js.map verso vendored-js/tippy/tippy.umd.min.js.map.json
-verso-data/verso-highlighted-code.css verso static-web/highlighted-code.css
-verso-data/verso-highlighted-code.js verso static-web/highlighted-code.js
-verso-data/verso-table.css verso static-web/table.css
-verso-search/domain-mappers.js verso static-web/search/domain-mappers.js
-verso-search/domain-searchables.js verso static-web/search/domain-searchables.js
-verso-search/elasticlunr.min.js verso vendored-js/elasticlunr/elasticlunr.js
-verso-search/fuzzysort.d.ts verso static-web/search/fuzzysort.d.ts
-verso-search/fuzzysort.min.js verso static-web/search/fuzzysort.min.js
-verso-search/jsconfig.json verso static-web/search/jsconfig.json
-verso-search/search-box.css verso static-web/search/search-box.css
-verso-search/search-box.js verso static-web/search/search-box.js
-verso-search/search-highlight.css verso static-web/search/search-highlight.css
-verso-search/search-highlight.js verso static-web/search/search-highlight.js
-verso-search/search-index.js verso static-web/search/search-index.js
-verso-search/search-init.js verso static-web/search/search-init.js
-verso-search/search-page.css verso static-web/search/search-page.css
-verso-search/search-page.js verso static-web/search/search-page.js
-verso-search/unicode-input-component.min.js verso static-web/search/unicode-input-component.min.js
-verso-search/unicode-input.min.js verso static-web/search/unicode-input.min.js
find.js verso static-web/find.js
theme-preload.js verso static-web/theme-preload.js
theme-toggle.js verso static-web/theme-toggle.js
toc-resize-preload.js verso static-web/toc-resize-preload.js
toc-resize.js verso static-web/toc-resize.js
verso-vars.css verso static-web/verso-vars.css
-verso-data/pilean-explorer.css pilean verso/manual/static/pilean-explorer.css
-verso-data/pilean-figure.css pilean verso/manual/static/pilean-figure.css
-verso-data/pilean-inline.css pilean verso/manual/static/pilean-inline.css
-verso-data/pilean-motion.css pilean verso/manual/static/pilean-motion.css
-verso-data/pilean-page.css pilean verso/manual/static/pilean-page.css
EOF
}
# from_tree: `<the site's path> <the path here>` a line: the manual's own scripts (manual/Main.lean)
from_tree() {
  cat <<'EOF'
-verso-data/ideil-book-links.js manual/static/ideil-book-links.js
-verso-data/ideil-source-links.js manual/static/ideil-source-links.js
EOF
}
# written: the files of the site that Lean code writes: Verso's (from its sources and the genre's
# settings), and the manual's theme (manual/Manual/Style.lean)
written() { printf '%s\n' book.css -verso-data/verso-docstring.css -verso-search/domain-display.css -verso-data/ideil-manual.css; }

# compare RECORD PINS [test]: PINS is `<package>=<commit>` a line. Match exact tree entries, then stream their blobs in request order.
compare() {
  /usr/bin/python3 -I -S - "$1" "$2" "$pkgs" "$(from_packages)" "$(from_tree)" "$(written)" "${3:-}" <<'PY'
import hashlib
import io
import re
import signal
import subprocess
import sys
from contextlib import contextmanager

record, pins, folder, copies, own, generated, mode = sys.argv[1:]
pins = dict(line.split("=") for line in pins.split())
oid_pattern = rb"[0-9a-f]{40}"
limit = 1024 * 1024


# Stop a blocked request, response or exit wait within the comparison budget.
def timeout(*_):
    raise TimeoutError("Git comparison deadline exceeded")


# Bound each Git exchange, check the final status and reap even on a malformed reply.
@contextmanager
def query(package, *args, batch=False):
    git = ["git", "--git-dir=" + folder + "/" + package + "/.git", "--literal-pathspecs"]
    with subprocess.Popen(git + list(args), stdin=subprocess.PIPE if batch else subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=65536) as child:
        signal.alarm(30)
        try:
            yield child
            if batch:
                child.stdin.close()
            if child.stdout.read(1):
                raise ValueError("surplus Git response")
            if child.wait():
                raise ValueError("Git failed to read the pinned sources")
        finally:
            signal.alarm(0)
            if child.poll() is None:
                child.kill()
                child.wait()


# Resolve a bounded list of literal paths. Equal objects at distinct paths are valid.
def tree(package, rev, paths):
    with query(package, "cat-file", "-t", rev) as proc:
        if proc.stdout.read(7) != b"commit\n":
            raise ValueError(f"no local commit of {package} at {rev}")
    with query(package, "ls-tree", "-z", rev, "--", *paths) as proc:
        data = proc.stdout.read(limit + 1)
        if len(data) > limit or not data.endswith(b"\0"):
            raise ValueError("missing or invalid tree response")
    objects = {}
    for row in data[:-1].split(b"\0"):
        meta, _, path = row.partition(b"\t")
        match = re.fullmatch(rb"100644 blob (" + oid_pattern + rb")", meta)
        if not match or path not in paths or path in objects:
            raise ValueError(f"unexpected entry or mode for {path!r}")
        objects[path] = match[1]
    if objects.keys() != paths.keys():
        raise ValueError(f"missing source {min(paths.keys() - objects.keys())!r}")
    return objects


# Hash only the declared payload. Check Git's object identity independently of the record.
def blob(stream, oid, remaining):
    header = stream.readline(128)
    match = re.fullmatch(oid + rb" blob (0|[1-9][0-9]{0,7})\n", header)
    if not match:
        raise ValueError("incorrect blob header")
    size = int(match[1])
    if size > min(remaining, 16 * limit):
        raise ValueError("source exceeds byte budget")
    identity = hashlib.sha1(b"blob " + match[1] + b"\0")
    digest = hashlib.sha256()
    left = size
    while left:
        chunk = stream.read(min(left, 65536))
        if not chunk:
            raise ValueError("truncated blob")
        digest.update(chunk)
        identity.update(chunk)
        left -= len(chunk)
    if stream.read(1) != b"\n" or identity.hexdigest().encode() != oid:
        raise ValueError("invalid blob terminator or object identity")
    return digest.hexdigest().encode(), remaining - size


# Classify the file lines: by package, the source paths; the files of the tree; the written ones.
# Other site content has a separate check.
def classify():
    mapping, written = {}, set(generated.encode().splitlines())
    rows = [row.split() for row in copies.encode().splitlines()]
    rows += [[site, b"", source] for site, source in map(bytes.split, own.encode().splitlines())]
    for site, package, source in rows:
        if site in mapping or site in written:
            raise ValueError("ambiguous file mapping")
        mapping[site] = package.decode(), source
    paths, tracked, seen = {package: {} for package in pins}, [], set()
    named = 0
    with open(record, "rb") as file:
        data = file.read(limit + 1)
    if len(data) > limit or data.count(b"\n") > 4096 or b"\0" in data:
        raise ValueError("invalid or oversized asset record")
    for line in data.split(b"\n"):
        if not line or line.startswith((b"#", b"tag ")):
            continue
        match = re.fullmatch(rb"([0-9a-f]{64})  (page .+|file .{1,256})", line)
        if not match:
            raise ValueError("invalid asset line")
        digest, kind = match.groups()
        path = kind[5:]
        if not kind.startswith(b"file ") or path == b"Proved-Properties/chapter.css":
            continue  # scripts/docs-build.sh compares the chapter's lines with the chapter's renderer
        if path in seen or len(seen) >= 512:
            raise ValueError("duplicate file or too many files")
        seen.add(path)
        if path in written:
            named += 1
            continue
        package, source = mapping.get(path, (None, None))
        font = re.fullmatch(rb"-verso-data/katex/fonts/([A-Za-z0-9_-]+\.(?:ttf|woff2?))", path)
        if font:
            package, source = "verso", b"vendored-js/katex/fonts/" + font[1]
        if not source:
            raise ValueError(f"{path.decode('ascii')}: a file of the record that this script does not know")
        if not package:
            tracked.append((path, source, digest))
            continue
        if source in paths[package]:
            raise ValueError("duplicate source mapping")
        paths[package][source] = (path, digest)
    return paths, tracked, named


# Say whether the digest GOT of the source is the record's, and print a difference.
def agrees(path, digest, source, got):
    if got == digest:
        return 1
    print(f"  FAIL {path.decode()}: the record has {digest.decode()}; {source} has {got.decode()}")
    return 0


# Exchange one request at a time so neither pipe can fill behind the other.
def compare():
    packages, tracked, named = classify()
    remaining, good = 64 * limit, True
    for package, paths in packages.items():
        rev, same = pins[package], 0
        if not paths:
            raise ValueError(f"the record has no file of {package}")
        objects = tree(package, rev, paths)
        with query(package, "cat-file", "--batch", batch=True) as proc:
            for source, (path, digest) in paths.items():
                oid = objects[source]
                proc.stdin.write(oid + b"\n")
                proc.stdin.flush()
                got, remaining = blob(proc.stdout, oid, remaining)
                same += agrees(path, digest, f"{package}'s {source.decode()} at {rev}", got)
        print(f"  {same} lines of the record are files of {package} at {rev}, byte for byte")
        good = good and same == len(paths)
    same = 0
    for path, source, digest in tracked:
        with open(source, "rb") as file:
            got = hashlib.sha256(file.read(limit)).hexdigest().encode()
        same += agrees(path, digest, source.decode(), got)
    print(f"  {same} are files of this repository, byte for byte; {named} are written by Lean code")
    return int(not good or same != len(tracked))


signal.signal(signal.SIGALRM, timeout)
try:
    if mode == "test":
        payload = b"a\n\0b"
        oid = hashlib.sha1(b"blob 4\0" + payload).hexdigest().encode()
        reply = oid + b" blob 4\n" + payload + b"\n"
        if blob(io.BytesIO(reply), oid, 4) != (hashlib.sha256(payload).hexdigest().encode(), 0):
            raise ValueError("binary blob comparison failed")
        for bad in (reply[:-1], reply[:-3], reply.replace(payload, b"abcd"),
                    reply.replace(oid, b"0" * 40), reply.replace(b"blob", b"tree"),
                    reply.replace(b" 4\n", b" 04\n"), reply.replace(b" 4\n", b" 99999999\n")):
            try:
                blob(io.BytesIO(bad), oid, 4)
            except ValueError:
                continue
            raise ValueError("accepted malformed blob")
    sys.exit(compare())
except (OSError, ValueError) as error:
    print("  FAIL", error)
    sys.exit(1)
PY
}

unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=0
export GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL='' GIT_NO_REPLACE_OBJECTS=1
pins="$(/usr/bin/python3 -I -S -c 'import json, re, sys
with open("manual/lake-manifest.json", "rb") as manifest:
    data = manifest.read(1048577)
if len(data) > 1048576:
    sys.exit(1)
packages = json.loads(data)["packages"]
for name in ("verso", "pilean"):
    pin, = [p["rev"] for p in packages if p["name"] == name]
    if not re.fullmatch("[0-9a-f]{40}", pin):
        sys.exit(1)
    print(name + "=" + pin)')" || { echo "site-asset-sources: FAIL (expected one full commit of verso and of pilean in manual/lake-manifest.json)"; exit 1; }
if [ ! -e "$pkgs/verso" ] && [ ! -L "$pkgs/verso" ] && [ "${1:-}" != --required ]; then
  echo "site-asset-sources: not compared (no checkout of Verso in $pkgs; scripts/docs-build.sh compares after a build of the manual)"
  exit 0
fi
if [ "${1:-}" = --selftest ]; then
  # Require both an error exit and the intended diagnostic.
  reject() {
    local output status
    output="$(compare "$T/$1" "$pins")"; status=$?
    if [ "$status" = 1 ] && grep -qF -- "$2" <<<"$output"; then
      echo "  ok   $3"
    else
      echo "  FAIL $1 (exit $status): $output"
      ok=1
    fi
  }

  T="$(mktemp -d "${TMPDIR:-/tmp}"/ideil-site-asset-sources.XXXXXX)" || exit 2
  trap 'rm -rf "$T"' EXIT
  ok=0
  record=scripts/site-assets.txt
  compare "$record" "$pins" test && echo "  ok   the record of the tree agrees with its sources" || ok=1
  sed 's/^[0-9a-f]\{64\}  file theme-toggle.js$/0000000000000000000000000000000000000000000000000000000000000000  file theme-toggle.js/' "$record" >"$T/changed"
  reject changed "FAIL theme-toggle.js: the record has 0000" "a record with another digest of a file of Verso fails"
  sed 's/^[0-9a-f]\{64\}  file -verso-data\/pilean-page.css$/0000000000000000000000000000000000000000000000000000000000000000  file -verso-data\/pilean-page.css/' "$record" >"$T/style"
  reject style "FAIL -verso-data/pilean-page.css: the record has 0000" "a record with another digest of a file of PILean fails"
  sed 's/^[0-9a-f]\{64\}  file -verso-data\/ideil-book-links.js$/0000000000000000000000000000000000000000000000000000000000000000  file -verso-data\/ideil-book-links.js/' "$record" >"$T/own"
  reject own "FAIL -verso-data/ideil-book-links.js: the record has 0000" "a record with another digest of a script of the manual fails"
  { cat "$record"; printf '%064d  file extra.js\n' 0; } >"$T/extra"
  reject extra "FAIL extra.js: a file of the record that this script does not know" "a record with a file of no list fails"
  { cat "$record"; printf '%064d  script\n' 0; } >"$T/inline"
  reject inline "invalid asset line" "a record with a line of an inline script fails"
  sed 's|/fonts/|/fonts/nested/|' "$record" >"$T/nested"
  reject nested "this script does not know" "a nested font name fails"
  { cat "$record"; grep '  file theme-toggle.js$' "$record"; } >"$T/duplicate"
  reject duplicate "duplicate file" "duplicate site names fail"
  [ "$ok" = 0 ] && echo "site-asset-sources selftest: PASS" || echo "site-asset-sources selftest: FAIL"
  exit "$ok"
fi
if compare scripts/site-assets.txt "$pins"; then echo "site-asset-sources: PASS"; else echo "site-asset-sources: FAIL"; exit 1; fi
