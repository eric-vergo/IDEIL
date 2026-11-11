#!/usr/bin/env bash
# QA-1 (round 6) helper: one pinned IDEiL test instance at a time, driven only through the guarded
# scripts/mac-drive.sh (docs/QA-GUI.md "Safety"). Never touches a process it did not start.
#   q.sh start <app|bin> [K=V ...] -- <args...>   launch (isolated env + IDEIL_GUI_INJECT), pin its pid
#   q.sh pid | stop | alive
#   q.sh shot <name>                              window capture -> $Q/shots/<name>.png
#   q.sh <any mac-drive.sh verb> ...              with IDEIL_PID / IDEIL_GUI_INJECT pinned
#   q.sh inj <line>                               append a raw line to the inject file (drag/zoom/...)
#   q.sh tgt <name>                               "x y w h" of a named target (window points)
# The caller holds /tmp/ideil-gui.lock while an instance is alive.
set -u
Q=${Q:-/tmp/qa1}
root="$(cd "$(dirname "$0")/../../../.." && pwd)"
md="$root/scripts/mac-drive.sh"
pidf="$Q/pid"; inj="$Q/inject"
mkdir -p "$Q/shots" "$Q/logs" "$Q/cfg" "$Q/bpcache" "$Q/trash"
cmd="${1:-}"; shift || true
# never fall back to "the newest IDEiL process": every verb but start needs our own pinned pid
case "$cmd" in start) ;; *) [ -s "$pidf" ] || { echo "q: no pinned instance" >&2; exit 1; } ;; esac
case "$cmd" in
  start)
    app="$1"; shift; envs=(); case "$app" in /*) ;; *) app="$PWD/$app" ;; esac
    while [ $# -gt 0 ] && [ "$1" != -- ]; do envs+=("$1"); shift; done
    [ "${1:-}" = -- ] && shift
    [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null && { echo "q: instance $(cat "$pidf") still alive" >&2; exit 1; }
    : >"$inj"; log="$Q/logs/run-$(date +%H%M%S).log"
    base=(IDEIL_CONFIG="$Q/cfg/config" IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off
      IDEIL_BLUEPRINT_CACHE="$Q/bpcache" IDEIL_TRASH="$Q/trash" IDEIL_GUI_INJECT="$inj" IDEIL_RECOVERY=off)
    if [ -d "$app" ]; then
      oe=(); for e in "${base[@]}" ${envs[@]+"${envs[@]}"}; do oe+=(--env "$e"); done
      before="$(ps -axo pid=,comm= | awk 'tolower($2) ~ /ideil\.app\/contents\/macos\/ideil$/ {print $1}' | sort -n | tr '\n' ' ')"
      open -n --stderr "$log" "${oe[@]}" -a "$app" "$@"
      for _ in $(seq 1 40); do
        p="$(ps -axo pid=,comm= | awk -v b=" $before" 'tolower($2) ~ /ideil\.app\/contents\/macos\/ideil$/ && index(b, " " $1 " ") == 0 {print $1}' | tail -1)"
        [ -n "$p" ] && break; sleep 0.25
      done
    else
      env "${base[@]}" ${envs[@]+"${envs[@]}"} IDEIL_GUI_STDERR=1 "$app" "$@" >"$log" 2>&1 &
      p=$!
    fi
    [ -n "${p:-}" ] || { echo "q: no new process" >&2; exit 1; }
    echo "$p" >"$pidf"; echo "$log" >"$Q/logpath"; echo "pid $p log $log" ;;
  pid) cat "$pidf" ;;
  alive) kill -0 "$(cat "$pidf")" 2>/dev/null && echo alive || echo gone ;;
  stop) p="$(cat "$pidf")"; kill "$p" 2>/dev/null; sleep 1; kill -0 "$p" 2>/dev/null && kill -9 "$p"; rm -f "$pidf"; echo stopped "$p" ;;
  shot) IDEIL_PID="$(cat "$pidf")" bash "$md" shot "$Q/shots/$1.png" ;;
  inj) echo "$*" >>"$inj" ;;
  tgt) p="$(cat "$pidf")"; d="$(getconf DARWIN_USER_TEMP_DIR)"; awk -v n="$1" '$1 == n {print $2, $3, $4, $5}' "${d%/}/ideil-gui-targets-$p.txt" ;;
  log) tail -n "${1:-40}" "$(cat "$Q/logpath")" ;;
  *) IDEIL_PID="$(cat "$pidf")" IDEIL_GUI_INJECT="$inj" bash "$md" "$cmd" "$@" ;;
esac
