#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proofs gate (stage `proofs` of scripts/qa.sh). In this order:
#  0. dependencies: the lakefiles and manifests of the packages under the root's .lake/packages
#     (which the proofs package shares with the app) against scripts/dependency-pins.txt, before
#     any `lake` run, since Lake runs a package's lakefile when it loads the workspace;
#  1. checker: builds the checker (lake exe ideil-proofs-check, proofs/ProofsCheck.lean and
#     proofs/ProofsCheck/, which import only Lean's own modules, so this build runs no code of
#     IDEiL's modules) before anything of IDEiL is built, copies it out of the repository into a
#     scratch directory and records its SHA-256;
#  2. scan: the source scan before the build (--scan): every source of the modules the program
#     roots and the theorems import (the dependencies' included), read with the toolchain's own
#     parser and held to the closed lists of proofs/ProofsCheck/Parse.lean; a source outside them
#     must be pinned whole (ProofsCheck.Pins.metaFiles), and the others are held to the
#     initializer form, the counts of ProofsCheck.Pins.metaSites and the C symbols;
#  3. build: the theorems (warnings as errors), the roots of every program and the planted faults;
#  4. selftest: the check's self-test on the planted faults (tests/fixtures/proofs/);
#  5. check: the verdict (--out): the axioms, docstrings and sources of the theorems, the compiled
#     code of every program root's imports, the rules of the caches' state on the GUI's two builds
#     and the C sources (lake exe ideil-proofs-check), then the generated files compared with the
#     committed ones (manual/Manual/ProvedProperties.lean, manual/proved.tsv,
#     manual/proved-subjects.tsv). The verdict process imports the modules' data only: it loads no
#     extension and runs no initializer, so no code of the modules it judges runs in it. The
#     script takes the stage's exit status and the fault count from that process alone;
#  6. recheck: the second checker on every constant of the theorems (their names from --names,
#     exported with everything they use by the toolchain's leanexport, judged by con-leche under the
#     editor's rule: `ideil-engine --check-export`), and on the planted Clean (accepted) and
#     SkipKernel (rejected). The engine is IDEiL's own program, so it runs only after the verdict
#     and the comparison are done.
# Before steps 4, 5 and 6 the checker's copy is checked against its recorded SHA-256. The whole
# script is read before it runs (one function, called at the end), so a change of this file while
# it runs changes nothing of this run.
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   build, check, and write the three generated files
#   bash scripts/proofs-check.sh --dependency-pins   print the lines of scripts/dependency-pins.txt
#                                           for the package folders as they are
# The first `lake` run of the proofs package and the engine's build run with -R, so Lake
# elaborates the (pinned) lakefiles again instead of loading a configuration it saved before.
# Toolchain: the pinned one, from scripts/env.sh, by full path (lake, leanexport and nm's input in
# $IDEIL_SUITE_TOOLCHAIN_DIR): elan's proxies are never called, so nothing is downloaded, and the
# script fails when env.sh fails. Environment: LAKE overrides the lake. Writes proofs/.lake, the
# root's .lake and a scratch directory (mktemp); --update also writes the three generated files.
# Exit status: 0 when the gate passes, 1 on a missing toolchain, a dependency file that differs
# from its pin, a failed build, scan, re-check, check, self-test or a stale generated file, 2 on a
# bad option.
# Shell, not Lean: it orders the builds and processes of a second Lake package and compares files;
# the checking itself is the Lean program proofs/ProofsCheck.lean.
set -u

# step NAME CMD...: runs CMD in proofs/, prints its output's last lines, and exits 1 when it fails.
step() {
  local name=$1; shift
  echo "-- $name"
  if ! (cd "$root/proofs" && "$@") >"$scratch/$name.log" 2>&1; then
    tail -n 40 "$scratch/$name.log"
    echo "proofs: FAIL ($name)"
    exit 1
  fi
  tail -n 8 "$scratch/$name.log"
}

# modules DIR: the module names of the .lean files under proofs/DIR, one per line, sorted.
modules() {
  (cd "$root/proofs" && find "$1" -name '*.lean') | sed 's/\.lean$//; s|/|.|g' | sort
}

# checked: fails unless the checker's copy still has the SHA-256 recorded when it was built.
checked() {
  if [ "$(shasum -a 256 "$scratch/bin/ideil-proofs-check" | cut -d' ' -f1)" != "$sum" ]; then
    echo "proofs: FAIL (the checker's copy changed after it was built)"
    exit 1
  fi
}

# verdict ARGS...: the checker's copy, run in proofs/ with the package's search path, given the
# toolchain runtime's symbols.
verdict() {
  checked
  (cd "$root/proofs" && LEAN_PATH="$lp" LEAN_SRC_PATH="$lsp" \
    "$scratch/bin/ideil-proofs-check" --runtime-symbols "$scratch/runtime-symbols.txt" "$@")
}

# recheck NAME MODULE...: the constants MODULE... declare, exported with everything they use by
# the toolchain's leanexport (a panic of the exporter fails the step), judged by con-leche under
# the editor's rule; the verdict line in $scratch/NAME.verdict, the engine's exit code returned (0
# accepted, 1 rejected, 2 declined, 3 no answer or an error, 4 a timeout; 9 when no export was
# made).
recheck() {
  local name=$1; shift
  verdict --names "$@" >"$scratch/$name.names" 2>"$scratch/$name.names.err" \
    || { cat "$scratch/$name.names.err"; return 9; }
  # shellcheck disable=SC2046
  (cd "$root/proofs" && LEAN_SYSROOT="$tc" LEAN_PATH="$lp" "$tc/bin/leanexport" "$@" -- \
      $(cat "$scratch/$name.names")) >"$scratch/$name.ndjson" 2>"$scratch/$name.export.err" \
    || { tail -n 20 "$scratch/$name.export.err"; return 9; }
  if grep -q "PANIC" "$scratch/$name.export.err"; then
    head -n 5 "$scratch/$name.export.err"; return 9
  fi
  "$engine" --check-export "$scratch/$name.ndjson" "$scratch/$name.names" \
    >"$scratch/$name.verdict" 2>&1
  local rc=$?
  rm -f "$scratch/$name.ndjson"
  return $rc
}

# dependency_files: every lakefile and manifest of a package folder under the root's
# .lake/packages, one path from the root a line, sorted.
dependency_files() {
  (cd "$root" && for f in .lake/packages/*/lakefile.lean .lake/packages/*/lakefile.toml \
      .lake/packages/*/lake-manifest.json; do [ -e "$f" ] && printf '%s\n' "$f"; done) | sort
}

# dependencies_pinned: fails unless every file of dependency_files is listed in
# scripts/dependency-pins.txt with its SHA-256 and every listed file exists with that digest.
dependencies_pinned() {
  local pins="$root/scripts/dependency-pins.txt" f want got bad=0
  while read -r want f; do
    case "$want" in ''|'#'*) continue ;; esac
    got="$(cd "$root" && shasum -a 256 "$f" 2>/dev/null | cut -d' ' -f1)"
    if [ "$got" != "$want" ]; then
      echo "proofs: $f is not the file pinned in scripts/dependency-pins.txt"; bad=1
    fi
  done <"$pins"
  while read -r f; do
    grep -q "  $f\$" "$pins" || { echo "proofs: $f is not pinned in scripts/dependency-pins.txt"; bad=1; }
  done < <(dependency_files)
  [ $bad = 0 ] || { echo "proofs: FAIL (dependencies)"; exit 1; }
  echo "-- dependencies: $(dependency_files | wc -l | tr -d ' ') configuration files as pinned"
}

# main ARGS...: the gate's steps in order (see the header); the helpers below read the globals it
# sets (root, lake, tc, engine, scratch, sum, lp, lsp).
main() {
  local update=0 a
  root="$(cd "$(dirname "$0")/.." && pwd)"
  # shellcheck source=env.sh
  source "$root/scripts/env.sh" || { echo "proofs: FAIL (the pinned toolchain is missing)"; exit 1; }
  lake="${LAKE:-$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake}"
  tc="$IDEIL_SUITE_TOOLCHAIN_DIR"
  engine="$root/.lake/build/bin/ideil-engine"
  for a in "$@"; do
    case "$a" in
      --update) update=1 ;;
      --dependency-pins)
        dependency_files | while read -r f; do (cd "$root" && shasum -a 256 "$f"); done
        exit 0 ;;
      -h|--help) sed -n '4,48p' "$0"; exit 0 ;;
      *) echo "usage: $0 [--update | --dependency-pins]" >&2; exit 2 ;;
    esac
  done
  dependencies_pinned
  scratch="$(mktemp -d /tmp/ideil-proofs.XXXXXX)"
  trap 'rm -rf "$scratch"' EXIT
  local chapter=manual/Manual/ProvedProperties.lean
  local index=manual/proved.tsv
  local subjects=manual/proved-subjects.tsv

  # 1. the checker, before anything of IDEiL is built
  step checker "$lake" -R build --wfail ideil-proofs-check
  mkdir -p "$scratch/bin"
  cp "$root/proofs/.lake/build/bin/ideil-proofs-check" "$scratch/bin/ideil-proofs-check"
  chmod 500 "$scratch/bin/ideil-proofs-check"
  sum="$(shasum -a 256 "$scratch/bin/ideil-proofs-check" | cut -d' ' -f1)"
  nm -gjU "$tc/lib/lean/libleanshared.dylib" >"$scratch/runtime-symbols.txt" \
    || { echo "proofs: FAIL (cannot list the runtime's symbols)"; exit 1; }
  lp="$(cd "$root/proofs" && "$lake" env printenv LEAN_PATH)" || exit 1
  lsp="$(cd "$root/proofs" && "$lake" env printenv LEAN_SRC_PATH)" || exit 1

  # 2. the source scan, before anything of IDEiL is built
  # shellcheck disable=SC2046
  step scan verdict --scan ProductMain Main EngineProductMain EngineTestMain IdeilGui.ProductMain \
    IdeilGui.Main $(modules IdeilProofs)

  # 3. the build: the theorems, the roots of every program (their imports are what step 5 reads)
  step build "$lake" build --wfail IdeilProofs
  step programs "$lake" build +IdeilGui.ProductMain +IdeilGui.Main +ProductMain +Main \
    +EngineProductMain +EngineTestMain
  if [ $update = 0 ]; then
    # the planted faults carry a `sorry` on purpose: built without --wfail
    step planted "$lake" build ProofsPlanted
    # 4. the self-test
    step selftest verdict --selftest
  fi

  # 5. the verdict, and the comparison of the files it generates
  step check verdict --out "$scratch/out"
  if [ $update = 1 ]; then
    cp "$scratch/out/ProvedProperties.lean" "$root/$chapter"
    cp "$scratch/out/proved.tsv" "$root/$index"
    cp "$scratch/out/proved-subjects.tsv" "$root/$subjects"
    echo "proofs: wrote $chapter, $index and $subjects"
    exit 0
  fi
  local stale=0 f
  for f in "$chapter" "$index" "$subjects"; do
    if ! diff -u "$root/$f" "$scratch/out/$(basename "$f")" >"$scratch/diff.txt" 2>&1; then
      head -n 40 "$scratch/diff.txt"
      echo "proofs: $f is stale; run bash scripts/proofs-check.sh --update"
      stale=1
    fi
  done
  [ $stale = 0 ] || { echo "proofs: FAIL (stale generated files)"; exit 1; }

  # 6. the second checker (the engine is IDEiL's own program: it runs after the verdict)
  echo "-- engine"
  (cd "$root" && "$lake" -R build ideil-engine) >"$scratch/engine.log" 2>&1 \
    || { tail -n 40 "$scratch/engine.log"; echo "proofs: FAIL (engine)"; exit 1; }
  echo "-- recheck"
  # shellcheck disable=SC2046
  recheck recheck $(modules IdeilProofs) || {
    cat "$scratch/recheck.verdict" 2>/dev/null; echo "proofs: FAIL (recheck)"; exit 1; }
  cat "$scratch/recheck.verdict"
  echo "-- recheck-clean"
  recheck recheck-clean ProofsPlanted.Clean || {
    cat "$scratch/recheck-clean.verdict" 2>/dev/null; echo "proofs: FAIL (recheck-clean)"; exit 1; }
  cat "$scratch/recheck-clean.verdict"
  echo "-- recheck-refuses"
  local rc
  recheck recheck-refuses ProofsPlanted.SkipKernel; rc=$?
  if [ $rc -ne 1 ] || ! grep -q "^con-leche: rejected: " "$scratch/recheck-refuses.verdict"; then
    cat "$scratch/recheck-refuses.verdict" 2>/dev/null
    echo "proofs: FAIL (recheck-refuses: ProofsPlanted.SkipKernel was not rejected, exit $rc)"
    exit 1
  fi
  echo "rejected ProofsPlanted.SkipKernel: $(head -1 "$scratch/recheck-refuses.verdict")"
  echo "proofs: PASS"
}

main "$@"
exit
