#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# Find All References on a built project: for each of three declarations used across files, one hidden background
# instance of this checkout's ideil-gui opens the defining file, asks for the references while the file is still
# being checked (steps/*.txt), and its References rows (`probe refs`) are compared with the uses counted straight
# from the project's .ilean files by scripts/ilean-refs.py.
#   run.sh <project copy> [rect|weier|holo]…     (default: all three; QA2 = run root, default /tmp/en8-refs)
# Output: $QA2/runs/<name>/gui.log and shots, one comparison line per declaration; exit 1 on any difference.
# Shell, not Lean: it launches the built app from outside (docs/qa/round7/tools/qa2_run.sh) and compares its log
# with an independent count.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
proj="$1"; shift
names=("$@"); [ ${#names[@]} -gt 0 ] || names=(rect weier holo)
export QA2="${QA2:-/tmp/en8-refs}"
export BIN="${BIN:-$root/.lake/build/bin/ideil-gui}"
export TIMEOUT="${TIMEOUT:-1800}"
fail=0
# decl(): the declaration, its file in the project and the step script of run name $1
decl() {
  case "$1" in
    rect) echo "RectangleBorder PrimeNumberTheoremAnd/Rectangle.lean" ;;
    weier) echo "Complex.weierstrassFactor PrimeNumberTheoremAnd/Mathlib/Analysis/Complex/WeierstrassFactor.lean" ;;
    holo) echo "HolomorphicOn PrimeNumberTheoremAnd/ResidueCalcOnRectangles.lean" ;;
  esac
}
for n in "${names[@]}"; do
  read -r name file <<<"$(decl "$n")"
  bash "$root/docs/qa/round7/tools/qa2_run.sh" "$n" "$here/steps/$n.txt" "$proj/$file"
  log="$QA2/runs/$n/gui.log"
  grep -F 'probe message' "$log" | sed 's/^ *[0-9]* //'
  value="$(grep -F "probe refs	" "$log" | tail -1 | cut -f2-)"
  printf '%s\n' "$value" >"$QA2/runs/$n/refs.txt"
  python3 -I "$root/scripts/ilean-refs.py" "$proj" --compare "$name" "$QA2/runs/$n/refs.txt" || fail=1
done
exit "$fail"
