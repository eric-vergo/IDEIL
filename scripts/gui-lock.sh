#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The GUI real-input lock /tmp/ideil-gui.lock (round 6 X3, docs/decisions/WP6-X3-parallel-tests.md): one
# holder at a time for everything that activates an app, posts real input or needs the frontmost window
# (mac-menu-check, the lights / first-click / live-resize / tap checks, bundle-app --test's launches,
# idle-cpu, mac-drive.sh stretches). Scripted runs (IDEIL_GUI_BACKGROUND=1) do not take it.
#   bash scripts/gui-lock.sh run [--wait SECS] [--why TEXT] [--waited FILE] <cmd> [args...]
#        take the lock (waiting up to SECS, default IDEIL_GUI_LOCK_WAIT or 5400), run the command,
#        release it (also on Ctrl-C / kill); exit status: the command's, or 75 when the wait ran out.
#        --waited FILE: write the whole seconds spent waiting for the lock into FILE (0 when it was free),
#        before the command runs; the time the command holds the lock is not in it.
#        Re-entrant: inside a `run` (IDEIL_GUI_LOCK_TOKEN matches the holder) it just runs the command.
#   bash scripts/gui-lock.sh status     who holds it (pid, start, worktree, command) and whether alive
#   bash scripts/gui-lock.sh selftest   the stale / foreign / re-entrant cases on a private lock path
# The holder writes `owner` inside the directory: pid, the pid's start time (`ps -o lstart=`, so a reused
# pid is not taken for the holder), token, worktree, start, command. Stale: the recorded pid is gone or
# was reused; such a lock is removed and retaken (with a message). An empty directory is an older
# worktree's `until mkdir /tmp/ideil-gui.lock; ... rmdir` holder: never removed, waited for. A lock is
# only ever released by its own `run`. IDEIL_GUI_LOCK_DIR overrides the path (selftest only).
# Exit status: as above; 2 on a usage error.
# Shell, not Lean: it is part of the test runners (mkdir is the atomic step older worktrees use too).
set -u
LOCK="${IDEIL_GUI_LOCK_DIR:-/tmp/ideil-gui.lock}"

# field <name>: print a field of the lock's owner file (empty when absent).
field() { sed -n "s/^$1=//p" "$LOCK/owner" 2>/dev/null | head -1; }
# started <pid>: print the start time of a live pid (empty when it is gone).
started() { ps -o lstart= -p "$1" 2>/dev/null | sed 's/^ *//; s/ *$//'; }
# holder: one line describing the current holder (or `none`).
holder() {
  [ -d "$LOCK" ] || { echo none; return; }
  [ -f "$LOCK/owner" ] || { echo "an older worktree's holder (empty $LOCK, since $(stat -f %Sm "$LOCK" 2>/dev/null))"; return; }
  local p s; p="$(field pid)"; s="$(field pidstart)"
  local alive=dead; [ -n "$p" ] && [ "$(started "$p")" = "$s" ] && alive=alive
  echo "pid $p ($alive), since $(field start), $(field worktree): $(field why)"
}
# stale: succeed when the lock has an owner file whose pid is dead or reused.
stale() {
  [ -f "$LOCK/owner" ] || return 1
  local p s; p="$(field pid)"; s="$(field pidstart)"
  [ -n "$p" ] || return 1
  [ "$(started "$p")" != "$s" ]
}
# try_take <why>: make the directory and write the owner file; succeed when it is ours.
try_take() {
  mkdir "$LOCK" 2>/dev/null || return 1
  TOKEN="$$-$(date +%s)-$RANDOM"
  {
    echo "pid=$$"; echo "pidstart=$(started $$)"; echo "token=$TOKEN"
    echo "worktree=$(git rev-parse --show-toplevel 2>/dev/null || pwd)"; echo "start=$(date '+%Y-%m-%d %H:%M:%S')"
    echo "why=$1"
  } >"$LOCK/owner.$$" && mv "$LOCK/owner.$$" "$LOCK/owner"
}
# release: remove the lock when its owner file carries our token.
release() {
  [ -n "${TOKEN:-}" ] && [ "$(field token)" = "$TOKEN" ] || return 0
  rm -f "$LOCK/owner"; rmdir "$LOCK" 2>/dev/null; TOKEN=""
}
# acquire <wait-secs> <why>: take the lock, removing a stale one; print who holds it every minute.
acquire() {
  local wait=$1 why=$2 t0 next; t0=$(date +%s); next=$t0
  while ! try_take "$why"; do
    if stale; then
      echo "gui-lock: removing a stale lock ($(holder))" >&2
      rm -f "$LOCK/owner"; rmdir "$LOCK" 2>/dev/null; continue
    fi
    local now; now=$(date +%s)
    if [ $((now - t0)) -ge "$wait" ]; then
      echo "gui-lock: gave up after ${wait} s; $LOCK is held by $(holder)" >&2; return 75
    fi
    if [ "$now" -ge "$next" ]; then echo "gui-lock: waiting for $LOCK ($(holder))" >&2; next=$((now + 60)); fi
    sleep 5
  done
  echo "gui-lock: taken ($why)" >&2
}

cmd="${1:-}"; shift 2>/dev/null
case "$cmd" in
  run)
    wait="${IDEIL_GUI_LOCK_WAIT:-5400}"; why=""; waited=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --wait) wait="$2"; shift 2 ;;
        --why) why="$2"; shift 2 ;;
        --waited) waited="$2"; shift 2 ;;
        --) shift; break ;;
        *) break ;;
      esac
    done
    [ $# -ge 1 ] || { echo "usage: gui-lock.sh run [--wait SECS] [--why TEXT] [--waited FILE] <cmd> [args...]" >&2; exit 2; }
    [ -n "$why" ] || why="$*"
    if [ -n "${IDEIL_GUI_LOCK_TOKEN:-}" ] && [ "$(field token)" = "$IDEIL_GUI_LOCK_TOKEN" ]; then
      [ -n "$waited" ] && echo 0 >"$waited"
      "$@"; exit $?
    fi
    TOKEN=""
    trap 'release' EXIT
    trap 'release; exit 130' INT
    trap 'release; exit 143' TERM
    w0=$(date +%s)
    acquire "$wait" "$why" || exit $?
    [ -n "$waited" ] && echo $(( $(date +%s) - w0 )) >"$waited"
    IDEIL_GUI_LOCK_TOKEN="$TOKEN" "$@"; rc=$?
    release; exit $rc ;;
  status) echo "gui-lock: $LOCK: $(holder)"; exit 0 ;;
  selftest)
    d="$(mktemp -d /tmp/ideil-gui-lock-test.XXXXXX)"; export IDEIL_GUI_LOCK_DIR="$d/lock"; me="$0"; bad=0
    # check <name> <expected> <actual>: print PASS/FAIL for one case.
    check() { if [ "$2" = "$3" ]; then echo "selftest $1: PASS"; else echo "selftest $1: FAIL (want $2, got $3)"; bad=1; fi; }
    bash "$me" run true; check free-run 0 $?
    [ -d "$d/lock" ]; check released-after-run 1 $?
    mkdir "$d/lock"; printf 'pid=999999\npidstart=Thu Jan  1 00:00:00 1970\ntoken=x\nwhy=dead\n' >"$d/lock/owner"
    bash "$me" run true 2>/dev/null; check stale-dead-pid-retaken 0 $?
    mkdir "$d/lock"; printf 'pid=%s\npidstart=not its start\ntoken=x\nwhy=reused\n' "$$" >"$d/lock/owner"
    bash "$me" run true 2>/dev/null; check stale-reused-pid-retaken 0 $?
    mkdir "$d/lock"; printf 'pid=%s\npidstart=%s\ntoken=x\nwhy=live\n' "$$" "$(started $$)" >"$d/lock/owner"
    bash "$me" run --wait 6 true 2>/dev/null; check live-holder-waited-out 75 $?
    [ -f "$d/lock/owner" ]; check live-holder-kept 0 $?
    rm -f "$d/lock/owner"
    bash "$me" run --wait 6 true 2>/dev/null; check old-style-empty-dir-waited-out 75 $?
    [ -d "$d/lock" ]; check old-style-empty-dir-kept 0 $?
    rmdir "$d/lock"
    bash "$me" run bash "$me" run --wait 6 true 2>/dev/null; check re-entrant 0 $?
    bash "$me" run bash -c 'exit 7'; check exit-status-passed 7 $?
    # --waited: 0 for a free lock; for a held one, at least the time until its holder let go, and never
    # the time the command itself holds it
    bash "$me" run --waited "$d/w0" sleep 2 2>/dev/null
    w0="$(cat "$d/w0" 2>/dev/null)"; [ -n "$w0" ] && [ "$w0" -le 1 ]; check waited-free 0 $?
    mkdir "$d/lock"; printf 'pid=%s\npidstart=%s\ntoken=x\nwhy=live\n' "$$" "$(started $$)" >"$d/lock/owner"
    (sleep 3; rm -f "$d/lock/owner"; rmdir "$d/lock") &
    bash "$me" run --wait 30 --waited "$d/w1" sleep 2 2>/dev/null; wait
    w1="$(cat "$d/w1" 2>/dev/null)"; [ -n "$w1" ] && [ "$w1" -ge 3 ] && [ "$w1" -le 12 ]; check waited-held 0 $?
    rm -rf "$d"; [ $bad = 0 ] && echo "gui-lock selftest: PASS" || echo "gui-lock selftest: FAIL"; exit $bad ;;
  *) sed -n '5,22p' "$0"; exit 2 ;;
esac
