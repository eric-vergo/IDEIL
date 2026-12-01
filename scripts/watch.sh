#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Watch mode (docs/design/testing.md): the user's toggle that shows exactly one
# scripted GUI suite on his display, the traditional way (a visible window, one flow after the other, a
# caption saying what it is), while every other suite stays hidden and parallel. Off by default.
#   bash scripts/watch.sh on [--suite NAME]   turn it on (NAME: gui-smoke, the default; gui-regress, golden,
#                                             docs-shots, app-flows); the user's switch: no script turns it on or off
#   bash scripts/watch.sh off                 turn it off (the history of watched runs is kept)
#   bash scripts/watch.sh status              on or off, which suite, since when, the last watched runs
#   bash scripts/watch.sh selftest            the toggle file, the env override, the slot claim with two
#                                             claimants at once, status, pacing and the driver, all in scratch
# The suites call the rest:
#   want <runner>      print the selection to watch for this runner (gui-smoke: gui-smoke | app-flows; gui-regress:
#                      gui-regress | golden; docs-shots: docs-shots), or nothing (the usual run)
#   drive <suite> -- <par.py command…>   run the job file of a par.py command: the selected jobs watched, one
#                      at a time, the others through par.py as usual at the same moment; the same logs,
#                      summary.tsv and exit status as par.py
#   pace <script>      print the path of a paced copy of a step script (the script itself when no pace)
#   claim <suite> <pid> / release <pid> / record <suite> <result> <secs>: the slot and the history, for a
#                      runner without par.py (docs-shots.sh)
# State: one file, <git common dir>/ideil-watch (shared by every worktree of the repository, kept across
# reboots, outside every tracked tree and the user's home settings): `state=on|off`, `suite=`, `since=`
# and the last 20 `run=` lines (time, worktree, suite, result, seconds). No file: off. IDEIL_WATCH=on|off
# overrides the file for one run (IDEIL_WATCH_SUITE its suite). The watch slot, one watched run at a time
# machine-wide (a non-blocking claim: a runner that finds it taken runs hidden and says "watch slot busy"):
# the directory /tmp/ideil-watch.slot with an owner file (pid, its start time, worktree, suite). A watched
# flow is a background instance shown on screen (IDEIL_GUI_BACKGROUND=watch, c/ideil_gui_watch.m: never
# active, click-through, raised once, private pasteboard) under the GUI lock for that flow only
# (scripts/gui-lock.sh, taken without waiting): when the lock is held or another runner waits for it, the
# flow runs hidden instead. IDEIL_WATCH_PACE_MS (default 400; 0 = none) adds that much idle time after each
# `shot` and `expect` step and before `quit` of a watched run, and twice that between flows; never in a
# hidden run. IDEIL_WATCH_DIR=<dir> puts the state file and the slot in <dir>, IDEIL_WATCH_FRONT_FILE=<file>
# names the front application (tests only).
# Exit status: 0; `want` 0 always; `drive` as par.py (0 when every job passed, 1 otherwise); 1 on a failed
# self-test; 2 on a usage error.
# Shell, not Lean: it is part of the shell test runners (par.py's jobs, gui-lock.sh, git, ps).
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
SUITES="gui-smoke gui-regress golden docs-shots app-flows"

# statefile: print the path of the toggle file.
statefile() {
  if [ -n "${IDEIL_WATCH_DIR:-}" ]; then echo "$IDEIL_WATCH_DIR/ideil-watch"; return; fi
  echo "$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || echo "$root/.git")/ideil-watch"
}
# slotdir: print the path of the machine-wide watch slot.
slotdir() { if [ -n "${IDEIL_WATCH_DIR:-}" ]; then echo "$IDEIL_WATCH_DIR/ideil-watch.slot"; else echo /tmp/ideil-watch.slot; fi; }
# get <key>: print a key's value from the toggle file (empty when absent).
get() { sed -n "s/^$1=//p" "$(statefile)" 2>/dev/null | tail -1; }
# now_s: the time of day for the file and the captions.
now_s() { date '+%Y-%m-%d %H:%M:%S'; }
# active: succeed when watch mode is on for this run (IDEIL_WATCH first, then the file; no file: off).
active() {
  case "${IDEIL_WATCH:-}" in on) return 0 ;; off) return 1 ;; esac
  [ "$(get state)" = on ]
}
# suite: print the suite to watch (IDEIL_WATCH_SUITE, else the file's, else gui-smoke).
suite() { local s="${IDEIL_WATCH_SUITE:-$(get suite)}"; echo "${s:-gui-smoke}"; }
# put <state> <suite>: rewrite the toggle file with a new state, keeping its last 20 runs.
put() {
  local f; f="$(statefile)"; mkdir -p "$(dirname "$f")" || return 1
  {
    echo "# IDEiL watch toggle (scripts/watch.sh; the user's: no script turns it on or off, they honour it)"
    echo "state=$1"; echo "suite=$2"; echo "since=$(now_s)"
    grep '^run=' "$f" 2>/dev/null | tail -20
  } >"$f.$$" && mv "$f.$$" "$f"
}
# record <suite> <result> <secs>: add a watched run to the history (time, worktree, suite, result, seconds).
record() {
  local f; f="$(statefile)"; [ -f "$f" ] || return 0
  printf 'run=%s\t%s\t%s\t%s\t%s s\n' "$(now_s)" "$(basename "$root")" "$1" "$2" "$3" >>"$f"
  if [ "$(grep -c '^run=' "$f")" -gt 20 ]; then
    { grep -v '^run=' "$f"; grep '^run=' "$f" | tail -20; } >"$f.$$" && mv "$f.$$" "$f"
  fi
}
# started <pid>: print the start time of a live pid (empty when it is gone).
started() { ps -o lstart= -p "$1" 2>/dev/null | sed 's/^ *//; s/ *$//'; }
# slot_holder: one line naming the holder of the watch slot (or `none`).
slot_holder() {
  local d; d="$(slotdir)"; [ -f "$d/owner" ] || { echo none; return; }
  echo "$(sed -n 's/^worktree=//p' "$d/owner") $(sed -n 's/^suite=//p' "$d/owner"), pid $(sed -n 's/^pid=//p' "$d/owner"), since $(sed -n 's/^start=//p' "$d/owner")"
}
# claim <suite> <pid>: take the watch slot for <pid> without waiting (a dead or reused holder's slot is
# taken over); succeed when it is ours.
claim() {
  local d p s; d="$(slotdir)"
  for _ in 1 2; do
    if mkdir "$d" 2>/dev/null; then
      printf 'pid=%s\npidstart=%s\nworktree=%s\nsuite=%s\nstart=%s\n' "$2" "$(started "$2")" "$(basename "$root")" "$1" "$(now_s)" >"$d/owner.$$" &&
        mv "$d/owner.$$" "$d/owner" && return 0
    fi
    p="$(sed -n 's/^pid=//p' "$d/owner" 2>/dev/null)"; s="$(sed -n 's/^pidstart=//p' "$d/owner" 2>/dev/null)"
    if [ -n "$p" ] && [ "$(started "$p")" != "$s" ]; then rm -f "$d/owner"; rmdir "$d" 2>/dev/null; continue; fi
    [ -z "$p" ] && [ -d "$d" ] && [ -z "$(find "$d" -maxdepth 0 -mmin -1 2>/dev/null)" ] && { rm -rf "$d"; continue; }
    return 1
  done
  return 1
}
# release <pid>: give the watch slot back when <pid> holds it.
release() {
  local d; d="$(slotdir)"
  [ "$(sed -n 's/^pid=//p' "$d/owner" 2>/dev/null)" = "$1" ] || return 0
  rm -f "$d/owner"; rmdir "$d" 2>/dev/null; return 0
}
# lockdir: the GUI lock's directory (as scripts/gui-lock.sh resolves it).
lockdir() { echo "${IDEIL_GUI_LOCK_DIR:-/tmp/ideil-gui.lock}"; }
# lock_busy: print why the GUI lock cannot be taken now (held by someone, or another runner waits for it);
# nothing when it is free. A waiter is a `gui-lock.sh run` process for the GUI lock that is not its holder.
lock_busy() {
  local L h p e; L="$(lockdir)"
  if [ -d "$L" ]; then echo "GUI lock held: $(bash "$here/gui-lock.sh" status | sed 's/^gui-lock: [^:]*: //')"; return; fi
  h="$(sed -n 's/^pid=//p' "$L/owner" 2>/dev/null)"
  for p in $(ps -axo pid=,command= | awk '$2 ~ /bash$/ && $3 ~ /gui-lock\.sh$/ && $4 == "run" { print $1 }'); do
    [ "$p" = "$h" ] && continue
    # macOS does not show another process's environment (ps -E), so the lock a waiter is for is told by its
    # caller: mac-smoke.sh's mathlib-check is the one run of gui-lock.sh on another lock (/tmp/ideil-mathlib.lock)
    e="$(ps -ww -p "$p" -o command= 2>/dev/null)"; [ -n "$e" ] || continue
    case "$e" in *mathlib-check*) continue ;; esac
    echo "another runner waits for the GUI lock (pid $p: $(echo "$e" | cut -c1-90))"; return
  done
}
# front: the display name of the frontmost application (empty when unknown); an IDEiL test instance in front
# (another runner's locked real-input check) counts as unknown, so it is never taken for the user's choice.
front() {
  [ -n "${IDEIL_WATCH_FRONT_FILE:-}" ] && { cat "$IDEIL_WATCH_FRONT_FILE"; return; }  # selftest only
  local n; n="$(lsappinfo info -only name "$(lsappinfo front 2>/dev/null)" 2>/dev/null | sed -n 's/.*"LSDisplayName"="\(.*\)"/\1/p')"
  case "$n" in IDEiL|ideil-gui) n="" ;; esac; echo "$n"
}
# pace_ms: the pace of a watched run in milliseconds.
pace_ms() { local p="${IDEIL_WATCH_PACE_MS:-400}"; case "$p" in ''|*[!0-9]*) p=400 ;; esac; echo "$p"; }
# pace <script>: print a copy of the step script with `wait <pace>` after each shot / expect and before quit.
pace() {
  local p d o; p="$(pace_ms)"; [ "$p" -gt 0 ] || { echo "$1"; return; }
  d="${IDEIL_WATCH_PACEDIR:-${TMPDIR:-/tmp}}"; mkdir -p "$d"; o="$(mktemp "$d/paced.XXXXXX")"
  awk -v w="wait $p" '{ s = $0; sub(/^[ \t]+/, "", s) }
    s ~ /^quit([ \t]|$)/ { print w } { print } s ~ /^(shot|expect)([ \t]|$)/ { print w }' "$1" >"$o"
  echo "$o"
}
# want <runner>: print the selection this runner should watch, or nothing.
want() {
  active || return 0
  local s; s="$(suite)"
  case "$1:$s" in gui-smoke:gui-smoke|gui-smoke:app-flows|gui-regress:gui-regress|gui-regress:golden|docs-shots:docs-shots) echo "$s" ;; esac
}
# drive <suite> -- <par.py command…>: the watched run of a suite's job file (see the header).
drive() {
  local s="$1"; shift; [ "${1:-}" = -- ] && shift
  local cmd=("$@") logs="" title=par printlogs=0 i
  for ((i = 0; i < ${#cmd[@]}; i++)); do
    case "${cmd[$i]}" in --logs) logs="${cmd[$((i + 1))]}" ;; --title) title="${cmd[$((i + 1))]}" ;; --print-logs) printlogs=1 ;; esac
  done
  local jf="${cmd[$((${#cmd[@]} - 1))]}"
  [ -n "$logs" ] && [ -f "$jf" ] || { echo "watch drive: need par.py's --logs and a job file" >&2; return 2; }
  if ! claim "$s" $$; then echo "watch: watch slot busy ($(slot_holder)): $s runs hidden"; "${cmd[@]}"; return $?; fi
  trap 'release $$' EXIT; trap 'release $$; [ -n "${hp:-}" ] && kill "$hp" 2>/dev/null; exit 130' INT TERM
  local wt; wt="$(basename "$root")"; local p; p="$(pace_ms)"
  echo "watch: watched $s on this display (one flow at a time, IDEIL_WATCH_PACE_MS=$p, $wt; slot $(slotdir))"
  local hjf="$logs/jobs.hidden.tsv" sel=() scmd=() name c; : >"$hjf"
  while IFS=$'\t' read -r name c; do
    case "$name" in ''|'#'*) continue ;; esac
    case "$s:$name" in app-flows:app_*|golden:golden|gui-smoke:*|gui-regress:*|docs-shots:*) sel+=("$name"); scmd+=("$c") ;;
      *) printf '%s\t%s\n' "$name" "$c" >>"$hjf" ;; esac
  done <"$jf"
  local hp=""; cmd[$((${#cmd[@]} - 1))]="$hjf"
  [ -s "$hjf" ] && { "${cmd[@]}" & hp=$!; }
  local ws="$logs/watch-summary.tsv" n=${#sel[@]} k noraise=0 f0 fn t0 t rc why log st secs bad=0 hid=0
  : >"$ws"; f0="$(front)"; t0=$(date +%s)
  for ((k = 0; k < n; k++)); do
    name="${sel[$k]}"; log="$logs/$name.log"; why="$(lock_busy)"; t=$(python3 -c 'import time; print(time.time())')
    if [ -z "$why" ]; then
      fn="$(front)"; [ -z "$f0" ] && f0="$fn"
      if [ "$noraise" = 0 ] && [ -n "$f0" ] && [ -n "$fn" ] && [ "$fn" != "$f0" ]; then
        noraise=1; echo "watch: $fn came to the front (was $f0): the watched windows stay where they open, unraised" >&2
      fi
      IDEIL_GUI_WATCH=1 IDEIL_WATCH_CAPTION="watch: $s · $name · $((k + 1))/$n · $wt" IDEIL_WATCH_NORAISE=$noraise \
        IDEIL_WATCH_PACE_MS="$p" IDEIL_WATCH_PACEDIR="$logs/watch-pace" \
        bash "$here/gui-lock.sh" run --wait 0 --why "watch: $s $name ($root)" bash -c "{ ${scmd[$k]}; } </dev/null >$(printf %q "$log") 2>&1" 2>>"$logs/watch-lock.log"; rc=$?
      [ "$rc" = 75 ] && tail -1 "$logs/watch-lock.log" | grep -q '^gui-lock: gave up' && why="the GUI lock was taken meanwhile"
    fi
    if [ -n "$why" ]; then
      echo "watch: $name runs hidden ($why)" >&2; hid=$((hid + 1))
      bash -c "${scmd[$k]}" </dev/null >"$log" 2>&1; rc=$?
    fi
    secs="$(python3 -c "import time; print(round(time.time() - $t, 1))")"
    if [ "$rc" = 0 ]; then st=ok; else st="FAIL($rc)"; bad=$((bad + 1)); fi
    printf '%s\t%s\t%s\t%s\n' "$name" "$st" "$secs" "$log" >>"$ws"
    echo "[$((k + 1))/$n] $name $st $secs s ($([ -n "$why" ] && echo hidden || echo watched))" >&2
    [ "$p" -gt 0 ] && [ $((k + 1)) -lt "$n" ] && sleep "$(python3 -c "print($p * 2 / 1000)")"
  done
  local hrc=0; [ -n "$hp" ] && { wait "$hp"; hrc=$?; }
  local hs="$logs/summary.tsv"; [ -s "$hjf" ] || : >"$hs"
  while IFS=$'\t' read -r name c; do
    case "$name" in ''|'#'*) continue ;; esac
    awk -F'\t' -v f="$name" '$1 == f' "$ws" "$hs" | head -1
  done <"$jf" >"$logs/summary.merged" && mv "$logs/summary.merged" "$hs"
  [ "$printlogs" = 1 ] && for name in ${sel[@]+"${sel[@]}"}; do cat "$logs/$name.log"; done
  for name in ${sel[@]+"${sel[@]}"}; do awk -F'\t' -v f="$name" -v T="$title" '$1 == f { print T ": " $1 " " $2 " " $3 " s " $4 " (watched)" }' "$hs"; done
  local res="PASS ($n flows)"; [ "$bad" -gt 0 ] && res="FAIL ($bad of $n flows)"
  [ "$hid" -gt 0 ] && res="$res, $hid hidden (GUI lock)"
  echo "watch: $s watched: $res in $(( $(date +%s) - t0 )) s"
  record "$s" "$res" "$(( $(date +%s) - t0 ))"
  release $$
  [ "$bad" = 0 ] && [ "$hrc" = 0 ]
}
# status: print the toggle's state, its suite and time, the slot and the last watched runs.
status() {
  local f; f="$(statefile)"
  if [ ! -f "$f" ]; then echo "watch: off (no toggle file; $f)"
  else echo "watch: $(get state) (suite $(suite), since $(get since); $f)"; fi
  case "${IDEIL_WATCH:-}" in on|off) echo "watch: IDEIL_WATCH=$IDEIL_WATCH overrides the file for this shell's runs" ;; esac
  echo "watch: slot $(slotdir): $(slot_holder)"
  local r; r="$(grep '^run=' "$f" 2>/dev/null | tail -5 | sed 's/^run=/  /')"
  if [ -n "$r" ]; then echo "watch: last watched runs (time, worktree, suite, result, seconds):"; echo "$r"; else echo "watch: no watched runs yet"; fi
}
# selftest: every case in a scratch directory (IDEIL_WATCH_DIR, a private GUI lock); never the real toggle.
selftest() {
  local d; d="$(mktemp -d /tmp/ideil-watch-test.XXXXXX)"; export IDEIL_WATCH_DIR="$d" IDEIL_GUI_LOCK_DIR="$d/gui.lock"
  unset IDEIL_WATCH IDEIL_WATCH_SUITE; local bad=0 me="$here/watch.sh" o
  # check <name> <expected> <actual>: print PASS / FAIL for one case.
  check() { if [ "$2" = "$3" ]; then echo "selftest $1: PASS"; else echo "selftest $1: FAIL (want '$2', got '$3')"; bad=1; fi; }
  check no-file-is-off "" "$(bash "$me" want gui-smoke)"
  check no-file-status "watch: off" "$(bash "$me" status | head -1 | cut -c1-10)"
  bash "$me" on >/dev/null; check on-default-suite gui-smoke "$(bash "$me" want gui-smoke)"
  check file-has-state "state=on suite=gui-smoke" "$(grep -E '^(state|suite)=' "$d/ideil-watch" | tr '\n' ' ' | sed 's/ $//')"
  check other-runner-not-watched "" "$(bash "$me" want gui-regress)"
  bash "$me" on --suite app-flows >/dev/null; check suite-app-flows app-flows "$(bash "$me" want gui-smoke)"
  bash "$me" on --suite golden >/dev/null; check suite-golden golden "$(bash "$me" want gui-regress)"
  bash "$me" on --suite nonsense >/dev/null 2>&1; check bad-suite-refused 2 $?
  check env-off-wins "" "$(IDEIL_WATCH=off bash "$me" want gui-regress)"
  bash "$me" off >/dev/null; check off "" "$(bash "$me" want gui-regress)"
  check env-on-wins golden "$(IDEIL_WATCH=on bash "$me" want gui-regress)"
  check env-on-suite docs-shots "$(IDEIL_WATCH=on IDEIL_WATCH_SUITE=docs-shots bash "$me" want docs-shots)"
  # two claimants at once (each a live process of its own): exactly one gets the slot
  ( sleep 6 ) & local a=$!; ( sleep 6 ) & local b=$!
  ( claim gui-smoke $a && echo A ) >"$d/ca" & local ca=$!; ( claim gui-smoke $b && echo B ) >"$d/cb" & local cb=$!
  wait $ca $cb; check one-claimant-wins 1 "$(cat "$d/ca" "$d/cb" | wc -l | tr -d ' ')"
  local w; w="$(cat "$d/ca" "$d/cb")"; local wp=$a; [ "$w" = B ] && wp=$b
  claim gui-smoke $$; check busy-slot-refused 1 $?
  release $$; check foreign-release-ignored 1 "$([ -f "$d/ideil-watch.slot/owner" ] && echo 1 || echo 0)"
  kill $a $b 2>/dev/null; wait $a $b 2>/dev/null
  claim gui-smoke $$; check dead-holder-taken-over 0 $?
  release $$; check released 0 "$([ -d "$d/ideil-watch.slot" ] && echo 1 || echo 0)"
  [ "$wp" ] || true
  # pacing: a wait after shot and expect, before quit; nothing else changes; 0 = the script itself
  printf 'key a\nshot x.png\n  expect tab ~ a\nquit\n' >"$d/s.txt"
  o="$(IDEIL_WATCH_PACEDIR="$d/p" IDEIL_WATCH_PACE_MS=250 bash "$me" pace "$d/s.txt")"
  check paced "key a|shot x.png|wait 250|  expect tab ~ a|wait 250|wait 250|quit" "$(tr '\n' '|' <"$o" | sed 's/|$//')"
  check pace-zero "$d/s.txt" "$(IDEIL_WATCH_PACE_MS=0 bash "$me" pace "$d/s.txt")"
  # the driver: two jobs watched (one fails), one hidden alongside (app-flows selects the app_ jobs); merged summary
  mkdir -p "$d/L"; printf 'app_a\techo a; [ "$IDEIL_GUI_WATCH" = 1 ] && echo watched-env; true\nplain\techo p\napp_b\texit 3\n' >"$d/L/jobs.tsv"
  o="$(IDEIL_WATCH_PACE_MS=0 bash "$me" drive app-flows -- python3 -I "$here/par.py" --no-slot '*' --logs "$d/L" --title t "$d/L/jobs.tsv" 2>/dev/null)"; check drive-exit 1 $?
  check drive-summary "app_a ok|plain ok|app_b FAIL(3)" "$(cut -f1,2 "$d/L/summary.tsv" | tr '\t\n' ' |' | sed 's/|$//')"
  check drive-watched-env "a watched-env" "$(tr '\n' ' ' <"$d/L/app_a.log" | sed 's/ $//')"
  check drive-said-watched 1 "$(echo "$o" | grep -c '^watch: watched app-flows on this display')"
  check drive-recorded "FAIL (1 of 2 flows)" "$(bash "$me" status | sed -n 's/.*\tapp-flows\t\(FAIL[^\t]*\)\t.*/\1/p' | tail -1)"
  # the GUI lock held by a live process: the watched jobs run hidden, and say so
  mkdir "$d/gui.lock"; printf 'pid=%s\npidstart=%s\ntoken=x\nwhy=other\n' "$$" "$(started $$)" >"$d/gui.lock/owner"
  o="$(IDEIL_WATCH_PACE_MS=0 bash "$me" drive app-flows -- python3 -I "$here/par.py" --no-slot '*' --logs "$d/L" --title t "$d/L/jobs.tsv" 2>&1)"
  check drive-lock-busy-hidden 2 "$(echo "$o" | grep -c 'runs hidden (GUI lock held')"
  check drive-hidden-env "a" "$(tr '\n' ' ' <"$d/L/app_a.log" | sed 's/ $//')"
  rm -rf "$d/gui.lock"
  # a slot held by another live runner: the suite runs hidden, all of it through par.py, "watch slot busy"
  ( sleep 5 ) & a=$!; claim gui-smoke $a
  o="$(IDEIL_WATCH_PACE_MS=0 bash "$me" drive app-flows -- python3 -I "$here/par.py" --no-slot '*' --logs "$d/L" --title t "$d/L/jobs.tsv" 2>/dev/null)"
  check slot-busy-note 1 "$(echo "$o" | grep -c '^watch: watch slot busy')"
  check slot-busy-all-par "app_a ok|plain ok|app_b FAIL(3)" "$(cut -f1,2 "$d/L/summary.tsv" | tr '\t\n' ' |' | sed 's/|$//')"
  kill $a 2>/dev/null; wait $a 2>/dev/null
  # the user brings another app to the front after the first flow: the next flows open unraised, and it says so
  printf 'app_x\techo raise=$IDEIL_WATCH_NORAISE; echo Safari >%q\napp_y\techo raise=$IDEIL_WATCH_NORAISE\n' "$d/front" >"$d/L/jobs.tsv"
  echo Code >"$d/front"
  o="$(IDEIL_WATCH_FRONT_FILE="$d/front" IDEIL_WATCH_PACE_MS=0 bash "$me" drive app-flows -- python3 -I "$here/par.py" --no-slot '*' --logs "$d/L" --title t "$d/L/jobs.tsv" 2>&1)"
  check front-first-raised "raise=0" "$(cat "$d/L/app_x.log")"
  check front-then-unraised "raise=1" "$(cat "$d/L/app_y.log")"
  check front-said 1 "$(echo "$o" | grep -c '^watch: Safari came to the front (was Code)')"
  check status-lists-runs 1 "$(bash "$me" status | grep -c 'last watched runs')"
  rm -rf "$d"; [ $bad = 0 ] && echo "watch selftest: PASS" || echo "watch selftest: FAIL"; return $bad
}

cmd="${1:-}"; shift 2>/dev/null
case "$cmd" in
  on)
    s=gui-smoke; [ "${1:-}" = --suite ] && { s="${2:-}"; }
    case " $SUITES " in *" $s "*) ;; *) echo "watch: no suite '$s' (one of: $SUITES)" >&2; exit 2 ;; esac
    put on "$s" && status ;;
  off) put off "$(suite)" && status ;;
  status) status ;;
  want) want "${1:-}" ;;
  claim) [ $# = 2 ] || exit 2; claim "$1" "$2" || { echo "watch: watch slot busy ($(slot_holder))"; exit 1; } ;;
  release) [ $# = 1 ] || exit 2; release "$1" ;;
  record) [ $# = 3 ] || exit 2; record "$@" ;;
  drive) drive "$@"; exit $? ;;
  pace) [ -f "${1:-}" ] || { echo "watch pace: no script ${1:-}" >&2; exit 2; }; pace "$1" ;;
  selftest) selftest; exit $? ;;
  *) sed -n '4,13p' "$0"; exit 2 ;;
esac
