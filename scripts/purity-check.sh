#!/usr/bin/env bash
# Copyright (c) 2026 Eric Vergo. All rights reserved.
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo
# Purity gate: how little of IDEiL is not Lean, and that what is not Lean is listed and documented.
# Exits 0 iff
#   1. every remaining use of the toolchain's runtime IO (IO.FS., IO.Process., Std.Internal) under
#      Ideil/ is on the allow list in docs/PURITY.md (between the purity-allow markers), with at
#      most the listed number of hits per file, and Ideil/Rt/ has none;
#   2. every C / Objective-C file (.c .h .m) under c/ and mac/ is under 100 lines and has a row in
#      the docs/PURITY.md ledger;
#   3. every C object of lakefile.lean (the c_objects rows) is built by cObj with -Werror;
#   4. the ledger covers every tracked non-Lean file and names each code file's top-level functions
#      exactly (scripts/purity-doc.py ledger);
#   5. every code file of the ledger has the Apache header, a purpose comment, and a comment on every
#      function (scripts/purity-doc.py check);
#   6. the checker's self-test passes (an undocumented file and an undocumented function are caught
#      in each language, an unlisted file by the ledger);
#   7. the manual's Non-Lean Surface chapter matches the ledger (scripts/purity-doc.py chapter --check).
# Prints the remaining call sites and every problem either way.
#   bash scripts/purity-check.sh
# Exit status: 0 when the gate passes, 1 on a violation or a missing allow list, 2 when the
# repository cannot be entered.
# Shell, not Lean: it greps the sources and the ledger and must run without building anything.
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
ledger=docs/PURITY.md
fail=0

hits="$(grep -rnE 'IO\.FS\.|IO\.Process\.|Std\.Internal' Ideil/ --include='*.lean' || true)"
echo "== runtime IO call sites under Ideil/"
if [ -n "$hits" ]; then echo "$hits"; else echo "(none)"; fi

# allow list rows: | `file` | count | ... |
allow="$(sed -n '/<!-- purity-allow:begin -->/,/<!-- purity-allow:end -->/p' "$ledger" \
  | grep -E '^\| `[^`]+` \| [0-9]+ \|' | sed -E 's/^\| `([^`]+)` \| ([0-9]+) \|.*/\1 \2/')"
[ -n "$allow" ] || { echo "FAIL: no allow list found in $ledger"; exit 1; }

echo "== per-file check"
files="$(printf '%s\n' "$hits" | sed -n 's/^\([^:]*\):.*/\1/p' | sort -u)"
for f in $files; do
  n="$(printf '%s\n' "$hits" | grep -c "^$f:")"
  max="$(printf '%s\n' "$allow" | awk -v f="$f" '$1 == f { print $2 }')"
  case "$f" in
    Ideil/Rt/*) echo "FAIL $f: $n hit(s); Ideil/Rt must not use runtime IO"; fail=1; continue ;;
  esac
  if [ -z "$max" ]; then
    echo "FAIL $f: $n hit(s), not on the allow list in $ledger"; fail=1
  elif [ "$n" -gt "$max" ]; then
    echo "FAIL $f: $n hit(s), allow list says at most $max"; fail=1
  else
    echo "ok   $f: $n (allowed $max)"
  fi
done

echo "== C ledger"
for c in c/*.c c/*.h c/*.m mac/*.c mac/*.h mac/*.m; do
  [ -f "$c" ] || continue
  lines="$(wc -l < "$c" | tr -d ' ')"
  if [ "$lines" -ge 100 ]; then echo "FAIL $c: $lines lines (limit: under 100)"; fail=1
  elif ! grep -qF "| \`$c\` | code |" "$ledger"; then echo "FAIL $c: no code row in $ledger"; fail=1
  else echo "ok   $c: $lines lines"; fi
done

# F-3 (QA8-320): every C / Objective-C object of the project is built with -Werror (a warning fails the build)
echo "== C warnings are errors"
# Round 6 B4: the objects are rows of `c_objects` tables, all compiled by the one `buildO` call in `cObj`;
# every `buildO`/`compileO` call in the lakefile must pass -Werror, and the tables must expand to `cObj`.
nb="$(grep -cE '\b(buildO|compileO)\b .*srcJob' lakefile.lean)"
nw="$(grep -E '\b(buildO|compileO)\b .*srcJob' lakefile.lean | grep -c -- '"-Werror"')"
rows="$(grep -cE '^  \| [A-Za-z0-9_]+_o "[^"]+\.(c|m)"' lakefile.lean)"
viaobj="$(grep -cF 'target $name:ident pkg : System.FilePath := do cObj pkg ' lakefile.lean)"
if [ "$nb" -gt 0 ] && [ "$nb" = "$nw" ] && [ "$rows" -gt 0 ] && [ "$viaobj" = 1 ]; then
  echo "ok   $rows C objects (c_objects rows) through cObj; $nw of $nb compile calls with -Werror"
else echo "FAIL only $nw of $nb compile calls with -Werror, or the $rows c_objects rows are not built by cObj (lakefile.lean)"; fail=1; fi

# The ledger, the documentation of every non-Lean code file, the checker's self-test, the chapter.
py=(python3 -I scripts/purity-doc.py)
echo "== ledger (every tracked non-Lean file, each code file's functions)"
"${py[@]}" ledger || fail=1
echo "== documentation (Apache header, purpose, a comment on every function)"
"${py[@]}" check || fail=1
echo "== self-test of the documentation and ledger checks"
"${py[@]}" selftest || fail=1
echo "== manual chapter"
"${py[@]}" chapter --check || fail=1

if [ $fail -eq 0 ]; then echo "purity-check: PASS"; else echo "purity-check: FAIL"; fi
exit $fail
