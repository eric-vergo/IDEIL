#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# IDEiL QA gate: build, unit tests, GUI stub tests, purity ledger, style gate, feature matrix, PTY tests (editor, scenarios, stress).
#   scripts/qa.sh          full run (stress tests take ~70 s)
#   scripts/qa.sh --quick  skips tests/pty/test_stress.py
#   IDEIL_QA_DOCS=off      skips the docs gate (scripts/docs-build.sh)
# IDEIL_QA_LOG_DIR: where the per-stage logs go. Prints one PASS/FAIL summary line; exits 0 when
# every stage passed, 1 on any failure, 2 on a bad argument.
# Shell, not Lean: it is the suite runner around lake, the test binaries, pytest and the other
# gates.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE" || exit 2
# shellcheck source=env.sh
source "$HERE/scripts/env.sh"

QUICK=0
for a in "$@"; do
  case "$a" in
    --quick) QUICK=1 ;;
    -h|--help) sed -n '5,12p' "$0"; exit 0 ;;
    *) echo "qa.sh: unknown argument $a" >&2; exit 2 ;;
  esac
done
export IDEIL_QA_QUICK=$QUICK

LOG_DIR="${IDEIL_QA_LOG_DIR:-$HERE/.lake/qa}"
mkdir -p "$LOG_DIR"
# round 6 X1: the crashdump stage at the end fails if this run added crash dumps (Crashpad folders)
bash scripts/crashdump-check.sh snapshot "$LOG_DIR/crashdump.before" >/dev/null; export IDEIL_CRASHDUMP_ROOT="$HERE"
START=$(date +%s)
declare -a RESULTS=()
FAILED=0

if command -v timeout >/dev/null 2>&1; then TIMEOUT=timeout
elif command -v gtimeout >/dev/null 2>&1; then TIMEOUT=gtimeout
else TIMEOUT=""; echo "warning: no timeout/gtimeout (brew install coreutils); stages run unbounded"; fi
run_bounded() {  # run_bounded <secs> <cmd...>
  local secs=$1; shift
  if [ -n "$TIMEOUT" ]; then "$TIMEOUT" --foreground -k 10 "$secs" "$@"; else "$@"; fi
}

stage() {  # stage <name> <timeout-seconds> <cmd...>
  local name=$1 secs=$2; shift 2
  local log="$LOG_DIR/$name.log"
  echo "== $name: $*"
  if run_bounded "$secs" "$@" >"$log" 2>&1; then
    RESULTS+=("$name=ok")
    tail -n 3 "$log"
  else
    local rc=$?
    FAILED=1
    RESULTS+=("$name=FAIL($rc)")
    tail -n 40 "$log"
    echo "-- $name failed (exit $rc); full log: $log"
  fi
}

stage build 600 lake build --wfail
if [ $FAILED -eq 0 ]; then
  stage unit-build 600 lake build --wfail ideil-test
fi
if [ $FAILED -eq 0 ]; then
  stage unit 120 ./.lake/build/bin/ideil-test
  stage gui-test-build 600 lake build --wfail ideil-gui-test
  stage gui-test 120 ./.lake/build/bin/ideil-gui-test
  stage gui-test-home 120 bash scripts/home-leak-check.sh ./.lake/build/bin/ideil-gui-test  # F (QA6-506)
  stage purity 60 bash scripts/purity-check.sh
  stage layer 60 bash scripts/layer-check.sh  # round 6 B6: imports go down scripts/layers.txt; the UI core imports no Lean.*
  # round 6 A2: the product is IDEiL in every tracked text file (historical documents on scripts/brand-allow.txt)
  stage brand-selftest 60 bash scripts/brand-check.sh --selftest
  stage brand 60 bash scripts/brand-check.sh
  stage crashdump-selftest 60 bash scripts/crashdump-check.sh selftest  # round 6 X1
  stage engine-unit-build 600 lake build --wfail ideil-engine-test
  stage engine-unit 120 ./.lake/build/bin/ideil-engine-test
  # the style gate (docs/STYLE.md): self-tests, then counts per rule / module in the logs; each
  # fails only for the paths listed in scripts/style-enforced.txt
  stage style 60 bash -c 'bash scripts/style-check.sh --selftest && bash scripts/style-check.sh'
  stage doc-check 600 bash -c 'lake build --wfail ideil-doc-check ideil-features ideil-kernel-test ideil-rt-test ideil-interp-test && lake exe ideil-doc-check --selftest && lake exe ideil-doc-check'
  stage abbrev-sync 30 python3 -I scripts/gen-abbrev.py --check vendor/vscode-lean4-abbreviations.json Ideil/Lang/AbbrevTable.lean
  stage theme-sync 60 python3 -I scripts/gen-theme-vscode.py --check --self-test  # round 5 V2; round 6 X2: against vendor/vscode-theme, no installed VS Code needed
  # QA9-114: mac-menu-check.sh refuses the installed app (with a fake `open`: nothing is launched)
  stage menu-check-guard 30 bash tests/gui/menu_check_guard.sh
  # WP5-T1: docs/FEATURES.md names a row for every command / menu entry / key / setting, and only tests that exist
  stage feature-coverage 600 bash scripts/feature-coverage.sh
  # 15-minute budget for the whole PTY suite
  stage pty 900 python3 -m unittest discover -s tests/pty -v
  # round 6 D1: the manual builds without warnings and its site checks out (IDEIL_QA_DOCS=off skips it;
  # the first run builds verso under manual/.lake, later runs only what changed)
  if [ "${IDEIL_QA_DOCS:-on}" = off ]; then RESULTS+=("docs=skip"); echo "== docs: skipped (IDEIL_QA_DOCS=off)"
  else stage docs 1800 bash scripts/docs-build.sh; fi
fi
stage crashdump 300 bash scripts/crashdump-check.sh compare "$LOG_DIR/crashdump.before"  # round 6 X1

ELAPSED=$(( $(date +%s) - START ))
MODE=full; [ $QUICK -eq 1 ] && MODE=quick
if [ $FAILED -eq 0 ]; then
  echo "QA PASS ($MODE, ${ELAPSED}s): ${RESULTS[*]}"
  exit 0
else
  echo "QA FAIL ($MODE, ${ELAPSED}s): ${RESULTS[*]}"
  exit 1
fi
