#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proofs gate (stage `proofs` of scripts/qa.sh): builds the theorems about IDEiL's code (the
# Lake package proofs/, warnings as errors), has the second checker check every constant the
# built modules declare (their names from `lake exe ideil-proofs-check --names`, exported with
# everything they use by the toolchain's `leanexport`, checked by con-leche under the editor's
# re-check rule: `ideil-engine --check-export`, which reads the export back first and takes an
# acceptance only with a count of every record written), runs the check's self-test on the
# planted faults (tests/fixtures/proofs/; the re-check must reject the one the kernel never checked
# and accept the clean one), then checks every
# declaration's axioms against the allow-list, every theorem's docstring and the sources for what
# the rule bans, every declaration of the GUI's two builds (IdeilGui.ProductMain and IdeilGui.Main,
# built here) against the rules of the caches' state (`ProofsCheck.guarded`: the reference, by its
# exact private name, used only as a read of the view's projections or a write by the interpreters
# `run` and `runGet` through IO's standard instances, its initializer exactly `IO.mkRef {}`, no
# other declaration that can hold a state, the operations plain data, the two theorems of the
# exact statement), the imports of every program root (built here) for compiled code outside the
# toolchain (a csimp rewrite, the form of a csimp lemma, an export) and for test modules, and the C
# sources for the reference's symbol (lake exe ideil-proofs-check), and compares the files it
# generates with the committed ones: the manual's chapter manual/Manual/ProvedProperties.lean, the index
# manual/proved.tsv that scripts/api-coverage.sh reads, and manual/proved-subjects.tsv (each
# theorem's IDEiL definitions), from which `lake exe ideil-reach check` checks that a shipped
# program runs what each theorem is about.
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   build, re-check, check, and write the three generated files
# Toolchain: the pinned one, from scripts/env.sh, by full path (lake and leanexport in
# $IDEIL_SUITE_TOOLCHAIN_DIR/bin; leanexport with LEAN_SYSROOT set to that folder, or it would start
# a `lean` from PATH): elan's proxies are never called, so nothing is downloaded, and the script
# fails when env.sh fails. The root's `ideil-engine` is built for the check. Environment: LAKE
# overrides the lake. Writes proofs/.lake, the root's .lake (the package requires IDEiL by path, so
# a stale IDEiL module is rebuilt there) and a scratch directory (mktemp); --update also writes the
# three generated files.
# Exit status: 0 when the gate passes, 1 on a missing toolchain, a failed build, re-check, check,
# self-test or a stale generated file, 2 on a bad option.
# Shell, not Lean: it chains lake builds of a second Lake package and compares files; the checking
# itself is the Lean program proofs/ProofsCheck.lean.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=env.sh
source "$root/scripts/env.sh" || { echo "proofs: FAIL (the pinned toolchain is missing)"; exit 1; }
lake="${LAKE:-$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake}"
tc="$IDEIL_SUITE_TOOLCHAIN_DIR"
engine="$root/.lake/build/bin/ideil-engine"
update=0
for a in "$@"; do
  case "$a" in
    --update) update=1 ;;
    -h|--help) sed -n '4,30p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--update]" >&2; exit 2 ;;
  esac
done
scratch="$(mktemp -d /tmp/ideil-proofs.XXXXXX)"
trap 'rm -rf "$scratch"' EXIT
chapter=manual/Manual/ProvedProperties.lean
index=manual/proved.tsv
subjects=manual/proved-subjects.tsv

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

# recheck NAME MODULE...: the constants MODULE... declare, exported with everything they use by
# the toolchain's leanexport (a panic of the exporter fails the step), judged by con-leche under the
# editor's rule; the verdict line in $scratch/NAME.verdict, the engine's exit code returned (0
# accepted, 1 rejected, 2 declined, 3 no answer or an error, 4 a timeout; 9 when no export was made).
recheck() {
  local name=$1; shift
  (cd "$root/proofs" && "$lake" exe ideil-proofs-check --names "$@") >"$scratch/$name.names" \
    2>"$scratch/$name.names.err" || { cat "$scratch/$name.names.err"; return 9; }
  local lp
  lp="$(cd "$root/proofs" && "$lake" env printenv LEAN_PATH)" || return 9
  # shellcheck disable=SC2046
  (cd "$root/proofs" && LEAN_SYSROOT="$tc" LEAN_PATH="$lp" "$tc/bin/leanexport" "$@" -- \
      $(cat "$scratch/$name.names")) >"$scratch/$name.ndjson" 2>"$scratch/$name.export.err" \
    || { tail -n 20 "$scratch/$name.export.err"; return 9; }
  if grep -q "PANIC" "$scratch/$name.export.err"; then
    head -n 5 "$scratch/$name.export.err"; return 9
  fi
  "$engine" --check-export "$scratch/$name.ndjson" "$scratch/$name.names" >"$scratch/$name.verdict" 2>&1
  local rc=$?
  rm -f "$scratch/$name.ndjson"
  return $rc
}

step build "$lake" build --wfail IdeilProofs ideil-proofs-check
# the roots of every program, product and test build, whose imports the check reads (the GUI's two
# against the rules of the guarded state, all for compiled code outside the toolchain)
step programs "$lake" build +IdeilGui.ProductMain +IdeilGui.Main +ProductMain +Main \
  +EngineProductMain +EngineTestMain
echo "-- engine"
(cd "$root" && "$lake" build ideil-engine) >"$scratch/engine.log" 2>&1 \
  || { tail -n 40 "$scratch/engine.log"; echo "proofs: FAIL (engine)"; exit 1; }
# the second checker checks every constant of the built modules with everything it uses
echo "-- recheck"
# shellcheck disable=SC2046
recheck recheck $(modules IdeilProofs) || {
  cat "$scratch/recheck.verdict" 2>/dev/null; echo "proofs: FAIL (recheck)"; exit 1; }
cat "$scratch/recheck.verdict"
if [ $update = 0 ]; then
  # the planted faults carry a `sorry` on purpose: built without --wfail
  step planted "$lake" build ProofsPlanted
  echo "-- recheck-clean"
  recheck recheck-clean ProofsPlanted.Clean || {
    cat "$scratch/recheck-clean.verdict" 2>/dev/null; echo "proofs: FAIL (recheck-clean)"; exit 1; }
  cat "$scratch/recheck-clean.verdict"
  echo "-- recheck-refuses"
  recheck recheck-refuses ProofsPlanted.SkipKernel; rc=$?
  if [ $rc -ne 1 ] || ! grep -q "^con-leche: rejected: " "$scratch/recheck-refuses.verdict"; then
    cat "$scratch/recheck-refuses.verdict" 2>/dev/null
    echo "proofs: FAIL (recheck-refuses: ProofsPlanted.SkipKernel was not rejected, exit $rc)"
    exit 1
  fi
  echo "rejected ProofsPlanted.SkipKernel: $(head -1 "$scratch/recheck-refuses.verdict")"
  step selftest "$lake" exe ideil-proofs-check --selftest
fi
step check "$lake" exe ideil-proofs-check --out "$scratch/out"
if [ $update = 1 ]; then
  cp "$scratch/out/ProvedProperties.lean" "$root/$chapter"
  cp "$scratch/out/proved.tsv" "$root/$index"
  cp "$scratch/out/proved-subjects.tsv" "$root/$subjects"
  echo "proofs: wrote $chapter, $index and $subjects"
  exit 0
fi
stale=0
for f in "$chapter" "$index" "$subjects"; do
  if ! diff -u "$root/$f" "$scratch/out/$(basename "$f")" >"$scratch/diff.txt" 2>&1; then
    head -n 40 "$scratch/diff.txt"
    echo "proofs: $f is stale; run bash scripts/proofs-check.sh --update"
    stale=1
  fi
done
[ $stale = 0 ] || { echo "proofs: FAIL (stale generated files)"; exit 1; }
echo "proofs: PASS"
