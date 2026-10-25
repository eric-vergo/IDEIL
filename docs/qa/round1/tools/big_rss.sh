#!/bin/bash
# RSS curve while the embedded engine elaborates a file. usage: big_rss.sh FILE ENGINE SECONDS
W=$(cd "$(dirname "$0")/../../../.." && pwd)
H="node $W/tests/harness/cli.mjs"; export PATH=/opt/lean/lean-4.35.0-linux/bin:$PATH PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers
cd $W
free -m | head -2
$H start --cols 120 --rows 40 -- ./.lake/build/bin/ideil --engine $2 $1 >/dev/null
$H expect --timeout 30000 "Ln 1, Col 1" >/dev/null
for i in $(seq 1 $(( $3 / 5 ))); do
  sleep 5
  $H proc | python3 -c "
import json,sys; d=json.load(sys.stdin)
if not d.get('alive', True) or 'rssKb' not in d: print('t=%ss DEAD' % ($i*5), d.get('exited', d)); sys.exit(1)
ch=sum(c['rssKb'] for c in d.get('children',[]))
print('t=%ss rssMB=%d childrenMB=%d threads=%s cpu%%=%s' % ($i*5, d['rssKb']//1024, ch//1024, d['threads'], d['cpuPercentSinceLast']))" || break
  $H text --plain | tail -1 | grep -q "$2 ✓" && { echo "engine ✓ at ~$((i*5)) s"; break; }
done
$H status | grep -A3 exited
$H text --plain | tail -2
free -m | head -2
