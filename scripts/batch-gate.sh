#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The one gate a batch runs before it lands (docs/AGENT-RULES.md "Gates"), on its branch with main
# merged in:
#
#   bash scripts/batch-gate.sh --id <ID> [--targets "<exe> ..."] [--units <a,b,...>]
#        [--test "<command>"]... [--manual] [--frames] [--no-build]
#   bash scripts/batch-gate.sh --selftest
#
# 1. The build with warnings as errors: `lake build --wfail` and the executables of --targets
#    (`ideil-gui-test ideil-test ideil-engine-test ideil-fuzz`, the product executables when the
#    batch changed what they contain), LEAN_NUM_THREADS=8.
# 2. The batch's own tests: --units runs those stub-suite units by name (IDEIL_TEST_UNITS, under a
#    scratch home); each --test is one shell command run from the checkout (a unit-suite selector, a
#    terminal scenario, a hidden GUI flow, an engine-suite flag), in order, with pipefail (a command
#    piped into `tail` still fails when the command fails).
# 3. The fast static checks, every time: style, brand, purity, layers, local headers, walk-check,
#    gui-flow-check, the shared lists (scripts/gen-registry.py --check) and docs-coverage.
# 4. --frames (the batch changed what a frame draws): the stub units that guard the recorded digests
#    (tests/b5/hit-digests.txt, tests/th/frame-digests.txt, tests/th/screen-digests.txt) must pass on
#    the merged head; re-record a file whose guard fails (docs/AGENT-RULES.md "Gates", item 4).
# 5. --manual (the batch touched the manual): the full manual build, scripts/docs-build.sh, which
#    takes a gate place first (scripts/gate-slot.py, at most two heavy runs at once).
#
# Every step runs; the summary lists each with ok or FAIL and the log under /tmp/<ID>-gate/, and the
# last line is `BATCH GATE PASS` (exit 0) or `BATCH GATE FAIL` (exit 1). Start it as an ordinary
# command of your shell (in the background if it is long), never under nohup or a detached `&`.
# --selftest checks the argument parsing, the summary and the exit status on stand-in steps.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2

id=""; targets=""; units=""; tests=(); manual=0; frames=0; build=1; selftest=0
while [ $# -gt 0 ]; do
  case "$1" in
    --id) id="${2:-}"; shift ;;
    --targets) targets="${2:-}"; shift ;;
    --units) units="${2:-}"; shift ;;
    --test) tests+=("${2:-}"); shift ;;
    --manual) manual=1 ;;
    --frames) frames=1 ;;
    --no-build) build=0 ;;
    --selftest) selftest=1 ;;
    *) echo "batch-gate: unknown argument $1" >&2; exit 2 ;;
  esac
  shift
done

# the digests' guard units (`IDEIL_TEST_UNITS` names)
FRAME_UNITS="R6B5aHit.run,ThCompose.runAll,ThProv.runAll"

names=(); results=(); logs=""

# step <name> <command…>: run one step, its output in $logs/<name>.log; record ok or FAIL
step() {
  local name="$1"; shift
  local log="$logs/$name.log"
  echo "batch-gate: $name ..."
  if "$@" >"$log" 2>&1; then results+=("ok"); else results+=("FAIL"); tail -20 "$log" | sed 's/^/    /'; fi
  names+=("$name")
}

# summary: the table and the last line; the exit status
summary() {
  local fail=0 i
  echo "batch-gate summary ($id):"
  for i in "${!names[@]}"; do
    printf '  %-16s %s\n' "${names[$i]}" "${results[$i]}"
    [ "${results[$i]}" = ok ] || fail=1
  done
  echo "  logs: $logs"
  if [ "$fail" = 0 ] && [ "${#names[@]}" -gt 0 ]; then echo "BATCH GATE PASS"; return 0; fi
  echo "BATCH GATE FAIL"; return 1
}

if [ "$selftest" = 1 ]; then
  logs="$(mktemp -d /tmp/batch-gate-selftest.XXXXXX)"; id=selftest; bad=0
  step good true; step bad false; step good2 bash -c 'echo hi'
  out="$(summary)"; st=$?
  echo "$out" | grep -q "^  bad *FAIL$" || { echo "selftest: the failed step is not listed"; bad=1; }
  echo "$out" | grep -q "^  good *ok$" || { echo "selftest: the passed step is not listed"; bad=1; }
  [ "$st" = 1 ] && [ "$(echo "$out" | tail -1)" = "BATCH GATE FAIL" ] || { echo "selftest: a failed step must fail the gate"; bad=1; }
  names=(); results=(); step only true; out="$(summary)"; st=$?
  [ "$st" = 0 ] && [ "$(echo "$out" | tail -1)" = "BATCH GATE PASS" ] || { echo "selftest: all ok must pass"; bad=1; }
  names=(); results=(); out="$(summary)"; st=$?
  [ "$st" = 1 ] || { echo "selftest: a gate that ran nothing must not pass"; bad=1; }
  bash "$0" --bogus >/dev/null 2>&1; [ $? = 2 ] || { echo "selftest: an unknown argument must exit 2"; bad=1; }
  bash "$0" >/dev/null 2>&1; [ $? = 2 ] || { echo "selftest: --id is required"; bad=1; }
  rm -rf "$logs"
  if [ "$bad" = 0 ]; then echo "batch-gate selftest: PASS"; exit 0; fi
  echo "batch-gate selftest: FAIL"; exit 1
fi

[ -n "$id" ] || { echo "batch-gate: --id <ID> is required" >&2; exit 2; }
logs="/tmp/$id-gate"; rm -rf "$logs"; mkdir -p "$logs"
# shellcheck disable=SC1091
source scripts/env.sh >/dev/null || { echo "batch-gate: scripts/env.sh failed" >&2; exit 2; }
export LEAN_NUM_THREADS=8

if [ -n "$units" ] || [ "$frames" = 1 ]; then
  case " $targets " in *" ideil-gui-test "*) ;; *) targets="$targets ideil-gui-test" ;; esac
fi
if [ "$build" = 1 ]; then
  # shellcheck disable=SC2086
  step build lake build --wfail $targets
fi
if [ -n "$units" ] || [ "$frames" = 1 ]; then
  sel="$units"; [ "$frames" = 1 ] && sel="${sel:+$sel,}$FRAME_UNITS"
  step stub-units bash -c 'source scripts/home-isolate.sh >/dev/null && IDEIL_TEST_UNITS="$1" .lake/build/bin/ideil-gui-test' _ "$sel"
fi
n=0
for t in "${tests[@]+"${tests[@]}"}"; do
  n=$((n + 1)); step "test-$n" bash -o pipefail -c "$t"
done
step style bash scripts/style-check.sh
step brand bash scripts/brand-check.sh
step purity bash scripts/purity-check.sh
step layers bash scripts/layer-check.sh
step headers bash tests/build/local_headers.sh
step walk python3 -I scripts/walk-check.py
step gui-flows python3 -I scripts/gui-flow-check.py
step registry python3 -I scripts/gen-registry.py --check
step docs-coverage bash scripts/docs-coverage.sh
if [ "$manual" = 1 ]; then
  for _ in $(seq 1 40); do
    python3 -I scripts/gate-slot.py take "$id" && break
  done
  step manual bash scripts/docs-build.sh
  python3 -I scripts/gate-slot.py free "$id"
fi
summary
