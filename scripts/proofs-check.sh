#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The proofs gate (stage `proofs` of scripts/qa.sh, the gate's `proofs` step). It never reads this
# checkout's build folders: the check runs in a sealed build (scripts/sealed-build.sh build), a new
# private directory with only the tracked sources of the walked libraries as they are on disk, the
# dependencies at their pinned revisions from their git objects, and the toolchain, run with a clean
# environment. In this order:
#  1. the sealed build: the dependencies' lakefiles and manifests against
#     scripts/dependency-pins.txt; the checker (it imports only Lean) built first and copied out
#     with its SHA-256; the source files Lake builds each walked module from, and the source scan;
#     the theorems, the program roots and the product executables built; their link inputs checked;
#     the verdict (axioms, docstrings, sources, compiled code, the rules of the caches' state, the C
#     sources) on the sealed .olean files; the seal manifest; the directory made read-only;
#  2. the generated files of the verdict compared with the committed ones
#     (manual/Manual/ProvedProperties.lean, manual/proved.tsv, manual/proved-subjects.tsv);
#  3. the self-test (scripts/sealed-build.sh selftest): the planted faults of tests/fixtures/proofs
#     built in a copy of the sealed directory (their metaprograms never run in it) and judged, and
#     the second checker on the planted Clean (accepted) and SkipKernel (rejected);
#  4. the second checker (scripts/sealed-build.sh recheck): every constant of the theorems exported
#     from the sealed .olean files and judged by con-leche under the editor's rule with the sealed
#     ideil-engine.
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   the sealed build, then write the three generated files
#   bash scripts/proofs-check.sh --keep     keep the sealed directory (its path is printed)
#   bash scripts/proofs-check.sh --dependency-pins   print the lines of scripts/dependency-pins.txt
#                                           for this checkout's package folders as they are
# Environment: IDEIL_SEALED_ROOT, the folder the sealed directories are made in (default
# /tmp/ideil-sealed; never inside this checkout). The pinned toolchain must be installed where
# scripts/env.sh finds it (which fails closed) and be the one the sealed build takes from the
# account's elan folder.
# Exit status: 0 when the gate passes, 1 on a missing toolchain, a failed step or a stale generated
# file, 2 on a bad option.
# Shell, not Lean: it orders the sealed build, the self-test and the second check and compares
# files; the checking itself is the Lean program proofs/ProofsCheck.lean.
set -u

# main ARGS...: the gate's steps in order (see the header).
main() {
  local update=0 keep=0 a root sealroot out S digest rc
  root="$(cd "$(dirname "$0")/.." && pwd)"
  for a in "$@"; do
    case "$a" in
      --update) update=1 ;;
      --keep) keep=1 ;;
      --dependency-pins)
        (cd "$root" && for f in .lake/packages/*/lakefile.lean .lake/packages/*/lakefile.toml \
            .lake/packages/*/lake-manifest.json; do [ -e "$f" ] && shasum -a 256 "$f"; done) | sort -k2
        exit 0 ;;
      -h|--help) sed -n '4,35p' "$0"; exit 0 ;;
      *) echo "usage: $0 [--update] [--keep] | --dependency-pins" >&2; exit 2 ;;
    esac
  done
  sealroot="${IDEIL_SEALED_ROOT:-/tmp/ideil-sealed}"
  # the suites' toolchain (scripts/env.sh, which fails closed and calls no elan proxy) must be the one
  # the sealed build takes (the account's elan folder): a variable that names another is refused
  # shellcheck source=env.sh
  source "$root/scripts/env.sh" || { echo "proofs: FAIL (the pinned toolchain is missing)"; exit 1; }
  # 1. the sealed build
  out="$(mktemp /tmp/ideil-proofs-seal.XXXXXX)"
  bash "$root/scripts/sealed-build.sh" build --root "$sealroot" 2>&1 | tee "$out"
  rc=${PIPESTATUS[0]}
  S="$(sed -n 's/^sealed-build: directory //p' "$out" | tail -1)"
  local tc; tc="$(sed -n 's/^sealed-build: toolchain //p' "$out" | tail -1)"
  if [ -n "$tc" ] && [ "$tc" != "$(cd "$IDEIL_SUITE_TOOLCHAIN_DIR" && pwd -P)" ]; then
    echo "proofs: FAIL (the sealed build's toolchain $tc is not the suites' $IDEIL_SUITE_TOOLCHAIN_DIR)"
    rc=1
  fi
  digest="$(sed -n 's/^sealed-build: SEALED [^ ]* //p' "$out" | tail -1)"
  rm -f "$out"
  if [ "$rc" != 0 ] || [ -z "$digest" ]; then
    echo "proofs: FAIL (the sealed build; its directory and logs: ${S:-none})"; exit 1
  fi
  # shellcheck disable=SC2064
  [ "$keep" = 1 ] || trap "chmod -R u+w '$S' 2>/dev/null; rm -rf '$S'" EXIT
  local chapter=manual/Manual/ProvedProperties.lean index=manual/proved.tsv
  local subjects=manual/proved-subjects.tsv f stale=0
  if [ "$update" = 1 ]; then
    for f in "$chapter" "$index" "$subjects"; do cp "$S/out/$(basename "$f")" "$root/$f"; done
    echo "proofs: wrote $chapter, $index and $subjects"
    exit 0
  fi
  # 2. the generated files
  for f in "$chapter" "$index" "$subjects"; do
    if ! diff -u "$root/$f" "$S/out/$(basename "$f")" >/tmp/ideil-proofs-diff.$$ 2>&1; then
      head -n 40 /tmp/ideil-proofs-diff.$$
      echo "proofs: $f is stale; run bash scripts/proofs-check.sh --update"
      stale=1
    fi
  done
  rm -f /tmp/ideil-proofs-diff.$$
  [ $stale = 0 ] || { echo "proofs: FAIL (stale generated files)"; exit 1; }
  # 3. the self-test, in a copy of the sealed directory
  bash "$root/scripts/sealed-build.sh" selftest "$S" || { echo "proofs: FAIL (selftest)"; exit 1; }
  # 4. the second checker
  echo "-- recheck"
  # shellcheck disable=SC2046
  bash "$root/scripts/sealed-build.sh" recheck "$S" recheck \
    $(cd "$S/src/proofs" && find IdeilProofs -name '*.lean' | sed 's/\.lean$//; s|/|.|g' | sort) \
    || { echo "proofs: FAIL (recheck)"; exit 1; }
  [ "$keep" = 1 ] && echo "proofs: kept the sealed directory $S (seal $digest)"
  echo "proofs: PASS (sealed $digest)"
}

main "$@"
exit
