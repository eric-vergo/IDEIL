#!/usr/bin/env bash
# Released under Apache 2.0 license as described in the file LICENSE.
# Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
# The input method's composition through the GUI's own window, checked on a hidden instance
# (IDEIL_GUI_BACKGROUND=1 through scripts/gui-drive.sh: never active, off-screen; no lock). The `mark`,
# `commit`, `unmark` and `keych` lines of IDEIL_GUI_INJECT (c/ideil_gui_inject2.m) make the calls an input
# method makes on the native view (NSTextInputClient) and post keys into the app's queue, so the marked
# text reaches Lean as the view's messages (c/ideil_native_mark.m, IdeilGui.Compose). On
# tests/fixtures/ok.lean, with the caret at 1:1:
#   1. marked text shows inline at the caret (the line moved right), the document is unchanged, and the
#      candidate window's rectangle that the view gives macOS is the one Lean computed, on the caret's row,
#      ending at the caret (the selected part);
#   2. a commit puts the text into the line once;
#   3. Escape while text is marked ends the composition, and the line is unchanged;
#   4. with the find widget open, Escape while text is marked does not close it (the input method took the
#      key), and the next Escape closes it;
#   5. unmarkText commits the marked text;
#   6. a click on the next line while text is marked commits it at the old caret, then the caret moves;
#   7. Command-S while text is marked commits it, then saves it (the file has the text);
#   8. press-and-hold (`e` typed, then `é` committed over the code unit before the caret, the range the
#      view's own selectedRange gives): the line shows `é`, not `eé`, and the view knew the `e`;
#   9. marked text over the code unit before the caret (a reconversion of the `é`) shows in its place, the
#      document unchanged; Escape ends it, and the line still has the `é`;
#  10. a composition of 5000 code points shows its first 4096, and its commit puts in all 5000;
#  11. a key that ends a chord unbound (Command-K, then press-and-hold over `e`: Lean drops the `e`, as VS
#      Code does), on a line longer than the view's copy (Lean sends its last 64 code points); nothing real is
#      erased in each order of the calls:
#      a. `ab` typed, `hold e`, Lean's text (without the `e`), then `é` over the range of the character
#         before the caret that the view gives then (the `b`): `abé`. It needs the rule that no range is
#         taken after Lean's count of taken text messages says the editor dropped one
#         (c/ideil_native_doc.m, Ideil.UI.Composition.tookText);
#      b. `c` typed, `holdpick e é` (the `é` chosen over the `e`'s range before Lean's text): `abécé`. It
#         needs the rule that a range over text that the view added after Lean's last text erases nothing;
#      c. `d` typed, the chord's `e` dropped, Lean's text, then a usual press-and-hold (`hold e`, Lean's
#         text, `é` over the `e`): `é` replaces the `e`, `abécédé`. It needs Lean's text after each step with
#         typed text, also when it is the same (Shell.imeDue): without it the view's copy keeps the dropped
#         `e`, and the `é` goes in after the `e`.
#  12. a range that press-and-hold took at one caret erases nothing at another (lines 3 and 4 hold the same
#      text before the column used):
#      a. `hold e` on line 3, Lean's text, a click at the same column of line 4, Lean's text, `é` chosen over
#         the held range: line 4 gets `é` at its caret and keeps its `q`, line 3 keeps its `e` (the view
#         refuses ranges after a press, c/ideil_native_view.m);
#      b. the same with the Up key in place of the click: line 3 keeps its `p` (Lean counts a caret move that
#         no text message made as a message not taken, Ideil.UI.Composition.count).
#  13. a caret move while the frame has no place for the candidate window (a second run, on a file of 300
#      lines): `hold e` at the end of `abc`, the wheel scrolls the caret out of the view (no rectangle), File:
#      Revert File gives back `abc` (the caret's line changes), then `é` chosen over the held range: `abcé`,
#      the `c` kept. It needs Lean's empty text and lower count at once, without a rectangle (IdeilGui.Loop,
#      Ideil.UI.Composition.push?): without them the view keeps `abce` and erases the `c`.
#  14. 🟢 (U+1F7E2) committed over a typed `a` (the range of the code unit before the caret): the line has 🟢 in
#      the `a`'s place. It catches the filter: a filter that takes U+1F7E2 for AppKit's function keys
#      (U+F700-U+F7FF) drops the text and its erase, and the `a` stays. (Erase and text as one message is
#      checked by tests/gui/native_view.sh, which can fill the queue.)
#  15. text with a line break committed outside a key event, as dictation's "hello new line world" commits it
#      (`commit hello<CR>world`: the inject file's lines end at LF, so the break is a CR): the line gets
#      `hello`, and the next line `world` with the editor's indentation (the typed break takes the editor's
#      indent rule, as Return without a popup does: 2 spaces on line 4). It catches the filter: a commit that
#      leaves out its break gives `helloworld` on one line. (The same break with the completion popup open,
#      which closes it without its suggestion, is checked by the stub unit TypedBreaks.run: with the engine
#      off, as here, no popup opens.)
#  16. a correction right after that break, as dictation sends one: `WORLD` committed over the 5 code units
#      before the caret (the range of `world` in the view's copy): line 5 is `  WORLD`. It needs the break to
#      be a text message that the editor took (c/ideil_native_doc.m, Ideil.UI.Composition.tookText): counted
#      as a move of the caret, it stops ranges until a plain commit, and the line gets `  worldWORLD`.
# A real input source (its candidate window, conversion) cannot be driven here: docs/hand-tests/native-input.md.
#   bash tests/gui/inline_ime_check.sh
# Exit status: 0 when every step held, 1 otherwise.
# Shell, not Lean: it launches the built app through gui-drive.sh and appends to its inject file from
# outside, as tests/gui/native_keys_check.sh does.
set -u
root="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$root" || exit 1
tmp="$(mktemp -d /tmp/ideil-inline-ime.XXXXXX)"; trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/work"; inj="$tmp/work/inject.txt"; : >"$inj"
line1='theorem t (p q : Prop) (hp : p) (hq : q) : p ∧ q := by'
cat >"$tmp/steps.txt" <<STEPS
wait 2500
key C-Home
expect cursor = 1:1
expect 8000 composition = かなカナ|2|2
expect screen ~ かなカナ$line1
expect line = $line1
probe cursorpt
probe imerect
wait 1500
expect 8000 composition = |0|0
expect line = かな$line1
expect cursor = 1:3
expect 8000 composition = x|1|0
expect 8000 composition = |0|0
wait 500
expect line = かな$line1
key C-f
expect find !~ closed
expect 8000 composition = y|1|0
expect 8000 composition = |0|0
wait 800
expect find !~ closed
expect 8000 find = closed
expect 8000 composition = ab|2|0
expect 8000 line ~ ab
expect composition = |0|0
key C-Home
expect cursor = 1:1
expect 8000 composition = xy|2|0
probe imerect
expect 8000 cursor ~ 2:
expect composition = |0|0
key C-Home
expect line ~ xy
expect 8000 composition = z|1|0
expect 8000 composition = |0|0
expect 8000 dirty = false
expect line ~ zxy
type e
expect line ~ zexy
wait 800
expect 8000 line ~ zéxy
expect line !~ zeé
expect 8000 composition = ê|1|0|1
expect screen ~ zêxy
expect line ~ zéxy
expect 8000 composition = |0|0
expect screen ~ zéxy
expect line ~ zéxy
expect 8000 composition ~ |0|4096
expect 8000 composition = |0|0
expect line ~ zé
type ab
expect line ~ aabxy
expect 8000 line ~ aabéxy
expect line !~ aaéxy
type c
expect line ~ aabécxy
expect 8000 line ~ aabécéxy
type d
expect line ~ aabécédxy
expect 8000 line ~ aabécédexy
expect 8000 line ~ aabécédéxy
key C-Home
key Down
key Down
key End
key Left
expect cursor = 3:12
expect 8000 line ~ exact hep
wait 1500
probe imerect
expect 8000 cursor = 4:13
expect 8000 line ~ exact hqé
key Up
expect line ~ exact hep
key Down
key Left
expect cursor = 4:13
expect 8000 line ~ exact hqeé
wait 1500
key Up
expect cursor = 3:14
expect 8000 line ~ exact hepé
key Down
expect line ~ exact hqeé
key End
expect cursor = 4:15
expect 8000 line ~ exact hqeéa
expect 8000 line ~ exact hqeé🟢
expect 8000 line ~ world
expect cursor = 5:8
expect 8000 line ~ WORLD
expect line !~ worldWORLD
expect cursor = 5:8
key C-s
wait 300
quit
STEPS
# after_ok <text>: wait (at most 30 s) until the script's log says `expect ok: <text>`.
after_ok() { after_log "expect ok: $1"; }
# after_log <text>: wait (at most 30 s) until a line of the script's log starts with <text>.
after_log() { for _ in $(seq 1 300); do grep -aq "^$1" "$tmp/work.run/gui.log" 2>/dev/null && return; sleep 0.1; done; }
# after_count <text> <n>: wait (at most 30 s) until n lines of the script's log start with <text>.
after_count() { for _ in $(seq 1 300); do [ "$(grep -ac "^$1" "$tmp/work.run/gui.log" 2>/dev/null)" -ge "$2" ] && return
  sleep 0.1; done; }
# add <line…>: append the lines to the inject file, which the app follows.
add() { printf '%s\n' "$@" >>"$inj"; }
# tap_below: a click half a line under the composition's rectangle (the last `probe imerect`).
tap_below() { sed -n 's/^probe imerect	//p' "$tmp/work.run/gui.log" | tail -1 |
  awk '{ printf "tap %d %d\n", $1 + 4, $2 + $4 + $4 / 2 }' >>"$inj"; }
( after_ok 'cursor = 1:1'; add 'mark 2 2 かなカナ'; after_log 'probe imerect'; add rect
  after_log 'inject ime 4'; sleep 0.3; add 'commit かな'
  after_ok 'cursor = 1:3'; add 'mark 1 0 x'; after_ok 'composition = x|1|0'; add 'keych 53 1b'
  after_ok 'find !~ closed'; add 'mark 1 0 y'; after_ok 'composition = y|1|0'; add 'keych 53 1b'
  sleep 2.5; add 'keych 53 1b'; after_ok 'find = closed'; add 'mark 2 0 ab'
  after_ok 'composition = ab|2|0'; add unmark
  after_count 'expect ok: cursor = 1:1' 2; add 'mark 2 0 xy'; after_count 'probe imerect' 2; sleep 0.3; tap_below
  after_ok 'line ~ xy'; add 'mark 1 0 z'; after_ok 'composition = z|1|0'; add 'keych 1 73 cmd'
  after_ok 'line ~ zexy'; sleep 1.2; add 'replace 1 é'
  after_ok 'line !~ zeé'; add 'markover 1 ê'; after_ok 'composition = ê|1|0|1'; add 'keych 53 1b'
  after_ok 'screen ~ zéxy'; add 'markrep 5000'; after_ok 'composition ~ |0|4096'; add unmark
  after_ok 'line ~ aabxy'; add 'keych 40 6b cmd'; sleep 0.3; add 'hold e'; sleep 1.2; add 'replace 1 é'
  after_ok 'line ~ aabécxy'; add 'keych 40 6b cmd'; sleep 0.3; add 'holdpick e é'
  after_ok 'line ~ aabécédxy'; add 'keych 40 6b cmd'; sleep 0.3; add 'hold e'; sleep 1.2; add 'hold e'
  after_ok 'line ~ aabécédexy'; sleep 1.2; add 'replace 1 é'
  after_ok 'cursor = 3:12'; sleep 0.3; add 'hold e'; after_count 'probe imerect' 3; sleep 0.3; tap_below
  after_ok 'cursor = 4:13'; sleep 1.2; add 'chosen é'
  after_count 'expect ok: cursor = 4:13' 2; sleep 0.3; add 'hold e'
  after_ok 'cursor = 3:14'; sleep 1.2; add 'chosen é'
  after_ok 'cursor = 4:15'; sleep 0.3; add 'keych 0 61'; after_ok 'line ~ exact hqeéa'; sleep 1.2
  add 'replace 1 🟢'; after_ok 'line ~ exact hqeé🟢'; sleep 0.3; add "$(printf 'commit hello\rworld')"
  after_ok 'cursor = 5:8'; sleep 1.2; add 'replace 5 WORLD' ) &
out="$(GUI_DRIVE_NOBUILD="${GUI_DRIVE_NOBUILD:-0}" GUI_DRIVE_TIMEOUT=90 GUI_DRIVE_WORK="$tmp/work" \
  GUI_DRIVE_ENV="IDEIL_GUI_INJECT=$inj IDEIL_ENGINE=off" bash scripts/gui-drive.sh "$tmp/steps.txt" tests/fixtures/ok.lean 2>&1)"
st=$?; wait
log="$tmp/work.run/gui.log"
grep -a '^inject ime\|^probe ' "$log" 2>/dev/null | sed 's/^/  /'
# the rectangle the view gives macOS is Lean's, on the caret's row, its right edge at the caret
lean="$(sed -n 's/^probe imerect	//p' "$log" | head -1)"; cur="$(sed -n 's/^probe cursorpt	//p' "$log" | head -1)"
view="$(sed -n 's/^inject ime 4 rect \([0-9-]* [0-9-]* [0-9-]* [0-9-]*\) marked 1$/\1/p' "$log" | head -1)"
rect_ok="$(python3 -I -c '
import sys
l, v, c = (list(map(int, a.split())) if a and a != "none" else None for a in sys.argv[1:4])
ok = l and v and c and all(abs(a - b) <= 1 for a, b in zip(l, v)) and l[1] == c[1] and abs(l[0] + l[2] - c[0]) <= 1 and l[2] > 1
print("ok" if ok else "bad")' "$lean" "$view" "$cur")"
# the view answered the input method with the character before the caret: the `e` (step 8), the `b` that
# is real text after the dropped `e` (11a), the `e` of the usual press-and-hold (11c), the `a` (14), and with
# the text after the break (16); the saved file has the commits
knew="$(sed -n "s/^inject ime 5 replaced '\(.*\)'$/\1/p" "$log" | tr -d '\n')"
saved="$(python3 -I -c '
import sys
t = open(sys.argv[1], encoding="utf-8").read().split("\n")[0]
ls = open(sys.argv[1], encoding="utf-8").read().split("\n")
broke = ls[3].endswith("🟢hello") and ls[4] == "  WORLD"
print("ok" if t.startswith("zé" + "a" * 5000 + "abécédéxy") and broke else
  "bad: " + t[:4] + "..." + t[5000:5016] + " | " + repr(ls[3:5]))' \
  "$tmp/work/ok.lean" 2>&1)"
# 13: the reviewer's order of the calls on a long file, in a second run of the app
mkdir -p "$tmp/long/work" "$tmp/long/src"; inj2="$tmp/long/work/inject.txt"; : >"$inj2"
{ echo abc; for i in $(seq 1 299); do echo "line $i"; done; } >"$tmp/long/src/long.lean"
cat >"$tmp/long/steps.txt" <<STEPS
wait 2500
key C-Home
key End
expect cursor = 1:4
expect 8000 line = abce
wait 1500
mouse wheel 40 10 200
wait 500
probe imerect
menu File Revert File
expect 8000 line = abc
wait 1500
probe imerect
expect 8000 line ~ é
wait 300
probe line
quit
STEPS
( for _ in $(seq 1 300); do grep -aq '^expect ok: cursor = 1:4' "$tmp/long/work.run/gui.log" 2>/dev/null && break; sleep 0.1; done
  sleep 0.3; printf 'hold e\n' >>"$inj2"
  for _ in $(seq 1 300); do [ "$(grep -ac '^probe imerect' "$tmp/long/work.run/gui.log" 2>/dev/null)" -ge 2 ] && break
    sleep 0.1; done
  sleep 0.3; printf 'chosen é\n' >>"$inj2" ) &
out2="$(GUI_DRIVE_NOBUILD=1 GUI_DRIVE_TIMEOUT=60 GUI_DRIVE_WORK="$tmp/long/work" \
  GUI_DRIVE_ENV="IDEIL_GUI_INJECT=$inj2 IDEIL_ENGINE=off" bash scripts/gui-drive.sh "$tmp/long/steps.txt" \
  "$tmp/long/src/long.lean" 2>&1)"
st2=$?; wait
log2="$tmp/long/work.run/gui.log"
grep -a '^inject ime\|^probe ' "$log2" 2>/dev/null | sed 's/^/  /'
rects="$(sed -n 's/^probe imerect	//p' "$log2" | tr '\n' ',')"
moved="$(sed -n 's/^probe line	//p' "$log2" | tail -1)"
if [ "$st2" = 0 ] && [ "$rects" = none,none, ] && [ "$moved" = abcé ]; then moved_ok=ok; else moved_ok=bad; fi
if [ "$st" = 0 ] && [ "$rect_ok" = ok ] && [ "$knew" = ebeaworld ] && [ "$saved" = ok ] && [ "$moved_ok" = ok ]; then
  echo "inline-ime: PASS (marked text inline, commit, cancel, a taken Escape, unmark, a click, Command-S,"\
    "press-and-hold, a cancelled reconversion, 5000 code points, a key the chord dropped in three orders,"\
    "a held range after a click and after a key, and after a revert with the caret out of the view;"\
    "🟢 over a typed letter; a committed line break as typed text with the editor's indent, and a correction"\
    "right after it;"\
    "candidate rectangle $view at the caret $cur)"
else echo "$out" | tail -5; echo "$out2" | tail -5
  echo "inline-ime: FAIL (gui-drive exit $st; rectangle Lean '$lean', view '$view', caret '$cur'; view gave '$knew' (want ebeaworld);"\
    "file: $saved; after the revert out of the view: exit $st2, rectangles '$rects' (want none,none,),"\
    "line '$moved' (want abcé))"; exit 1; fi
