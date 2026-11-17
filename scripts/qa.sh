#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# IDEiL QA gate: build, unit tests, GUI stub tests, purity ledger, style gate, feature matrix, PTY tests (editor, scenarios, stress).
#   scripts/qa.sh          full run (stress tests take ~70 s)
#   scripts/qa.sh --quick  skips tests/pty/test_stress.py
#   scripts/qa.sh --serial today's order, one stage at a time, the pty suite as one unittest process
#   scripts/qa.sh --no-pty / --no-docs   leave those stages out (scripts/accept.sh runs them itself)
#   IDEIL_QA_DOCS=off      skips the docs gate (scripts/docs-build.sh)
# Round 6 X3 (docs/decisions/WP6-X3-parallel-tests.md): the build stages run first, one after the other;
# then every test stage at once (scripts/par.py, IDEIL_TEST_JOBS workers; logs as before), the pty suite
# sharded (tests/pty/run_par.py: same verbose lines and `Ran N tests` / `OK` lines); a failed `unit`
# stage, or a stub-suite shard `gui-<k>`, `gui-timing`, `unit-timing`, `engine-unit` (the test binaries' waits are
# load-sensitive), is run once more alone and reported `<stage>=ok(retried)` when it then passes; their stdout and
# stderr go to `<stage>.log` and `<stage>.stderr.log` (a child's stderr cannot split a PASS / FAIL line).
# The stub suite runs as IDEIL_GUI_SHARDS (4) shards `gui-<k>` that share out its units, and its timing checks in
# `gui-timing` under the machine-wide timing lock: a failure there while the load stays above IDEIL_TIMING_MAX_LOAD
# (default: the core count) is `gui-timing=ok(not comparable: <checks>)` (docs/decisions/WP7-FX9-gate-speed.md);
# the unit suite's timing checks likewise in `unit-timing`.
# A retry covers a failed check that depends on timing (a wait that ran out under load), not a stage that ran past its
# limit for lack of headroom: every limit is at least 1.5 times the longest run seen beside other gates
# (docs/decisions/WP7-FX6-stage-limits.md, WP7-FX9-gate-speed.md), so `ok(retried)` means a check failed. The
# summary line lists the stages in the order of the serial run.
# IDEIL_QA_LOG_DIR: where the per-stage logs go. Prints one PASS/FAIL summary line; exits 0 when
# every stage passed, 1 on any failure, 2 on a bad argument.
# Shell, not Lean: it is the suite runner around lake, the test binaries, pytest and the other
# gates.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1: no crash dumps from test children
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
HERE="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HERE" || exit 2
# shellcheck source=env.sh
source "$HERE/scripts/env.sh" || { echo "qa: FAIL (the pinned toolchain is missing; scripts/env.sh)"; exit 1; }

QUICK=0; SERIAL=0; PTY=1; DOCS=1
for a in "$@"; do
  case "$a" in
    --quick) QUICK=1 ;;
    --serial) SERIAL=1 ;;
    --no-pty) PTY=0 ;;
    --no-docs) DOCS=0 ;;
    -h|--help) sed -n '4,23p' "$0"; exit 0 ;;
    *) echo "qa.sh: unknown argument $a" >&2; exit 2 ;;
  esac
done
export IDEIL_QA_QUICK=$QUICK

LOG_DIR="${IDEIL_QA_LOG_DIR:-$HERE/.lake/qa}"
mkdir -p "$LOG_DIR"
# round 6 X1: the crashdump stage at the end fails if this run added crash dumps (Crashpad folders)
bash scripts/crashdump-check.sh snapshot "$LOG_DIR/crashdump.before" >/dev/null; export IDEIL_CRASHDUMP_ROOT="$HERE"
START=$(date +%s)
# the stub suite's shards (below), their claims and the last run's unit times
GUI_SHARDS="${IDEIL_GUI_SHARDS:-4}"; GUI_CLAIMS="$LOG_DIR/gui-claims"; GUI_COSTS="$LOG_DIR/gui-unit-costs.tsv"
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
# first_failures LOG...: the names of the failed checks in a test binary's logs (its `FAIL: <name>` lines),
# at most three, `; `-separated, each cut to 70 characters ("" when none is named).
first_failures() {
  cat "$@" 2>/dev/null | sed -n 's/^FAIL: //p' | cut -c1-70 | head -3 | paste -sd ';' - | sed 's/;/; /g'
}
# the test stages: name, timeout, command (in the serial run's order; between them the build stages)
T=()
# tstage <name> <secs> <cmd...>: queue a test stage (the serial run runs it at once).
tstage() { if [ $SERIAL = 1 ]; then stage "$@"; else T+=("$(printf '%q ' "$@")"); fi; }
if [ $FAILED -eq 0 ]; then
  # the unit suite (LeanTests/Unit.lean, units as the stub suite's): its untimed units, then its timing units in
  # unit-timing, one after the other under the machine-wide timing lock, not comparable above IDEIL_TIMING_MAX_LOAD
  tstage unit 120 env IDEIL_TEST_SHARD=1/1 ./.lake/build/bin/ideil-test
  tstage unit-timing 120 env IDEIL_TEST_SHARD=timing ./.lake/build/bin/ideil-test
  stage gui-test-build 600 lake build --wfail ideil-gui-test
  # the stub suite (docs/decisions/WP7-FX9-gate-speed.md): GUI_SHARDS shards that share out its untimed units
  # as they go (LeanTests/Support/Units.lean: each unit runs in the shard that claims it first, the costliest
  # first by the last run's unit times), each under a throwaway HOME that must stay empty
  # (scripts/home-leak-check.sh, QA6-506); its timing units in one stage, one after the other, each under the
  # machine-wide timing lock, a failure above load IDEIL_TIMING_MAX_LOAD (the core count) reported not comparable
  rm -rf "$GUI_CLAIMS"
  for k in $(seq 1 "$GUI_SHARDS"); do
    tstage "gui-$k" 240 bash scripts/home-leak-check.sh env IDEIL_TEST_SHARD="$k/$GUI_SHARDS" \
      IDEIL_TEST_CLAIMS="$GUI_CLAIMS" IDEIL_TEST_COSTS="$GUI_COSTS" IDEIL_TEST_UNIT_TIMES=1 ./.lake/build/bin/ideil-gui-test
  done
  tstage gui-timing 300 bash scripts/home-leak-check.sh env IDEIL_TEST_SHARD=timing IDEIL_TEST_UNIT_TIMES=1 \
    ./.lake/build/bin/ideil-gui-test
  # TH14 begin: the theme designer's paint provenance on its quick-gate presets and the designer's other suites run
  # as units of the shards above (LeanTests/Gui.lean: ThProv.runAll and the Th*.runAll lines; their timing checks
  # are units of gui-timing); IDEIL_TH_ONLY=1 runs them alone, and scripts/accept.sh's th-provenance row runs every
  # preset
  # TH14 end
  tstage purity 60 bash scripts/purity-check.sh
  tstage local-headers 60 bash -c 'bash tests/build/local_headers.sh && bash tests/build/manifest_dep.sh'  # the lakefile's header and embedded-file tracking
  tstage layer 60 bash scripts/layer-check.sh  # round 6 B6: imports go down scripts/layers.txt; the UI core imports no Lean.*
  # TR8 begin: every suite that starts IDEiL goes through the suites' workspace trust (scripts/home-isolate.sh,
  # the Lean test mains' trustFixtureRoots): the self-test on planted launchers, then the count
  tstage trust-suites 60 bash -c 'python3 -I scripts/trust-suites-check.py --selftest && python3 -I scripts/trust-suites-check.py'
  # TR8 end
  # TR5 begin: no suite can pick up the toolchain `elan default` names (scripts/env.sh pins the checkout's
  # toolchain for every suite): the self-test on planted cases, then the scan and the probe of the set-up
  tstage toolchain-suites 60 bash -c 'python3 -I scripts/toolchain-suites-check.py --selftest && python3 -I scripts/toolchain-suites-check.py'
  # TR5 end
  # the reach gate (LeanTests/Reach.lean), on the environment and the C objects the build produced: nothing starts
  # a process, loads or elaborates code, opens a file or lists a folder around a permit, the bounded readers and
  # the one tree walk, except the declarations its lists name. Every program of both builds first (built by the
  # prebuild below when the stages run at once; the default targets by the build stage); then its
  # plants (each must be reported), the trust checks removed one at a time (each must fail to compile), the check
  tstage reach 900 bash -c 'lake build --wfail ideil-reach ideil ideil-gui ideil-product ideil-gui-product ideil-engine ideil-engine-hooks &&
    lake exe ideil-reach selftest && lake exe ideil-reach plants && lake exe ideil-reach check'
  # the product honours no test hook, and every IDEIL_ variable it reads is a documented one: on the sources (a
  # new raw read fails until it is documented or made a hook) and on the three product programs just built
  tstage product-names 120 bash -c 'bash scripts/product-check.sh names --selftest && bash scripts/product-check.sh names &&
    bash scripts/product-check.sh static --selftest &&
    bash scripts/product-check.sh static .lake/build/bin/ideil-product .lake/build/bin/ideil-gui-product .lake/build/bin/ideil-engine'
  tstage merge-markers 60 bash -c 'python3 -I scripts/merge-marker-check.py --selftest && python3 -I scripts/merge-marker-check.py'
  # FX13 begin: every scripted GUI flow aims at named targets and checks what it does (no window positions, an
  # expect in every flow that acts, mouse-only names honest): the self-test on planted flows, then the scan
  tstage gui-flows 60 bash -c 'python3 -I scripts/gui-flow-check.py --selftest && python3 -I scripts/gui-flow-check.py'
  # FX13 end
  # the shared lists (generated imports, union-merged lists): two scratch branches append and merge, then the check
  tstage registry 60 bash -c 'python3 -I scripts/gen-registry.py --selftest && python3 -I scripts/gen-registry.py --check'
  tstage batch-gate-selftest 60 bash -c 'bash scripts/batch-gate.sh --selftest && python3 -I scripts/gate-slot.py selftest && bash scripts/fresh-binary.sh --selftest && bash tests/gui/flicker_check.sh --selftest'
  # PV3 begin: a bundle's provenance without building one (tests/build/provenance.sh): the manifests' self-test,
  # the raylib pin on fake prefixes, the identity and the manual's Source links in a scratch clone, no home path
  # in the built binaries
  tstage provenance 300 bash tests/build/provenance.sh
  # PV3 end
  # round 6 A2: the product is IDEiL in every tracked text file (historical documents on scripts/brand-allow.txt)
  tstage brand-selftest 60 bash scripts/brand-check.sh --selftest
  tstage brand 60 bash scripts/brand-check.sh
  tstage crashdump-selftest 60 bash scripts/crashdump-check.sh selftest  # round 6 X1
  tstage home-guard-selftest 60 python3 -I scripts/home_guard.py selftest  # round 6 F-6: a planted write fails
  tstage qa-retry-selftest 60 bash tests/build/qa_first_failures.sh  # round 6 F-6: a retry names the failed checks
  tstage par-selftest 60 bash tests/build/par_groups.sh  # par.py ends each job's process group with the job
  tstage docs-selftest 60 bash scripts/docs-build.sh --selftest  # an unresolved {ref}, an example's warning
  tstage accept-selftest 60 bash scripts/accept.sh --selftest  # the acceptance's skip rows and verdict line
  stage engine-unit-build 600 lake build --wfail ideil-engine-test ideil-engine-hooks
  # proofs stage begin: the theorems about IDEiL's code (proofs/, its own Lake package): built with
  # warnings as errors, the check's self-test on planted faults, every declaration's axioms against
  # the allow-list, the generated chapter and index current (scripts/proofs-check.sh). A stage of
  # its own, not queued: it runs lake on the root package's build as the build stages do.
  stage proofs 900 bash scripts/proofs-check.sh
  # proofs stage end
  tstage engine-unit 360 ./.lake/build/bin/ideil-engine-test
  # BP3 begin: the auto-blueprint extractor on its fixture (it builds small Lake projects with
  # IDEiL's toolchain and, when installed, 4.34.1 and 4.36.0-rc2; LeanTests/AutoBlueprint.lean)
  tstage auto-blueprint 900 ./.lake/build/bin/ideil-engine-test --auto-blueprint
  # BP3 end
  # TR10 begin
  # the fuzz stage (LeanTests/FuzzMain.lean): the stored cases of tests/fixtures/fuzz replayed, the
  # harness's self-test on planted bugs, the extreme inputs, every target at a fixed seed and count;
  # a failing input is shrunk and written under the log folder (fuzz-found/), never into the tree
  stage fuzz-build 600 lake build --wfail ideil-fuzz
  tstage fuzz 300 ./.lake/build/bin/ideil-fuzz --seed 7 --count 2000 --found "$LOG_DIR/fuzz-found"
  # TR10 end
  # the style gate (docs/STYLE.md): self-tests, then counts per rule / module in the logs; each
  # fails only for the paths listed in scripts/style-enforced.txt
  tstage style 60 bash -c 'bash scripts/style-check.sh --selftest && bash scripts/style-check.sh'
  tstage doc-check 600 bash -c 'lake build --wfail ideil-doc-check ideil-features ideil-kernel-test ideil-rt-test ideil-interp-test ideil-product ideil-gui-product ideil-reach && lake exe ideil-doc-check --selftest && lake exe ideil-doc-check'
  tstage abbrev-sync 30 python3 -I scripts/gen-abbrev.py --check vendor/vscode-lean4-abbreviations.json Ideil/Lang/AbbrevTable.lean
  tstage theme-sync 60 python3 -I scripts/gen-theme-vscode.py --check --self-test  # round 5 V2; round 6 X2: against vendor/vscode-theme, no installed VS Code needed
  # the pictures ideil-art draws with PILean (icon, Welcome mark, disk-image art, file icons) against
  # tests/art/hashes.txt, label plates >= 4.5:1, glyph coverage; its self-test plants changes
  tstage art-sync 600 bash -c 'lake build ideil-art && .lake/build/bin/ideil-art check --selftest && .lake/build/bin/ideil-art check'
  # DM3 begin: the disk image's window layout (writer read back by its independent reader; a scratch HFS+ image
  # under /tmp) and the designed image built around a small stand-in app by the code path of bundle-app.sh --dmg,
  # with planted faults (both attach under /tmp with -nobrowse -noautoopen; Finder is never involved)
  tstage dmg-layout 120 python3 -I tests/build/dmg_layout_test.py
  tstage dmg-build 300 python3 -I tests/build/dmg_build_test.py
  # DM3 end
  # QA9-114: mac-menu-check.sh refuses the installed app (with a fake `open`: nothing is launched)
  tstage menu-check-guard 30 bash tests/gui/menu_check_guard.sh
  # WP5-T1: docs/FEATURES.md names a row for every command / menu entry / key / setting, and only tests that exist
  tstage feature-coverage 600 bash scripts/feature-coverage.sh
  # 15-minute budget for the whole PTY suite (round 6 X3: sharded; --serial: one unittest process as before)
  if [ $PTY = 0 ]; then RESULTS+=("pty=skip"); echo "== pty: skipped (--no-pty)"
  elif [ $SERIAL = 1 ]; then stage pty 900 python3 -m unittest discover -s tests/pty -v
  else tstage pty 900 python3 tests/pty/run_par.py --log-dir "$LOG_DIR/pty-shards"; fi
  # round 6 D1: the manual builds without warnings and its site checks out (IDEIL_QA_DOCS=off skips it;
  # the first run builds verso under manual/.lake, later runs only what changed)
  # the API reference's pages are current (scripts/api-coverage.sh: regenerated into a scratch
  # directory and compared; it prints the allow-list of modules that may still lack docstrings)
  tstage api 300 bash scripts/api-coverage.sh
  if [ "${IDEIL_QA_DOCS:-on}" = off ] || [ $DOCS = 0 ]; then RESULTS+=("docs=skip"); echo "== docs: skipped"
  else tstage docs 1800 bash scripts/docs-build.sh; fi
fi
# round 6 X3: the queued test stages at once; then their results in queue order (as the serial run lists them).
# The targets some stages build themselves (doc-check, feature-coverage) are built first, with the product
# executables (the doc-check stage reads their modules' build output, so a fresh tree needs them), so no two lake
# builds run in this workspace at once (a failure here shows again in the stage that needs the target).
# Every module is built with the same options whichever target asks for it (the lakefile gives the ideil-gui
# executable the options of the IdeilGui library, which also builds its root module); were they to differ, the
# api stage's `lake build IdeilGui` would rewrite IdeilGui/Main.olean while doc-check reads it.
if [ ${#T[@]} -gt 0 ]; then
  echo "== prebuild: lake build --wfail ideil-features ideil-doc-check ideil-kernel-test ideil-rt-test ideil-interp-test ideil-gui ideil-product ideil-gui-product ideil ideil-engine ideil-engine-hooks ideil-reach"
  lake build --wfail ideil-features ideil-doc-check ideil-kernel-test ideil-rt-test ideil-interp-test ideil-gui ideil-product ideil-gui-product ideil ideil-engine ideil-engine-hooks ideil-reach >"$LOG_DIR/prebuild.log" 2>&1 || tail -n 5 "$LOG_DIR/prebuild.log"
  jobs="$LOG_DIR/stages.tsv"; : >"$jobs"; names=()
  for t in "${T[@]}"; do
    eval "set -- $t"; n=$1 secs=$2; shift 2; names+=("$n")
    cmd="$(printf '%q ' "$@")"
    if [ -n "$TIMEOUT" ]; then cmd="$TIMEOUT --foreground -k 10 $secs $cmd"; fi
    # stdout and stderr apart: a child's stderr line cannot split a test binary's PASS / FAIL line
    printf '%s\t%s >%q 2>%q\n' "$n" "$cmd" "$LOG_DIR/$n.log" "$LOG_DIR/$n.stderr.log" >>"$jobs"
    printf '%s\n' "$cmd" >"$LOG_DIR/$n.cmd"  # for a retry (bash 3.2 has no associative arrays)
  done
  echo "== ${#names[@]} test stages at once (scripts/par.py): ${names[*]}"
  # the long stages first; the heavy ones (several processes or builds each) at most IDEIL_TEST_HEAVY at once; gui-timing
  # once every other stage has started and few still run (scripts/par.py)
  python3 -I scripts/par.py --logs "$LOG_DIR/par" --title qa --first pty,docs,auto-blueprint,engine-unit,provenance,doc-check,feature-coverage \
    --heavy pty,docs,auto-blueprint,engine-unit,provenance --late gui-timing,unit-timing --no-slot pty "$jobs" >"$LOG_DIR/par.out" 2>&1
  # every untimed unit of the stub suite ran in a shard (the shards claimed them all), and the unit times for the
  # next run's order
  gui_logs=(); for k in $(seq 1 "$GUI_SHARDS"); do gui_logs+=("$LOG_DIR/gui-$k.log"); done
  gui_units="$(sed -n 's/^units: [0-9]* claimed here of \([0-9]*\) untimed$/\1/p' "${gui_logs[@]}" 2>/dev/null | sort -u)"
  gui_claimed="$(find "$GUI_CLAIMS" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')"
  cat "${gui_logs[@]}" 2>/dev/null | grep $'^unit\t' >"$GUI_COSTS.new" && mv "$GUI_COSTS.new" "$GUI_COSTS"
  for n in "${names[@]}"; do
    st="$(awk -F'\t' -v f="$n" '$1 == f { print $2 }' "$LOG_DIR/par/summary.tsv")"
    log="$LOG_DIR/$n.log"
    case "$n" in unit|unit-timing|gui-[0-9]*|gui-timing|engine-unit) retry=1 ;; *) retry=0 ;; esac
    if [ "$st" != ok ] && [ $retry = 1 ]; then  # the test binaries' timing checks are load-sensitive: once more, alone
      echo "== $n: failed under load ($st), once more alone"; cp "$log" "$LOG_DIR/$n.first.log"
      # round 6 F-6: the first attempt's stderr (the test binaries' FAIL lines) is kept too, and the
      # checks that failed are named in the result
      cp "$LOG_DIR/$n.stderr.log" "$LOG_DIR/$n.first.stderr.log" 2>/dev/null
      firstfail="$(first_failures "$LOG_DIR/$n.first.log" "$LOG_DIR/$n.first.stderr.log")"
      [ -n "$firstfail" ] && echo "   first attempt failed: $firstfail (logs $n.first.log, $n.first.stderr.log)"
      # a shard runs again exactly the units it claimed (IDEIL_TEST_RERUN); through scripts/par.py, so the retry's
      # process group ends with it as the first attempt's did
      printf '%s\tIDEIL_TEST_RERUN=1 %s >%q 2>%q\n' "$n" "$(cat "$LOG_DIR/$n.cmd")" "$log" "$LOG_DIR/$n.stderr.log" \
        >"$LOG_DIR/$n.retry.tsv"
      python3 -I scripts/par.py -j 1 --no-slot '*' --logs "$LOG_DIR/par-retry" --title retry "$LOG_DIR/$n.retry.tsv" \
        >>"$LOG_DIR/par.out" 2>&1
      rst="$(awk -F'\t' -v f="$n" '$1 == f { print $2 }' "$LOG_DIR/par-retry/summary.tsv" 2>/dev/null)"
      if [ "$rst" = ok ]; then st="ok(retried${firstfail:+; first run failed: $firstfail})"; else st="${rst:-FAIL(2)}"; fi
    fi
    # a failed test binary's result names the checks that failed (its FAIL lines)
    if [ "${st%%(*}" = FAIL ]; then
      failed="$(first_failures "$log" "$LOG_DIR/$n.stderr.log")"
      [ -n "$failed" ] && st="${st%)}; failed: $failed)"
    fi
    # the timing stage: the checks it reported not comparable (the load stayed above the limit), named
    nc="$(sed -n 's/^NOT COMPARABLE: //p' "$LOG_DIR/$n.stderr.log" 2>/dev/null | cut -c1-70 | head -3 | paste -sd ';' - | sed 's/;/; /g')"
    [ "$st" = ok ] && [ -n "$nc" ] && st="ok(not comparable: $nc)"
    # a shard whose run did not end with its unit count, or shards that together did not claim every unit
    case "$n" in gui-[0-9]*)
      if [ "${st%%(*}" = ok ] && { [ "$(echo "$gui_units" | wc -l | tr -d ' ')" != 1 ] || [ -z "$gui_units" ] ||
          [ "$gui_claimed" != "$gui_units" ]; }; then
        st="FAIL(units: $gui_claimed claimed of ${gui_units:-?})"
      fi ;;
    esac
    echo "== $n"
    if [ "${st%%(*}" = ok ]; then RESULTS+=("$n=$st"); tail -n 3 "$log"
    else FAILED=1; RESULTS+=("$n=FAIL${st#FAIL}"); tail -n 40 "$log"; echo "-- $n failed ($st); full log: $log"; fi
  done
fi
stage crashdump 300 bash scripts/crashdump-check.sh compare "$LOG_DIR/crashdump.before"  # round 6 X1

# the results in the serial run's order (the build stages ran before the parallel test stages)
ORD=(build unit-build unit unit-timing gui-test-build $(for k in $(seq 1 "$GUI_SHARDS"); do echo "gui-$k"; done) gui-timing purity brand-selftest brand crashdump-selftest home-guard-selftest qa-retry-selftest par-selftest docs-selftest accept-selftest
  engine-unit-build engine-unit style doc-check abbrev-sync theme-sync art-sync dmg-layout dmg-build menu-check-guard feature-coverage pty docs crashdump)
SORTED=()
for o in "${ORD[@]}"; do for r in "${RESULTS[@]}"; do [ "${r%%=*}" = "$o" ] && SORTED+=("$r"); done; done
for r in "${RESULTS[@]}"; do case " ${ORD[*]} " in *" ${r%%=*} "*) ;; *) SORTED+=("$r") ;; esac; done
RESULTS=("${SORTED[@]}")
ELAPSED=$(( $(date +%s) - START ))
MODE=full; [ $QUICK -eq 1 ] && MODE=quick
if [ $FAILED -eq 0 ]; then
  echo "QA PASS ($MODE, ${ELAPSED}s): ${RESULTS[*]}"
  exit 0
else
  echo "QA FAIL ($MODE, ${ELAPSED}s): ${RESULTS[*]}"
  exit 1
fi
