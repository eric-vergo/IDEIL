#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
# The record of the manual's style sheets and scripts against the pinned packages' own files
# (docs/design/release-site-assets.md, "The trusted source"): a help for the person who reads a
# change of scripts/site-assets.txt, outside the trusted base.
#   bash tests/build/site_asset_sources.sh [--selftest | --required]
# Every line `file <path>` of the record is of one of two lists of this script:
# - a file of Verso, copied byte for byte (`from_verso`: the site's path and the package's): the
#   record's SHA-256 must be that of the file at the revision that manual/lake-manifest.json pins,
#   read from the git objects of manual/.lake/packages/verso (`git cat-file`), not from its
#   working copy;
# - a file that Verso's Lean code writes (`written`): its bytes are read as text when the record
#   changes, and this script only names it.
# A line of neither list fails, so a new file of the site is put into one of them. Two inline
# scripts are files of Verso too (`inline_from_verso`): each must be a line `script`.
# It fetches nothing. Without the package's folder it prints why and
# ends with 0 (a checkout before its first build of the manual); scripts/docs-build.sh runs it
# with --required after a build. A missing commit in a present package always fails.
# --selftest: a record with one changed digest, and one with a line of neither list, fail.
# Exit status: 0 when every line agrees (or the package is not there), 1 otherwise.
# Shell, not Lean: it compares digests of files of a git repository.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
pkg=manual/.lake/packages/verso

# from_verso: `<the site's path> <the path in Verso>` a line; the fonts are added below
from_verso() {
  cat <<'EOF'
-verso-data/katex/katex.css vendored-js/katex/katex.min.css
-verso-data/katex/katex.js vendored-js/katex/katex.min.js
-verso-data/katex/math.js static-web/math.js
-verso-data/popper.min.js vendored-js/popper/popper.min.js
-verso-data/popper.min.js.map vendored-js/popper/popper.min.js.map
-verso-data/tippy-border.css vendored-js/tippy/border.css
-verso-data/tippy-bundle.umd.min.js vendored-js/tippy/tippy-bundle.umd.min.js
-verso-data/tippy-bundle.umd.min.js.map vendored-js/tippy/tippy-bundle.umd.min.js.map.json
-verso-search/domain-mappers.d.ts static-web/search/domain-mappers.d.ts
-verso-search/elasticlunr.min.js vendored-js/elasticlunr/elasticlunr.js
-verso-search/fuzzysort.d.ts static-web/search/fuzzysort.d.ts
-verso-search/fuzzysort.min.js static-web/search/fuzzysort.min.js
-verso-search/jsconfig.json static-web/search/jsconfig.json
-verso-search/search-box.css static-web/search/search-box.css
-verso-search/search-box.js static-web/search/search-box.js
-verso-search/search-highlight.css static-web/search/search-highlight.css
-verso-search/search-highlight.js static-web/search/search-highlight.js
-verso-search/search-init.js static-web/search/search-init.js
-verso-search/search-page.css static-web/search/search-page.css
-verso-search/search-page.js static-web/search/search-page.js
-verso-search/unicode-input-component.min.js static-web/search/unicode-input-component.min.js
-verso-search/unicode-input.min.js static-web/search/unicode-input.min.js
theme-toggle.js static-web/theme-toggle.js
toc-resize.js static-web/toc-resize.js
EOF
}
# written: the files of the site that Verso's Lean code writes (from its sources and the genre's
# settings; `verso-vars.css` is Verso's static-web/verso-vars.css with a line feed more)
written() { printf '%s\n' book.css verso-vars.css -verso-search/domain-display.css -verso-search/domain-mappers.js -verso-search/search-config.js; }
# inline_from_verso: the files of Verso that a page holds as an inline script
inline_from_verso() { printf '%s\n' static-web/toc-resize-preload.js static-web/theme-preload.js; }

# compare RECORD REV: match exact tree entries, then stream their blobs in request order.
compare() {
  /usr/bin/python3 -I -S - "$1" "$2" "$pkg" "$(from_verso)" "$(written)" "$(inline_from_verso)" "${3:-}" <<'PY'
import hashlib
import io
import re
import signal
import subprocess
import sys
from contextlib import contextmanager

record, rev, package, copies, generated, inline, mode = sys.argv[1:]
git = ["git", "--git-dir=" + package + "/.git", "--literal-pathspecs"]
oid_pattern = rb"[0-9a-f]{40}"
limit = 1024 * 1024


# Stop a blocked request, response or exit wait within the comparison budget.
def timeout(*_):
    raise TimeoutError("Git comparison deadline exceeded")


# Bound each Git exchange, check the final status and reap even on a malformed reply.
@contextmanager
def query(*args, batch=False):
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
def tree(paths):
    with query("cat-file", "-t", rev) as proc:
        if proc.stdout.read(7) != b"commit\n":
            raise ValueError("no local commit at " + rev)
    with query("ls-tree", "-z", rev, "--", *paths) as proc:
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


# Classify file lines and collect inline digests. Other site content has a separate check.
def classify():
    mapping = {}
    written = set(generated.encode().splitlines())
    for row in copies.encode().splitlines():
        site, source = row.split()
        if site in mapping or site in written:
            raise ValueError("ambiguous file mapping")
        mapping[site] = source
    paths, seen, scripts = {}, set(), set()
    named = 0
    with open(record, "rb") as file:
        data = file.read(limit + 1)
    if len(data) > limit or data.count(b"\n") > 4096 or b"\0" in data:
        raise ValueError("invalid or oversized asset record")
    for line in data.split(b"\n"):
        if not line or line.startswith((b"#", b"tag ")):
            continue
        match = re.fullmatch(rb"([0-9a-f]{64})  (script|style|data-script|page .+|file .{1,256})", line)
        if not match:
            raise ValueError("invalid asset line")
        digest, kind = match.groups()
        if kind == b"script":
            scripts.add(digest)
        if not kind.startswith(b"file "):
            continue
        path = kind[5:]
        if path in seen or len(seen) >= 512:
            raise ValueError("duplicate file or too many files")
        seen.add(path)
        if path in written:
            named += 1
            continue
        source = mapping.get(path)
        font = re.fullmatch(rb"-verso-data/katex/fonts/([A-Za-z0-9_-]+\.(?:ttf|woff2?))", path)
        if font:
            source = b"vendored-js/katex/fonts/" + font[1]
        if not source:
            raise ValueError(f"{path.decode('ascii')}: a file of the record that this script does not know")
        if source in paths:
            raise ValueError("duplicate source mapping")
        paths[source] = (path, digest)
    for source in inline.encode().splitlines():
        if source in paths:
            raise ValueError("duplicate inline mapping")
        paths[source] = None
    return paths, scripts, named


# Exchange one request at a time so neither pipe can fill behind the other.
def compare():
    paths, scripts, named = classify()
    objects = tree(paths)
    same, remaining = 0, 64 * limit
    with query("cat-file", "--batch", batch=True) as proc:
        for source, entry in paths.items():
            oid = objects[source]
            proc.stdin.write(oid + b"\n")
            proc.stdin.flush()
            got, remaining = blob(proc.stdout, oid, remaining)
            if entry is None and got not in scripts:
                print(f"  FAIL the record has no line script for Verso's {source.decode()} at {rev} ({got.decode()})")
            elif entry and got != entry[1]:
                print(f"  FAIL {entry[0].decode()}: the record has {entry[1].decode()}; "
                      f"Verso's {source.decode()} at {rev} has {got.decode()}")
            else:
                same += 1
    print(f"  {same} lines of the record are files of Verso at {rev}, byte for byte; "
          f"{named} files are written by Verso's Lean code")
    return int(same != len(paths))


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
rev="$(/usr/bin/python3 -I -S -c 'import json, re, sys
with open("manual/lake-manifest.json", "rb") as manifest:
    data = manifest.read(1048577)
if len(data) > 1048576:
    sys.exit(1)
pin, = [p["rev"] for p in json.loads(data)["packages"] if p["name"] == "verso"]
if not re.fullmatch("[0-9a-f]{40}", pin):
    sys.exit(1)
print(pin)')" || { echo "site-asset-sources: FAIL (expected one full Verso commit in manual/lake-manifest.json)"; exit 1; }
if [ ! -e "$pkg" ] && [ ! -L "$pkg" ] && [ "${1:-}" != --required ]; then
  echo "site-asset-sources: not compared (no checkout of Verso at $rev in $pkg; scripts/docs-build.sh compares after a build of the manual)"
  exit 0
fi
if [ "${1:-}" = --selftest ]; then
  # Require both an error exit and the intended diagnostic.
  reject() {
    local output status
    output="$(compare "$T/$1" "$rev")"; status=$?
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
  compare "$record" "$rev" test && echo "  ok   the record of the tree agrees with Verso's files" || ok=1
  sed 's/^[0-9a-f]\{64\}  file theme-toggle.js$/0000000000000000000000000000000000000000000000000000000000000000  file theme-toggle.js/' "$record" >"$T/changed"
  reject changed "FAIL theme-toggle.js: the record has 0000" "a record with another digest of a file of Verso fails"
  { cat "$record"; printf '%064d  file extra.js\n' 0; } >"$T/extra"
  reject extra "FAIL extra.js: a file of the record that this script does not know" "a record with a file of neither list fails"
  grep -v '  script$' "$record" >"$T/inline"
  reject inline "FAIL the record has no line script for Verso's static-web/toc-resize-preload.js" "a record without the line of an inline script of Verso fails"
  sed 's|/fonts/|/fonts/nested/|' "$record" >"$T/nested"
  reject nested "this script does not know" "a nested font name fails"
  { cat "$record"; grep '  file theme-toggle.js$' "$record"; } >"$T/duplicate"
  reject duplicate "duplicate file" "duplicate site names fail"
  [ "$ok" = 0 ] && echo "site-asset-sources selftest: PASS" || echo "site-asset-sources selftest: FAIL"
  exit "$ok"
fi
if compare scripts/site-assets.txt "$rev"; then echo "site-asset-sources: PASS"; else echo "site-asset-sources: FAIL"; exit 1; fi
