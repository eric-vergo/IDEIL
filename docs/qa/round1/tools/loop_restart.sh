#!/bin/bash
# Embedded engine + infinite #eval: does Ctrl-R stop the runaway evaluation?
W=$(cd "$(dirname "$0")/../../../.." && pwd)
H="node $W/tests/harness/cli.mjs"; export PATH=/opt/lean/lean-4.35.0-linux/bin:$PATH PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers
cd $W
$H start --cols 100 --rows 15 -- ./.lake/build/bin/ideil --engine embedded .lake/qa/loop.lean >/dev/null
$H expect "embedded ⟳" >/dev/null
sample() {
  $H proc >/dev/null; sleep 2
  $H proc | python3 -c "import json,sys; d=json.load(sys.stdin); print('$1:', 'cpu%=', d['cpuPercentSinceLast'], 'threads=', d['threads'], 'rssKb=', d['rssKb'])"
}
sleep 2; sample "before restart"
for i in 1 2 3; do $H key C-r >/dev/null; sleep 3; sample "after Ctrl-R #$i"; done
$H text --plain | tail -2
$H stop >/dev/null
