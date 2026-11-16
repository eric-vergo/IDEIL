#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Elaboration parity with `lean` run as the language server runs it (owner decision 55: what VS Code
# does): for each file, N rounds (default 5) of three runs, interleaved, each under /usr/bin/time -l, the
# load average read before every run:
#   leansrv  `lake env lean` with the language server's options (-Dinternal.cmdlineSnapshots=false
#            -DElab.inServer=true) and the project's own options (the `options` `lake setup-file` reports
#            for the file: the lakefile's leanOptions, which Lean's server and the engine apply), the baseline;
#   plain    plain `lake env lean` with the project's options, the second column (the command line);
#   ideil    `ideil-engine --engine KIND --diags <file>`.
# Per file it prints one line per run, then the medians and spread (min-max) of wall, user + sys and peak
# RSS, the ratios engine / leansrv and engine / lean (and the median of the ratios of adjacent runs), and
# whether the engine reports the same diagnostics at the same positions as leansrv (start line:column and
# severity; lean's column is 0-based, the engine's 1-based).
#
#   scripts/elab-parity.sh [--runs N] [--engine BIN] [--kind KIND] [--lean-arg ARG]... [--gate]
#                          [--no-lock] PROJECT [FILE ...]
#
# PROJECT is a built Lake project (an APFS copy of /tmp/pnt7, never the original); FILE paths are
# relative to it. Without files the six reference files of PrimeNumberTheoremAnd are used.
# --engine defaults to this checkout's .lake/build/bin/ideil-engine; --kind is its engine (default
# supervised; external: Lean's server on the project's route, lean-beam from 4.36). --lean-arg adds an
# argument to both `lean` runs (e.g. Beam's -Dexperimental.module=true). Environment variables the caller
# sets (IDEIL_ELAB_ASYNC, LEAN_NUM_THREADS, ...) reach the engine unchanged. --server is accepted and
# changes nothing (the server-options run is always made).
# Timing lock: before each file's runs the script takes the machine-wide lock /tmp/ideil-timing.lock
# (mkdir; retried every 10 s; owner file "<ELAB_PARITY_OWNER or elab-parity> pid <pid>"), and removes
# it after that file, also on failure or interrupt. A lock older than 30 minutes whose owner pid is
# gone is removed. --no-lock skips this (for runs outside any shared machine).
# --gate: exit 1 unless, against leansrv, the large files (Wiener, Erdos392, ZetaAppendix) are within
# 1.1x of its median wall time and of its median peak RSS, the other files within 1.2x of its wall
# time, ZetaAppendix's user + sys within 1.3x, every file's diagnostics match, and the engine never said
# (a `project:` line on its standard error) that Lake gave it no answer for the file. Output of each run
# is kept under $ELAB_PARITY_OUT (default /tmp/elab-parity-out). Exit status: 0 done (gate passed),
# 1 gate failed, 2 usage or setup error.
# Shell, not Lean: it times other programs from outside with /usr/bin/time, as the probe it grew
# from (docs/research/round7/s1/ref.sh).
set -u
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/crashpad-off.sh"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
runs=5; eng="$here/.lake/build/bin/ideil-engine"; gate=0; lock=1; kind=supervised; leanargs=()
while [ $# -gt 0 ]; do
  case "$1" in
    --runs) runs="$2"; shift 2 ;;
    --engine) eng="$2"; shift 2 ;;
    --kind) kind="$2"; shift 2 ;;
    --lean-arg) leanargs+=("$2"); shift 2 ;;
    --gate) gate=1; shift ;;
    --server) shift ;;
    --no-lock) lock=0; shift ;;
    -h|--help) sed -n '4,39p' "$0"; exit 0 ;;
    *) break ;;
  esac
done
[ $# -ge 1 ] || { sed -n '4,39p' "$0"; exit 2; }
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

# med LAB FIELD: the median of FIELD over LAB's runs of the current file ($b.LAB.rows).
med() { field "$2" <"$b.$1.rows" | median; }
# cpu LAB: the median of user + sys over LAB's runs of the current file.
cpu() { awk '{for(i=1;i<NF;i++){if($i=="user")u=$(i+1); if($i=="sys")s=$(i+1)} print u+s}' "$b.$1.rows" | median; }
# spread LAB: the fastest and the slowest wall time of LAB's runs, as "min-max".
spread() { field wall <"$b.$1.rows" | sort -g | awk 'NR==1{a=$1} {b=$1} END{print a "-" b}'; }
# div A B: A / B with two decimals (0 when B is 0).
div() { awk -v a="$1" -v b="$2" 'BEGIN{printf "%.2f", (b > 0 ? a / b : 0)}'; }
# pairs LAB: the median of the ratios of adjacent runs (LAB k, engine k): steadier on a loaded machine.
pairs() { paste <(field wall <"$b.$1.rows") <(field wall <"$b.ideil.rows") | awk '{printf "%.4f\n", $2/$1}' | median; }
# projopts FILE: the project's options for FILE as -D arguments, one per line (`lake --no-build
# setup-file`'s `options`; nothing when Lake gives none).
projopts() {
  "$lake" --no-build setup-file "$1" 2>/dev/null | grep '^{' | tail -1 | python3 -I -c '
import json, sys
try: o = json.loads(sys.stdin.read() or "{}").get("options", {})
except ValueError: o = {}
for k, v in o.items():
    print("-D%s=%s" % (k, ("true" if v else "false") if isinstance(v, bool) else v))'
}

echo "# elab-parity $(date '+%Y-%m-%d %H:%M:%S') engine $eng ($(git -C "$(dirname "$eng")" rev-parse --short HEAD 2>/dev/null)) project $proj runs $runs"
echo "# machine $(sysctl -n hw.model) $(sysctl -n hw.ncpu) cores; IDEIL_ELAB_ASYNC=${IDEIL_ELAB_ASYNC:-unset} LEAN_NUM_THREADS=${LEAN_NUM_THREADS:-unset}, engine kind $kind, arguments to lean: ${leanargs[*]:-none}"
fail=0
for f in "$@"; do
  [ -f "$f" ] || { echo "elab-parity: no file $f" >&2; fail=1; continue; }
  take_lock
  log="$out/$(basename "$f" .lean).runs"; : >"$log"
  popts=(); while IFS= read -r o; do [ -n "$o" ] && popts+=("$o"); done < <(projopts "$f")
  echo "## $f"
  echo "# project options: ${popts[*]:-none}"
  for k in $(seq 1 "$runs"); do
    one leansrv "$f" "$k" "$lake" env lean -Dinternal.cmdlineSnapshots=false -DElab.inServer=true ${popts[@]+"${popts[@]}"} ${leanargs[@]+"${leanargs[@]}"} "$f" | tee -a "$log"
    one plain "$f" "$k" "$lake" env lean ${popts[@]+"${popts[@]}"} ${leanargs[@]+"${leanargs[@]}"} "$f" | tee -a "$log"
    one ideil "$f" "$k" "$eng" --engine "$kind" --timeout 1800000 --diags "$f" | tee -a "$log"
  done
  drop_lock
  b="$out/$(basename "$f" .lean)"
  positions lean "$f" "$b.leansrv.1.out" >"$b.leansrv.pos"; positions ideil "$f" "$b.ideil.1.out" >"$b.ideil.pos"
  nerr=$(grep -c ' error$' "$b.leansrv.pos"); same=yes
  cmp -s "$b.leansrv.pos" "$b.ideil.pos" || same=no
  for lab in plain leansrv ideil; do
    grep "^run $lab " "$log" >"$b.$lab.rows"
  done
  ws=$(med leansrv wall); wl=$(med plain wall); wi=$(med ideil wall)
  cs=$(cpu leansrv); cl=$(cpu plain); ci=$(cpu ideil)
  ss=$(med leansrv sys); sl=$(med plain sys); si=$(med ideil sys)
  rs=$(med leansrv rss); rl=$(med plain rss); ri=$(med ideil rss)
  ratio=$(div "$wi" "$ws"); cratio=$(div "$ci" "$cs"); rratio=$(div "$ri" "$rs")
  echo "median $(basename "$f") leansrv wall $ws ($(spread leansrv)) ideil wall $wi ($(spread ideil))" \
    "ratio-server $ratio (pairs $(printf '%.2f' "$(pairs leansrv)")) |" \
    "user+sys leansrv $cs ideil $ci ratio $cratio | sys leansrv $ss ideil $si |" \
    "rss MB leansrv $rs ideil $ri ratio $rratio | diagnostics same=$same errors=$nerr" \
    "| plain lean wall $wl ($(spread plain)) ratio-plain $(div "$wi" "$wl") (pairs $(printf '%.2f' "$(pairs plain)"))" \
    "user+sys $cl ratio $(div "$ci" "$cl") sys $sl rss $rl ratio $(div "$ri" "$rl")"
  [ $same = yes ] || diff "$b.leansrv.pos" "$b.ideil.pos" | head -10 | sed 's/^/  diag /'
  # the engine's own word that Lake gave it no answer for the file (its standard error, kept with the
  # times): its diagnostics were then made without the project's options and compare with nothing
  noproj="$(grep -h '^project: ' "$b".ideil.*.time 2>/dev/null | sort -u | head -3)"
  [ -z "$noproj" ] || printf '%s\n' "$noproj" | sed 's/^/  engine /'
  if [ $gate = 1 ]; then
    case "$f" in
      *Wiener.lean|*Erdos392.lean|*ZetaAppendix.lean) lim=1.10 ;;
      *) lim=1.20 ;;
    esac
    awk -v r="$ratio" -v l="$lim" 'BEGIN{exit !(r > l)}' && { echo "GATE FAIL $f: wall ratio $ratio > $lim"; fail=1; }
    case "$f" in *Wiener.lean|*Erdos392.lean|*ZetaAppendix.lean)
      awk -v r="$rratio" 'BEGIN{exit !(r > 1.10)}' && { echo "GATE FAIL $f: rss ratio $rratio > 1.10"; fail=1; } ;;
    esac
    case "$f" in *ZetaAppendix.lean)
      awk -v r="$cratio" 'BEGIN{exit !(r > 1.30)}' && { echo "GATE FAIL $f: user+sys ratio $cratio > 1.30"; fail=1; } ;;
    esac
    [ $same = yes ] || { echo "GATE FAIL $f: diagnostics differ"; fail=1; }
    [ -z "$noproj" ] || { echo "GATE FAIL $f: the engine ran without the project's options (its project: lines above)"; fail=1; }
  fi
done
[ $gate = 1 ] && { [ $fail = 0 ] && echo "elab-parity: GATE PASS" || echo "elab-parity: GATE FAIL"; }
exit $fail
