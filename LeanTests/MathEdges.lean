/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneMath
import LeanTests.ThCompose
import IdeilGui.Probe
import LeanTests.Support

/-!
# The math preview at its edges

Formulas where they meet the rest of the window, as the TeX QA pass found them (run from
`LeanTests/Gui.lean`'s `main`; `IDEIL_MATH_EDGES_ONLY=1`: these checks with the math back end's
and the panes' formula checks). The fixtures are the pass's, in `tests/fixtures/math/qa/`.

1. **store**: a formula-dense window (`Dense.lean` at 2560 × 1440 points zoomed out three times,
   with the command palette open) and one with very large formulas (`Deep.lean` at 1100 × 640
   points) compose frames whose every op reaches the GUI's op store: the chrome, the overlays and
   the caret are never lost to content.
2. **editor**: an inline formula cut by the text area's right edge starts at its own first cell,
   flush left, and is clipped before the `»` mark (`Long.lean` at 1100 × 640 points); formulas
   both engines reject keep their red, squiggled source without the web view, with the engine
   `lean` and with `auto` (`Bad.lean`); the partly visible row under the last whole one shows its
   formulas, not their source (`Dense.lean` at heights that leave such a row, and scrolled by part
   of a row).
-/

namespace LeanTests.MathEdges

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- A QA fixture's text. -/
def fixture (name : String) : IO String :=
  IO.FS.readFile (System.FilePath.mk "tests/fixtures/math/qa" / name)

/-- A pixel-chrome GUI state on `txt` (`path`) in a `w × h` point window at 2x, the editor font
at `fontPt` points (12, the default; each zoom step one point), the math preview on with engine
`engine`, chrome on. -/
def gui (txt : String) (path : String) (w h : Nat) (fontPt : Nat := 12)
    (engine : MathEngine := .auto) (render : Bool := true) : State :=
  let s := V1Pixel.guiPx w h (m := { icons := true })
  let g : PxGeom :=
    { s.pxGeom.get! with cellW := 722 * fontPt / 12, cellH := 150 * fontPt, fontPt := fontPt }
  let d : EditorDoc :=
      ({ buf := Buffer.ofString txt, doc := { path := path } } : EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := true, mathRender := render,
                    mathEngine := engine, pxGeom := some g }
  let (cols, rows) := PxFrame.gridFor s g
  R6B5aHit.settle { s with cols, rows }

/-! ## 1. The op store -/

/-- The texts of a frame's chrome ops, in order, with their op index. -/
private def texts (scr : Screen) : Array (Nat × String) :=
  scr.chrome.zipIdx.filterMap fun (op, i) =>
    match (ChromeOp.unshift op).2.2 with | .text _ _ t .. => some (i, t) | _ => none

/-- The index of the last formula op (a glyph, rule or mask) of a frame's chrome. -/
private def lastFormulaOp (scr : Screen) : Nat :=
  scr.chrome.zipIdx.foldl (init := 0) fun n (op, i) =>
    match op with | .glyph .. | .rule .. | .bitmap .. => i | _ => n

/-- Whether every one of `labels` is the text of a chrome op after the formulas' ops, every op of
the frame within the op store's room, no formula left out. -/
private def chromeKept (scr : Screen) (labels : Array String) : Bool :=
  let after := (texts scr).filter (·.1 > lastFormulaOp scr)
  labels.all (fun l => after.any (has ·.2 l)) && PxFrame.storeUse scr.chrome ≤ PxFrame.opMax &&
    scr.formulasCut == 0

private def storeChecks (check : Check) : IO Unit := do
  -- the store's sizes as C has them
  let px := "c/ideil_gui_px.c"
  let sizes := (← ThCompose.cDefine px "NOPS", ← ThCompose.cDefine px "NPOOL",
    ← ThCompose.cDefine px "MAXOPS", ← ThCompose.cDefine px "MAXPOOL")
  check "store: the Lean sizes mirror the C store's (NOPS, NPOOL, MAXOPS, MAXPOOL)"
    (sizes == (some Draw.opStore, some Draw.textPool, some PxFrame.opMax, some PxFrame.poolMax))
    s!"{sizes}"
  -- Dense.lean at 2560 × 1440 points zoomed out three times, the command palette open: more
  -- formula ops than the store's first size, and every chrome and overlay op after them
  let dense ← fixture "Dense.lean"
  for engine in [MathEngine.auto, .lean] do
    let s := gui dense "/w/Dense.lean" 2560 1440 (fontPt := 9) (engine := engine)
    let s := R6B5aHit.run1 s .palette
    let f := Draw.frame s
    let labels := #["Ln 1, Col 1", "Dense.lean", "IDEiL commands", "Lean: Restart Engine"]
    check s!"store: Dense.lean zoomed out, palette open ({repr engine}): more than 500 formulas, \
        more ops than the store's first {Draw.opStore}, the palette, status bar and breadcrumbs \
        after them"
      (f.formulas.size > 500 && PxFrame.storeUse f.chrome > Draw.opStore && chromeKept f labels &&
        (Probe.overlayText s).startsWith "pick")
      s!"{f.formulas.size} formulas, {PxFrame.storeUse f.chrome} entries, cut {f.formulasCut}, \
        {(texts f).filter (·.1 > lastFormulaOp f) |>.map (·.2) |>.filter (· != "")}"
  -- Deep.lean at 1100 × 640 points: three very large formulas
  let deep ← fixture "Deep.lean"
  let s := gui deep "/w/Deep.lean" 1100 640
  let f := Draw.frame s
  check "store: Deep.lean at 1100 × 640: the tab, the side bar and the status bar after its formulas"
    (PxFrame.storeUse f.chrome > Draw.opStore && chromeKept f #["Deep.lean", "Ln 1, Col 1"])
    s!"{PxFrame.storeUse f.chrome} entries, \
      {(texts f).filter (·.1 > lastFormulaOp f) |>.map (·.2) |>.filter (· != "")}"
  -- through the stub shell: the store holds the frame's every op, nothing dropped
  let (r, b) ← V3Chrome.pxShell 1100 640
  let some _ ← step b {} { st := s } | check "store: shell step" false ""; return
  let _ ← Stub.take r
  let (n, _, d) ← IdeilGui.storeLast.get
  check "store: the shell sends Deep.lean's frame whole: the store's entries, none dropped"
    (n > Draw.opStore && d == 0) s!"{n} {d}"
  -- a frame past the store's last entry: the ops past it are counted as dropped (`store` probe)
  let before ← IdeilGui.storeDropped.get
  let big : Screen :=
    { Screen.blank 10 2 with chrome := Array.replicate (PxFrame.opMax + 7) (.rect 0 0 1 1 .default) }
  IdeilGui.noteStore b big
  let (_, _, d) ← IdeilGui.storeLast.get
  let total ← IdeilGui.storeDropped.get
  IdeilGui.storeDropped.set before
  check "store: ops past the store's room are counted as dropped, not lost silently"
    (d == 7 && total == before + 7) s!"{d} {total - before}"
  -- content gives way: with room for only some formulas the frame keeps its chrome
  let ofs : Array (Array ChromeOp) := #[#[.rule 0 0 1 1 .default, .rule 0 0 1 1 .default],
    #[.rule 0 0 1 1 .default], #[.rule 0 0 1 1 .default, .rule 0 0 1 1 .default]]
  let (kept, cut) := PxFrame.formulaRun ofs 3
  check "store: formulas past the room are left out whole and counted (formulasCut)"
    (kept.size == 3 && cut == 1) s!"{kept.size} {cut}"

/-- Guard for the whole stub suite: no frame of the run dropped an op from the op store. -/
def noDrops (check : Check) : IO Unit := do
  let d ← IdeilGui.storeDropped.get
  check "store: no frame of the stub suite dropped an op from the op store" (d == 0) s!"{d}"

/-! ## 2. The editor -/

/-- The cells of screen row `y` from column `x`, as text. -/
private def rowFrom (scr : Screen) (y x : Nat) : String :=
  String.ofList ((scr.rowText y).toList.drop x)

private def editorChecks (check : Check) : IO Unit := do
  -- a formula cut by the right edge: Long.lean's fourth line (a rejected `$\eps > 0$` before it)
  let long ← fixture "Long.lean"
  for engine in [MathEngine.lean, .auto] do
    let s := gui long "/w/Long.lean" 1100 640 (engine := engine)
    let l := layout s
    let t := l.text
    let right := t.x + t.w
    let scr := render s s.cols s.rows
    let row := t.y + 3
    let cut := scr.formulas.filter fun d => d.y == row && d.x + d.w ≥ right - 1
    let text := rowFrom scr row t.x
    let ok := cut.size == 1 && cut.all fun d =>
      let a := PxFrame.rectPt l.px.get! (PxFrame.tiles s) ⟨d.x, d.y, d.w, d.h⟩
      let o := PxFrame.formulaOrigin s.pxGeom.get! a d
      d.place == 9 && o.1 ≥ a.x * 100 && (d.clip.any fun (cx, _, cw, _) => cx + cw ≤ right - 1)
    check s!"editor: a formula cut by the right edge starts at its first cell, flush left, \
        clipped before the » mark ({repr engine})"
      (ok && has text "and a long " && (scr.rowText row).endsWith "»")
      s!"{cut.map fun d => (d.x, d.w, d.place, d.clip)} right {right} {text}"
  -- rejected formulas keep their source in the error colour, squiggled, without the web view
  let bad ← fixture "Bad.lean"
  for engine in [MathEngine.lean, .auto] do
    let s := gui bad "/w/Bad.lean" 1100 640 (engine := engine) (render := false)
    let t := (layout s).text
    let scr := render s s.cols s.rows
    let err := (s.theme.diag .error).fg
    let marked (r : Nat) (src : String) : Bool :=
      let cs := (scr.cells.getD (t.y + r) #[]).extract t.x (t.x + t.w)
      let txt := String.ofList (cs.toList.map (·.ch))
      match (txt.splitOn src) with
      | pre :: _ :: _ =>
        let a := pre.length
        (cs.extract a (a + src.length)).all fun c => c.style.fg == err && c.style.underline
      | _ => false
    check s!"editor: formulas both engines reject show their source red and squiggled without \
        the web view ({repr engine})"
      (marked 2 "$\\eps > 0$" && marked 3 "$\\frac{a}{b$" && marked 4 "$a $b$")
      s!"{rowFrom scr (t.y + 2) t.x}"
  -- the partly visible row under the last whole one shows its formulas
  let dense ← fixture "Dense.lean"
  let mut tried := 0
  for hgt in [880, 884, 888, 893, 897] do
    for sub in [0, 700] do
      let s := gui dense "/w/Dense.lean" 1440 hgt
      let s := if sub == 0 then s else
        R6B5aHit.settle (s.modifyDoc fun d => { d with scrollLine := 3, scrollSub := sub })
      let l := layout s
      if s.textRowsAfter l == 0 then continue
      tried := tried + 1
      match afterText? s l with
      | some (rows, (_, fs), _) =>
        let txt := String.join (rows.toList.map fun (_, _, cs) => String.ofList (cs.toList.map (·.ch)))
        check s!"editor: the partly shown row at {hgt} points (scrolled {sub}) shows its formulas"
          (!txt.contains '$' && !fs.isEmpty) txt
      | none => check s!"editor: the row after the text at {hgt} points" false ""
  check "editor: some window heights leave a partly shown row" (tried ≥ 2) s!"{tried}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  storeChecks check
  editorChecks check

end LeanTests.MathEdges
