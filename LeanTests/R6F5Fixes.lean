/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.V3Chrome
import LeanTests.Support

/-!
# Regression tests for the findings of a QA pass of the manual, the Help menu and the bundle

Run from `LeanTests/Gui.lean`'s `main` (`docs/qa/BUGS.md`, `docs/status/WP6-F5.md`). One section
per finding:

1. Two web tabs side by side: each group's toolbar is drawn over its own page, and both groups'
   toolbars are named targets (`web:*` in the focused group, `web:2:*` in the other).
2. A regular expression's step budget that stops a long line's search is visible: `findAll`'s
   flag, the find bar's count (`n+ (stopped early)`), Find in Files' truncated flag (and the next
   files are still searched).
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
  -- the focused group's toolbar: no later op of the frame paints over its ⟳
  let all := PxChrome.ops sp
  let ts := PxTargets.targets sp
  let covered (n : String) : Bool := match ts.find? (·.1 == n) with
    | none => true
    | some (_, r) =>
      let i0 := (all.toList.zipIdx.find? fun (o, _) => match o with
        | .icon _ x y _ _ => x ≥ r.x && x < r.x + r.w && y ≥ r.y && y < r.y + r.h
        | _ => false).map (·.2)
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
    s!"{f.cur.tabName} {f.otherCur?.map (·.tabName)} \
      {tf.filter (·.1.startsWith "web") |>.map (·.1)}"

/-! ### the step budget is visible -/

private def budgetChecks (check : Check) : IO Unit := do
  let line := String.ofList (List.replicate 20000 'a')
  let some r := (Regex.compile "a*x|a" true).toOption | check "F-5 compile" false ""; return
  let (ms, cut) := r.findAll line
  check "F-5 findAll keeps the budget's flag: a*x|a on 20,000 a, cut, fewer matches"
    (cut && ms.size < 20000) s!"{ms.size} {cut}"
  let some r2 := (Regex.compile "a+" true).toOption | check "F-5 compile" false ""; return
  check "F-5 findAll: a search that ends is not flagged" (!(r2.findAll line).2) ""
  let f : FindState := { query := "a*x|a", regex := true }
  let f := f.recompute "/w/x.txt" #[line, "a"] ⟨0, 0⟩
  check "F-5 find bar: the count says the search stopped early"
    (f.cutLines == 1 && (f.countText.splitOn "+ (stopped early)").length > 1) f.countText
  let g : FindState := { query := "a+", regex := true }
  let g := g.recompute "/w/x.txt" #[line, "a"] ⟨0, 0⟩
  check "F-5 find bar: a complete search has a plain count"
    (g.cutLines == 0 && g.countText == "1/2")
    g.countText
  let root : System.FilePath := s!"/tmp/ideil-f5-budget-{← IO.monoNanosNow}"
  try
    IO.FS.createDirAll root
    IO.FS.writeFile (root / "a-long.txt") (line ++ "\n")
    IO.FS.writeFile (root / "b.txt") "xa\n"
    let (hs, trunc) ← Ideil.Project.Search.searchFiles root { text := "a*x|a", regex := true }
    check "F-5 Find in Files: truncated by the budget, the next file still searched"
      (trunc && hs.any (·.path == root / "b.txt")) s!"{hs.size} {trunc}"
  finally
    try IO.FS.removeDirAll root catch _ => pure ()

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  webSplitChecks check
  budgetChecks check

end R6F5Fixes
