#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# QA-2 (round 6): A/B screenshots of the QA-1 build against this build. Each case runs one script of
# tools/ab/ on the same files at the same path with each executable (engine off, math preview on,
# 1x frames: the QA-1 build has no 2x offscreen frame), then compares every shot pair with
# tests/gui/golden_cmp.py (±8 per channel; prints the differing pixels per mille, writes a diff PNG).
#   qa2_ab.sh <base ideil-gui> <new ideil-gui> [case …]   cases: doc bad md welcome rok rok2 noper
# (rok and rok2 run on the clone /tmp/qa2/rok2; QA-2 ran `rok` on /tmp/qa2/rok before the soak used it)
# Output: /tmp/qa2/ab/<case>/{base,new}/… and one `golden <name>: …` line per shot.
# Shell, not Lean: it runs two builds of the app from outside and compares their PNGs.
set -u
source "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts/home-isolate.sh"  # round 6 F-6: HOME is a scratch directory
here="$(cd "$(dirname "$0")" && pwd)"; root="$(cd "$here/../../../.." && pwd)"
base="$1"; new="$2"; shift 2
cases="${*:-doc bad md welcome rok noper}"
fx="$root/tests/fixtures/math"
# files <case>: prepare the case's files under /tmp/qa2/abw/<case> and print the app arguments
files() {
  local w="/tmp/qa2/abw/$1"
  case "$1" in
    doc) rm -rf "$w"; mkdir -p "$w"; cp "$fx/Doc.lean" "$w/"; echo "$w/Doc.lean" ;;
    bad) rm -rf "$w"; mkdir -p "$w"; cp "$fx/Bad.lean" "$fx/Chapter.lean" "$w/"; echo "$w/Bad.lean $w/Chapter.lean" ;;
    md) rm -rf "$w"; mkdir -p "$w"; cp "$fx/Notes.md" "$w/"; echo "$w/Notes.md" ;;
    welcome) rm -rf "$w"; mkdir -p "$w"; echo "" ;;
    rok|rok2) echo "/tmp/qa2/rok2 /tmp/qa2/rok2/RokickiConstant/Defs.lean" ;;
    noper) echo "/tmp/qa2/noper" ;;
  esac
}
for c in $cases; do
  for side in base new; do
    bin="$base"; [ $side = new ] && bin="$new"
    args="$(files "$c")"
    [ "$c" = welcome ] && cd "/tmp/qa2/abw/welcome"
    QA2=/tmp/qa2/ab/$c BIN="$bin" TIMEOUT=240 \
      ENV="IDEIL_ENGINE=off IDEIL_MATH_PREVIEW=on IDEIL_GUI_SCALE=1" bash "$here/qa2_run.sh" "$side" "$here/ab/ab_$c.txt" $args
    cd "$root"
  done
  for s in /tmp/qa2/ab/$c/runs/base/shots/*.png; do
    n="$(basename "$s")"; mkdir -p "/tmp/qa2/ab/$c/diff"
    python3 -I "$root/tests/gui/golden_cmp.py" "$s" "/tmp/qa2/ab/$c/runs/new/shots/$n" "/tmp/qa2/ab/$c/diff/$n"
  done
done
