#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proofs gate (stage `proofs` of scripts/qa.sh): builds the theorems about IDEiL's code (the
# Lake package proofs/, warnings as errors, so no `sorry`), runs the check's self-test on the
# planted faults (tests/fixtures/proofs/), then checks every declaration's axioms against the
# allow-list and every theorem's docstring (lake exe ideil-proofs-check), and compares the files it
# generates with the committed ones: the manual's chapter manual/Manual/ProvedProperties.lean and
# the index manual/proved.tsv that scripts/api-coverage.sh reads.
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   build, check, and write the two generated files
# Environment: LAKE (default "${ELAN_HOME:-$HOME/.elan}/bin/lake"). Writes only proofs/.lake and a
# scratch directory (mktemp) unless --update, so several worktrees may run it at once.
# Exit status: 0 when the gate passes, 1 on a failed build, check, self-test or a stale generated
# file, 2 on a bad option.
# Shell, not Lean: it chains lake builds of a second Lake package and compares files; the checking
# itself is the Lean program proofs/ProofsCheck.lean.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
lake="${LAKE:-${ELAN_HOME:-$HOME/.elan}/bin/lake}"
update=0
for a in "$@"; do
  case "$a" in
    --update) update=1 ;;
    -h|--help) sed -n '4,15p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--update]" >&2; exit 2 ;;
  esac
done
scratch="$(mktemp -d /tmp/ideil-proofs.XXXXXX)"
trap 'rm -rf "$scratch"' EXIT
chapter=manual/Manual/ProvedProperties.lean
index=manual/proved.tsv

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

step build "$lake" build --wfail IdeilProofs ideil-proofs-check
if [ $update = 0 ]; then
  # the planted faults carry a `sorry` on purpose: built without --wfail
  step planted "$lake" build ProofsPlanted
  step selftest "$lake" exe ideil-proofs-check --selftest
fi
step check "$lake" exe ideil-proofs-check --out "$scratch/out"
if [ $update = 1 ]; then
  cp "$scratch/out/ProvedProperties.lean" "$root/$chapter"
  cp "$scratch/out/proved.tsv" "$root/$index"
  echo "proofs: wrote $chapter and $index"
  exit 0
fi
stale=0
for f in "$chapter" "$index"; do
  if ! diff -u "$root/$f" "$scratch/out/$(basename "$f")" >"$scratch/diff.txt" 2>&1; then
    head -n 40 "$scratch/diff.txt"
    echo "proofs: $f is stale; run bash scripts/proofs-check.sh --update"
    stale=1
  fi
done
[ $stale = 0 ] || { echo "proofs: FAIL (stale generated files)"; exit 1; }
echo "proofs: PASS"
