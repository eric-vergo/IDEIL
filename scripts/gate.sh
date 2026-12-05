#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The one gate a change runs before it lands, on its branch with main
# merged in (it builds, runs the change's own tests, and runs the fast static and documentation
# checks of `qa.sh --quick`):
#
#   bash scripts/gate.sh --id <ID> [--targets "<exe> ..."] [--units <a,b,...>]
#        [--test "<command>"]... [--manual] [--frames] [--proofs] [--no-build]
#   bash scripts/gate.sh --selftest
#
# 1. The build with warnings as errors: `lake build --wfail` and the executables of --targets
#    (`ideil-gui-test ideil-test ideil-engine-test ideil-fuzz`, the product executables when the
#    change touched what they contain), LEAN_NUM_THREADS=8. `ideil-gui-test` is always built (the
#    pinned units below need it).
# 2. The change's own tests: --units runs those stub-suite units by name (IDEIL_TEST_UNITS, under a
#    scratch home), with the units that pin recorded values across themes (PINNED_UNITS) always
#    added; each --test is one shell command run from the checkout (a unit-suite selector, a
#    terminal scenario, a hidden GUI flow, an engine-suite flag), in order, with pipefail (a command
#    piped into `tail` still fails when the command fails).
#    A flow of tests/gui/app-flows.sh takes its output folder first: --test "bash tests/gui/app-flows.sh
#    /tmp/<ID>-app replay codesite" (the runner refuses a flow's name in that place).
#    Every time, also the engine suite's `lookup` lane (step engine-lookup): `ideil-engine` on the
#    command line looks a file up to the end and applies its project's options.
# 3. Every fast static and documentation check of `qa.sh --quick`, every time (STATIC_STAGES: the
#    checks and their self-tests, the syncs, doc-check with the builds it reads, feature-coverage,
#    the API pages, docs-coverage). The proofs (scripts/proofs-check.sh: the build, con-leche's check
#    and the generated manual page) run when the branch changed `proofs/` or a module the proofs
#    import, or with --proofs.
# 4. --frames (the change alters what a frame draws): the stub units that guard the recorded digests
#    (tests/digests/hit-digests.txt, tests/digests/frame-digests.txt, tests/digests/screen-digests.txt) must pass on
#    the merged head; re-record a file whose guard fails.
# 5. --manual (the change touched the manual): the full manual build, scripts/docs-build.sh, which
#    takes a gate place first (scripts/gate-slot.py, at most two heavy runs at once) and fails
#    without building when none is free after 40 waits.
#
# Every step runs; the summary lists each with ok or FAIL and the log under /tmp/<ID>-gate/ (a folder that a gate
# still running owns is refused; one left by an earlier run is moved aside to /tmp/<ID>-gate.old-<date-time>), then the
# `qa.sh --quick` stages this run did not cover (`not run: ...`), and the
# last line is `GATE PASS` (exit 0) or `GATE FAIL` (exit 1). Start it as an ordinary
# command of your shell (in the background if it is long), never under nohup or a detached `&`.
# --selftest checks the argument parsing, the summary, the exit status on stand-in steps, and that
# every stage of scripts/qa.sh is named here as run or as left to a full `qa.sh --quick` run.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2

id=""; targets=""; units=""; tests=(); manual=0; frames=0; build=1; selftest=0; proofs=0
while [ $# -gt 0 ]; do
  case "$1" in
    --id) id="${2:-}"; shift ;;
    --targets) targets="${2:-}"; shift ;;
    --units) units="${2:-}"; shift ;;
    --test) tests+=("${2:-}"); shift ;;
    --manual) manual=1 ;;
    --frames) frames=1 ;;
    --proofs) proofs=1 ;;
    --no-build) build=0 ;;
    --selftest) selftest=1 ;;
    *) echo "gate: unknown argument $1" >&2; exit 2 ;;
  esac
  shift
done

# the digests' guard units (`IDEIL_TEST_UNITS` names)
FRAME_UNITS="PixelHitPath.run,ThCompose.runAll,ThProv.runAll"
# stub units that pin a recorded value another change can move (the Normal themes' digests)
PINNED_UNITS="ThFixes.run"
# the stages of `qa.sh --quick` this gate runs every time (step 3), by their qa.sh names
STATIC_STAGES="purity local-headers layer trust-suites toolchain-suites reach product-names merge-markers release-check gui-flows registry
gate-selftest brand-selftest brand crashdump-selftest home-guard-selftest qa-retry-selftest
par-selftest docs-selftest accept-selftest style doc-check abbrev-sync casefold-sync codicon-sync theme-sync art-sync
dmg-layout menu-check-guard feature-coverage api generator"
# the stages it runs when asked or when the branch needs them (the builds by --targets, proofs, docs)
COND_STAGES="build unit-build gui-test-build engine-unit-build fuzz-build proofs docs"
# the stages left to a full `qa.sh --quick` run (whole suites, slow or machine-wide checks)
LEFT_STAGES="unit unit-timing gui-<k> gui-timing engine-unit auto-blueprint fuzz pty provenance
dmg-build crashdump"
# the test executables doc-check reads the modules of (their build output must be current), and the
# umbrella modules that no executable imports
DOC_TARGETS="ideil-test ideil-gui-test ideil-engine-test ideil-fuzz ideil-doc-check ideil-features ideil-reach
ideil-kernel-test ideil-rt-test ideil-interp-test ideil-product ideil-gui-product ideil-native-test
+Ideil.UI.Layout +IdeilGui +LeanTests.Support"

# what the reach gate reads: every program of both builds and the native view's test program (their modules'
# environments, every object of c/)
REACH_TARGETS="ideil-reach ideil ideil-gui ideil-product ideil-gui-product ideil-engine ideil-engine-hooks
ideil-native-test"

names=(); results=(); logs=""; covered=""

# step <name> <command…>: run one step, its output in $logs/<name>.log; record ok or FAIL
step() {
  local name="$1"; shift
  local log="$logs/$name.log"
  echo "gate: $name ..."
  if "$@" >"$log" 2>&1; then results+=("ok"); else results+=("FAIL"); tail -20 "$log" | sed 's/^/    /'; fi
  names+=("$name")
}

# cover <stage>…: record qa.sh stages this run covered
cover() { covered="$covered $*"; }

# qa_stages: the stage names of scripts/qa.sh (a shard stage `gui-$k` as `gui-<k>`; the helper's
# own `stage "$@"` left out), one per line
qa_stages() {
  grep -v '^[[:space:]]*#' "${QA_SH:-scripts/qa.sh}" | grep -oE '(^|[^a-z_])t?stage [a-z0-9"$-]+' |
    sed -E 's/.*stage //; s/"//g; s/\$k/<k>/' | grep -v '^\$' | sort -u
}

# not_run: the qa.sh stages not in $covered, space-separated
not_run() {
  local s out=""
  for s in $(qa_stages); do
    case " $covered " in *" $s "*) ;; *) out="$out $s" ;; esac
  done
  echo "${out# }"
}

# summary: the table, the stages not run and the last line; the exit status
summary() {
  local fail=0 i
  echo "gate summary ($id):"
  for i in "${!names[@]}"; do
    printf '  %-16s %s\n' "${names[$i]}" "${results[$i]}"
    [ "${results[$i]}" = ok ] || fail=1
  done
  echo "  logs: $logs"
  echo "  not run (qa.sh --quick stages): $(not_run)"
  if [ "$fail" = 0 ] && [ "${#names[@]}" -gt 0 ]; then echo "GATE PASS"; return 0; fi
  echo "GATE FAIL"; return 1
}

# main_branch: the branch of the main checkout (the first worktree)
main_branch() {
  git worktree list --porcelain | sed -n 's|^branch refs/heads/||p' | head -1
}

# proofs_touched: exit 0 when the branch (commits since main and the working tree) changed
# `proofs/` or an IDEiL module a proofs module imports
proofs_touched() {
  local base changed imp
  base="$(git merge-base HEAD "$(main_branch)" 2>/dev/null)" || return 0
  changed="$( { git diff --name-only "$base"; git ls-files --others --exclude-standard; } | sort -u)"
  echo "$changed" | grep -q '^proofs/' && return 0
  # every module the proofs import, as a path (a module outside the checkout matches no change)
  for imp in $(grep -rhoE '^import [A-Za-z0-9.]+' proofs/IdeilProofs --include='*.lean' |
      sed 's/^import //' | sort -u); do
    echo "$changed" | grep -qx "${imp//.//}.lean" && return 0
  done
  return 1
}

# claim_logs <dir>: make <dir> this run's log folder, its holder file (`.gate-holder`: this shell's pid and its start
# time) inside. A folder whose holder still runs is refused (status 1, nothing changed); any other is moved aside to
# `<dir>.old-<date-time>` (never deleted), then made afresh.
claim_logs() {
  local d="$1" old
  if [ -f "$d/.gate-holder" ] && python3 -I scripts/home_isolate.py alive "$d/.gate-holder"; then
    echo "gate: $d belongs to a gate that still runs (pid $(cut -d' ' -f1 "$d/.gate-holder")); choose another --id" >&2
    return 1
  fi
  if [ -e "$d" ]; then
    old="$d.old-$(date +%Y%m%d-%H%M%S)"; [ -e "$old" ] && old="$old-$$"
    mv "$d" "$old" || return 1
    echo "gate: the logs of an earlier run of this id are in $old"
  fi
  mkdir -p "$d" || return 1
  printf '%s %s\n' "$$" "$(ps -o lstart= -p "$$" | sed 's/^ *//; s/ *$//')" >"$d/.gate-holder"
}

if [ "$selftest" = 1 ]; then
  logs="$(mktemp -d /tmp/gate-selftest.XXXXXX)"; id=selftest; bad=0
  # a log folder of a live run is refused and kept; one of a finished run is moved aside, not deleted
  cl="$logs/claim"; mkdir -p "$cl"; echo keep >"$cl/x.log"
  printf '%s %s\n' "$$" "$(ps -o lstart= -p "$$" | sed 's/^ *//; s/ *$//')" >"$cl/.gate-holder"
  ( claim_logs "$cl" ) 2>/dev/null && { echo "selftest: a live run's log folder was taken"; bad=1; }
  [ -f "$cl/x.log" ] || { echo "selftest: a live run's logs were changed"; bad=1; }
  printf '1 Thu Jan  1 00:00:00 1970\n' >"$cl/.gate-holder"
  ( claim_logs "$cl" ) >/dev/null 2>&1 || { echo "selftest: a finished run's log folder was refused"; bad=1; }
  ls "$cl".old-*/x.log >/dev/null 2>&1 || { echo "selftest: a finished run's logs were not kept aside"; bad=1; }
  [ -d "$cl" ] && [ ! -e "$cl/x.log" ] || { echo "selftest: the log folder was not made afresh"; bad=1; }
  rm -rf "$cl" "$cl".old-*
  step good true; step bad false; step good2 bash -c 'echo hi'
  out="$(summary)"; st=$?
  echo "$out" | grep -q "^  bad *FAIL$" || { echo "selftest: the failed step is not listed"; bad=1; }
  echo "$out" | grep -q "^  good *ok$" || { echo "selftest: the passed step is not listed"; bad=1; }
  [ "$st" = 1 ] && [ "$(echo "$out" | tail -1)" = "GATE FAIL" ] || { echo "selftest: a failed step must fail the gate"; bad=1; }
  names=(); results=(); step only true; out="$(summary)"; st=$?
  [ "$st" = 0 ] && [ "$(echo "$out" | tail -1)" = "GATE PASS" ] || { echo "selftest: all ok must pass"; bad=1; }
  names=(); results=(); out="$(summary)"; st=$?
  [ "$st" = 1 ] || { echo "selftest: a gate that ran nothing must not pass"; bad=1; }
  bash "$0" --bogus >/dev/null 2>&1; [ $? = 2 ] || { echo "selftest: an unknown argument must exit 2"; bad=1; }
  bash "$0" >/dev/null 2>&1; [ $? = 2 ] || { echo "selftest: --id is required"; bad=1; }
  # every qa.sh stage is named here, as run every time, run when needed or left to a full `qa.sh --quick` run
  known=" $(echo $STATIC_STAGES $COND_STAGES $LEFT_STAGES) "
  for s in $(qa_stages); do
    case "$known" in *" $s "*) ;; *) echo "selftest: qa.sh stage $s is not named in gate.sh"; bad=1 ;; esac
  done
  # the generator of each qa.sh sync stage runs in a step here (a stage named as run that no step
  # runs would let a stale generated file pass the gate)
  for g in $(grep -E '^[[:space:]]*t?stage [a-z-]+-sync ' scripts/qa.sh | grep -oE 'scripts/gen-[a-z-]+\.py' | sort -u); do
    grep -v '^[[:space:]]*#' "$0" | grep -q "^[[:space:]]*\(step syncs.*\)\?python3 -I $g " ||
      { echo "selftest: qa.sh runs $g in a sync stage and no gate step does"; bad=1; }
  done
  [ "$(qa_stages | wc -l)" -ge 30 ] || { echo "selftest: qa.sh's stages were not read"; bad=1; }
  # a planted stage in a copy of qa.sh is found
  QA_SH="$logs/qa.sh"; { cat scripts/qa.sh; echo '  tstage planted-check 60 true'; } >"$QA_SH"
  qa_stages | grep -qx planted-check || { echo "selftest: a new qa.sh stage is not found"; bad=1; }
  unset QA_SH
  # the summary names what it did not cover
  names=(); results=(); covered="$STATIC_STAGES"; step only true; out="$(summary)"
  echo "$out" | grep -q "^  not run (qa.sh --quick stages): .*pty" || { echo "selftest: the summary must name the stages not run"; bad=1; }
  echo "$out" | grep "^  not run" | grep -q " feature-coverage" && { echo "selftest: a covered stage is named as not run"; bad=1; }
  rm -rf "$logs"
  if [ "$bad" = 0 ]; then echo "gate selftest: PASS"; exit 0; fi
  echo "gate selftest: FAIL"; exit 1
fi

[ -n "$id" ] || { echo "gate: --id <ID> is required" >&2; exit 2; }
logs="/tmp/$id-gate"; claim_logs "$logs" || exit 2
# shellcheck disable=SC1091
source scripts/env.sh >/dev/null || { echo "gate: scripts/env.sh failed" >&2; exit 2; }
export LEAN_NUM_THREADS=8

case " $targets " in *" ideil-gui-test "*) ;; *) targets="$targets ideil-gui-test" ;; esac
if [ "$build" = 1 ]; then
  # shellcheck disable=SC2086
  step build "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build --wfail $targets
  cover build
  for t in $targets; do
    case "$t" in
      ideil-test) cover unit-build ;; ideil-gui-test) cover gui-test-build ;;
      ideil-engine-test) cover engine-unit-build ;; ideil-fuzz) cover fuzz-build ;;
    esac
  done
fi
sel="${units:+$units,}$PINNED_UNITS"; [ "$frames" = 1 ] && sel="$sel,$FRAME_UNITS"
step stub-units bash -c 'source scripts/home-isolate.sh >/dev/null && IDEIL_TEST_UNITS="$1" .lake/build/bin/ideil-gui-test' _ "$sel"
# the engine program on the command line, every time: a file's Lake lookup runs to its end in a folder no
# trust record covers and the project's options apply; a file Lake gives no answer for gets no verdict
# (the engine suite's `lookup` lane, well under a minute: the whole engine suite is the full run's, and a
# change that broke every command-line lookup once landed between two of its runs). Its output folder
# is removed first, so the lane runs as in a fresh worktree and must make that folder itself.
step engine-lookup bash -c '"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-engine ideil-engine-lib ideil-engine-rt >/dev/null &&
  rm -rf .lake/engine-test-out && ENGINE_LANE=lookup bash tests/engine/run.sh'
n=0
for t in "${tests[@]+"${tests[@]}"}"; do
  n=$((n + 1)); step "test-$n" bash -o pipefail -c "$t"
done
step style bash -c 'bash scripts/style-check.sh --selftest && bash scripts/style-check.sh'
step brand bash -c 'bash scripts/brand-check.sh --selftest && bash scripts/brand-check.sh'
step purity bash scripts/purity-check.sh
step layers bash scripts/layer-check.sh
step headers bash -c 'bash tests/build/local_headers.sh && bash tests/build/manifest_dep.sh'
# the reach gate on what the build produced (LeanTests/Reach.lean): every program and C object built first, then
# its plants (each must be reported), the trust checks removed one at a time (each must fail to compile), the check
# shellcheck disable=SC2086
step reach bash -c '"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build --wfail && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build --wfail $1 && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe ideil-reach selftest &&
  "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe ideil-reach plants && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe ideil-reach check' _ "$(echo $REACH_TARGETS)"
step product-names bash -c 'bash scripts/product-check.sh names --selftest && bash scripts/product-check.sh names &&
  bash scripts/product-check.sh static --selftest &&
  bash scripts/product-check.sh static .lake/build/bin/ideil-product .lake/build/bin/ideil-gui-product .lake/build/bin/ideil-engine'
step merge-markers bash -c 'python3 -I scripts/merge-marker-check.py --selftest && python3 -I scripts/merge-marker-check.py'
step release-check bash -c 'bash scripts/release-check.sh --selftest && bash scripts/release-check.sh --tracked'
step gui-flows bash -c 'python3 -I scripts/gui-flow-check.py --selftest && python3 -I scripts/gui-flow-check.py'
step registry bash -c 'python3 -I scripts/gen-registry.py --selftest && python3 -I scripts/gen-registry.py --check'
step trust-suites bash -c 'python3 -I scripts/trust-suites-check.py --selftest && python3 -I scripts/trust-suites-check.py'
step toolchain bash -c 'python3 -I scripts/toolchain-suites-check.py --selftest && python3 -I scripts/toolchain-suites-check.py'
step selftests bash -c 'bash scripts/gate.sh --selftest && python3 -I scripts/gate-slot.py selftest && bash scripts/qa.sh --tools-selftest &&
  bash scripts/fresh-binary.sh --selftest &&
  bash scripts/crashdump-check.sh selftest &&
  python3 -I scripts/home_guard.py selftest && python3 -I scripts/home_isolate.py selftest &&
  bash tests/build/qa_first_failures.sh && python3 -I scripts/retry_rule.py selftest &&
  bash tests/build/par_groups.sh && bash scripts/docs-build.sh --selftest && bash scripts/accept.sh --selftest &&
  bash tests/gui/menu_check_guard.sh && bash tests/gui/flicker_check.sh --selftest'
# the generated files against their generators (the qa.sh stages *-sync, each named in STATIC_STAGES)
step syncs bash -c 'python3 -I scripts/gen-abbrev.py --check vendor/vscode-lean4-abbreviations.json Ideil/Lang/AbbrevTable.lean &&
  python3 -I scripts/gen-casefold.py --check &&
  python3 -I scripts/gen-codicons.py vendor/codicons/codicon.css | cmp - Ideil/UI/Codicon.lean &&
  python3 -I scripts/gen-theme-vscode.py --check --self-test && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build ideil-art &&
  .lake/build/bin/ideil-art check --selftest && .lake/build/bin/ideil-art check &&
  python3 -I tests/build/dmg_layout_test.py'
# shellcheck disable=SC2086
step doc-check bash -c '"$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" build --wfail $1 && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe ideil-doc-check --selftest && "$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake" exe ideil-doc-check' _ "$(echo $DOC_TARGETS)"
# the site generator the bundle ships, built when its inputs changed (a library built at other pins says
# "proved" by other rules: a stale one once passed every other check)
step generator bash scripts/generator-build.sh --fresh
step features bash scripts/feature-coverage.sh
step api bash scripts/api-coverage.sh
step docs-coverage bash scripts/docs-coverage.sh
# shellcheck disable=SC2086
cover $STATIC_STAGES
if [ "$proofs" = 1 ] || proofs_touched; then
  step proofs bash scripts/proofs-check.sh
  cover proofs
fi
if [ "$manual" = 1 ]; then
  # the full manual build is a heavy run: it starts only with a gate place, and fails without one
  slot=0
  for _ in $(seq 1 40); do
    if python3 -I scripts/gate-slot.py take "$id"; then slot=1; break; fi
  done
  if [ "$slot" = 1 ]; then
    step manual bash scripts/docs-build.sh
    python3 -I scripts/gate-slot.py free "$id"
  else
    step manual bash -c 'echo "gate: no gate place after 40 waits (scripts/gate-slot.py status); the manual was not built" >&2; exit 1'
  fi
  cover docs
fi
summary
