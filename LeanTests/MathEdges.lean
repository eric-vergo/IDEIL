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
3. **panes**: in the Markdown preview and the infoview a formula wider than its row is drawn once:
   an inline one broken between its parts (each of its ops drawn exactly once, on the rows its
   pieces take), a display one whole on its row, flush left, cut at the pane; no text is drawn in a
   formula's rectangle (`Notes2.md` at 1440 × 900 and 760 × 700 points, a message as `Panes3.lean`'s
   `#eval` prints it). A formula both engines reject shows its source in the error colour,
   underlined, as in the editor (`$\eps$`).
4. **advances**: a glyph KaTeX's faces lack (the double bar, the bullet, CJK in
   `\text`, an emoji) is laid out at the advance of the font that draws it, so no two glyphs of a
   line overlap; the shell measures each such character once (`Backend.glyphAdvance`) and lays the
   formulas out again before the frame, in the editor, the preview, the infoview and the hover;
   with the engine `auto` and no web view LeAnTeX draws them.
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
  check "store: Deep.lean at 1100 × 640: the tab, the side bar, the status bar after its formulas"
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
    { Screen.blank 10 2 with
      chrome := Array.replicate (PxFrame.opMax + 7) (.rect 0 0 1 1 .default) }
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
        let txt := String.join (rows.toList.map fun (_, _, cs) =>
          String.ofList (cs.toList.map (·.ch)))
        check s!"editor: the partly shown row at {hgt} points (scrolled {sub}) shows its formulas"
          (!txt.contains '$' && !fs.isEmpty) txt
      | none => check s!"editor: the row after the text at {hgt} points" false ""
  check "editor: some window heights leave a partly shown row" (tried ≥ 2) s!"{tried}"

/-! ## 3. The panes -/

/-- Whether screen cell `c` is blank (a space, or a formula's no-break space). -/
private def blankCell (c : Cell) : Bool := c.ch == ' ' || c.ch == '\u00A0'

/-- The formulas of `scr` inside the column range `[x0, x1)`, and what is wrong with them: text in
a formula's rectangle; an inline formula whose pieces do not draw each of its ops exactly once; a
display formula drawn more than once. -/
private def paneFaults (scr : Screen) (x0 x1 : Nat) : Array FormulaDraw × Array String :=
  Id.run do
  let fs := scr.formulas.filter fun d => x0 ≤ d.x && d.x < x1
  let mut bad : Array String := #[]
  for d in fs do
    for r in [d.y:d.y + d.h] do
      let cs := (scr.cells.getD r #[]).extract d.x (min (d.x + d.w) x1)
      if !cs.all blankCell then
        let txt := String.ofList (cs.toList.map (·.ch))
        bad := bad.push s!"text in the formula at ({d.x}, {r}): {txt}"
  for d in fs.filter (·.place == 2) do
    let same := fs.filter fun e =>
      e.place == 2 && e.ops.size == d.ops.size && e.ascent == d.ascent
    if same.size > 1 then
      bad := bad.push s!"a display formula drawn more than once at row {d.y}"
  return (fs, bad)

/-- Formula draws sorted by row, then column. -/
private def inRowOrder (fs : Array FormulaDraw) : Array FormulaDraw :=
  fs.qsort fun a b => a.y < b.y || (a.y == b.y && a.x < b.x)

/-- Whether `a` occurs in `b` as a run of consecutive elements. -/
private def runIn (a b : Array (Char × Nat)) : Bool :=
  (List.range (b.size + 1 - min (b.size + 1) a.size)).any fun i => b.extract i (i + a.size) == a

/-- The glyphs of an op list as (code point, face) pairs, in order. -/
private def glyphSeq (ops : Array ChromeOp) : Array (Char × Nat) :=
  ops.filterMap fun | .glyph _ _ ch f .. => some (ch, f) | _ => none

private def paneChecks (check : Check) : IO Unit := do
  let notes ← fixture "Notes2.md"
  let sum := "a_1 + a_2 + a_3 + a_4 + a_5 + a_6 + a_7 + a_8 + a_9 + a_{10} + a_{11} + a_{12} + " ++
    "a_{13} + a_{14} + a_{15} + a_{16} + a_{17} + a_{18} + a_{19} + a_{20}"
  for (w, h) in [(1440, 900), (760, 700)] do
    let s := gui notes "/w/Notes2.md" w h (engine := .lean)
    let (s, _) := s.openPreview false
    let s := R6B5aHit.settle s
    let scr := render s s.cols s.rows
    let (fs, bad) := paneFaults scr 0 s.cols
    -- the long sum: its pieces' glyphs, in row order, are the whole formula's, each once
    let whole := (s.texSized? sum false).map (glyphSeq ·.ops)
    let pieces := inRowOrder (fs.filter fun d => d.place != 2)
    let seq := pieces.foldl (fun acc d => acc ++ glyphSeq d.ops) #[]
    let sumOnce := whole.any fun g => runIn g seq
    -- seven inline formulas, the long sum broken over rows at the narrower width
    let broke := w > 1000 || pieces.size > 7
    check s!"panes: the preview at {w} × {h} draws each formula once, broken between its parts, no \
        text in a formula's rectangle"
      (bad.isEmpty && fs.size ≥ 4 && sumOnce && broke) s!"{bad} {fs.size} formulas, \
        {pieces.size} inline pieces"
    -- a rejected formula: its source in the error colour, underlined
    let err := (s.theme.diag .error).fg
    let rows := scr.cells.filter fun row =>
      has (String.ofList (row.toList.map (·.ch))) "$\\eps$"
    let marked := rows.any fun row =>
      let txt := String.ofList (row.toList.map (·.ch))
      match txt.splitOn "$\\eps$" with
      | pre :: _ :: _ => (row.extract pre.length (pre.length + 6)).all fun c =>
          c.style.fg == err && c.style.underline
      | _ => false
    check s!"panes: a formula both engines reject shows its source, red and underlined, in the \
        preview ({w} × {h})" marked s!"{rows.size} rows with it"
  -- the same in the infoview: a message's long inline formula and a wide display matrix
  let msg := s!"long ${sum} + {sum}$ end and wide\n$$\\begin\{pmatrix} a & b & c & d & e & f & \
    g & h & i & j & k & l & m & n & o & p & q & r & s & t \\end\{pmatrix}$$\ncloses and $\\eps$"
  let s := PaneMath.infoState #[msg]
  let rc := (layout s).infoview
  let scr := render s s.cols s.rows
  let (fs, bad) := paneFaults scr rc.x (rc.x + rc.w)
  let whole := (s.texSized? (sum ++ " + " ++ sum) false).map (glyphSeq ·.ops)
  let pieces := inRowOrder (fs.filter fun d => d.place != 2)
  let seq := pieces.foldl (fun acc d => acc ++ glyphSeq d.ops) #[]
  check "panes: the infoview draws each formula once, the long one broken over rows, no text in a \
      formula's rectangle"
    (bad.isEmpty && pieces.size ≥ 2 && whole.any (· == seq)) s!"{bad} {pieces.size} pieces"
  let rows := PaneMath.rowText s
  check "panes: the infoview shows a rejected formula's source" (rows.any (has · "$\\eps$"))
    s!"{rows}"
  -- the Markdown renderer alone: a look that rejects `\eps` gives its source in the error style
  let th := Theme.gui
  let look : Markdown.MathLook := fun tex _ =>
    if tex == "\\eps" then .failed "KaTeX parse error: Undefined control sequence: \\eps"
    else .pending
  let ls := Markdown.render "a bad $\\eps$ here" 60 th {} (some look)
  let segs := ls.flatMap (·.segs)
  check "panes: Markdown.render shows a rejected formula's source in the error style, not ε"
    (segs.any fun (t, st) => t == "$\\eps$" && st.fg == (th.diag .error).fg && st.underline)
    s!"{segs.map (·.1)}"

/-! ## 4. Advances of glyphs KaTeX's faces lack -/

/-- Formulas whose glyphs KaTeX's faces lack, as Mathlib's docstrings write them. -/
def otherGlyphs : Array String :=
  #["‖x‖ ≤ 1", "‖p n‖ ≤ 1", "f • m = f(a) • m", "\\text{日本} + x", "x = 😀"]

/-- The stub's measurement of every character `s`'s frame wants, laid out again. -/
def measured (s : State) : State :=
  let ws := s.texWants (Draw.frame s)
  (s.texMeasured (ws.map fun (f, c) => ((f, c), some (Stub.stubAdvance c)))).prepareFrame

/-- The pairs of glyphs of a display list on one baseline, one after the other, that overlap: the
second starts before the first's advance ends (KaTeX's advance for a face's own character, `adv`'s
for the others), less 0.01 em. -/
def overlaps (dl : LeAnTeX.DisplayList) (adv : TexMath.Advances) : Array (Char × Char) := Id.run do
  let gs := dl.items.filterMap fun
    | .glyph f c x y size e .. => some (f, c, x, y, size, e)
    | _ => none
  let mut out : Array (Char × Char) := #[]
  for i in [1:gs.size] do
    let (f, c, x, y, size, e) := gs[i - 1]!
    let (_, c', x', y', _, _) := gs[i]!
    if y != y' then continue
    let w : LeAnTeX.Em := if e then (LeAnTeX.Display.charWidth f c).1 else
      match (adv[(f.name, c)]?).bind id with
      | some n => LeAnTeX.Em.ofRatio n 100000
      | none => (LeAnTeX.Display.charWidth f c).1
    if (x' - (x + w * size)).raw < -(LeAnTeX.Em.ofRatio 1 100).raw then out := out.push (c, c')
  return out

private def advanceChecks (check : Check) : IO Unit := do
  -- the layout: with the fonts' advances no glyph overlaps the next; without them some do
  let mut fixed := 0
  for tex in otherGlyphs do
    match TexMath.layout tex false with
    | .ok l0 =>
      let adv : TexMath.Advances := l0.missing.foldl (init := {}) fun m (f, c) =>
        m.insert (f, c) (some (Stub.stubAdvance c))
      match TexMath.layout tex false adv with
      | .ok l =>
        check s!"advances: {tex}: glyphs its faces lack, laid out at their fonts' advances, \
            overlap nothing" (!l0.exact && !l0.missing.isEmpty && l.missing.isEmpty &&
              (overlaps l.dl adv).isEmpty) s!"{l0.missing} {overlaps l.dl adv}"
        if !(overlaps l0.dl adv).isEmpty then fixed := fixed + 1
      | .error e => check s!"advances: {tex} lays out" false e
    | .error e => check s!"advances: {tex} lays out" false e
  check "advances: KaTeX's stand-in advances made glyphs overlap (what the measured ones fix)"
    (fixed ≥ 3) s!"{fixed}"
  -- the editor: the frame wants them measured, then draws them from the measured layout
  let uni ← fixture "Uni.lean"
  for engine in [MathEngine.lean, .auto] do
    let s := gui uni "/w/Uni.lean" 1440 900 (engine := engine) (render := false)
    let w0 := s.texWants (Draw.frame s)
    let s := measured s
    let sp := (s.cur.math.on 2)[0]?
    let ok := sp.any fun sp => match s.mathShown? sp with
      | some (.tex l _) => l.missing.isEmpty && (overlaps l.dl s.texAdv).isEmpty
      | _ => false
    check s!"advances: the editor measures the characters once and draws them without overlap \
        ({repr engine}, no web view)"
      (!w0.isEmpty && (s.texWants (Draw.frame s)).isEmpty && ok) s!"{w0}"
  -- with the web view, `auto` still sends such a formula to KaTeX
  let s := gui uni "/w/Uni.lean" 1440 900 (engine := .auto)
  check "advances: with the web view, `auto` asks KaTeX for a formula with other fonts' glyphs"
    (s.mathRequests.2.any (·.tex == "‖p n‖ ≤ 1")) s!"{s.mathRequests.2.map (·.tex)}"
  -- the shell: the stub measures each character once, before the frame
  let (r, b) ← V3Chrome.pxShell 1440 900
  let st := gui uni "/w/Uni.lean" 1440 900 (engine := .lean)
  let some sh ← step b {} { st } | check "advances: shell step" false ""; return
  let log ← Stub.take r
  let asked := log.filter (·.startsWith "glyph advance")
  check "advances: the shell measures the wanted characters once, before the frame it draws"
    (!asked.isEmpty && asked.size == asked.toList.eraseDups.length &&
      (sh.st.texWants (Draw.frame sh.st)).isEmpty) s!"{asked}"
  -- the infoview and the hover
  let si := measured (PaneMath.infoState #["norm $‖x‖ ≤ 1$ and $f • m$"])
  check "advances: the infoview's formulas are measured too"
    ((si.texWants (Draw.frame si)).isEmpty && si.texAdv.size ≥ 2) s!"{si.texAdv.size}"
  let sh0 := PaneMath.hoverScene "The norm $‖x‖ ≤ 1$ and $x₀$."
  let w0 := sh0.texWants (Draw.frame sh0)
  let shv := measured sh0
  check "advances: the hover's formulas are measured too"
    (!w0.isEmpty && (shv.texWants (Draw.frame shv)).isEmpty) s!"{w0}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  storeChecks check
  editorChecks check
  paneChecks check
  advanceChecks check

end LeanTests.MathEdges
