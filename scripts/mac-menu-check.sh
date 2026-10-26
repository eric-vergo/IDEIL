#!/usr/bin/env bash
# QA-0 (U3's verification): launch IDEIL.app, list its menu bar with `mac-drive.sh menus`, PASS
# when an `IDEIL` menu is among them. The observed list is printed either way.
# Usage: bash scripts/mac-menu-check.sh [path/to/IDEIL.app]
#   default: dist/IDEIL.app when present, else /Applications/IDEIL.app
set -u
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/.." && pwd)"
app="${1:-}"
if [ -z "$app" ]; then
  if [ -d "$root/dist/IDEIL.app" ]; then app="$root/dist/IDEIL.app"; else app=/Applications/IDEIL.app; fi
fi
[ -d "$app" ] || { echo "mac-menu-check: FAIL (no app at $app)"; exit 1; }
work="$(mktemp -d /tmp/ideil-menu.XXXXXX)"
cp "$root/tests/fixtures/ok.lean" "$work/ok.lean"
before="$(bash "$here/mac-drive.sh" pid 2>/dev/null)"
open -n --env IDEIL_RECOVERY=off --env IDEIL_RECENT=off --env IDEIL_GUI_QUIT_MS=8000 -a "$app" "$work/ok.lean"
sleep 4
pid="$(bash "$here/mac-drive.sh" pid 2>/dev/null)"
if [ -z "$pid" ] || [ "$pid" = "$before" ]; then echo "mac-menu-check: FAIL (the app did not start)"; exit 1; fi
IDEIL_PID="$pid" bash "$here/mac-drive.sh" activate
menus="$(IDEIL_PID="$pid" bash "$here/mac-drive.sh" menus)"
echo "menu bar of pid $pid ($app):"
if [ -n "$menus" ]; then echo "$menus" | sed 's/^/  /'; else echo "  (none: the process has no menu bar)"; fi
# the app quits itself (IDEIL_GUI_QUIT_MS); wait for it so the next check starts clean
for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
rm -rf "$work"
if echo "$menus" | grep -qx IDEIL; then echo "mac-menu-check: PASS"; exit 0; fi
echo "mac-menu-check: FAIL (no IDEIL menu; U3 adds it)"
exit 1
