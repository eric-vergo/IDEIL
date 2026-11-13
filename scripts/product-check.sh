#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The product build honours no test hook (SECURITY S-12, docs/decisions/WP7-TR9-product-build.md): the
# checks of a product bundle or binary.
#
#   bash scripts/product-check.sh static <IDEiL.app | binary>...
#        no test hook's variable name in any of the binaries' strings (the names: the literals of
#        Ideil/Rt/TestBuild.lean and the getenv calls of the C test objects, read from the sources), no
#        symbol of the Lean module Ideil.Rt.TestBuild, and no symbol that only the C test objects define
#        (lakefile.lean's ideil_gui_hooks_a, less the stand-ins of c/ideil_gui_nohooks.c, read from the
#        built archive). For an app: Contents/MacOS/IDEiL, Contents/MacOS/ideil-engine, the shared-runtime
#        worker's Contents/MacOS/ideil-engine-rt and Contents/Frameworks/libideil_engine.dylib, and the
#        blueprint site generator's Contents/Frameworks/libideil_vbp.dylib when the bundle has it.
#   bash scripts/product-check.sh static --selftest
#        the check finds the hooks in the test build (.lake/build/bin/ideil-gui) and in a planted file,
#        and passes the product build (.lake/build/bin/ideil-gui-product)
#   bash scripts/product-check.sh launch [--control] <IDEiL.app>
#        one launch of the app's executable, under the GUI lock (scripts/gui-lock.sh: the product
#        activates like any app), in a scratch home, on a copy of tests/fixtures/ok.lean, with every
#        test hook set: a step script that shoots and quits, a shot and a timed close, a background
#        instance, injected input, a URL program, a shell, IDEIL_TRUST=off. After 8 s it must still run
#        (no close), have written no PNG, have said nothing of a background instance, and have started
#        no engine (trust stays on: the file is not trusted); then it is quit by its pid (SIGTERM, then
#        SIGKILL after 15 s, which fails the check). --control runs the same launch on a test bundle as
#        a hidden instance (no lock) and expects the hooks to work: the shots written, the app closed.
# Exit status: 0 on PASS, 1 on FAIL, 2 on a usage error.
# Shell, not Lean: it inspects built binaries with strings and nm and launches the bundle as a black box.
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from the launched app
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2

# hook_names: the test hooks' variable names, one per line: the string literals of
# Ideil/Rt/TestBuild.lean and the getenv names of the C test objects' sources.
hook_names() {
  {
    grep -oE '"IDEIL_[A-Z0-9_]+"' Ideil/Rt/TestBuild.lean | tr -d '"'
    for f in $(hook_sources); do grep -oE 'getenv\("IDEIL_[A-Z0-9_]+"\)' "c/$f" | sed 's/getenv("//; s/")//'; done
  } | LC_ALL=C sort -u
}

# hook_sources: the source files of lakefile.lean's ideil_gui_hooks_a archive, one per line.
hook_sources() {
  local objs o
  objs="$(sed -n '/^target ideil_gui_hooks_a/,/buildStaticLib/p' lakefile.lean | grep -oE 'ideil_gui_[a-z0-9_]+_o' | sort -u)"
  for o in $objs; do
    grep -E "^ *\| $o \"" lakefile.lean | sed 's/.*"\(.*\)".*/\1/'
  done
}

# hook_symbols: IDEiL's own global symbols (`_ideil_*`) that only the C test objects define (the built
# archive's, less those of c/ideil_gui_nohooks.c, the product's stand-ins); empty when the archive is
# not built.
hook_symbols() {
  local a=.lake/build/c/libideil_gui_hooks.a n=.lake/build/c/ideil_gui_nohooks.o
  [ -f "$a" ] || return 0
  comm -23 <(nm -g -U "$a" 2>/dev/null | awk 'NF == 3 && $3 ~ /^_ideil_/ { print $3 }' | LC_ALL=C sort -u) \
    <( { [ -f "$n" ] && nm -g -U "$n" 2>/dev/null | awk 'NF == 3 { print $3 }'; } | LC_ALL=C sort -u)
}

# check_binary BIN: print one line per problem found in BIN (nothing when it is clean).
check_binary() {
  local b="$1" t
  [ -f "$b" ] || { echo "$b: missing"; return; }
  t="$(mktemp -d /tmp/product-check.XXXXXX)"
  hook_names >"$t/hooks"; hook_symbols >"$t/hooksyms"
  strings -a "$b" | grep -oE 'IDEIL_[A-Z0-9_]+' | LC_ALL=C sort -u >"$t/names"
  nm "$b" 2>/dev/null | awk '{ print $NF }' | LC_ALL=C sort -u >"$t/syms"
  grep -Fxf "$t/hooks" "$t/names" | sed "s|^|$b: names the test hook |"
  grep -c 'Ideil_Rt_TestBuild' "$t/syms" | grep -qv '^0$' && echo "$b: links the Lean module Ideil.Rt.TestBuild"
  [ -s "$t/hooksyms" ] && grep -Fxf "$t/hooksyms" "$t/syms" | sed "s|^|$b: links the C test object symbol |"
  rm -rf "$t"
}

# binaries_of PATH: the binaries a static check covers for PATH (an app's executables and the
# shared-runtime worker's launcher and engine library, or PATH itself).
binaries_of() {
  case "$1" in
    *.app|*.app/)
      printf '%s\n' "${1%/}/Contents/MacOS/IDEiL" "${1%/}/Contents/MacOS/ideil-engine"
      printf '%s\n' "${1%/}/Contents/MacOS/ideil-engine-rt" "${1%/}/Contents/Frameworks/libideil_engine.dylib"
      # the blueprint site generator, when the bundle has it (bundle-app.sh --no-generator leaves it out)
      [ ! -f "${1%/}/Contents/Frameworks/libideil_vbp.dylib" ] || echo "${1%/}/Contents/Frameworks/libideil_vbp.dylib" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# static_check PATH...: the static check over every binary of the paths; exit 0 when clean.
static_check() {
  local p b out="" nn
  nn="$(hook_names | wc -l | tr -d ' ')"
  [ "$nn" -ge 10 ] || { echo "product-check: FAIL (only $nn hook names found in the sources)"; return 1; }
  for p in "$@"; do
    while read -r b; do out="$out$(check_binary "$b")"$'\n'; done < <(binaries_of "$p")
  done
  out="$(printf '%s' "$out" | sed '/^$/d')"
  if [ -n "$out" ]; then printf '%s\n' "$out" | sed 's/^/  /'; echo "product-check: static FAIL"; return 1; fi
  echo "product-check: static PASS ($# path(s); $nn hook names, $(hook_symbols | wc -l | tr -d ' ') test-object symbols, the module Ideil.Rt.TestBuild: none present)"
}

# static_selftest: the check must find the hooks in the test build and in a planted file, and pass the
# product build and an empty file.
static_selftest() {
  local t ok=1; t="$(mktemp -d /tmp/product-check.XXXXXX)"
  printf 'x IDEIL_GUI_SCRIPT y' >"$t/planted"; : >"$t/empty"
  static_check "$t/planted" >/dev/null && { echo "  selftest: a planted name passed"; ok=0; }
  static_check "$t/empty" >/dev/null || { echo "  selftest: an empty file failed"; ok=0; }
  if [ -x .lake/build/bin/ideil-gui ]; then
    static_check .lake/build/bin/ideil-gui >/dev/null && { echo "  selftest: the test build passed"; ok=0; }
  fi
  if [ -x .lake/build/bin/ideil-gui-product ]; then
    static_check .lake/build/bin/ideil-gui-product .lake/build/bin/ideil-product >"$t/p.out" \
      || { echo "  selftest: the product build failed:"; cat "$t/p.out"; ok=0; }
  fi
  rm -rf "$t"
  if [ "$ok" = 1 ]; then echo "product-check: selftest PASS"; else echo "product-check: selftest FAIL"; return 1; fi
}

# launch_probe APP CONTROL: one launch of APP with every hook set (CONTROL=1: a hidden instance that must
# honour them); prints the observations and returns 0 when they are as expected.
launch_probe() {
  local app="$1" control="$2" exe="$1/Contents/MacOS/IDEiL" work pid alive=1 ok=1 kids rc
  [ -x "$exe" ] || { echo "product-check: no $exe"; return 2; }
  work="$(mktemp -d /tmp/product-check-launch.XXXXXX)"
  cp tests/fixtures/ok.lean "$work/ok.lean"
  printf 'wait 1000\nshot %s/script.png\nquit\n' "$work" >"$work/steps.txt"
  : >"$work/inject.txt"
  printf '#!/bin/sh\necho "$@" >>%s/opened\n' "$work" >"$work/open.sh"; chmod +x "$work/open.sh"
  env -u IDEIL_TRUST IDEIL_TRUST=off IDEIL_RECOVERY=off IDEIL_SESSION=off IDEIL_RECENT=off \
    IDEIL_GUI_SCRIPT="$work/steps.txt" IDEIL_GUI_SHOT="$work/shot.png" IDEIL_GUI_SHOT_MS=500 \
    IDEIL_GUI_QUIT_MS=3000 IDEIL_GUI_BACKGROUND=1 IDEIL_GUI_INJECT="$work/inject.txt" \
    IDEIL_OPEN_URL="$work/open.sh" IDEIL_SHELL=/bin/sh \
    "$exe" "$work/ok.lean" >"$work/stdout.log" 2>"$work/stderr.log" &
  pid=$!
  for _ in $(seq 1 16); do sleep 0.5; kill -0 "$pid" 2>/dev/null || { alive=0; break; }; done
  kids="$(pgrep -P "$pid" 2>/dev/null | while read -r k; do ps -o comm= -p "$k"; done | xargs -n1 basename 2>/dev/null | sort -u | tr '\n' ' ')"
  if [ "$control" = 1 ]; then
    [ "$alive" = 0 ] || { echo "  control: still running after 8 s (the step script's quit and the timed close not honoured)"; ok=0; }
    [ -s "$work/shot.png" ] && [ -s "$work/script.png" ] || { echo "  control: the shots were not written"; ok=0; }
    grep -q 'background instance' "$work/stderr.log" || { echo "  control: no background instance"; ok=0; }
  else
    [ "$alive" = 1 ] || { echo "  closed by itself within 8 s (a hook honoured?)"; ok=0; }
    [ -e "$work/shot.png" ] && { echo "  IDEIL_GUI_SHOT honoured: $work/shot.png"; ok=0; }
    [ -e "$work/script.png" ] && { echo "  IDEIL_GUI_SCRIPT honoured: $work/script.png"; ok=0; }
    grep -q 'background instance\|watched instance' "$work/stderr.log" && { echo "  IDEIL_GUI_BACKGROUND honoured"; ok=0; }
    case " $kids " in *" ideil-engine "*|*" lake "*) echo "  IDEIL_TRUST=off honoured: the engine started on an untrusted file ($kids)"; ok=0 ;; esac
    [ -e "$work/opened" ] && { echo "  IDEIL_OPEN_URL honoured"; ok=0; }
  fi
  if kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid" 2>/dev/null
    for _ in $(seq 1 30); do sleep 0.5; kill -0 "$pid" 2>/dev/null || break; done
    if kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null; echo "  did not quit within 15 s of SIGTERM (killed)"; ok=0
    fi
  fi
  wait "$pid" 2>/dev/null; rc=$?
  echo "  pid $pid, exit status $rc, children seen: ${kids:-none}; logs in $work"
  [ "$ok" = 1 ]
}

case "${1:-}" in
  static)
    shift
    [ $# -ge 1 ] || { echo "usage: product-check.sh static <IDEiL.app | binary>... | --selftest" >&2; exit 2; }
    if [ "$1" = --selftest ]; then static_selftest; exit $?; fi
    static_check "$@"; exit $? ;;
  launch)
    shift; control=0
    [ "${1:-}" = --control ] && { control=1; shift; }
    [ $# -eq 1 ] || { echo "usage: product-check.sh launch [--control] <IDEiL.app>" >&2; exit 2; }
    [ "$(uname -s)" = Darwin ] || { echo "product-check: launch: SKIP (not macOS)"; exit 0; }
    app="$(cd "$1" 2>/dev/null && pwd)" || { echo "product-check: no app $1" >&2; exit 2; }
    case "$app" in /Applications/*) echo "product-check: never the installed app" >&2; exit 2 ;; esac
    if [ "$control" = 1 ]; then
      if launch_probe "$app" 1; then echo "product-check: launch control PASS (the test build honours the hooks)"; exit 0; fi
      echo "product-check: launch control FAIL"; exit 1
    fi
    if [ -z "${IDEIL_GUI_LOCK_TOKEN:-}" ]; then  # the product activates: under the GUI lock
      exec bash scripts/gui-lock.sh run --why "product-check launch ($root)" bash "$0" launch "$app"
    fi
    if launch_probe "$app" 0; then echo "product-check: launch PASS (every hook ignored; quit by pid)"; exit 0; fi
    echo "product-check: launch FAIL"; exit 1 ;;
  *) echo "usage: product-check.sh static <IDEiL.app | binary>... | static --selftest | launch [--control] <IDEiL.app>" >&2; exit 2 ;;
esac
