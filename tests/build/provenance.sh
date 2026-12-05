#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The provenance of a bundle (docs/design/build-manifests.md), without building one:
#   1. scripts/build-manifest.py selftest (the path check, the normalisation, the manifests, the
#      worker's links beside the terminal editor);
#   2. the raylib pin (lakefile.lean `raylibPin`, `raylibCheck`, run with the toolchain's `lean` as
#      tests/build/local_headers.sh runs `localHeaders`): the installed raylib passes when it is
#      the pinned one, and fake prefixes (copies under /tmp with one byte of libraylib.a changed, a
#      header gone, another RAYLIB_VERSION) are refused with the difference named (what was found,
#      what the pin expects) and the step that updates the pin once the new raylib is reviewed;
#      nothing installed is touched;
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

echo "== the raylib pin"
defs="$(awk '/^def raylibPin/{on=1} /^def raylibCheck/{on=1} /^def raylibPrefixDrift/{on=1} on&&/^$/{on=0; print ""} on' lakefile.lean)"
real="${RAYLIB_PREFIX:-/opt/homebrew/opt/raylib}"
# pin_check PREFIX: the output of raylibCheck on PREFIX (`pinned` when it passes)
pin_check() {
  { printf '%s\n' "$defs"
    printf '#eval show IO Unit from do\n  try raylibCheck "%s"; IO.println "pinned"\n' "$1"
    printf '  catch e => IO.println s!"refused: {e}"\n'; } >"$tmp/Pin.lean"
  lean "$tmp/Pin.lean" 2>&1
}
ok "raylibPin and raylibCheck found in lakefile.lean" test -n "$defs"
if [ -f "$real/include/raylib.h" ]; then
  out="$(pin_check "$real")"
  ok "the installed raylib ($real) is the pinned build" test "$out" = pinned
  [ "$out" = pinned ] || echo "       $out"
else
  echo "  skip the installed raylib: no raylib at $real"
fi
mkfake() {  # mkfake DIR: a writable copy of the pinned file set (empty files when raylib is absent)
  mkdir -p "$1/include" "$1/lib"
  for f in lib/libraylib.a include/raylib.h include/raymath.h include/rcamera.h include/rlgl.h; do
    if [ -f "$real/$f" ]; then cp "$real/$f" "$1/$f"; else : >"$1/$f"; fi
    chmod u+w "$1/$f"
  done
}
mkfake "$tmp/fake1"; printf 'x' >>"$tmp/fake1/lib/libraylib.a"
out="$(pin_check "$tmp/fake1")"
ok "a changed libraylib.a is refused, naming the file" grep -q 'refused: .*lib/libraylib.a: sha256' <<<"$out"
ok "the refusal names the sha256 found and the one pinned" \
  grep -Eq 'lib/libraylib.a: sha256 [0-9a-f]{64}, the pin is [0-9a-f]{64}' <<<"$out"
ok "the refusal names the pin's place and the update step: the version, the shasum command, the check" \
  bash -c 'grep -q "update the pin in lakefile.lean: in \`raylibPin\` set the version to" <<<"$1" &&
    grep -qF "  shasum -a 256 '"'"'$2/lib/libraylib.a'"'"' '"'"'$2/include/raylib.h'"'"'" <<<"$1" &&
    grep -qF "then check the pin with \`lake build raylib_pin\`" <<<"$1"' x "$out" "$tmp/fake1"
mkfake "$tmp/fake2"; rm "$tmp/fake2/include/rlgl.h"
out="$(pin_check "$tmp/fake2")"
ok "a missing header is refused" grep -q 'refused: .*rlgl.h missing' <<<"$out"
mkfake "$tmp/fake3"
perl -pi -e 's/^#define RAYLIB_VERSION .*/#define RAYLIB_VERSION  "9.9"/' "$tmp/fake3/include/raylib.h"
out="$(pin_check "$tmp/fake3")"
ok "another RAYLIB_VERSION is refused, naming both versions" grep -q 'refused: .*version 9.9, the pin is' <<<"$out"
ok "the update step names the version found" grep -qF 'set the version to "9.9"' <<<"$out"
# drift NOW CONFIGURED: raylibPrefixDrift's answer (`same` when none): a build whose RAYLIB_PREFIX is
# not the prefix Lake's cached configuration (the GUI's link arguments) was elaborated with
drift() {
  { printf '%s\n' "$defs"
    printf '#eval IO.println ((raylibPrefixDrift "%s" "%s").getD "same")\n' "$1" "$2"; } >"$tmp/Drift.lean"
  lean "$tmp/Drift.lean" 2>&1
}
ok "raylibPrefixDrift found in lakefile.lean" grep -q '^def raylibPrefixDrift' <<<"$defs"
ok "the prefix Lake's configuration holds passes" test "$(drift "$real" "$real")" = same
out="$(drift "$tmp/fake1" "$real")"
ok "another prefix than the configured one is refused, naming both and the reset (lake build -R)" \
  bash -c 'grep -qF "RAYLIB_PREFIX names $2, but Lake'"'"'s configuration was elaborated with $3" <<<"$1" &&
    grep -qF "Run \`lake build -R\`" <<<"$1"' x "$out" "$tmp/fake1" "$real"

echo "== identity.sh in a scratch clone"
c="$tmp/clone"
git clone -q --shared "$root" "$c"
cp scripts/identity.sh scripts/build-manifest.py "$c/scripts/"
git -C "$c" add -A scripts >/dev/null
git -C "$c" -c user.name=test -c user.email=test@example.org commit -qm "working scripts" >/dev/null 2>&1 || true
head="$(git -C "$c" rev-parse HEAD)"
# site DIR: a planted manual with the two Source links the generator writes, and a near miss
site() {
  mkdir -p "$1/A"
  printf '%s\n' '<head><meta name="ideil-source-url" content="https://example.org/r/blob/main"/></head>' \
    '<a href="https://example.org/r/blob/main">Source Code</a> <a href="https://example.org/r/blob/mainline">x</a>' \
    >"$1/index.html"
  cp "$1/index.html" "$1/A/index.html"
}
site "$tmp/s1"
ok "a fresh manual links blob/main" test "$(bash "$c/scripts/identity.sh" links "$tmp/s1")" = blob/main
ok "clean: srclinks prints the commit" test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s1")" = "blob/$head"
ok "clean: every page links blob/<commit>" test "$(grep -rlF "/blob/$head\"" "$tmp/s1" | wc -l | tr -d ' ')" = 2
ok "clean: no page links blob/main" test -z "$(grep -rlF '/blob/main"' "$tmp/s1")"
ok "clean: a near miss (blob/mainline) is left alone" grep -qF 'blob/mainline' "$tmp/s1/A/index.html"
id="$(cd "$c" && bash scripts/identity.sh source "$tmp/src1" --inputs "$tmp/inputs-a.json" --flavour product)"
ih="$(shasum -a 256 "$tmp/inputs-a.json" | cut -c1-12)"
ok "clean: the identity names the input manifest ($ih) and no -dirty" \
  bash -c 'case "$1" in *"commit '"${head:0:12}"', "*", inputs $2, "*) exit 0 ;; *) exit 1 ;; esac' _ "$id" "$ih"
ok "clean: the input manifest says flavour product, not dirty, links at the commit" \
  python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); s=d["source"]; sys.exit(0 if d["flavour"]=="product" and not s["dirty"] and s["manual_source_links"]=="blob/"+sys.argv[2] else 1)' "$tmp/inputs-a.json" "$head"
ok "clean: the source manifest verifies" bash -c 'bash "$1/scripts/identity.sh" verify "$2" >/dev/null' _ "$c" "$tmp/src1"
echo '-- a change' >>"$c/Ideil/Core/Version.lean"
site "$tmp/s2"
ok "a changed tracked file: srclinks keeps main" \
  test "$(bash "$c/scripts/identity.sh" srclinks "$tmp/s2")" = "blob/main (dirty tree)"
ok "a changed tracked file: the pages still link blob/main" test "$(bash "$c/scripts/identity.sh" links "$tmp/s2")" = blob/main
id="$(cd "$c" && bash scripts/identity.sh source "$tmp/src2" --inputs "$tmp/inputs-b.json" --flavour test)"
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
