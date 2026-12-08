#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# scripts/mac-menu-check.sh never launches an installed app. Runs the script with a fake
# `open` first in PATH (it records a call and starts nothing), so even a broken guard launches
# nothing: (1) a tree without the test bundle dist/test/IDEiL.app → exit 2, no launch; (2) an app under /Applications
# (a directory there, through a symlink: resolved) → refused, exit 2, no launch.
#   bash tests/gui/menu_check_guard.sh
# Exit status: 0 on PASS, 1 on a failed case.
# Shell, not Lean: it tests a shell script by running it with a fake `open` on PATH.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../scripts/home-isolate.sh"  # HOME is a scratch directory
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/../.." && pwd)"
t="$(mktemp -d /tmp/ideil-menuguard.XXXXXX)"; trap 'rm -rf "$t"; ideil_home_done' EXIT
mkdir -p "$t/bin" "$t/tree/scripts"
printf '#!/bin/sh\necho "$@" >>"%s/opened"\nexit 1\n' "$t" >"$t/bin/open"; chmod +x "$t/bin/open"
cp "$root/scripts/mac-menu-check.sh" "$t/tree/scripts/"
fail=0
out="$(PATH="$t/bin:$PATH" bash "$t/tree/scripts/mac-menu-check.sh" 2>&1)"; rc=$?
if [ $rc = 2 ] && echo "$out" | grep -q "no dist/test/IDEiL.app" && [ ! -e "$t/opened" ]; then echo "  no dist: PASS"
else echo "  no dist: FAIL (rc $rc: $out)"; fail=1; fi
ln -s /Applications/Utilities "$t/Linked.app"  # any directory under /Applications
out="$(PATH="$t/bin:$PATH" bash "$t/tree/scripts/mac-menu-check.sh" "$t/Linked.app" 2>&1)"; rc=$?
if [ $rc = 2 ] && echo "$out" | grep -q "refusing the installed app" && [ ! -e "$t/opened" ]; then echo "  installed: PASS"
else echo "  installed: FAIL (rc $rc: $out)"; fail=1; fi
[ $fail = 0 ] && echo "menu-check-guard: PASS" || { echo "menu-check-guard: FAIL"; exit 1; }
