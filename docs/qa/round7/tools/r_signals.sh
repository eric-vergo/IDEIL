#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# R (round 6): settings written on change and on SIGTERM (QA9-608), and no process left behind after a normal
# quit, a SIGTERM and a SIGKILL of the app (QA9-604), on the bundled app and a Rokicki clone.
#   r_signals.sh <app-binary> <rokicki-clone>        (scripted background instances: no GUI lock needed)
# Shell, not Lean: it signals and inspects processes from outside the app.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
export BIN="$1" QA2=/tmp/r6; rok="$2"
# kids <pid>: every descendant of <pid> (pid comm)
kids() { local p; for p in $(pgrep -P "$1"); do echo "$p $(ps -o comm= -p "$p")"; kids "$p"; done; }
# alive <pids…>: those still running
alive() { local p; for p in "$@"; do kill -0 "$p" 2>/dev/null && echo "$p $(ps -o comm= -p "$p")"; done; }
start() {  # start <name> <script> <args…>: qa2_run.sh in the background, wait for its pid
  local n="$1"; rm -rf "$QA2/runs/$n"; TIMEOUT=600 bash "$here/qa2_run.sh" "$@" >/dev/null 2>&1 &
  for _ in $(seq 1 100); do [ -s "$QA2/runs/$n/pid" ] && break; sleep 0.1; done; cat "$QA2/runs/$n/pid"; }
# waitlog <run> <pattern> [n]: wait (n half-seconds, default 600) until the run's log shows <pattern>
waitlog() { for _ in $(seq 1 ${3:-600}); do grep -q "$2" "$QA2/runs/$1/gui.log" 2>/dev/null && return 0; sleep 0.5; done; return 1; }
# 1. settings on change, then SIGTERM right after a second change
p=$(start settings "$here/r_settings.txt" "$rok" "$rok/RokickiConstant/Defs.lean"); cfg="$QA2/runs/settings/cfg"
waitlog settings 'probe prefs'; sleep 0.5
echo "settings: after Toggle Math Preview (+5 s): $(grep -h -i 'math' "$cfg"/config 2>/dev/null || echo 'no config file')"
waitlog settings 'probe sidebar'; kill -TERM "$p"; t0=$(date +%s)
while kill -0 "$p" 2>/dev/null; do sleep 0.1; done
sleep 1; echo "settings: TERM → exit $(cat "$QA2/runs/settings/exit" 2>/dev/null) after ≤ $(( $(date +%s) - t0 )) s"
echo "settings: config after TERM: $(tr '\n' ';' < "$cfg/config" 2>/dev/null | grep -o -i -E 'mathPreview[^;]*|sidebar[^;]*' | tr '\n' ' ')"
# 2. a normal quit after elaboration and an open blueprint
p=$(start quit "$here/r_quit_after_elab.txt" "$rok" "$rok/RokickiConstant/Defs.lean")
waitlog quit 'page 1 title' 900; k="$(kids "$p")"; echo "quit: children while running: $(echo "$k" | awk '{print $2}' | xargs -n1 basename | sort | uniq -c | tr '\n' ' ')"
while kill -0 "$p" 2>/dev/null; do sleep 0.2; done; sleep 3
echo "quit: exit $(cat "$QA2/runs/quit/exit"); left 3 s after: [$(alive $(echo "$k" | awk '{print $1}'))]"
# 3. SIGTERM and SIGKILL while the worker elaborates
for sig in TERM KILL; do
  n="sig$sig"; p=$(start "$n" "$here/r_hold.txt" "$rok" "$rok/RokickiConstant/Defs.lean")
  waitlog "$n" 'supervised' 120; sleep 8; k="$(kids "$p")"
  echo "$sig: children before: $(echo "$k" | awk '{print $2}' | xargs -n1 basename 2>/dev/null | sort | uniq -c | tr '\n' ' ')"
  kill -"$sig" "$p"; sleep 5
  echo "$sig: left 5 s after: [$(alive $(echo "$k" | awk '{print $1}'))]"; sleep 10
  echo "$sig: left 15 s after: [$(alive $(echo "$k" | awk '{print $1}'))]"
done
