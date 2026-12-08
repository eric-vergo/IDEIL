#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# IDEiL's parity runner: metrics M1-M12 of docs/measurements/vscode-parity.md on hidden background instances
# (scripts/gui-drive.sh: never active, no real input, the harness's workspace trust), each figure beside VS Code's
# recorded one (the same file) in one JSON and one Markdown table (tests/parity/ideil/parity.py), then the gate.
#   quick set (default; no test project): M1 live resize, M2 wheel (injection into the window's scroll input, a 120 Hz notch stream),
#     M3 keystroke to swap (40 keys 60 ms apart, as VS Code's figure) and input to swap (40 taps woken from idle,
#     the second rows), M9 idle CPU (inside an `idle` step, no script, a plain wait):
#     tests/parity/ideil/feel.sh's scenarios; M4 launch (exec to the first swap, 3 launches) and M6 the
#     500,001-line file (Go to File Enter to its text, 30 keys at its end) and a file of 500,001 declarations (keys at
#     its start, middle and end, a far jump), driven here.
#   --rok DIR   M5 file open and elaboration, M7 goals after a cursor move, M8 memory and M9 with the file checked,
#     on DIR, an APFS copy of /tmp/rok6 (RokickiConstant/PartialSums.lean, the infoview open).
#   --pfm DIR   M10: the goal-latency probe (ideil-engine --engine supervised --goals 13:4 on Check/Sched.lean,
#     written into DIR, an APFS copy of /tmp/ideil-preflight-mathlib) idle and beside 24 default-class burners,
#     --m10-runs each (default 5); scripted keys with and without the burners.
#   --pnt DIR   M11: scripts/elab-parity.sh --server on DIR (an APFS copy of /tmp/pnt7) for --m11-files (default
#     the small reference file ZetaConj.lean), --m11-runs each (default 3).
#     With --rok also M12: a second file (Chi4.lean) checked, four switches between the two, the time to each tab
#     and whether a progress line (a re-elaboration) shows in the 3 s after it; then M5 again: PartialSums.lean's tab
#     closed and the file opened again (a later open, as VS Code's later opens).
#   --only m7 (with --rok DIR): M7 alone, the rok part's open and moves without the rest (a shorter stretch under
#     the lock); the bridge's goal trace splits each move (the wait before the request, the engine, the frame).
# Every measured stretch holds the machine-wide timing lock /tmp/ideil-timing.lock (run.sh and elab-parity.sh take it
# themselves; the stretches here take it around their launches); the load average is recorded before and after each.
# M10's burners each end by themselves when the stretch's longest time has passed or this runner is gone (whatever
# ended it, SIGKILL included), checked every 100,000 loop turns. M10 is not measured when this runner runs at a
# raised nice level (a shell's background job: zsh's BG_NICE): some classes then read lower and others do not, which
# would shift the engine against the burners; out/m10/refused.txt says so and meta.json records the level.
# Usage: bash scripts/parity.sh [--out DIR] [--gate] [--only feel,launch,big,rok,m7,m10,m11] [--rok DIR] [--pfm DIR]
#          [--pnt DIR] [--bin GUI] [--engine ENGINE] [--m10-runs N] [--m11-runs N] [--m11-files "F ..."]
#        bash scripts/parity.sh --selftest      (the gate on synthetic runs with planted regressions)
#        bash scripts/parity.sh --burners N SECS  (N burners for SECS seconds, their pids on stdout: the
#          burners' own test, tests/parity/ideil/test_burners.sh)
#   --out: the run directory (default .lake/parity/<date-time>; .lake/parity/latest links it).
#   --gate: exit 1 when a failing row fails (tests/parity/ideil/parity.py MODES); without it the exit is 0 unless
#     the runner itself broke. Rows of parts that did not run (not in --only, or --rok / --pfm / --pnt not given)
#     are reported "not run", never failed. A part that was selected and could not start (its binary refused by the
#     stale-binary guard, no log left) is reported "NOT RUN" with its reason, counted apart from the parts not
#     selected (meta.json's `refused`), and fails the gate. PARITY_OWNER names the lock's owner (default parity).
# Shell, not Lean: it launches the built app and the engine as black boxes from outside, around the locks.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # no crash dumps from test children
root="$(cd "$(dirname "$0")/.." && pwd)"
here="$root/tests/parity/ideil"
out=""; gate=0; only="feel,launch,big,rok,m10,m11"; rok=""; pfm=""; pnt=""; burnonly=""
bin="$root/.lake/build/bin/ideil-gui"; eng="$root/.lake/build/bin/ideil-engine"
m10runs=5; m11runs=3; m11files="PrimeNumberTheoremAnd/ZetaConj.lean"
while [ $# -gt 0 ]; do
  case "$1" in
    --out) out="$2"; shift ;; --gate) gate=1 ;; --only) only="$2"; shift ;;
    --rok) rok="$2"; shift ;; --pfm) pfm="$2"; shift ;; --pnt) pnt="$2"; shift ;;
    --bin) bin="$2"; shift ;; --engine) eng="$2"; shift ;;
    --m10-runs) m10runs="$2"; shift ;; --m11-runs) m11runs="$2"; shift ;; --m11-files) m11files="$2"; shift ;;
    --selftest) exec python3 -I "$here/parity.py" --selftest ;;
    --burners) burnonly="$2 $3"; shift 2 ;;
    -h|--help) sed -n '4,31p' "$0"; exit 0 ;;
    *) echo "parity: unknown argument $1 (--help)" >&2; exit 2 ;;
  esac
  shift
done
burners=()
# stop_burners: end the load processes this script started (by their recorded pids only).
stop_burners() { for p in ${burners[@]+"${burners[@]}"}; do kill "$p" 2>/dev/null; done; burners=(); }
# start_burners <n> <secs>: n default-class busy loops, each ending by itself after <secs> seconds or once this
# runner is gone (kill -0 of its parent every 100,000 turns); their pids appended to `burners`.
start_burners() {
  local k
  for k in $(seq 1 "$1"); do
    /bin/bash -c 'p=$PPID; i=0; while :; do i=$((i + 1)); if [ $i -ge 100000 ]; then i=0
      [ $SECONDS -lt $1 ] && kill -0 $p 2>/dev/null || exit 0; fi; done' burner "$2" &
    burners+=($!)
  done
}
if [ -n "$burnonly" ]; then  # --burners N SECS: the burners alone, for their test
  burners=(); set -- $burnonly; trap 'stop_burners' EXIT; start_burners "$1" "$2"; echo "burners ${burners[*]}"
  wait; exit 0  # the burners end by themselves after SECS
fi
[ -x "$bin" ] || { echo "parity: no GUI binary at $bin (lake build ideil-gui)" >&2; exit 2; }
runnice="$(ps -o nice= -p $$ | tr -d ' ')"
if [ -z "$out" ]; then
  stamp="$(date +%Y%m%d-%H%M%S)"; out="$root/.lake/parity/$stamp"; mkdir -p "$out"; ln -sfn "$stamp" "$root/.lake/parity/latest"
fi
mkdir -p "$out"; out="$(cd "$out" && pwd)"
owner="${PARITY_OWNER:-parity}"
scratch="$(mktemp -d /tmp/ideil-parity.XXXXXX)"
lock=/tmp/ideil-timing.lock; held=0; burners=()
# drop_lock: remove the timing lock if this script holds it.
drop_lock() { if [ "$held" = 1 ]; then rm -rf "$lock"; held=0; fi; }
trap 'stop_burners; drop_lock; rm -rf "$scratch"' EXIT
trap 'exit 130' INT TERM
# take_lock: the machine-wide timing lock, waited for every 10 s (a holder older than 30 minutes whose process is
# gone is stale and removed).
take_lock() {
  until mkdir "$lock" 2>/dev/null; do
    local p; p="$(awk '{print $2}' "$lock/owner" 2>/dev/null)"
    if [ -n "$(find "$lock" -maxdepth 0 -mmin +30 2>/dev/null)" ] && { [ -z "$p" ] || ! kill -0 "$p" 2>/dev/null; }; then
      echo "parity: removing a stale timing lock ($(cat "$lock/owner" 2>/dev/null))"; rm -rf "$lock"; continue
    fi
    sleep 10
  done
  held=1; echo "$owner $$ parity $(date +%s)" > "$lock/owner"
}
loads=(); ran=(); refused=()
# refuse <part> <why>: part <part> was selected and could not run (the first reason is kept); the gate fails on it.
refuse() { local r; for r in ${refused[@]+"${refused[@]}"}; do [ "${r%%=*}" = "$1" ] && return 0; done; refused+=("$1=$2"); }
# loadavg <label>: append the 1-minute load average under <label> to the run's load list.
loadavg() { loads+=("$1 $(sysctl -n vm.loadavg | awk '{print $2}')"); }
# meta: write meta.json (commit, binary, date, the parts that ran, the parts refused with their reasons, the load
# averages so far).
meta() {
  PARITY_REFUSED="$(printf '%s\n' ${refused[@]+"${refused[@]}"})" python3 -I -c 'import json, os, sys; print(json.dumps({"commit": sys.argv[1], "bin": sys.argv[2], "date": sys.argv[3], "nice": int(sys.argv[4] or 0), "parts": [p for p in sys.argv[5].split(",") if p], "refused": dict(x.split("=", 1) for x in os.environ.get("PARITY_REFUSED", "").split("\n") if x), "load": [x.split(" ", 1) for x in sys.argv[6:]]}))' \
    "$(git -C "$root" rev-parse --short HEAD)$(git -C "$root" diff --quiet HEAD 2>/dev/null || echo +)" "$bin" "$(date '+%Y-%m-%d %H:%M')" "$runnice" \
    "$(IFS=,; echo "${ran[*]+"${ran[*]}"}")" ${loads[@]+"${loads[@]}"} > "$out/meta.json"
}
# part <name>: note that part <name> runs (the gate then checks its rows; rows of parts not run are "not run").
part() { ran+=("$1"); }
want() { case ",$only," in *",$1,"*) return 0 ;; esac; return 1; }  # want <part>: the part is in --only
# drive <dir> <name> <script> <files...>: one hidden instance under the trace, its log to <dir>/<name>.log. With
# DRIVE_PART=<part> set, a run that leaves no log (the stale-binary guard refused it, the instance did not start)
# marks the part refused with the driver's last line. DRIVE_BIN is a wrapper around $bin: the guard checks $bin.
drive() {
  local d="$1" name="$2" script="$3"; shift 3
  mkdir -p "$d/$name.work"
  (cd "$root" && GUI_DRIVE_NOBUILD=1 GUI_DRIVE_BIN="${DRIVE_BIN:-$bin}" GUI_DRIVE_GUARD_BIN="${DRIVE_BIN:+$bin}" GUI_DRIVE_TIMEOUT="${TIMEOUT:-120}" GUI_DRIVE_WORK="$d/$name.work" \
    GUI_DRIVE_ENV="IDEIL_GUI_TRACE=1 IDEIL_CHROME=on IDEIL_GUI_SCALE=1 ${RUN_ENV:-}" bash scripts/gui-drive.sh "$script" "$@" >"$d/$name.drive" 2>&1)
  local code=$?
  cp "$d/$name.work.run/gui.log" "$d/$name.log" 2>/dev/null
  [ -z "${DRIVE_PART:-}" ] || [ -s "$d/$name.log" ] || refuse "$DRIVE_PART" "$name left no log: $(grep -m1 REFUSED "$d/$name.drive" || tail -1 "$d/$name.drive")"
  echo "parity: $name: $(tail -1 "$d/$name.drive")"
  return $code
}
# gui_pid: the pid of the GUI this script launched (its own binary path; one at a time).
gui_pid() { ps -A -o pid=,command= | awk -v b="$bin" '$2 == b { print $1; exit }'; }
echo "parity: run $out; binary $bin"
loadavg start; meta

# ---------------------------------------------------------------- M1, M2, M3, M9: the feel runner's scenarios
if want feel; then
  part feel
  FEEL_PKG="$owner" FEEL_BIN="$bin" bash "$root/tests/parity/ideil/feel.sh" "$out/feel" \
    resize-c5 resize-c200 wheel-notch wheel-burst wheel-precise wheel-stream wheel-trackpad wheel-trackpad-60 \
    type taps-long idle-step idle-none idle-wait \
    2>&1 | sed 's/^/  /'
  loadavg feel; meta
fi

# ---------------------------------------------------------------- M4 launch and M6 the 500,001-line file
if want launch || want big; then
  take_lock; loadavg launch-big
  if want launch; then
    part launch
    printf 'wait 1500\nquit\n' > "$scratch/launch.txt"
    for k in 1 2 3; do
      DRIVE_PART=launch DRIVE_BIN="$here/launch_stamp.py" RUN_ENV="PARITY_EXEC=$bin IDEIL_DOCS=off" TIMEOUT=60 \
        drive "$out/launch" "launch-$k" "$scratch/launch.txt" "$root/tests/fixtures/big5k.lean"
    done
  fi
  if want big; then
    part big
    mkdir -p "$scratch/big"
    python3 -I -c '
import sys
with open(sys.argv[1], "w") as f:
    for i in range(1, 500001):
        f.write("-- line %d\n" % i)
    f.write("theorem t500k : 1 + 1 = 2 := rfl\n")' "$scratch/big/big500k.lean"
    printf -- '-- a small file\n' > "$scratch/big/small.lean"
    # two more copies, opened fresh for the far jumps (Go to Line, a scroll-bar click): nothing lexed below their top
    cp "$scratch/big/big500k.lean" "$scratch/big/big500k-b.lean"; cp "$scratch/big/big500k.lean" "$scratch/big/big500k-c.lean"
    { echo "resize 1440 900 pt"; echo "wait 1500"; echo "key s-p"; echo "expect 10000 overlay ~ pick"
      echo "type big500k.lean"; echo "probe file"; echo "key Enter"; echo "expect 60000 tab = big500k.lean"; echo "probe lines"
      echo "wait 1000"; echo "key C-End"; echo "probe cursor"
      for i in $(seq 1 30); do echo "type x"; echo "wait 60"; done; echo "wait 300"
      # far jumps (M6): Go to Line in a fresh copy (the frame of its Enter follows the first `probe tab`), the scroll bar's
      # thumb dragged past the end of its track in another (the drag's frame follows the second `probe tab`)
      echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type big500k-b.lean"; echo "key Enter"
      echo "expect 60000 tab = big500k-b.lean"; echo "wait 1000"; echo "key C-g"; echo "expect 5000 overlay ~ pick"
      echo "type 375000"; echo "wait 300"; echo "probe tab"; echo "key Enter"; echo "expect 5000 cursor = 375000:1"
      echo "wait 300"; echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type big500k-c.lean"; echo "key Enter"
      echo "expect 60000 tab = big500k-c.lean"; echo "wait 1000"; echo "mouse press @scroll:editor"; echo "wait 200"
      echo "probe tab"; echo "mouse drag @status:gotoLine"; echo "wait 200"; echo "mouse release @status:gotoLine"
      echo "wait 1500"; echo "quit"
    } > "$scratch/big.txt"
    TIMEOUT=150 GUI_DRIVE_CWD="$scratch/big" GUI_DRIVE_NOFILE=1 RUN_ENV="IDEIL_RECOVERY=on" DRIVE_PART=big \
      drive "$out/big" big "$scratch/big.txt" "$scratch/big"
    # M6 on a file of 500,001 declarations (the side bar's OUTLINE section, the breadcrumbs and the current symbol
    # have something to show): keys at its start, its middle and its end, and a far jump; recovery copies on, as in
    # the product (docs/design/editor-buffer.md)
    mkdir -p "$scratch/decls"
    python3 -I -c '
import sys
with open(sys.argv[1], "w") as f:
    for i in range(500001):
        f.write("def f%d : Nat := %d -- n\n" % (i, i))' "$scratch/decls/decls500k.lean"
    { echo "resize 1440 900 pt"; echo "wait 1500"; echo "key s-p"; echo "expect 10000 overlay ~ pick"
      echo "type decls500k.lean"; echo "key Enter"; echo "expect 60000 tab = decls500k.lean"; echo "wait 1500"
      for at in 1:6 250000:6 500001:6; do
        echo "key C-g"; echo "expect 5000 overlay ~ pick"; echo "type $at"; echo "key Enter"; echo "wait 1500"
        echo "probe cursor"; for i in $(seq 1 15); do echo "type x"; echo "wait 60"; done; echo "wait 300"; echo "probe lines"
      done
      echo "key C-g"; echo "expect 5000 overlay ~ pick"; echo "type 375000"; echo "wait 300"; echo "probe tab"
      echo "key Enter"; echo "expect 5000 cursor = 375000:1"; echo "wait 1500"; echo "quit"
    } > "$scratch/decls.txt"
    TIMEOUT=150 GUI_DRIVE_CWD="$scratch/decls" GUI_DRIVE_NOFILE=1 RUN_ENV="IDEIL_RECOVERY=on" DRIVE_PART=big \
      drive "$out/big" decls "$scratch/decls.txt" "$scratch/decls"
  fi
  loadavg launch-big-end; drop_lock; meta
fi

# ---------------------------------------------------------------- M5, M7, M8, M9 with a Lean file
# m7steps: PartialSums.lean opened and checked, the cursor at 60:3, then ten moves between lines 60 and 61 (whose goals
# differ by the hypothesis hN), each waited for by its `expect`: the steps M5 and M7 read.
m7steps() {
  echo "resize 1440 900 pt"; echo "wait 2000"; echo "menu View Toggle Infoview"; echo "key s-p"
  echo "expect 10000 overlay ~ pick"; echo "type RokickiConstant/PartialSums.lean"; echo "probe file"; echo "key Enter"
  echo "expect 30000 tab = PartialSums.lean"; echo "expect 300000 progress ~ line"; echo "expect 1800000 progress = idle"
  echo "probe diags"; echo "menu Go Go to Line…"; echo "type 60:3"; echo "key Enter"
  echo "expect 60000 goals ~ ⊢"; echo "expect 30000 goals !~ hN :"
  for _ in 1 2 3 4 5; do
    echo "probe line"; echo "key Down"; echo "expect 30000 goals ~ hN :"
    echo "probe line"; echo "key Up"; echo "expect 30000 goals !~ hN :"
  done
}
if want m7 && ! want rok && [ -n "$rok" ]; then
  [ -f "$rok/RokickiConstant/PartialSums.lean" ] || { echo "parity: $rok has no RokickiConstant/PartialSums.lean" >&2; exit 2; }
  part m7
  { m7steps; echo "quit"; } > "$scratch/m7.txt"
  take_lock; loadavg m7
  TIMEOUT=1900 GUI_DRIVE_CWD="$rok" GUI_DRIVE_NOFILE=1 DRIVE_PART=m7 drive "$out/m7" m7 "$scratch/m7.txt" "$rok"
  loadavg m7-end; drop_lock; meta
fi
if want rok && [ -n "$rok" ]; then
  [ -f "$rok/RokickiConstant/PartialSums.lean" ] || { echo "parity: $rok has no RokickiConstant/PartialSums.lean" >&2; exit 2; }
  part rok
  m7steps > "$scratch/rok.txt"
  {
    # M12: a second file checked, then four switches between the two through Go to File, the progress probed
    # six times in the 3 s after each (a kept worker shows no progress line)
    echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type RokickiConstant/Chi4.lean"; echo "key Enter"
    echo "expect 30000 tab = Chi4.lean"; echo "expect 300000 progress ~ line"; echo "expect 1800000 progress = idle"
    for f in PartialSums Chi4 PartialSums Chi4; do
      echo "probe docs"; echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type RokickiConstant/$f.lean"
      echo "key Enter"; echo "expect 30000 tab = $f.lean"
      for _ in 1 2 3 4 5 6; do echo "wait 500"; echo "probe progress"; done
    done
    # M5 again, a later open: the tab closed (its worker ends, as VS Code's later opens), then opened again
    echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type RokickiConstant/PartialSums.lean"; echo "key Enter"
    echo "expect 30000 tab = PartialSums.lean"
    echo "menu File Close Tab"; echo "expect 10000 tab = Chi4.lean"; echo "wait 3000"
    echo "key s-p"; echo "expect 10000 overlay ~ pick"; echo "type RokickiConstant/PartialSums.lean"; echo "probe file"
    echo "key Enter"; echo "expect 30000 tab = PartialSums.lean"; echo "expect 300000 progress ~ line"
    echo "expect 1800000 progress = idle"
    echo "probe tab"; echo "idle 30000"; echo "quit"
  } >> "$scratch/rok.txt"
  mkdir -p "$out/rok"
  # the sampler: once the script reaches its `probe tab` marker, 3 s of quiet, then memory and 10 s of CPU
  ( for _ in $(seq 1 1200); do
      grep -q '^probe tab' "$out/rok/rok.work.run/gui.log" 2>/dev/null && break; sleep 1
    done
    sleep 3; p="$(gui_pid)"
    [ -n "$p" ] && python3 -I "$here/parity.py" tree "$p" 10 "$out/rok/rok.mem" ) &
  sampler=$!
  take_lock; loadavg rok
  TIMEOUT=1900 GUI_DRIVE_CWD="$rok" GUI_DRIVE_NOFILE=1 DRIVE_PART=rok drive "$out/rok" rok "$scratch/rok.txt" "$rok"
  loadavg rok-end; drop_lock; meta
  wait "$sampler" 2>/dev/null
fi

# ---------------------------------------------------------------- M10 beside 24 default-class burners
if want m10 && [ -n "$pfm" ] && [ "$runnice" != 0 ]; then
  mkdir -p "$out/m10"
  echo "not measured: this runner is at nice $runnice (a shell's background job: zsh's BG_NICE); run it in the foreground" \
    | tee "$out/m10/refused.txt"
elif want m10 && [ -n "$pfm" ]; then
  part m10
  mkdir -p "$pfm/Check" "$out/m10"
  cat > "$pfm/Check/Sched.lean" <<'EOF'
import Mathlib.Analysis.SpecialFunctions.Pow.Real

example (x : ℝ) : x ^ (2 : ℝ) = x * x := by
  rw [Real.rpow_two, sq]

example (a b : ℝ) (h : a ≤ b) : a + 1 ≤ b + 1 := by
  linarith

theorem sum_id (n : ℕ) : 2 * (∑ i ∈ Finset.range (n + 1), i) = n * (n + 1) := by
  induction n with
  | zero => simp
  | succ k ih =>
    rw [Finset.sum_range_succ, mul_add, ih]
    ring
EOF
  # goals <label>: the engine's goal answer at 13:4, wall time per run, --m10-runs runs
  goals() {
    for k in $(seq 1 "$m10runs"); do
      local s e; s="$(python3 -I -c 'import time; print(time.monotonic())')"
      (cd "$pfm" && "$eng" --engine supervised --timeout 600000 --goals 13:4 Check/Sched.lean >"$out/m10/$1.$k.out" 2>&1)
      e="$(python3 -I -c 'import time; print(time.monotonic())')"
      echo "$1 $k $(python3 -I -c "print(round($e - $s, 2))") load $(sysctl -n vm.loadavg | awk '{print $2}')" | tee -a "$out/m10/goals.txt"
    done
  }
  { echo "wait 1500"; echo "key C-End"; echo "wait 300"
    for i in $(seq 1 40); do echo "type x"; echo "wait 60"; done; echo "wait 300"; echo "quit"; } > "$scratch/type.txt"
  # keys <label>: the feel runner's typing scenario, here under this script's lock
  keys() {
    TIMEOUT=60 drive "$out/m10" "type-$1" "$scratch/type.txt" "$root/tests/fixtures/big5k.lean"
    grep -E '^(ft|ftc|ftk|ftp|fwh|fi|ft-clock|ft-pace) ' "$out/m10/type-$1.log" > "$out/m10/type-$1.trace"
    python3 -I "$root/scripts/trace-stats.py" --json "$out/m10/type-$1.trace" > "$out/m10/type-$1.json"
  }
  : > "$out/m10/goals.txt"
  take_lock; loadavg m10-idle
  (cd "$pfm" && "$eng" --engine supervised --timeout 600000 --goals 13:4 Check/Sched.lean >"$out/m10/warm.out" 2>&1)  # warm the caches
  goals idle; keys idle
  start_burners 24 $((m10runs * 600 + 300))  # the goal probe's timeout per run, and the keys
  sleep 2; loadavg m10-burners
  goals burn; keys burn
  stop_burners; loadavg m10-end; drop_lock; meta
fi

# ---------------------------------------------------------------- M11 against lean with the server's options
if want m11 && [ -n "$pnt" ]; then
  part m11
  mkdir -p "$out/m11"; loadavg m11
  # shellcheck disable=SC2086
  ELAB_PARITY_OWNER="$owner" ELAB_PARITY_OUT="$out/m11/runs" bash "$root/scripts/elab-parity.sh" --server --runs "$m11runs" \
    --engine "$eng" "$pnt" $m11files > "$out/m11/elab.txt" 2>&1
  grep -E '^(median|GATE)' "$out/m11/elab.txt" | sed 's/^/  /'
  loadavg m11-end; meta
fi

loadavg end; meta
python3 -I "$here/parity.py" $([ "$gate" = 1 ] && echo gate || echo collect) "$out" >"$out/parity.out"; code=$?
[ "$gate" = 1 ] && cat "$out/parity.out" || tail -n +1 "$out/PARITY.md"
echo "parity: table $out/PARITY.md, figures $out/parity.json"
[ "$gate" = 1 ] && exit "$code"
exit 0
