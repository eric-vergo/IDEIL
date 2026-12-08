#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Run ideil-gui under a step script (IDEIL_GUI_SCRIPT, IdeilGui/Script.lean, docs/QA-GUI.md)
# and print the PNG every `shot` step wrote. Deterministic repros and CI; for real input
# use scripts/mac-drive.sh.
# Usage: bash scripts/gui-drive.sh <script> [file.lean ...]
#   The files are copied into a temp dir first (the app edits them); none: an empty scratch.lean.
#   GUI_DRIVE_OUT: where relative shot paths land (default /tmp/ideil-gui-drive.<checkout name>).
#   GUI_DRIVE_TIMEOUT: seconds before the app is killed (default 120).
#   GUI_DRIVE_ENV: extra "K=V K=V" settings for the app (e.g. IDEIL_GUI_SHOT_CANVAS=1).
#   GUI_DRIVE_UNSET="K …": variables removed from the app's environment (e.g. HOME: no settings folder).
#     Unless GUI_DRIVE_ENV names a TMPDIR or GUI_DRIVE_UNSET removes it, the app's TMPDIR is the scratch home's tmp/
#     (one per run of the caller, removed with the scratch home): the files of one process a killed run leaves, and
#     the crash-recovery copies of a run without a settings folder, go there.
#   GUI_DRIVE_NOFILE=1: launch with no file argument (no scratch.lean either).
#   GUI_DRIVE_CWD=<dir>: the app's working directory (with GUI_DRIVE_NOFILE, the Welcome tab's
#     workspace root; default: the repository)
#   GUI_DRIVE_WORK=<dir>: copy into (and keep) this work directory instead of a fresh temp one
#     (two runs on the same files, e.g. session restore).
#   The runner's own files are never in the work directory (the app's workspace, which the Explorer, Go to File and
#     every search show and a replace can rewrite): the app's stderr `gui.log` and the timeout marker go to the
#     sibling folder `<work>.run` (GUI_DRIVE_RUN=<dir> names another), which a caller reads (`<work>.run/gui.log`).
#   A work folder the runner made itself (no GUI_DRIVE_WORK), and its `.run` (no GUI_DRIVE_RUN), are removed when
#     the run passes; a failed run keeps them and names them on its last line. GUI_DRIVE_MADE=<file>: each folder
#     the runner made is appended there (the gate checks that none is left after a passing run).
#   A directory argument is passed through unchanged (the folder argument), not copied.
#   The app runs as a background instance (IDEIL_GUI_BACKGROUND=1, c/ideil_gui_bg.m: never
#     active or frontmost, its windows off-screen), so no GUI lock is needed and runs can go in parallel;
#     GUI_FOREGROUND=1 gives the visible, frontmost window of before (hold scripts/gui-lock.sh then).
#   IDEIL_GUI_WATCH=1 (set by scripts/watch.sh drive for a watched flow, under the GUI lock): the
#     background instance shown on the display (IDEIL_GUI_BACKGROUND=watch, c/ideil_gui_watch.m) on a paced
#     copy of the script (scripts/watch.sh pace: idle time after shot / expect, before quit).
#   GUI_DRIVE_PIDFILE=<file>: the app's process id is written there once it is started (a caller that samples
#     the instance's children reads it; no search of the process table by name).
#   GUI_DRIVE_NOBUILD=1: skip `lake build ideil-gui` (the suite runners build once first).
#   GUI_DRIVE_BIN=<path>: run this executable instead of .lake/build/bin/ideil-gui (the bundled app's
#     Contents/MacOS/IDEiL, which finds its manual and source in the bundle; implies no build).
#   GUI_DRIVE_GUARD_BIN=<path>: the executable the stale-binary guard checks when GUI_DRIVE_BIN is a wrapper that
#     replaces itself with the real one (the parity runner's launch stamp); default: the binary itself.
#   Either way the binary must be built from the checkout's sources (scripts/fresh-binary.sh);
#     GUI_DRIVE_STALE_OK=1 runs an older one on purpose.
#   Every `expect` step of the script must run: when the app exits 0 with expects not run (a step closed it
#     early), the run fails with exit 4 and names each expect that did not run.
# Usage: bash scripts/gui-drive.sh --selftest   runs tests/gui/quit_before_expects.txt, whose app closes before
#   its last two expects, and passes only when that run fails with exit 4, names both, and keeps and names the
#   folders it made (which the selftest then removes).
# Exit code: the app's (124 when the timeout killed it; 4 when it exited 0 before every expect ran); 2 on a
#   usage error; 1 when the build fails.
# Shell, not Lean: it builds and launches the app, bounds it with a timeout and collects its shots,
# driving it from outside as a black box.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
# --selftest: a flow that closes the app before two of its expects must fail and name both (exit status above)
if [ "${1:-}" = --selftest ]; then
  st="$(GUI_DRIVE_MADE= bash "$0" "$root/tests/gui/quit_before_expects.txt")"; sc=$?
  # the failed run keeps the folders it made and names them; they are the selftest's own, removed here
  kept="$(echo "$st" | sed -n 's/^gui-drive: kept for the failed run: //p')"
  ok=1; for k in $kept; do [ -d "$k" ] || ok=0; case "$k" in /tmp/ideil-gui-drive.*) rm -rf "$k" ;; esac; done
  if [ "$sc" = 4 ] && echo "$st" | grep -qx '  not run: expect 20000 tab = no-such-tab.lean' &&
    echo "$st" | grep -qx '  not run: expect dirty = true' && [ -n "$kept" ] && [ "$ok" = 1 ]; then
    echo "gui-drive: selftest PASS"; exit 0; fi
  echo "$st" | tail -8
  echo "gui-drive: selftest FAIL (exit $sc; want 4, both expects named as not run, and the run's folders kept and named)"
  exit 1
fi
[ $# -ge 1 ] || { echo "usage: gui-drive.sh <script> [file.lean ...]" >&2; exit 2; }
script="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
[ -f "$script" ] || { echo "gui-drive: no script $1" >&2; exit 2; }
shift
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-drive: SKIP (not macOS)"; exit 0; }
bin="${GUI_DRIVE_BIN:-$root/.lake/build/bin/ideil-gui}"
[ "${GUI_DRIVE_NOBUILD:-0}" = 1 ] || [ -n "${GUI_DRIVE_BIN:-}" ] || "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-gui ideil-art-logo ideil-art-icons >/dev/null || { echo "gui-drive: FAIL (build)"; exit 1; }
# a binary that was not just built is checked against the checkout's sources (GUI_DRIVE_STALE_OK=1 runs a
# stale one on purpose)
bash "$root/scripts/fresh-binary.sh" "${GUI_DRIVE_GUARD_BIN:-$bin}" || { echo "gui-drive: FAIL (stale binary)"; exit 1; }
out="${GUI_DRIVE_OUT:-/tmp/ideil-gui-drive.$(basename "$root")}"
case "$out" in /*) ;; *) out="$root/$out" ;; esac
mkdir -p "$out"
if [ -n "${GUI_DRIVE_WORK:-}" ]; then work="${GUI_DRIVE_WORK%/}"; mkdir -p "$work"; else work="$(mktemp -d /tmp/ideil-gui-drive.XXXXXX)"; fi
# the runner's files beside the workspace, never in it
run="${GUI_DRIVE_RUN:-$work.run}"; mkdir -p "$run"; rm -f "$run/timeout"
# the folders this run made itself, which it removes at its end (GUI_DRIVE_MADE: a file that records them, for
# the gate's check that none is left)
made=()
[ -z "${GUI_DRIVE_WORK:-}" ] && made+=("$work")
[ -z "${GUI_DRIVE_WORK:-}" ] && [ -z "${GUI_DRIVE_RUN:-}" ] && made+=("$run")
[ -n "${GUI_DRIVE_MADE:-}" ] && for m in ${made[@]+"${made[@]}"}; do echo "$m" >> "$GUI_DRIVE_MADE"; done
files=()
for f in "$@"; do
  if [ -d "$f" ]; then files+=("$f"); continue; fi  # a folder argument as is
  cp "$f" "$work/$(basename "$f")" && files+=("$work/$(basename "$f")")
done
[ ${#files[@]} -gt 0 ] || [ "${GUI_DRIVE_NOFILE:-0}" = 1 ] || { : > "$work/scratch.lean"; files=("$work/scratch.lean"); }
# the shots the script asks for, absolute
shots=()
while read -r kw path; do
  [ "$kw" = shot ] || continue
  case "$path" in /*) shots+=("$path") ;; *) shots+=("$out/$path") ;; esac
done < <(sed -e 's/^[[:space:]]*//' "$script")
for s in ${shots[@]+"${shots[@]}"}; do rm -f "$s"; done
log="$run/gui.log"
[ -n "${GUI_DRIVE_CWD:-}" ] && { cd "$GUI_DRIVE_CWD" || exit 2; }
# the VS Code chrome off (row-based probes; GUI_DRIVE_ENV="IDEIL_CHROME=on" turns it on).
# IDEIL_GUI_SCALE=2, 2 pixels per point on any display (docs/design/pixel-chrome.md).
# A background instance unless GUI_FOREGROUND=1 (GUI_DRIVE_ENV can still override it).
bg=1; [ "${GUI_FOREGROUND:-0}" = 1 ] && bg=0
[ "${IDEIL_GUI_WATCH:-0}" = 1 ] && { bg=watch; script="$(bash "$root/scripts/watch.sh" pace "$script")"; }
# the app's TMPDIR: this run's own temporary folder (the scratch home's tmp/, removed with it), unless GUI_DRIVE_ENV
# names one or GUI_DRIVE_UNSET removes it: what a run leaves there (the files of one process when it is killed, the
# crash-recovery copies of a run without a settings folder) is never in the shared temporary folder, and a flow never
# sees another run's
tmpenv=""
case " ${GUI_DRIVE_ENV:-} ${GUI_DRIVE_UNSET:-} " in
  *" TMPDIR="*|*" TMPDIR "*) ;;
  *) mkdir -p -m 700 "$HOME/tmp"; tmpenv="TMPDIR=$HOME/tmp" ;;
esac
unset_args=(); for k in ${GUI_DRIVE_UNSET:-}; do unset_args+=(-u "$k"); done
# shellcheck disable=SC2086
env ${unset_args[@]+"${unset_args[@]}"} IDEIL_GUI_BACKGROUND=$bg IDEIL_TRASH=off IDEIL_RECOVERY=off IDEIL_RECENT=off IDEIL_CONFIG=off IDEIL_THEME=off IDEIL_GIT=off IDEIL_CHROME=off IDEIL_GUI_NO_DIALOGS=1 IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off IDEIL_BLUEPRINT_CACHE=off IDEIL_GUI_STDERR=1 IDEIL_GUI_SCRIPT="$script" \
  IDEIL_GUI_SCALE=2 IDEIL_GUI_SHOT_DIR="$out" $tmpenv ${GUI_DRIVE_ENV:-} "$bin" ${files[@]+"${files[@]}"} >"$log" 2>&1 &
pid=$!
[ -n "${GUI_DRIVE_PIDFILE:-}" ] && echo "$pid" > "$GUI_DRIVE_PIDFILE"  # the instance, for a caller's sampling
# the watchdog's output away from ours (a caller's `$(…)` would wait for its `sleep` to end: every run
# took GUI_DRIVE_TIMEOUT seconds), and its sleep killed with it
( sleep "${GUI_DRIVE_TIMEOUT:-120}"; kill "$pid" 2>/dev/null && touch "$run/timeout" ) </dev/null >/dev/null 2>&1 &
dog=$!
wait "$pid"; code=$?
pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
[ -e "$run/timeout" ] && { echo "gui-drive: timeout, killed"; code=124; }
# every expect ran: the steps run in order and the app logs `expect ok` for each that held, so an app that
# exited 0 with fewer was closed by a step before the rest (they are named)
if [ "$code" -eq 0 ]; then
  want="$(grep -cE '^[[:space:]]*expect ' "$script")"; got="$(grep -c '^expect ok' "$log")"
  if [ "$got" -lt "$want" ]; then
    echo "gui-drive: FAIL (the app exited 0 after $got of $want expects; the steps after it closed did not run)"
    grep -E '^[[:space:]]*expect ' "$script" | tail -n +"$((got + 1))" | sed -e 's/^[[:space:]]*/  not run: /'
    code=4
  fi
fi
missing=0
for s in ${shots[@]+"${shots[@]}"}; do
  if [ -s "$s" ]; then echo "shot: $s"; else echo "shot missing: $s"; missing=1; fi
done
if [ "$code" -ne 0 ] || [ "$missing" = 1 ]; then
  echo "gui-drive: app log ($log):"; grep -v Connection "$log" | tail -20
fi
echo "gui-drive: exit $code"
# the folders this run made: removed when it passed; a failed run keeps them for its log, named here
if [ ${#made[@]} -gt 0 ]; then
  if [ "$code" -eq 0 ] && [ "$missing" = 0 ]; then rm -rf "${made[@]}"
  else echo "gui-drive: kept for the failed run: ${made[*]}"; fi
fi
exit "$code"
