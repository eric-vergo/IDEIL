#!/usr/bin/env bash
# Engine acceptance tests: runs `ideil-engine` in both engine modes against
# tests/engine/fixtures, diffs against *.expected (whitespace-normalised) and
# diffs embedded vs external output directly.
#
#   tests/engine/run.sh            # run (builds ideil-engine first)
#   tests/engine/run.sh --update   # regenerate *.expected from the embedded engine
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$root" || exit 1
# shellcheck source=/dev/null
source scripts/env.sh

update=0
[ "${1:-}" = "--update" ] && update=1

lake build ideil-engine >/dev/null 2>&1 || { echo "build failed"; lake build ideil-engine; exit 1; }
bin="$root/.lake/build/bin/ideil-engine"
fx="$here/fixtures"
out="$root/.lake/engine-test-out"
rm -rf "$out"; mkdir -p "$out"

pass=0; fail=0
norm() { sed -e 's/[[:space:]]\+/ /g' -e 's/^ //' -e 's/ $//' "$1" | sed -e '/^$/d'; }
check() { # name expected actual
  if diff <(norm "$2") <(norm "$3") >"$out/diff.tmp" 2>&1; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "FAIL $1"; sed 's/^/    /' "$out/diff.tmp"
  fi
}

run_one() { # engine kind(diags|goals) pos file outfile
  local e=$1 kind=$2 pos=$3 f=$4 o=$5 rc
  if [ "$kind" = diags ]; then
    "$bin" --engine "$e" --timeout 60000 --diags "$f" >"$o" 2>"$o.err"; rc=$?
  else
    "$bin" --engine "$e" --timeout 60000 --goals "$pos" "$f" >"$o" 2>"$o.err"; rc=$?
  fi
  if [ $rc -ne 0 ]; then
    fail=$((fail+1)); echo "FAIL $(basename "$o"): exit $rc"; sed 's/^/    /' "$o.err"
  fi
}

for f in "$fx"/*.lean; do
  b="$(basename "$f" .lean)"
  # diagnostics
  for e in embedded external; do
    run_one "$e" diags "" "$f" "$out/$b.diags.$e"
  done
  if [ $update = 1 ]; then cp "$out/$b.diags.embedded" "$fx/$b.diags.expected"; fi
  for e in embedded external; do
    check "$b.diags [$e]" "$fx/$b.diags.expected" "$out/$b.diags.$e"
  done
  check "$b.diags [embedded vs external]" "$out/$b.diags.embedded" "$out/$b.diags.external"
  # goals: one expected file per queried position, named <b>.goals.<L>_<C>.expected
  for g in "$fx/$b".goals.*.expected; do
    [ -e "$g" ] || continue
    tag="${g#"$fx/$b".goals.}"; tag="${tag%.expected}"
    pos="${tag/_/:}"
    for e in embedded external; do
      run_one "$e" goals "$pos" "$f" "$out/$b.goals.$tag.$e"
    done
    if [ $update = 1 ]; then cp "$out/$b.goals.$tag.embedded" "$g"; fi
    for e in embedded external; do
      check "$b.goals@$pos [$e]" "$g" "$out/$b.goals.$tag.$e"
    done
    check "$b.goals@$pos [embedded vs external]" "$out/$b.goals.$tag.embedded" "$out/$b.goals.$tag.external"
  done
done

# WP-E1: editor-feature modes are embedded-only (the external engine prints
# `unavailable`); one expected file per mode and position,
# <b>.<mode>.<L>_<C>.expected, compared against the embedded engine only.
feature_flag() { # mode -> ideil-engine flag
  case "$1" in
    hover) echo --hover ;;
    goals2) echo --goals-structured ;;
    *) echo "" ;;
  esac
}
for mode in hover goals2; do
  flag="$(feature_flag "$mode")"
  for g in "$fx"/*."$mode".*.expected; do
    [ -e "$g" ] || continue
    name="$(basename "$g" .expected)"; b="${name%%."$mode".*}"; tag="${name#"$b.$mode".}"
    pos="${tag/_/:}"; o="$out/$b.$mode.$tag.embedded"
    "$bin" --engine embedded --timeout 60000 "$flag" "$pos" "$fx/$b.lean" >"$o" 2>"$o.err"; rc=$?
    if [ $rc -ne 0 ]; then
      fail=$((fail+1)); echo "FAIL $b.$mode@$pos: exit $rc"; sed 's/^/    /' "$o.err"; continue
    fi
    if [ $update = 1 ]; then cp "$o" "$g"; fi
    check "$b.$mode@$pos [embedded]" "$g" "$o"
  done
done
"$bin" --engine external --hover 3:5 "$fx/ok.lean" >"$out/external-hover.out" 2>"$out/external-hover.err"; rc=$?
if [ $rc -eq 0 ] && [ "$(cat "$out/external-hover.out")" = "unavailable" ]; then
  pass=$((pass+1))
else
  fail=$((fail+1)); echo "FAIL external --hover prints unavailable: exit $rc"
  sed 's/^/    /' "$out/external-hover.out" "$out/external-hover.err"
fi

# edit / header change / restart sequence (both engines must agree)
for sc in "$fx"/*.scenario.expected; do
  [ -e "$sc" ] || continue
  b="$(basename "$sc" .scenario.expected)"
  for e in embedded external; do
    "$bin" --engine "$e" --scenario "$fx/$b.lean" >"$out/$b.scenario.$e" 2>"$out/$b.scenario.$e.err" \
      || { fail=$((fail+1)); echo "FAIL $b.scenario [$e]: exit $?"; sed 's/^/    /' "$out/$b.scenario.$e.err"; }
  done
  if [ $update = 1 ]; then cp "$out/$b.scenario.embedded" "$sc"; fi
  for e in embedded external; do check "$b.scenario [$e]" "$sc" "$out/$b.scenario.$e"; done
done

# a server that dies immediately must surface as exit 2 with a lastError
fake="$out/fakebin"; mkdir -p "$fake"
printf '#!/bin/sh\necho "simulated crash" >&2\nexit 3\n' >"$fake/lean"; chmod +x "$fake/lean"
PATH="$fake:$PATH" "$bin" --engine external --timeout 5000 --diags "$fx/ok.lean" >"$out/crash.out" 2>"$out/crash.err"
rc=$?
if [ $rc -eq 2 ] && grep -q "lean --server exited" "$out/crash.err"; then
  pass=$((pass+1))
else
  fail=$((fail+1)); echo "FAIL dead-server handling: exit $rc"; sed 's/^/    /' "$out/crash.err"
fi

# WP-05: imports of a Lake package resolve in both engines (tests/fixtures/lakeproj).
# `lake build` exits 1 there on purpose (Lakeproj/Bad.lean), but A and B get built.
proj="$root/tests/fixtures/lakeproj"
(cd "$proj" && lake build >"$out/lakeproj-build.log" 2>&1)
expect_proj() { # name expected-substring-or-empty actual-file
  if { [ -z "$2" ] && [ ! -s "$3" ]; } || { [ -n "$2" ] && grep -qF -- "$2" "$3"; }; then
    pass=$((pass+1))
  else
    fail=$((fail+1)); echo "FAIL $1 (want ${2:-no output})"; sed 's/^/    /' "$3" "$3.err" 2>/dev/null
  fi
}
for e in embedded external; do
  run_one "$e" diags "" "$proj/Lakeproj/B.lean" "$out/lakeproj-B.diags.$e"
  expect_proj "lakeproj B.diags [$e]" "" "$out/lakeproj-B.diags.$e"
  run_one "$e" goals "8:3" "$proj/Lakeproj/B.lean" "$out/lakeproj-B.goals.$e"
  expect_proj "lakeproj B.goals@8:3 [$e]" "⊢ m + m = 2 * m" "$out/lakeproj-B.goals.$e"
  run_one "$e" diags "" "$proj/Lakeproj/Bad.lean" "$out/lakeproj-Bad.diags.$e"
  expect_proj "lakeproj Bad.diags [$e]" "6:9-6:20 error: Unknown identifier" "$out/lakeproj-Bad.diags.$e"
done
# control: the same file outside the package cannot import Lakeproj.A
mkdir -p "$out/noproj"; cp "$proj/Lakeproj/B.lean" "$out/noproj/B.lean"
"$bin" --engine embedded --timeout 60000 --diags "$out/noproj/B.lean" >"$out/noproj.diags" 2>&1
expect_proj "B.lean outside the package [embedded]" "error" "$out/noproj.diags"

echo "engine tests: $pass passed, $fail failed"
[ $fail -eq 0 ]
