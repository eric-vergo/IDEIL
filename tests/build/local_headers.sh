#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The lakefile's header tracking (`localHeaders`, which joins the headers a C object includes to its
# trace) on tests/fixtures/cheaders: top.c includes "sub/a.h", which includes "b.h". The compiler
# finds sub/b.h (beside the header that includes it; the top-level b.h is a decoy that fails the
# compile), so the tracked set must be exactly {sub/a.h, sub/b.h}.
#   bash tests/build/local_headers.sh
# Exit status: 0 when the set is right, 1 otherwise (the set printed), 2 when the function cannot
# be read out of lakefile.lean.
# Shell, not Lean: the function lives in lakefile.lean, which no Lean module can import; the script
# copies its text (and only that) into a scratch file and runs it with the toolchain's `lean`.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 2
source scripts/env.sh
tmp="$(mktemp -d /tmp/ideil-headers.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
# the definition: from its `partial def` line to the next blank line
def="$(awk '/^partial def localHeaders/{on=1} on&&/^$/{exit} on' lakefile.lean)"
[ -n "$def" ] || { echo "local_headers: localHeaders not found in lakefile.lean"; exit 2; }
fx="$root/tests/fixtures/cheaders"
{ printf '%s\n\n' "$def"
  printf '#eval show IO Unit from do\n'
  printf '  let hs ← localHeaders "%s/top.c"\n' "$fx"
  printf '  for h in hs.qsort (·.toString < ·.toString) do IO.println h\n'; } >"$tmp/T.lean"
got="$(lean "$tmp/T.lean" 2>&1)"
want="$(printf '%s\n%s' "$fx/sub/a.h" "$fx/sub/b.h")"
if [ "$got" = "$want" ]; then echo "local_headers: PASS"; exit 0; fi
echo "local_headers: FAIL"; echo "want:"; echo "$want"; echo "got:"; echo "$got"; exit 1
