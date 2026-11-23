#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proofs gate (stage `proofs` of scripts/qa.sh): builds the theorems about IDEiL's code (the
# Lake package proofs/, warnings as errors), replays every built module through the kernel
# (`leanchecker`), runs the check's self-test on the planted faults (tests/fixtures/proofs/; the
# replay must refuse the one the kernel never checked and pass the clean one), then checks every
# declaration's axioms against the allow-list, every theorem's docstring and the sources for what
# the rule bans (lake exe ideil-proofs-check), and compares the files it generates with the
# committed ones: the manual's chapter manual/Manual/ProvedProperties.lean, the index
# manual/proved.tsv that scripts/api-coverage.sh reads, and manual/proved-subjects.tsv (each
# theorem's IDEiL definitions), from which `lake exe ideil-reach check` checks that a shipped
# program runs what each theorem is about.
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   build, replay, check, and write the three generated files
# Toolchain: the pinned one, from scripts/env.sh, by full path (lake and leanchecker in
# $IDEIL_SUITE_TOOLCHAIN_DIR/bin): elan's proxies are never called, so nothing is downloaded, and
# the script fails when env.sh fails. Environment: LAKE overrides the lake. Writes proofs/.lake,
# the root's .lake (the package requires IDEiL by path, so a stale IDEiL module is rebuilt there)
# and a scratch directory (mktemp); --update also writes the three generated files.
# Exit status: 0 when the gate passes, 1 on a missing toolchain, a failed build, replay, check,
# self-test or a stale generated file, 2 on a bad option.
# Shell, not Lean: it chains lake builds of a second Lake package and compares files; the checking
# itself is the Lean program proofs/ProofsCheck.lean.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=env.sh
source "$root/scripts/env.sh" || { echo "proofs: FAIL (the pinned toolchain is missing)"; exit 1; }
lake="${LAKE:-$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake}"
checker="$IDEIL_SUITE_TOOLCHAIN_DIR/bin/leanchecker"
update=0
for a in "$@"; do
  case "$a" in
    --update) update=1 ;;
    -h|--help) sed -n '4,20p' "$0"; exit 0 ;;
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

step build "$lake" build --wfail IdeilProofs ideil-proofs-check
# the kernel replays every declaration of the built modules (their imports are taken as checked)
# shellcheck disable=SC2046
step replay "$lake" env "$checker" $(modules IdeilProofs)
if [ $update = 0 ]; then
  # the planted faults carry a `sorry` on purpose: built without --wfail
  step planted "$lake" build ProofsPlanted
  step replay-clean "$lake" env "$checker" ProofsPlanted.Clean
  echo "-- replay-refuses"
  if (cd "$root/proofs" && "$lake" env "$checker" ProofsPlanted.SkipKernel) \
      >"$scratch/replay-refuses.log" 2>&1; then
    echo "proofs: FAIL (replay-refuses: the kernel replay passed ProofsPlanted.SkipKernel)"
    exit 1
  fi
  grep -q "declaration type mismatch" "$scratch/replay-refuses.log" || {
    tail -n 20 "$scratch/replay-refuses.log"
    echo "proofs: FAIL (replay-refuses: the replay failed for another reason)"; exit 1; }
  echo "refused ProofsPlanted.SkipKernel: $(grep -m1 'declaration type mismatch' "$scratch/replay-refuses.log")"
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
