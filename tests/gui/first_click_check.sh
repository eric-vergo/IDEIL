#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The first press on an IDEiL window that is not the key window acts. In-process
# only (docs/QA-GUI.md "Safety"): `blur` (c/ideil_gui_inject2.m) gives the key window to a second
# window of the same process, then one in-process tap (IDEIL_GUI_INJECT, c/ideil_gui_inject.m) lands
# on the main window, and the check is that this single press did its job (a tree folder expands /
# collapses; the Explorer activity item hides / shows the side bar). Each tap's log line says
# whether the main window was key when it was posted (`key=0` is required here). This covers
# AppKit's first-mouse rule inside the app and IDEiL's own press handling; the window server's
# click-through with another *app* frontmost needs a physical click.
#   bash tests/gui/first_click_check.sh [n]     (n rounds, default 5)
# Needs the GUI lock (/tmp/ideil-gui.lock) held by the caller. Exit 0 iff every first press acted.
# Shell, not Lean: it launches the built app and drives it from outside as a black-box test
# (mac-drive.sh).
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
n=${1:-5}
tmp="$(mktemp -d /tmp/ideil-first-click.XXXXXX)"; inj="$tmp/inject"; : >"$inj"
mkdir -p "$tmp/proj/Folder"; echo "def a := 1" >"$tmp/proj/A.lean"; echo "def c := 1" >"$tmp/proj/Folder/C.lean"
# the instance can send no Apple Event at all (c/ideil_aeguard.c)
cc -Werror -dynamiclib -o "$tmp/aeguard.dylib" c/ideil_aeguard.c -framework CoreServices || exit 2
DYLD_INSERT_LIBRARIES="$tmp/aeguard.dylib" IDEIL_AEGUARD_LOG="$tmp/ae.log" IDEIL_GUI_INJECT="$inj" IDEIL_GUI_STDERR=1 \
  IDEIL_CONFIG="$tmp/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off \
  IDEIL_BLUEPRINT_CACHE="$tmp/bp" IDEIL_TRASH="$tmp/trash" IDEIL_RECOVERY=off IDEIL_ENGINE=off \
  .lake/build/bin/ideil-gui "$tmp/proj" >"$tmp/out" 2>&1 &
pid=$!; trap 'kill $pid 2>/dev/null; rm -rf "$tmp"; ideil_home_done' EXIT
export IDEIL_PID=$pid IDEIL_GUI_INJECT="$inj"
# D <verb> [args...]: run scripts/mac-drive.sh against the pinned test instance.
D() { bash scripts/mac-drive.sh "$@"; }
for _ in $(seq 1 40); do D targets >/dev/null 2>&1 && break; sleep 0.5; done
# rows: print 1 when the targets file shows the tree row C.lean (the child of Folder, so Folder is
# expanded), else 0.
rows() { D targets | grep -c '^tree:C.lean '; }
# side: print how many side bar cards the targets file shows (card:sidebar), 0 or 1.
side() { D targets | grep -c '^card:sidebar'; }
# waitfor <command> <op> <value>: poll up to 2 s (40 x 50 ms) until `<command> <op> <value>` holds;
# returns 0 when it did, 1 on timeout.
waitfor() { local i; for i in $(seq 1 40); do [ "$($1)" "$2" "$3" ] && return 0; sleep 0.05; done; return 1; }
# nblur: print how many `inject blur 1: main key=0` lines the app's output has so far.
nblur() { grep -c '^inject blur 1: main key=0' "$tmp/out"; }
# blur: ask the app (inject file) to give the key window to a second window and wait up to 2 s for
# the log to confirm it; returns 0 on success, 1 when the main window stayed key.
blur() { local b0; b0=$(nblur); echo blur >>"$inj"; for _ in $(seq 1 40); do [ "$(nblur)" -gt "$b0" ] && return 0; sleep 0.05; done; return 1; }
ok=0; total=0; notkey=0
for i in $(seq 1 "$n"); do
  for what in tree side; do
    blur || { echo "  blur: the main window stayed key"; continue; }
    before=$(wc -l <"$tmp/out")
    total=$((total + 1))
    if [ $what = tree ]; then r0=$(rows); D itap tree:Folder 8; waitfor rows != "$r0" && ok=$((ok + 1)) || echo "  miss: tree:Folder"
    else s0=$(side); D itap activity:explorer 8; waitfor side != "$s0" && ok=$((ok + 1)) || echo "  miss: activity:explorer"; fi
    tail -n +"$((before + 1))" "$tmp/out" | grep -q '^inject tap .* key=0' && notkey=$((notkey + 1))
    [ "$(side)" = 1 ] || { echo unblur >>"$inj"; sleep 0.3; D itap activity:explorer 30; sleep 0.8; }
    sleep 0.8
  done
done
echo unblur >>"$inj"; sleep 0.5
echo "first press on a window that is not key: $ok of $total acted ($notkey taps logged key=0)"
grep -c '^inject blur 1: main key=0' "$tmp/out" | sed 's/^/blur lines with main key=0: /'
if [ -s "$tmp/ae.log" ]; then echo "Apple Events the instance tried to send (refused):"; grep '^AE\|DENIED' "$tmp/ae.log"; fi
[ "$total" -gt 0 ] && [ "$ok" = "$total" ] && [ "$notkey" = "$total" ]
