/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.V3Chrome
import LeanTests.Support

/-!
# Regression tests for the findings of the third QA pass of round 6

Run from `LeanTests/Gui.lean`'s `main` (`docs/qa/BUGS.md`, `docs/status/WP6-F5.md`). One section
per finding:

1. Two web tabs side by side: each group's toolbar is drawn over its own page, and both groups'
   toolbars are named targets (`web:*` in the focused group, `web2:*` in the other).
-/

namespace R6F5Fixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-! ### two web tabs side by side -/

/-- The x of every text op of the web toolbars, with its text. -/
def toolbarTexts (s : State) : Array (Nat × String) :=
  (PxWeb.ops s).filterMap fun | .text x _ t _ _ _ => some (x, t) | _ => none

private def webSplitChecks (check : Check) : IO Unit := do
  let g := V3Chrome.guiDocs 1440 900 #["/w/a.lean"]
  let (g1, _) := g.openWebTab "http://127.0.0.1:8000/index.html" "Site"
  let (g2, _) := g1.prepareFrame.openWebTab "http://127.0.0.1:9000/index.html" "Docs"
  let (sp, _) := Command.moveTabToOther.run g2.prepareFrame
  let sp := sp.prepareFrame
  let l := layout sp
  -- the focused group's toolbar: no later op of the frame paints over its ⟳
  let all := PxChrome.ops sp
  let ts := PxTargets.targets sp
  let covered (n : String) : Bool := match ts.find? (·.1 == n) with
    | none => true
    | some (_, r) =>
      let i0 := (all.toList.zipIdx.find? fun (o, _) => match o with
        | .icon _ x y _ _ => x ≥ r.x && x < r.x + r.w && y ≥ r.y && y < r.y + r.h | _ => false).map (·.2)
      match i0 with
      | none => true
      | some i => all.toList.zipIdx.any fun (o, j) => j > i && match o with
        | .rect x y w h _ _ => x ≤ r.x && r.x < x + w && y ≤ r.y + 2 && r.y + 2 < y + h
        | _ => false
  check "F-5 split, a web tab in each group: the focused group's ⟳ is drawn and stays visible"
    (sp.isSplit && !covered "web:reload") s!"{ts.filter (·.1.startsWith "web") |>.map (·.1)}"
  check "F-5 split, a web tab in each group: the other group's ⟳ too"
    (!covered "web:2:reload") ""
  check "F-5 split: each group's toolbar is a set of named targets, the other's with 2:"
    (["back", "forward", "reload", "url", "lean", "browser", "detach"].all fun a =>
      ts.any (·.1 == s!"web:{a}") && ts.any (·.1 == s!"web:2:{a}")) ""
  let rOf (n : String) := (ts.find? (·.1 == n)).map (·.2.x) |>.getD 0
  check "F-5 split: the focused (right) group's toolbar right of the other's"
    (rOf "web:back" > rOf "web:2:detach") s!"{rOf "web:back"} {rOf "web:2:detach"}"
  check "F-5 split: the other group's ◀ has the same tooltip"
    (PxTargets.tooltipText "web:2:back" == some "Back") ""
  -- a lone web tab in the other group, the focus on a text tab: its toolbar has names too
  let (f, _) := Command.focusOtherGroup.run sp
  let (f, _) := Command.moveTabToOther.run f.prepareFrame
  -- the text tab's group in front
  let (f, _) := if f.prepareFrame.cur.kind.isWeb then
    Command.focusOtherGroup.run f.prepareFrame else (f, #[])
  let f := f.prepareFrame
  let tf := PxTargets.targets f
  check "F-5 split, the web tab only in the other group: web:2:* names, no web:*"
    (f.isSplit && tf.any (·.1 == "web:2:reload") && !tf.any (·.1 == "web:reload"))
    s!"{f.cur.tabName} {f.otherCur?.map (·.tabName)} {tf.filter (·.1.startsWith "web") |>.map (·.1)}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  webSplitChecks check

end R6F5Fixes
