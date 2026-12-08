#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The feature-coverage gate. Builds `ideil-features` (LeanTests/FeatureDump.lean: the
# command registry `Command.all`, the macOS menu bar + the terminal's menu tree, `KeyMap.table` +
# `KeyMap.chords`, the UI config keys), then scripts/feature-coverage.py checks docs/FEATURES.md
# against it (and against the `IDEIL_*` variables grepped from the sources): every registered
# feature has a row, no row names a feature that is gone, every test a row names exists and, in the
# gui script column, is run by a runner (scripts/qa.sh, scripts/accept.sh, scripts/gate.sh or a
# script they run). The checker's self-test runs first.
#   scripts/feature-coverage.sh            check (exit 1 on any error), print the counts
#   scripts/feature-coverage.sh --missing  skeleton rows for unregistered features
#   scripts/feature-coverage.sh --suggest  heuristic rows for every feature (bootstrap; review)
# Environment: LAKE (default "${ELAN_HOME:-$HOME/.elan}/bin/lake", else `lake` from PATH).
# Exit status: 0 when the matrix agrees, 1 on a failed build or dump or any error found.
# Shell, not Lean: it builds the dump with lake and hands it to scripts/feature-coverage.py, which
# does the text processing of the Markdown matrix.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/home-isolate.sh"  # HOME is a scratch directory
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
lake="${LAKE:-$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake}"  # the pinned toolchain's own (scripts/env.sh)
"$lake" build --wfail ideil-features >/dev/null 2>&1 || { "$lake" build --wfail ideil-features 2>&1 | tail -20; echo "feature-coverage: FAIL (build)"; exit 1; }
dump="$(mktemp "${TMPDIR:-/tmp}"/ideil-features.XXXXXX)"
trap 'rm -f "$dump"; ideil_home_done' EXIT
./.lake/build/bin/ideil-features >"$dump" || { echo "feature-coverage: FAIL (dump)"; exit 1; }
# the rules' self-test first (a cited test that no runner runs must be refused), then the check
python3 -I scripts/feature-coverage.py --selftest >/dev/null || { python3 -I scripts/feature-coverage.py --selftest; echo "feature-coverage: FAIL (selftest)"; exit 1; }
python3 -I scripts/feature-coverage.py --dump "$dump" "$@"
