#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# scripts/par.py ends each job's process group with the job: a process a job left running in its group (a
# background child of a job that exited; the grandchild of a wrapper that `timeout --foreground` killed, as a
# test binary under scripts/home-leak-check.sh) is gone when par.py returns, and a process outside the job's
# group (started by this script) is untouched. Every process here is a `sleep` started by this script, recorded
# by pid, and killed by pid at the end.
#   bash tests/build/par_groups.sh
# Exit status: 0 when every case holds, 1 otherwise.
# Shell, not Lean: it drives a Python runner with shell jobs and watches their processes.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"
d="$(mktemp -d /tmp/ideil-par-groups.XXXXXX)"
mine=()
# cleanup: kill the recorded pids of this run (only those), then remove the scratch folder
cleanup() {
  for f in "$d"/*.pid; do [ -f "$f" ] && kill -9 "$(cat "$f")" 2>/dev/null; done
  for p in ${mine[@]+"${mine[@]}"}; do kill -9 "$p" 2>/dev/null; done
  rm -rf "$d"
}
trap cleanup EXIT
TO="$(command -v timeout || command -v gtimeout || true)"
ok=0
# alive PIDFILE: whether the process whose pid the file holds still runs (a zombie counts as gone)
alive() {
  local p; p="$(cat "$1" 2>/dev/null)"; [ -n "$p" ] || return 1
  local st; st="$(ps -o stat= -p "$p" 2>/dev/null | tr -d ' ')"
  [ -n "$st" ] && [ "${st#Z}" = "$st" ]
}
# report NAME COND...: one result line
report() {
  local name=$1; shift
  if "$@"; then echo "  ok   $name"; else echo "  FAIL $name"; ok=1; fi
}
# a process outside every job's group, which must survive
sleep 300 & mine+=("$!"); echo "$!" >"$d/outside.pid"; disown
{
  printf 'left\tsleep 300 & echo $! >%s/left.pid; exit 0\n' "$d"
  if [ -n "$TO" ]; then
    printf 'orphan\t%s --foreground -k 1 1 bash -c %q\n' "$TO" "sleep 300 & echo \$! >$d/orphan.pid; wait"
  fi
  printf 'plain\ttrue\n'
} >"$d/jobs.tsv"
python3 -I "$root/scripts/par.py" -j 2 --no-slot '*' --logs "$d/logs" --title par-groups "$d/jobs.tsv" \
  >"$d/out" 2>&1
rc=$?
report "par.py reports the timed-out job and the others" \
  test "$(awk -F'\t' '{print $1 "=" $2}' "$d/logs/summary.tsv" | tr '\n' ' ')" = \
  "left=ok $([ -n "$TO" ] && echo 'orphan=FAIL(124) ')plain=ok "
report "par.py exits 1 when a job failed" test "$rc" = "$([ -n "$TO" ] && echo 1 || echo 0)"
report "the job recorded its background child" test -s "$d/left.pid"
alive "$d/left.pid" && { echo "  FAIL the job's background child still runs"; ok=1; } || echo "  ok   the job's background child is gone"
if [ -n "$TO" ]; then
  report "timeout's child recorded its grandchild" test -s "$d/orphan.pid"
  alive "$d/orphan.pid" && { echo "  FAIL the killed wrapper's grandchild still runs"; ok=1; } \
    || echo "  ok   the killed wrapper's grandchild is gone"
else
  echo "  skip timeout / gtimeout not found: the orphan case"
fi
alive "$d/outside.pid" && echo "  ok   a process outside the jobs' groups is untouched" \
  || { echo "  FAIL a process outside the jobs' groups was killed"; ok=1; }
[ "$ok" = 0 ] && echo "par_groups: PASS" || { echo "par_groups: FAIL"; cat "$d/out"; }
exit "$ok"
