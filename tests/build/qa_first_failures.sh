#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# scripts/qa.sh names the checks a retried stage failed on its first attempt (`first_failures`, round 6
# F-6): the FAIL lines of the kept first logs (stdout and stderr), at most three, cut to 70 characters.
# The script copies the function's text out of qa.sh and runs it on planted logs.
#   bash tests/build/qa_first_failures.sh
# Exit status: 0 when every case gives the expected names, 1 otherwise, 2 when the function is not found.
# Shell, not Lean: it tests a shell function of a shell script on files.
set -u
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/../.." && pwd)"
d="$(mktemp -d)"; trap 'rm -rf "$d"' EXIT
sed -n '/^first_failures()/,/^}/p' "$root/scripts/qa.sh" >"$d/f.sh"
[ -s "$d/f.sh" ] || { echo "qa_first_failures: no first_failures in scripts/qa.sh"; exit 2; }
# source the function, then call it with the given log files
names() { bash -c "source $d/f.sh; first_failures $*"; }
printf 'unit: 1072 passed, 1 failed\n' >"$d/out"
printf 'FAIL: QA6-217 pin message\nother noise\n' >"$d/err"
printf 'FAIL: a\nFAIL: b\nFAIL: c\nFAIL: d\n' >"$d/many"
ok=0
[ "$(names "$d/out" "$d/err")" = "QA6-217 pin message" ] && echo "  ok   the stderr's FAIL line is named" || { echo "  FAIL stderr"; ok=1; }
[ "$(names "$d/many")" = "a; b; c" ] && echo "  ok   at most three" || { echo "  FAIL three"; ok=1; }
[ -z "$(names "$d/out")" ] && echo "  ok   none named: empty" || { echo "  FAIL empty"; ok=1; }
[ "$ok" = 0 ] && echo "qa_first_failures: PASS" || echo "qa_first_failures: FAIL"
exit "$ok"
