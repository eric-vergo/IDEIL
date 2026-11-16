/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.FrameTrace
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# The frame trace's lines

Run from `LeanTests/Gui.lean`'s `main`. The `ft` line of `IdeilGui.FrameTrace` is read by
`scripts/trace-stats.py` and the parity runners, so its shape is pinned here (the trace itself is
switched on by an environment variable read once at start-up, so the stub suite checks the pure
parts):

1. `Pending.note` gathers a step's events: the count, the vertical and horizontal wheel events as
   signed hundredths of a step (`+0` / `-0` for a step of unknown size), summed over steps;
2. `line` starts with the tag, the version, the frame number and kind, ends with the wheel fields,
   and every word after the tag is a `key=value`;
3. `geom` on a pixel-chrome state reports the window, the cell, the editor text's x right of the
   side bar card, the card's width, no infoview, the scroll position and the caret.
-/

namespace FrameTraceTests

open Ideil.Core Ideil.Term Ideil.UI IdeilGui IdeilGui.FrameTrace
open LeanTests.Support (Check)

/-- A wheel event of kind `k` and size `amount`. -/
def wheel (k : MouseKind) (amount : Nat) : Event := .mouse { kind := k, col := 1, row := 1, amount }

/-- The value of `key` in a trace line's `key=value` words. -/
def field? (l key : String) : Option String :=
  (l.splitOn " ").findSome? fun w =>
    match w.splitOn "=" with | [k, v] => if k == key then some v else none | _ => none

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- 1. gathering
  let p := ({} : Pending).note 5 #[wheel .wheelDown 300, .key (.char 'a') {}, wheel .wheelUp 0]
  let p := p.note 9 #[wheel .wheelRight 50]
  check "frame trace: the step's start is the last step's" (p.t0 == 9) s!"{p.t0}"
  check "frame trace: every event counted" (p.events == 4) s!"{p.events}"
  check "frame trace: vertical wheel events signed, in order" (p.wv == #["+300", "-0"]) s!"{p.wv}"
  check "frame trace: horizontal wheel events apart" (p.wh == #["+50"]) s!"{p.wh}"
  -- 2. the line
  let l := line 7 false p 11 13 "win=1x2"
  check "frame trace: the line's head" (l.startsWith "ft v=1 n=7 k=main t0=9 tw=0 tl=11 te=13 ") l
  check "frame trace: the line's wheel fields, then the scroll positions and the groups' width"
    (l.endsWith "ev=4 wv=+300,-0 wh=+50 wrem=- sp=- lp=- gw=- why=-" &&
      (line 7 false p 11 13 "win=1x2" (sp := "4250") (lp := "5000") (gw := "220")).endsWith
        "wrem=- sp=4250 lp=5000 gw=220 why=-") l
  check "frame trace: every word after the tag is key=value"
    (((l.splitOn " ").drop 1).all fun w => (w.splitOn "=").length == 2) l
  check "frame trace: a live frame, no wheel events" ((line 1 true {} 0 0 "").startsWith
    "ft v=1 n=1 k=live" && field? (line 1 true {} 0 0 "") "wv" == some "-") (line 1 true {} 0 0 "")
  -- 3. the layout fields
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"] (dpi := 100)
  let s := s.setBuf { s.buf with cursor := ⟨1, 3⟩ }
  let g := geom s (layout s)
  let n (k : String) : Nat := ((field? g k).bind String.toNat?).getD 0
  check "frame trace: geom's window and cell" (field? g "win" == some "1440x900" &&
    field? g "cell" == some s!"{s.pxGeom.get!.cellW}x{s.pxGeom.get!.cellH}") g
  check "frame trace: the side bar card shown, the text right of it" (n "side" > 0 &&
    n "tx" > n "side") g
  check "frame trace: no infoview, scroll at the top, the caret" (n "info" == 0 && n "sl" == 0 &&
    n "sc" == 0 && n "cl" == 1 && n "cc" == 3) g
  -- the editor groups' width: the editor card less its two border points (Code-OSS's editor part,
  -- which the side bar starts to shrink for at 220)
  let ed := ((field? g "ed").bind fun e => ((e.splitOn ":").getD 1 "").toNat?).getD 0
  check "frame trace: the groups' width is the editor card's less its two border points"
    (groupsField s == toString (ed - 2) && ed > 2) s!"{groupsField s} {g}"
  let narrow := PixelChrome.guiDocs 480 900 #["/w/a.lean"] (dpi := 100)
  check "frame trace: in a narrow window the groups keep their 220 points (Code-OSS's minimum)"
    (groupsField narrow == "220") (groupsField narrow)
  check "frame trace: no groups' width without pixel chrome" (groupsField ({} : State) == "-") ""

end FrameTraceTests
