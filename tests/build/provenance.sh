#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
# The provenance of a bundle (docs/design/build-manifests.md), without building one:
#   1. scripts/build-manifest.py selftest (the path check, the normalisation, the manifests, the
#      worker's links beside the terminal editor);
#   2. the GUI's libraries: each built GUI binary (ideil-gui, ideil-gui-product; a missing one is named)
#      loads only the system's (/System/Library, /usr/lib), so nothing outside the macOS SDK is linked;
#   3. scripts/identity.sh in a scratch clone of this checkout (its working scripts committed
#      there): a clean tree's identity names the input manifest and its pages' Source links move
#      from `blob/main` to `blob/<commit>`; a changed tracked file and an untracked shipped file
#      each make the tree dirty (`-dirty`, and the links stay at `main`); the manifest verifies;
#   4. no `/Users/` string but the toolchain's own in the built product and engine binaries
#      (those of .lake/build/bin that exist; each missing one is named).
#   bash tests/build/provenance.sh
# Exit status: 0 when every check passes, 1 otherwise (each failure named).
# Shell, not Lean: it drives the shell and Python tools of the bundle step and git, and the
# lakefile's functions, which no Lean module can import.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
source scripts/env.sh
tmp="$(mktemp -d /tmp/ideil-provenance.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
fail=0
# ok NAME COND...: run COND; print the result line; remember a failure
ok() { local n="$1"; shift; if "$@"; then echo "  ok   $n"; else echo "  FAIL $n"; fail=1; fi; }

echo "== build-manifest.py selftest"
python3 -I scripts/build-manifest.py selftest | sed 's/^/  /'
[ "${PIPESTATUS[0]}" = 0 ] || fail=1

echo "== the GUI's libraries"
# every library a built GUI binary loads is the system's (/System/Library, /usr/lib): nothing outside the SDK
for b in ideil-gui ideil-gui-product; do
  f=".lake/build/bin/$b"
  if [ -x "$f" ]; then
    other="$(otool -L "$f" | tail -n +2 | awk '{print $1}' | grep -v '^/System/Library/\|^/usr/lib/')"
    ok "$b loads only system libraries${other:+ (also: $other)}" test -z "$other"
  else
    echo "  skip $b: not built"
  fi
done

echo "== identity.sh in a scratch clone"
c="$tmp/clone"
git clone -q --shared "$root" "$c"
cp scripts/identity.sh scripts/build-manifest.py "$c/scripts/"
git -C "$c" add -A scripts >/dev/null
git -C "$c" -c user.name=test -c user.email=test@example.org commit -qm "working scripts" >/dev/null 2>&1 || true
head="$(git -C "$c" rev-parse HEAD)"
# site DIR [URL]: a planted manual with the two Source links the generator writes at URL (default a
# repository address of the form release-data.py's SOURCE_URL accepts), and a near miss
site() {
  local u="${2:-https://github.com/example/r/blob/main}"
  mkdir -p "$1/A"
  printf '%s\n' "<head><meta name=\"ideil-source-url\" content=\"$u\"/></head>" \
    "<a href=\"$u\">Source Code</a> <a href=\"${u}line\">x</a>" >"$1/index.html"
  cp "$1/index.html" "$1/A/index.html"
}
site "$tmp/s0" https://example.org/r/blob/main
ok "a Source address off a repository's form is refused and the pages keep it" \
  bash -c '! bash "$1/scripts/identity.sh" srclinks "$2" >/dev/null 2>&1 && test "$(grep -rlF "https://example.org/r/blob/main\"" "$2" | wc -l | tr -d " ")" = 2' \
  _ "$c" "$tmp/s0"
site "$tmp/s1"
ok "a fresh manual links blob/main" test "$(bash "$c/scripts/identity.sh" links "$tmp/s1")" = blob/main
ok "clean: srclinks prints the commit" test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s1")" = "blob/$head"
ok "clean: every page links blob/<commit>" test "$(grep -rlF "/blob/$head\"" "$tmp/s1" | wc -l | tr -d ' ')" = 2
ok "clean: no page links blob/main" test -z "$(grep -rlF '/blob/main"' "$tmp/s1")"
ok "clean: a near miss (blob/mainline) is left alone" grep -qF 'blob/mainline' "$tmp/s1/A/index.html"
id="$(cd "$c" && bash scripts/identity.sh source "$tmp/src1" --inputs "$tmp/inputs-a.json" --flavour product --generator 0 --books 0)"
ih="$(shasum -a 256 "$tmp/inputs-a.json" | cut -c1-12)"
ok "clean: the identity names the input manifest ($ih) and no -dirty" \
  bash -c 'case "$1" in *"commit '"${head:0:12}"', "*", inputs $2, "*) exit 0 ;; *) exit 1 ;; esac' _ "$id" "$ih"
ok "clean: the input manifest says flavour product, not dirty, links at the commit" \
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); s=d["source"]; sys.exit(0 if d["flavour"]=="product" and not s["dirty"] and s["manual_source_links"]=="blob/"+sys.argv[2] else 1)' "$tmp/inputs-a.json" "$head"
ok "clean: the record gives the selected components" \
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))
sys.exit(0 if d["schema"]=="ideil-build-inputs/2" and d["components"]==dict(generator=False,books=False,manual=False) else 1)' "$tmp/inputs-a.json"
ok "clean: the source manifest verifies" bash -c 'bash "$1/scripts/identity.sh" verify "$2" >/dev/null' _ "$c" "$tmp/src1"
echo '-- a change' >>"$c/Ideil/Core/Version.lean"
site "$tmp/s2"
ok "a changed tracked file: srclinks keeps main" \
  test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s2")" = "blob/main (dirty tree)"
ok "a changed tracked file: the pages still link blob/main" test "$(bash "$c/scripts/identity.sh" links "$tmp/s2")" = blob/main
id="$(cd "$c" && bash scripts/identity.sh source "$tmp/src2" --inputs "$tmp/inputs-b.json" --flavour test --generator 0 --books 0)"
ok "a changed tracked file: the identity says -dirty" bash -c 'case "$1" in *"-dirty, "*) exit 0 ;; *) exit 1 ;; esac' _ "$id"
ok "a changed tracked file: the input manifest says dirty, links at main" \
  python3 -I -c 'import json,sys; s=json.load(open(sys.argv[1]))["source"]; sys.exit(0 if s["dirty"] and s["manual_source_links"]=="blob/main" else 1)' "$tmp/inputs-b.json"
git -C "$c" checkout -q -- Ideil/Core/Version.lean
echo '-- planted' >"$c/Ideil/Planted.lean"
site "$tmp/s3"
ok "an untracked shipped file: srclinks keeps main" \
  test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s3")" = "blob/main (dirty tree)"
id="$(cd "$c" && bash scripts/identity.sh source "$tmp/src-untracked")"
ok "an untracked shipped file: the identity says -dirty" bash -c 'case "$1" in *"-dirty, "*) exit 0 ;; *) exit 1 ;; esac' _ "$id"
ok "an untracked shipped file ships" test -f "$tmp/src-untracked/Ideil/Planted.lean"
rm -f "$c/Ideil/Planted.lean"
echo '-- not shipped' >"$c/docs/planted.md"
site "$tmp/s4"
ok "an untracked file that does not ship leaves the tree clean" \
  test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s4")" = "blob/$head"

echo "== no home path in the built binaries"
bins=()
for b in ideil-gui-product ideil-product ideil-engine; do
  if [ -f ".lake/build/bin/$b" ]; then bins+=(".lake/build/bin/$b"); else echo "  skip $b: not built"; fi
done
if [ "${#bins[@]}" -gt 0 ]; then
  out="$(python3 -I scripts/build-manifest.py paths "${bins[@]}" 2>&1)"; st=$?
  ok "no /Users/ path of this build in ${#bins[@]} binaries" test "$st" = 0
  grep -v 'no /Users/ path' <<<"$out" | sed 's/^/       /'
fi

[ "$fail" = 0 ] && { echo "provenance: PASS"; exit 0; }
echo "provenance: FAIL"; exit 1
