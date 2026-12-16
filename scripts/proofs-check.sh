#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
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
#  2.-4. the proofs stage (rl_proofs_stage of scripts/release-lib.sh, which the release runs too):
#     the generated files of the verdict compared with the committed ones
#     (manual/Manual/ProvedProperties.lean, manual/proved.tsv, manual/proved-subjects.tsv,
#     manual/proved-chapter.json); the
#     self-test (scripts/sealed-build.sh selftest): the planted faults of tests/fixtures/proofs
#     built in a copy of the sealed directory (their metaprograms never run in it) and judged, and
#     the second checker on the planted Clean (accepted) and SkipKernel (rejected); the second
#     checker (scripts/sealed-build.sh recheck): every constant of the theorems exported from the
#     sealed .olean files and judged by con-leche under the editor's rule with the sealed
#     ideil-engine.
# The sealed build names its directory and digest in a result file this script makes (never in
# its output); the directory is removed at the end only by the bounded removal of
# scripts/release-lib.sh (directly under the sealed root, named seal.XXXXXX, with the sealed
# build's marker, no symbolic link followed).
#   bash scripts/proofs-check.sh            the gate
#   bash scripts/proofs-check.sh --update   the sealed build, then write the four generated files
#   bash scripts/proofs-check.sh --keep     keep the sealed directory (its path is printed)
#   bash scripts/proofs-check.sh --render SITE --identity ID --tree TREE   the gate, then the manual SITE's Proved Properties
#                                           chapter written from the verdict (scripts/proved-pages.py
#                                           install --origin site: phase A's chapter folder removed;
#                                           scripts/docs-publish.sh runs it on the published copy)
#   bash scripts/proofs-check.sh --dependency-pins   print the lines of scripts/dependency-pins.txt
#                                           for this checkout's package folders as they are
# Environment: IDEIL_SEALED_ROOT, the folder the sealed directories are made in (default
# `$(getconf DARWIN_USER_TEMP_DIR)ideil-sealed`; never inside this checkout; owned by this account
# and writable by nobody else). The pinned toolchain must be installed where
# scripts/env.sh finds it (which fails closed) and be the one the sealed build takes from the
# account's elan folder.
# Exit status: 0 when the gate passes, 1 on a missing toolchain, a failed step or a stale generated
# file, 2 on a bad option.
# Shell, not Lean: it orders the sealed build, the self-test and the second check and compares
# files; the checking itself is the Lean program proofs/ProofsCheck.lean.
set -u

# drop_sealed: the EXIT trap: the sealed directory removed by the bounded removal (removal_root,
# removal_dir), or a line saying it was not.
drop_sealed() {
  rl_bounded_remove "$removal_root" "$removal_dir" || echo "proofs: the sealed directory was not removed"
}

# main ARGS...: the gate's steps in order (see the header); called on the last line together with
# `exit`, so an edit of this file while it runs changes nothing.
main() {
  local update=0 keep=0 a root sealroot res S digest rc f render="" next="" identity="" tree=""
  root="$(cd "$(/usr/bin/dirname "$0")/.." && pwd -P)"
  for a in "$@"; do
    if [ "$next" = render ]; then render="$a"; next=""; continue; fi
    if [ "$next" = identity ]; then identity="$a"; next=""; continue; fi
    if [ "$next" = tree ]; then tree="$a"; next=""; continue; fi
    case "$a" in
      --update) update=1 ;;
      --render) next=render ;;
      --identity) next=identity ;;
      --tree) next=tree ;;
      --keep) keep=1 ;;
      --dependency-pins)
        (cd "$root" && for f in .lake/packages/*/lakefile.lean .lake/packages/*/lakefile.toml \
            .lake/packages/*/lake-manifest.json; do [ -e "$f" ] && /usr/bin/shasum -a 256 "$f"; done) | /usr/bin/sort -k2
        # the line of PILean's audit program is kept as it is: this script runs no program of a package
        /usr/bin/grep '^audit-identity ' "$root/scripts/dependency-pins.txt"
        exit 0 ;;
      -h|--help) /usr/bin/sed -n '4,44p' "$0"; exit 0 ;;
      *) echo "usage: $0 [--update] [--keep] [--render SITE --identity ID --tree TREE] | --dependency-pins" >&2; exit 2 ;;
    esac
  done
  [ "$next" = "" ] || { echo "usage: $0 [--update] [--keep] [--render SITE --identity ID --tree TREE] | --dependency-pins" >&2; exit 2; }
  if [ -n "$render" ]; then
    [ -n "$identity" ] && [ -n "$tree" ] || { echo "proofs: --render needs --identity and --tree"; exit 2; }
    [ -f "$render/index.html" ] || { echo "proofs: FAIL (no manual at $render)"; exit 1; }
    render="$(cd "$render" && pwd -P)"
  fi
  # shellcheck source=release-lib.sh
  source "$root/scripts/release-lib.sh"
  sealroot="$(rl_root_ok "${IDEIL_SEALED_ROOT:-$(rl_user_tmp)/ideil-sealed}")" \
    || { echo "proofs: FAIL ($sealroot)"; exit 1; }
  # the suites' toolchain (scripts/env.sh, which fails closed and calls no elan proxy) must be the one
  # the sealed build takes (the account's elan folder): a variable that names another is refused
  # shellcheck source=env.sh
  source "$root/scripts/env.sh" || { echo "proofs: FAIL (the pinned toolchain is missing)"; exit 1; }
  # 1. the sealed build; its directory and digest come only from the result file
  res="$(rl_result_new)" || { echo "proofs: FAIL (no result file)"; exit 1; }
  /bin/bash "$root/scripts/sealed-build.sh" build --root "$sealroot" --result "$res"; rc=$?
  S="$(rl_result_get "$res" directory)"; digest="$(rl_result_get "$res" digest)"
  local tc; tc="$(rl_result_get "$res" toolchain)"
  [ "$(rl_result_get "$res" result)" = PASS ] || rc=1
  rl_result_drop "$res"
  if [ -n "$tc" ] && [ "$tc" != "$(cd "$IDEIL_SUITE_TOOLCHAIN_DIR" && pwd -P)" ]; then
    echo "proofs: FAIL (the sealed build's toolchain $tc is not the suites' $IDEIL_SUITE_TOOLCHAIN_DIR)"
    rc=1
  fi
  if [ "$keep" = 0 ] && [ -n "$S" ]; then
    removal_root="$sealroot"; removal_dir="$S"
    trap drop_sealed EXIT
  fi
  if [ "$rc" != 0 ] || [ -z "$digest" ]; then
    echo "proofs: FAIL (the sealed build; its directory and logs: ${S:-none})"; exit 1
  fi
  if [ "$update" = 1 ]; then
    for f in "${rl_generated[@]}"; do
      /bin/cp "$S/out/$(/usr/bin/basename "$f")" "$root/$f" && /bin/chmod 0644 "$root/$f"
    done
    echo "proofs: wrote ${rl_generated[*]}"
    exit 0
  fi
  # 2.-4. the proofs stage, shared with the release
  rl_proofs_stage "$root" "$S" "$root/scripts" || exit 1
  if [ -n "$render" ]; then
    /usr/bin/python3 -I -S "$root/scripts/proved-pages.py" install "$render" "$S/out/proved-chapter.json" \
      --origin site --tree "$tree" --identity "$identity" \
      && /usr/bin/python3 -I -S "$root/scripts/proved-pages.py" same "$render" "$S/out/proved-chapter.json" \
      --origin site --tree "$tree" --identity "$identity" \
      || { echo "proofs: FAIL (the chapter of $render)"; exit 1; }
  fi
  [ "$keep" = 1 ] && echo "proofs: kept the sealed directory $S (seal $digest)"
  echo "proofs: PASS (sealed $digest)"
}

main "$@"; exit $?  # one line: bash has read the exit before main runs
