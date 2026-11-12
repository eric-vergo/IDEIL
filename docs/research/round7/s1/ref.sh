#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Research probe (round 7, S1 scale test): for each file, the command-line reference (`lake env lean <file>`)
# and one IDEiL engine query through the supervised worker, each timed with /usr/bin/time -l, one line per run:
#   <label> <file> <wall s> <peak RSS MB> <exit>
#   ref.sh <engine binary> <project dir> <query args, e.g. "--diags"> <file …>
# Shell, not Lean: it times other programs from outside with /usr/bin/time.
set -u
source "$(cd "$(dirname "$0")/../../../.." && pwd)/scripts/crashpad-off.sh"
E="$1"; P="$2"; Q="$3"; shift 3
cd "$P" || exit 2
# one(): run "$@" under /usr/bin/time -l and print label, file, wall seconds, peak RSS MB and exit code
one() {
  local label="$1" f="$2"; shift 2
  local t; t="$(mktemp)"
  /usr/bin/time -l "$@" >"$t.out" 2>"$t"; local code=$?
  local wall rss
  wall="$(awk '/ real /{print $1}' "$t")"
  rss="$(awk '/maximum resident set size/{printf "%d", $1/1048576}' "$t")"
  echo "$label $f $wall $rss $code"
  cp "$t.out" "/tmp/ref-$(basename "$f" .lean)-$label.out" 2>/dev/null
  rm -f "$t" "$t.out"
}
for f in "$@"; do
  one lean "$f" "${ELAN_HOME:-$HOME/.elan}/bin/lake" env lean "$f"
  # shellcheck disable=SC2086
  one ideil "$f" "$E" --engine supervised --timeout 1800000 $Q "$f"
done
