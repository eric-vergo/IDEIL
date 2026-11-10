#!/usr/bin/env bash
# Purity gate (WP-09). Exits 0 iff
#   1. every remaining use of the toolchain's runtime IO (IO.FS., IO.Process., Std.Internal) under
#      Ideil/ is on the allow list in docs/PURITY.md (between the purity-allow markers), with at
#      most the listed number of hits per file, and Ideil/Rt/ has none;
#   2. every C file (.c and .h) and Objective-C file (.m, WP3-U3) under c/ and every Objective-C file
#      under mac/ is under 100 lines and is
#      named in the docs/PURITY.md ledger.
# Prints the remaining call sites either way.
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
for c in c/*.c c/*.h c/*.m mac/*.m; do
  [ -f "$c" ] || continue
  lines="$(wc -l < "$c" | tr -d ' ')"
  if [ "$lines" -ge 100 ]; then echo "FAIL $c: $lines lines (limit: under 100)"; fail=1
  elif ! grep -q "$c" "$ledger"; then echo "FAIL $c: not in $ledger"; fail=1
  else echo "ok   $c: $lines lines"; fi
done

# F-3 (QA8-320): every C / Objective-C object of the project is built with -Werror (a warning fails the build)
echo "== C warnings are errors"
nb="$(grep -c 'buildO oFile srcJob' lakefile.lean)"; nw="$(grep 'buildO oFile srcJob' lakefile.lean | grep -c -- '"-Werror"')"
if [ "$nb" -gt 0 ] && [ "$nb" = "$nw" ]; then echo "ok   $nw of $nb C objects with -Werror"
else echo "FAIL only $nw of $nb C objects built with -Werror (lakefile.lean)"; fail=1; fi

if [ $fail -eq 0 ]; then echo "purity-check: PASS"; else echo "purity-check: FAIL"; fi
exit $fail
