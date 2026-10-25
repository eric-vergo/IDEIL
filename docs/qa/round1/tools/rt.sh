#!/bin/bash
# Round-trip edge-case files: open, Ctrl-S without edits, compare bytes.
W=$(cd "$(dirname "$0")/../../../.." && pwd)
H="node $W/tests/harness/cli.mjs"; export PATH=/opt/lean/lean-4.35.0-linux/bin:$PATH PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers
cd $W
printf 'def a := 1\ndef b := 2' > .lake/qa/noeol.lean
printf 'def a := 1\r\ndef b := 2\r\n' > .lake/qa/crlf.lean
printf 'def a := 1\n\n\n' > .lake/qa/trail.lean
printf 'def a :=\n\t1\n' > .lake/qa/tab.lean
printf '' > .lake/qa/empty.lean
printf '\xef\xbb\xbfdef a := 1\n' > .lake/qa/bom.lean
printf 'def a := "\xff\xfe"\n' > .lake/qa/badutf8.lean
for f in noeol crlf trail tab empty bom badutf8; do
  cp .lake/qa/$f.lean .lake/qa/$f.orig
  $H start --cols 80 --rows 10 -- ./.lake/build/bin/ideil --engine off .lake/qa/$f.lean >/dev/null
  $H expect "engine: off" >/dev/null
  $H text --plain | sed -n '1,3p;10p' | sed 's/ *$//'
  $H key C-s >/dev/null; $H expect "Saved|rror" >/dev/null
  $H text --plain | sed -n '9p' | sed 's/ *$//'
  if cmp -s .lake/qa/$f.lean .lake/qa/$f.orig; then echo "$f: save-unchanged IDENTICAL"
  else echo "$f: CHANGED"; od -c .lake/qa/$f.orig | head -3; echo '  ->'; od -c .lake/qa/$f.lean | head -3; fi
  echo ====
done
$H stop >/dev/null
