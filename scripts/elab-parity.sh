#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Elaboration parity with plain `lean`: for each file, N runs (default 5) of
# `lake env lean <file>` and of `ideil-engine --engine supervised --diags <file>`, interleaved
# (lean, engine, lean, engine, ...), each under /usr/bin/time -l, the load average read before every
# run. Per file it prints one line per run, then the medians and spread (min-max) of wall, user + sys
# and peak RSS, the ratios engine / lean (and the median of the ratios of adjacent runs), and whether both report the same diagnostics at the same
# positions (start line:column and severity; lean's column is 0-based, the engine's 1-based).
#
#   scripts/elab-parity.sh [--runs N] [--engine BIN] [--kind KIND] [--lean-arg ARG]... [--server] [--gate]
#                          [--no-lock] PROJECT [FILE ...]
#
# PROJECT is a built Lake project (an APFS copy of /tmp/pnt7, never the original); FILE paths are
# relative to it. Without files the six reference files of PrimeNumberTheoremAnd are used.
# --engine defaults to this checkout's .lake/build/bin/ideil-engine; --kind is its engine (default
# supervised; external: Lean's server on the project's route, lean-beam from 4.36). --lean-arg adds an
# argument to `lean` (the options the language server gives its workers, e.g. Beam's
# -Dexperimental.module=true). Environment variables the caller sets (IDEIL_ELAB_ASYNC,
# LEAN_NUM_THREADS, ...) reach the engine unchanged.
# Timing lock: before each file's runs the script takes the machine-wide lock /tmp/ideil-timing.lock
# (mkdir; retried every 10 s; owner file "<ELAB_PARITY_OWNER or elab-parity> pid <pid>"), and removes
# it after that file, also on failure or interrupt. A lock older than 30 minutes whose owner pid is
# gone is removed. --no-lock skips this (for runs outside any shared machine).
# --server: a third run per round, `lake env lean` with the language server's options
# (-Dinternal.cmdlineSnapshots=false -DElab.inServer=true, what the editor's server runs), the reference the
# elaboration target is measured against (owner decision 55); the median line adds "leansrv wall <s> ratio-server
# <engine / leansrv>" and --gate then compares against it (plain lean stays the second column).
# --gate: exit 1 unless the large files (Wiener, Erdos392, ZetaAppendix) are within 1.1x of lean's
# median wall time, the other files within 1.2x, ZetaAppendix's user + sys within 1.3x, and every
# file's diagnostics match. Output of each run is kept under $ELAB_PARITY_OUT (default
# /tmp/elab-parity-out). Exit status: 0 done (gate passed), 1 gate failed, 2 usage or setup error.
# Shell, not Lean: it times other programs from outside with /usr/bin/time, as the probe it grew
# from (docs/research/round7/s1/ref.sh).
set -u
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/crashpad-off.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
runs=5; eng="$here/.lake/build/bin/ideil-engine"; gate=0; lock=1; server=0; kind=supervised; leanargs=()
while [ $# -gt 0 ]; do
  case "$1" in
    --runs) runs="$2"; shift 2 ;;
    --engine) eng="$2"; shift 2 ;;
    --kind) kind="$2"; shift 2 ;;
    --lean-arg) leanargs+=("$2"); shift 2 ;;
    --gate) gate=1; shift ;;
    --server) server=1; shift ;;
    --no-lock) lock=0; shift ;;
    -h|--help) sed -n '4,32p' "$0"; exit 0 ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || { sed -n '4,32p' "$0"; exit 2; }
proj="$1"; shift
[ -x "$eng" ] || { echo "elab-parity: no engine at $eng" >&2; exit 2; }
cd "$proj" || exit 2
[ -f lakefile.lean ] || [ -f lakefile.toml ] || { echo "elab-parity: $proj is not a Lake project" >&2; exit 2; }
if [ $# -eq 0 ]; then
  set -- PrimeNumberTheoremAnd/ZetaConj.lean \
    PrimeNumberTheoremAnd/Mathlib/Analysis/SpecialFunctions/Gamma/StripBounds.lean \
    PrimeNumberTheoremAnd/Wiener.lean PrimeNumberTheoremAnd/IEANTN/Erdos392.lean \
    PrimeNumberTheoremAnd/IEANTN/ZetaAppendix.lean PrimeNumberTheoremAnd/IEANTN/CH2/CH2_part1.lean
fi
lake="${ELAN_HOME:-$HOME/.elan}/bin/lake"
out="${ELAB_PARITY_OUT:-/tmp/elab-parity-out}"; mkdir -p "$out"
L=/tmp/ideil-timing.lock; owner="${ELAB_PARITY_OWNER:-elab-parity}"; held=0

# take_lock: wait for the machine-wide timing lock (a stale one is removed) and note the owner.
take_lock() {
  [ $lock = 1 ] || return 0
  until mkdir "$L" 2>/dev/null; do
    local age pid
    age=$(( $(date +%s) - $(stat -f %m "$L" 2>/dev/null || date +%s) ))
    pid=$(awk '{print $3}' "$L/owner" 2>/dev/null)
    if [ "$age" -gt 1800 ] && { [ -z "$pid" ] || ! kill -0 "$pid" 2>/dev/null; }; then
      echo "elab-parity: removing stale lock ($(cat "$L/owner" 2>/dev/null), ${age} s old)" >&2
      rm -rf "$L"; continue
    fi
    echo "elab-parity: waiting for the timing lock ($(cat "$L/owner" 2>/dev/null))" >&2
    sleep 10
  done
  echo "$owner pid $$" >"$L/owner"; held=1
}
# drop_lock: remove the lock if this script holds it.
drop_lock() { if [ $held = 1 ]; then rm -rf "$L"; held=0; fi; }
trap 'drop_lock' EXIT
trap 'drop_lock; exit 130' INT TERM

# one LABEL FILE K CMD...: run CMD under /usr/bin/time -l; print
# "run <label> <k> wall <s> user <s> sys <s> rss <MB> exit <code> load <1-min load>".
one() {
  local label="$1" f="$2" k="$3"; shift 3
  local base; base="$out/$(basename "$f" .lean).$label.$k"
  local load; load="$(sysctl -n vm.loadavg | awk '{print $2}')"
  /usr/bin/time -l "$@" >"$base.out" 2>"$base.time"; local code=$?
  awk -v l="$label" -v k="$k" -v c="$code" -v ld="$load" '
    / real /{w=$1; u=$3; s=$5} /maximum resident set size/{r=int($1/1048576)}
    END{printf "run %s %d wall %.2f user %.2f sys %.2f rss %d exit %d load %s\n", l, k, w, u, s, r, c, ld}' "$base.time"
}
# positions LABEL FILE OUT: the diagnostics of one run's output as sorted "line:col severity" lines.
positions() {
  if [ "$1" = lean ]; then
    grep -oE "^[^ ]*$(basename "$2"):[0-9]+:[0-9]+: (error|warning|info)" "$3" |
      awk -F: '{sub(/^ /, "", $4); printf "%d:%d %s\n", $2, $3 + 1, $4}' | sort
  else
    grep -oE '^[0-9]+:[0-9]+-[0-9]+:[0-9]+ (error|warning|information|info)' "$3" |
      sed -E 's/-[0-9]+:[0-9]+ / /; s/information/info/' | sort
  fi
}
# median: the median of the numbers on stdin (one per line).
median() { sort -g | awk '{a[NR]=$1} END{if(NR%2) print a[(NR+1)/2]; else printf "%.2f\n", (a[NR/2]+a[NR/2+1])/2}'; }
# field NAME: the value after NAME on each stdin line.
field() { awk -v n="$1" '{for(i=1;i<NF;i++) if($i==n) print $(i+1)}'; }

echo "# elab-parity $(date '+%Y-%m-%d %H:%M:%S') engine $eng ($(git -C "$(dirname "$eng")" rev-parse --short HEAD 2>/dev/null)) project $proj runs $runs"
echo "# machine $(sysctl -n hw.model) $(sysctl -n hw.ncpu) cores; IDEIL_ELAB_ASYNC=${IDEIL_ELAB_ASYNC:-unset} LEAN_NUM_THREADS=${LEAN_NUM_THREADS:-unset}, engine kind $kind, arguments to lean: ${leanargs[*]:-none}"
fail=0
for f in "$@"; do
  [ -f "$f" ] || { echo "elab-parity: no file $f" >&2; fail=1; continue; }
  take_lock
  log="$out/$(basename "$f" .lean).runs"; : >"$log"
  echo "## $f"
  for k in $(seq 1 "$runs"); do
    one lean "$f" "$k" "$lake" env lean ${leanargs[@]+"${leanargs[@]}"} "$f" | tee -a "$log"
    [ $server = 1 ] && one leansrv "$f" "$k" "$lake" env lean -Dinternal.cmdlineSnapshots=false -DElab.inServer=true ${leanargs[@]+"${leanargs[@]}"} "$f" | tee -a "$log"
    one ideil "$f" "$k" "$eng" --engine "$kind" --timeout 1800000 --diags "$f" | tee -a "$log"
  done
  drop_lock
  b="$out/$(basename "$f" .lean)"
  positions lean "$f" "$b.lean.1.out" >"$b.lean.pos"; positions ideil "$f" "$b.ideil.1.out" >"$b.ideil.pos"
  nerr=$(grep -c ' error$' "$b.lean.pos"); same=yes
  cmp -s "$b.lean.pos" "$b.ideil.pos" || same=no
  for lab in lean leansrv ideil; do
    grep "^run $lab " "$log" >"$b.$lab.rows"
  done
  wl=$(field wall <"$b.lean.rows" | median); wi=$(field wall <"$b.ideil.rows" | median)
  cl=$(awk '{for(i=1;i<NF;i++){if($i=="user")u=$(i+1); if($i=="sys")s=$(i+1)} print u+s}' "$b.lean.rows" | median)
  ci=$(awk '{for(i=1;i<NF;i++){if($i=="user")u=$(i+1); if($i=="sys")s=$(i+1)} print u+s}' "$b.ideil.rows" | median)
  sl=$(field sys <"$b.lean.rows" | median); si=$(field sys <"$b.ideil.rows" | median)
  rl=$(field rss <"$b.lean.rows" | median); ri=$(field rss <"$b.ideil.rows" | median)
  spl=$(field wall <"$b.lean.rows" | sort -g | awk 'NR==1{a=$1} {b=$1} END{print a "-" b}')
  spi=$(field wall <"$b.ideil.rows" | sort -g | awk 'NR==1{a=$1} {b=$1} END{print a "-" b}')
  ratio=$(awk -v a="$wi" -v b="$wl" 'BEGIN{printf "%.2f", a/b}')
  # the median of the ratios of adjacent runs (lean k, engine k): steadier on a loaded machine
  pratio=$(paste <(field wall <"$b.lean.rows") <(field wall <"$b.ideil.rows") |
    awk '{printf "%.4f\n", $2/$1}' | median)
  cratio=$(awk -v a="$ci" -v b="$cl" 'BEGIN{printf "%.2f", a/b}')
  srv=""; gratio="$ratio"
  if [ $server = 1 ]; then
    ws=$(field wall <"$b.leansrv.rows" | median); gratio=$(awk -v a="$wi" -v b="$ws" 'BEGIN{printf "%.2f", a/b}')
    srv=" | leansrv wall $ws ratio-server $gratio"
  fi
  echo "median $(basename "$f") lean wall $wl ($spl) ideil wall $wi ($spi) ratio $ratio" \
    "(pairs $(printf '%.2f' "$pratio")) |" \
    "user+sys lean $cl ideil $ci ratio $cratio | sys lean $sl ideil $si |" \
    "rss MB lean $rl ideil $ri | diagnostics same=$same errors=$nerr$srv"
  [ $same = yes ] || diff "$b.lean.pos" "$b.ideil.pos" | head -10 | sed 's/^/  diag /'
  if [ $gate = 1 ]; then
    case "$f" in
      *Wiener.lean|*Erdos392.lean|*ZetaAppendix.lean) lim=1.10 ;;
      *) lim=1.20 ;;
    esac
    awk -v r="$gratio" -v l="$lim" 'BEGIN{exit !(r > l)}' && { echo "GATE FAIL $f: wall ratio $gratio > $lim"; fail=1; }
    case "$f" in *ZetaAppendix.lean)
      awk -v r="$cratio" 'BEGIN{exit !(r > 1.30)}' && { echo "GATE FAIL $f: user+sys ratio $cratio > 1.30"; fail=1; } ;;
    esac
    [ $same = yes ] || { echo "GATE FAIL $f: diagnostics differ"; fail=1; }
  fi
done
[ $gate = 1 ] && { [ $fail = 0 ] && echo "elab-parity: GATE PASS" || echo "elab-parity: GATE FAIL"; }
exit $fail
