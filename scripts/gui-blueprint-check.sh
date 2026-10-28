#!/usr/bin/env bash
# Round 4 B1: blueprint build / cancel / serve / stop by mouse, one ideil-gui run through
# scripts/gui-drive.sh (run by scripts/gui-smoke.sh) on a folder with a fake toolchain:
#   proj/ (lakefile.toml, lean-toolchain v4.35.0, BlueprintMain.lean, Main.lean) and
#   elan/toolchains/leanprover--lean4---v4.35.0/bin/{lean,lake} from tests/fixtures/blueprint/
#   (ELAN_HOME points at elan/; the fake `lake exe vbp build` prints progress, an error, the
#   preview URL with --serve and keeps a grandchild `sleep 30`).
# The script (tests/gui/blueprint_build_mouse.txt): Blueprint > Build, [Cancel], the status
# item (serve + open the page: IDEIL_OPEN_URL=off logs `open-url <url>`), Blueprint > Stop Server.
# PASS: exit 0, every shot written, the log has `open-url http://127.0.0.1:8123/`, and no
# `sleep 30` of the fake toolchain is left (stop, cancel and quit kill the process tree).
# Usage: bash scripts/gui-blueprint-check.sh [out-dir]   (default /tmp/ideil-gui-smoke)
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 2
[ "$(uname -s)" = "Darwin" ] || { echo "gui-blueprint-check: SKIP (not macOS)"; exit 0; }
out="${1:-/tmp/ideil-gui-smoke}"
work="$(mktemp -d /tmp/ideil-b1-blueprint.XXXXXX)"
mkdir -p "$work/proj" "$work/elan/toolchains/leanprover--lean4---v4.35.0/bin"
printf 'name = "proj"\n' > "$work/proj/lakefile.toml"
printf 'leanprover/lean4:v4.35.0\n' > "$work/proj/lean-toolchain"
printf -- '-- blueprint main\n' > "$work/proj/BlueprintMain.lean"
printf 'def a := 1\n' > "$work/proj/Main.lean"
bin="$work/elan/toolchains/leanprover--lean4---v4.35.0/bin"
cp tests/fixtures/blueprint/fake-lake "$bin/lake"
cp tests/fixtures/blueprint/fake-lean "$bin/lean"
chmod +x "$bin/lake" "$bin/lean"
fail() { echo "$1"; echo "gui-blueprint-check: FAIL ($2)"; exit 1; }
r1="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_WORK="$work" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" \
  GUI_DRIVE_ENV="IDEIL_CHROME=on IDEIL_ENGINE=off ELAN_HOME=$work/elan" \
  bash scripts/gui-drive.sh tests/gui/blueprint_build_mouse.txt "$work/proj")" || fail "$r1" "exit"
echo "$r1" | grep -q "^shot missing" && fail "$r1" "shot"
grep -q "^open-url http://127.0.0.1:8123/" "$work/gui.log" || fail "$r1"$'\n'"$(tail -20 "$work/gui.log")" "no open-url in the log"
sleep 1
left="$(pgrep -f 'sleep 3[0]' || true)"
[ -z "$left" ] || { pkill -f 'sleep 3[0]'; fail "$r1" "fake toolchain processes left: $left"; }
echo "$r1"
rm -rf "$work"
echo "gui-blueprint-check: PASS"
exit 0
