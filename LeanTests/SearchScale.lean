/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support

/-!
# Search box and pickers at scale

Run from `LeanTests/Gui.lean`'s `main` (`docs/decisions/WP7-FE15-search-scale.md`).

1. Inputs take the text as typed: the Find in Files and Replace in Files prompts, the command
   palette, Go to File and the one-line prompts never rewrite a backslash sequence (`\chapter`
   stays `\chapter`, `\R ` stays `\R `); the editor still expands abbreviations.
2. Go to File: a query and Enter that arrive before the workspace scan open the query's top match
   once the scan arrives; with the scan already there they open it at once.
-/

namespace SearchScaleTests

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs keys typed hasJob)

/-- The open quick pick's query, `<closed>` without one. -/
def queryOf (s : State) : String :=
  match s.overlay with
  | some (.quickPick q) => q.query
  | _ => "<closed>"

/-- A state with one Lean file open in a folder `/w`, terminal or GUI. -/
def base (gui : Bool) : State :=
  { docs := #[{ buf := Buffer.ofString "theorem a : True := trivial",
                doc := { path := "/w/A.lean" } }],
    cols := 120, rows := 30, tree := FileTree.ofRoot "/w" "/", isGui := gui }

/-! ### Inputs take the text as typed -/

/-- The checks of decision 34: search and picker inputs keep backslash sequences. -/
def typedChecks (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := base gui
    -- Find in Files: the TeX command a LaTeX project is searched for
    let f0 := (Command.findInFiles.run s0).1
    for q in ["\\chapter", "\\R ", "x\\alpha", "t\\d+", "\\\\", "\\to"] do
      let f1 := typed f0 q
      check s!"FE15 ({ui}) Find in Files shows `{q}` as typed" (queryOf f1 == q) (queryOf f1)
      let (f2, cs) := evs f1 [.key .enter {}]
      check s!"FE15 ({ui}) Find in Files searches for `{q}` as typed"
        (f2.search.query == q && hasJob cs fun | .searchFiles _ _ sq => sq.text == q | _ => false)
        s!"{f2.search.query} {repr cs}"
    -- Tab and Space after a backslash sequence are text too
    let ft := (evs (typed f0 "\\R") [.key .tab {}]).1
    check s!"FE15 ({ui}) Tab after `\\R` leaves the query alone" (queryOf ft == "\\R") (queryOf ft)
    -- `.*` turned on afterwards searches for the same text
    let (fr, _) := evs (typed f0 "t\\d+") [.key .enter {}]
    let (fr2, cr) := Command.searchToggleRegex.run fr
    check s!"FE15 ({ui}) `.*` on after `t\\d+` searches for `t\\d+`"
      (fr2.search.query == "t\\d+" &&
        hasJob cr fun | .searchFiles _ _ sq => sq.regex && sq.text == "t\\d+" | _ => false)
      fr2.search.query
    -- Replace in Files: the query and the replacement
    let r0 := (Command.replaceInFiles.run s0).1
    let r1 := typed r0 "\\alpha"
    check s!"FE15 ({ui}) Replace in Files' query as typed" (queryOf r1 == "\\alpha") (queryOf r1)
    let r2 := typed (evs r1 [.key .enter {}]).1 "\\beta"
    check s!"FE15 ({ui}) Replace in Files' replacement as typed" (queryOf r2 == "\\beta")
      (queryOf r2)
    -- the command palette and Go to File
    let p1 := typed (Command.palette.run s0).1 "\\alpha "
    check s!"FE15 ({ui}) the palette's query as typed" (queryOf p1 == "\\alpha ") (queryOf p1)
    let q1 := typed (Command.quickOpen.run s0).1 "\\to"
    check s!"FE15 ({ui}) Go to File's query as typed" (queryOf q1 == "\\to") (queryOf q1)
    -- with the editor's abbreviations switched off nothing changes either
    let o1 := typed (Command.findInFiles.run { s0 with abbrevEnabled := false }).1 "\\chapter"
    check s!"FE15 ({ui}) abbreviations off: as typed too" (queryOf o1 == "\\chapter") (queryOf o1)
    -- the editor still expands
    let e1 := typed s0 "\\alpha "
    check s!"FE15 ({ui}) the editor still expands `\\alpha `"
      ((e1.buf.getLine 0).startsWith "α ") (e1.buf.getLine 0)

/-! ### Go to File: the query and Enter in one frame -/

/-- The workspace scan's answer for `/w`. -/
def scanned : Event := .app (.treeScanned #["A.lean", "Lib/Rectangle.lean", "Lib/ZetaConj.lean"])

/-- Whether `cs` opens `p`. -/
def opens (cs : Array Cmd) (p : System.FilePath) : Bool := cs.any (· == .openFile p)

/-- The checks of Go to File's query and Enter in one frame. -/
def goToFileChecks (check : Check) : IO Unit := do
  for (ui, gui) in [("TUI", false), ("GUI", true)] do
    let s0 := base gui
    -- the scan is asked for by Go to File; the query and Enter come before its answer
    let (q0, c0) := s0.openQuickOpen
    check s!"FE15 ({ui}) Go to File asks for the workspace scan"
      (hasJob c0 fun | .scanWorkspace _ => true | _ => false) s!"{repr c0}"
    let keysIn := "ZetaConj".toList.map (fun c => Event.key (.char c) {}) ++ [.key .enter {}]
    let (q1, c1) := evs q0 keysIn
    check s!"FE15 ({ui}) Enter before the scan keeps the picker open"
      (q1.overlay.isSome && !opens c1 "/w/Lib/ZetaConj.lean") s!"{queryOf q1} {repr c1}"
    let (q2, c2) := evs q1 [scanned]
    check s!"FE15 ({ui}) the scan's answer opens the query's top match"
      (q2.overlay.isNone && opens c2 "/w/Lib/ZetaConj.lean") s!"{queryOf q2} {repr c2}"
    -- in one step: the query, Enter and the scan's answer
    let (q3, c3) := evs q0 (keysIn ++ [scanned])
    check s!"FE15 ({ui}) query, Enter and scan in one frame open the file"
      (q3.overlay.isNone && opens c3 "/w/Lib/ZetaConj.lean") s!"{queryOf q3} {repr c3}"
    -- with the scan there already, at once
    let (r0, _) := evs q0 [scanned]
    let (r1, c4) := evs r0 [.key .esc {}]
    let (r2, _) := r1.openQuickOpen
    let (r3, c5) := evs r2 keysIn
    check s!"FE15 ({ui}) with the scan cached, the query and Enter open the file at once"
      (r3.overlay.isNone && opens c5 "/w/Lib/ZetaConj.lean" && c4.isEmpty) s!"{repr c5}"
    -- a query typed after the pending Enter cancels it; Esc closes as usual
    let (t1, _) := evs q1 [.key (.char 'x') {}]
    let (t2, ct) := evs t1 [scanned]
    check s!"FE15 ({ui}) typing after a pending Enter cancels it"
      (t2.overlay.isSome && !opens ct "/w/Lib/ZetaConj.lean") s!"{queryOf t2} {repr ct}"
    let (u1, _) := evs q1 [.key .esc {}]
    let (u2, cu) := evs u1 [scanned]
    check s!"FE15 ({ui}) Esc after a pending Enter: nothing opens"
      (u2.overlay.isNone && !opens cu "/w/Lib/ZetaConj.lean") s!"{repr cu}"
    -- no match once the scan arrived: the picker stays open, nothing opens
    let (v1, _) := evs q0 ("qqqq".toList.map (fun c => Event.key (.char c) {}) ++ [.key .enter {}])
    let (v2, cv) := evs v1 [scanned]
    check s!"FE15 ({ui}) a pending Enter without a match leaves the picker open"
      (v2.overlay.isSome && !cv.any (· matches .openFile _)) s!"{queryOf v2} {repr cv}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  typedChecks check
  goToFileChecks check

end SearchScaleTests
