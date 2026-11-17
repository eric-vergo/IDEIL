#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Kernel-check acceptance tests.
#
#   tests/kernel/run.sh
#
# 1. `ideil-engine --check` (con-leche) on the fixtures: ok accepts, sorry and
#    axiom are declined/rejected with the reason.
# 2. A hand-corrupted export (theorem `t` of ok.lean retyped as `False`) fed to
#    con-leche directly must not be accepted.
# 3. `ideil-engine --checker leanchecker --check` on ok.lean accepts.
# 4. `ideil-engine --kernel-check` (lean4lean replay) accepts ok.lean.
#    1, 3 and 4 also run with `--engine supervised` (`Engine.verify`/`kernelCheck` in the
#    worker).
# 5. `ideil-kernel-test`: lean4lean rejects a hand-built ill-typed declaration.
# Exit status: 0 when every check passed, 1 otherwise.
# Shell, not Lean: it is the suite runner around the built `ideil-engine` and `ideil-kernel-test`
# binaries and the external checkers.
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$root" || exit 1
# shellcheck source=/dev/null
source scripts/env.sh

# the shared-runtime worker too (ideil-engine-lib, ideil-engine-rt: the supervised engine's default)
lake build ideil-engine ideil-engine-lib ideil-engine-rt ideil-kernel-test >/dev/null 2>&1 \
  || { echo "build failed"; lake build ideil-engine ideil-engine-lib ideil-engine-rt ideil-kernel-test; exit 1; }
bin="$root/.lake/build/bin/ideil-engine"
fx="$root/tests/fixtures"
out="$root/.lake/kernel-test-out"
rm -rf "$out"; mkdir -p "$out"

pass=0; fail=0
# ok <name>, ko <name> [file]: ok counts and prints a passed check; ko counts a failure, prints it,
# and shows the optional file's lines indented.
ok() { pass=$((pass+1)); echo "PASS $1"; }
ko() { fail=$((fail+1)); echo "FAIL $1"; [ -n "${2:-}" ] && sed 's/^/    /' "$2"; }

# expect NAME FILE RC_REGEX OUTPUT_REGEX [extra args...]
expect() {
  local name=$1 f=$2 rcre=$3 re=$4; shift 4
  "$bin" "$@" --check "$f" >"$out/$name.out" 2>&1; local rc=$?
  echo "rc=$rc" >>"$out/$name.out"
  if [[ "$rc" =~ ^($rcre)$ ]] && grep -Eq "$re" "$out/$name.out"; then ok "$name"
  else ko "$name (rc=$rc)" "$out/$name.out"; fi
}

expect ok-accepted     "$fx/ok.lean"    0   'con-leche: accepted [1-9][0-9]* declarations'
expect sorry-declined  "$fx/sorry.lean" 2   'con-leche: declined: .*sorryAx'
expect axiom-not-acc   "$fx/axiom.lean" '1|2' 'con-leche: (declined|rejected): .*evil'
expect leanchecker-ok  "$fx/ok.lean"    0   'leanchecker: accepted' --checker leanchecker
# The same checks through `Engine.verify` in an `ideil-engine --serve` worker
expect ok-accepted-sup    "$fx/ok.lean"    0   'con-leche: accepted [1-9][0-9]* declarations' --engine supervised
expect sorry-declined-sup "$fx/sorry.lean" 2   'con-leche: declined: .*sorryAx' --engine supervised
expect leanchecker-ok-sup "$fx/ok.lean"    0   'leanchecker: accepted' --engine supervised --checker leanchecker

# corrupted export, straight to con-leche
"$bin" --export "$fx/ok.lean" >"$out/ok.ndjson" 2>"$out/export.err"
if python3 "$here/corrupt.py" "$out/ok.ndjson" "$out/bad.ndjson" t 2>"$out/corrupt.err"; then
  con-leche --verified --jobs=2 "$out/bad.ndjson" >"$out/bad.out" 2>&1; rc=$?
  echo "rc=$rc" >>"$out/bad.out"
  con-leche --verified --jobs=2 "$out/ok.ndjson" >"$out/good.out" 2>&1; rc0=$?
  if [ "$rc" -ne 0 ] && [ "$rc0" -eq 0 ]; then ok "corrupted-export-rejected ($(head -1 "$out/bad.out"))"
  else ko "corrupted-export-rejected (rc=$rc, clean rc=$rc0)" "$out/bad.out"; fi
else
  ko "corrupted-export-rejected (corrupt.py failed)" "$out/corrupt.err"
fi

# lean4lean route on a real file
"$bin" --kernel-check "$fx/ok.lean" >"$out/lean4lean.out" 2>&1; rc=$?
if [ "$rc" -eq 0 ] && grep -q 'kernel: lean4lean ✓ [1-9]' "$out/lean4lean.out"; then ok "lean4lean-route-ok"
else ko "lean4lean-route-ok (rc=$rc)" "$out/lean4lean.out"; fi
# `Engine.kernelCheck` in the worker (started with --skip-kernel-tc)
"$bin" --engine supervised --kernel-check "$fx/ok.lean" >"$out/lean4lean-sup.out" 2>&1; rc=$?
if [ "$rc" -eq 0 ] && grep -q 'kernel: lean4lean ✓ [1-9]' "$out/lean4lean-sup.out" \
   && [ "$(sed 's/ ([0-9]* commands.*//' "$out/lean4lean.out")" = "$(sed 's/ ([0-9]* commands.*//' "$out/lean4lean-sup.out")" ]; then
  ok "lean4lean-route-ok-sup"
else ko "lean4lean-route-ok-sup (rc=$rc)" "$out/lean4lean-sup.out"; fi

# lean4lean on hand-built declarations
if "$root/.lake/build/bin/ideil-kernel-test" >"$out/unit.out" 2>&1; then ok "kernel-unit ($(tail -1 "$out/unit.out"))"
else ko "kernel-unit" "$out/unit.out"; fi

echo "kernel tests: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
