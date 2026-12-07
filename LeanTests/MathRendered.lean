/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.UI.MathView
import LeanTests.PixelChromeBase
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Rendered math in the GUI

Rendered math in the editor and the Markdown preview (`docs/design/math-renderer.md`;
run from `LeanTests/Gui.lean`'s `main`), on states the stub backend draws: the formulas LeAnTeX
lays out in the frame that shows them.

1. The reducer: a formula's cells (blank) and its `FormulaDraw` at the span, display blocks of
   their laid-out rows; a keystroke lays out only the formula it changed; a rejected formula shows
   its source with the error squiggle (not while the caret is inside) and KaTeX's message in the
   hover and the block row; the hover over a concealed span shows its source; the counts.
2. The Markdown preview: formulas in its rows (`math` / `mathBlock` spans), the approximation
   where a formula is not drawn.
3. `IDEIL_MATH_PREVIEW` is a run override (the config keeps the stored value); up / down landing
   on a formula keep the column of its source; Page Down counts block rows.
4. The keystroke frame with 50 drawn formulas (printed; ≤ 9 ms).
-/

namespace MathRendered

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Lang
open LeanTests.Support (Check)
open Ideil.Lang.MathScan

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- A pixel-chrome GUI state on one Lean file `txt` with the math preview on (`on`), prepared for
its first frame (the formulas on screen laid out). -/
def gui (txt : String) (path : String := "/w/M.lean") (on : Bool := true) : State :=
  let s := PixelChromeBase.guiPx 1200 800
  let d : EditorDoc :=
      ({ buf := Buffer.ofString txt, doc := { path := path } } : EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := on }
  s.prepareFrame

/-- The composed frame. -/
def frame (s : State) : Screen := PxFrame.screen s (render s s.cols s.rows)

private def textRow (s : State) (scr : Screen) (r : Nat) : String :=
  let t := (layout s).text
  String.ofList ((scr.rowText (t.y + r)).toList.drop t.x)

private def at' (s : State) (p : Pos) : State := (s.setBuf (s.buf.setCursor p)).prepareFrame

private def key (s : State) (k : Key) (m : Mods := {}) : State :=
    ((update s (.key k m)).1).prepareFrame

private def src : String :=
    "def a := 1\n-- the square $x^2$ here\n/-- $$\\sum_i i$$ -/\ndef b := 2\n-- bad $\\frac{1$ \
          end\n"

private def reducerChecks (check : Check) : IO Unit := do
  let s2 := gui src
  let t := (layout s2).text
  let sq := (s2.cur.math.on 1)[0]!
  let n := s2.mathCells sq
  let scr0 := render s2 s2.cols s2.rows
  let fs := scr0.formulas
  check "view: the concealed span's cells are blank, the formula drawn over them"
    (n < "$x^2$".length && (textRow s2 scr0 1).startsWith
      ("-- the square " ++ String.ofList (List.replicate n ' ') ++ " here"))
    s!"{n} {textRow s2 scr0 1}"
  let comp := (frame s2).formulas
  check
      "view: an inline formula (place 1) and a display block (place 2), clipped to the \
            text area"
    (comp.size == 2 && comp.any (·.place == 1) && comp.any (·.place == 2) &&
        comp.all (·.clip.isSome)) s!"{comp.map (·.place)}"
  let rows := s2.mathExtraRows 2
  check
      "view: the inline formula covers the span's cells on its row, the block its rows \
            below line 3"
    (fs.any (fun d => d.place == 1 && d.x == t.x + 14 && d.y == t.y + 1 && d.w == n && d.h == 1) &&
     fs.any (fun d => d.place == 2 && d.y == t.y + 3 && d.h == rows))
    s!"{fs.map fun d => (d.place, d.x, d.y, d.w, d.h)}"
  check "rows: the block takes its laid-out rows (line 4 two rows further down)"
    ((s2.viewRows t.h).rowOf? 3 == some 5 && rows == 2)
        s!"{(s2.viewRows t.h).rowOf? 3}"
  -- the error: the source, squiggled, KaTeX's message in the hover
  let bad := (s2.cur.math.on 4)[0]!
  check "error: KaTeX's message kept, the span shows its source"
      ((s2.mathError? bad).any (has · "KaTeX parse error") &&
    (textRow s2 (render s2 s2.cols s2.rows) 6).startsWith "-- bad $\\frac{1$ end")
    (textRow s2 (render s2 s2.cols s2.rows) 6)
  let cells := (render s2 s2.cols s2.rows).cells[t.y + 6]!
  check "error: the squiggle (underline in the error colour) on the span only"
    ((cells[t.x + 7]!).style.underline && (cells[t.x + 7]!).style.fg == (s2.theme.diag .error).fg &&
        !(cells[t.x + 3]!).style.underline) ""
  let inBad := at' s2 ⟨4, 10⟩
  check "error: no squiggle while the caret is inside"
      (!((render inBad inBad.cols inBad.rows).cells[t.y + 6]![t.x + 7]!).style.underline) ""
  let hv := s2.mathHover? (t.x + 8) (t.y + 6)
  check "hover: KaTeX's message over a failed span"
      (hv.any fun h =>
        h.sig == "$\\frac{1$" && h.doc.startsWith "KaTeX: " && !has h.doc "KaTeX parse error")
        s!"{hv.map (·.doc)}"
  let hv2 := s2.mathHover? (t.x + 15) (t.y + 1)
  check "hover: the source over a concealed span"
      (hv2.any fun h => h.sig == "$x^2$" && h.doc.isEmpty && h.byMouse) s!"{hv2.map (·.sig)}"
  check "hover: the source over a display block's row"
      ((s2.mathHover? (t.x + 4) (t.y + 4)).any (·.sig == "$$\\sum_i i$$")) ""
  check "hover: nothing over plain text" ((s2.mathHover? (t.x + 2) (t.y + 1)).isNone) ""
  -- the mouse rests over the span: the hover comes from the reducer, no engine request
  let rest := { s2 with mouseRest? := some (t.x + 15, t.y + 1, 0), nowMs := 10_000 }
  let (rested, _) := rest.navTick
  check "hover: a resting mouse over a formula opens it"
      (rested.hover?.any (·.sig == "$x^2$") && rested.navReq?.isNone) ""
  -- the same through the reducer's events: a motion, then ticks past the rest delay
  let (mv, _) :=
      update { s2 with nowMs := 5_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 8, row := t.y + 6 })
  let (mv2, _) := update mv (.tick 5_100)
  let (mv3, _) := update mv2 (.tick 6_000)
  check "hover: events (motion, rest) over a failed span open KaTeX's message"
    (mv3.hover?.any (has ·.doc "KaTeX"))
        s!"rest {mv.mouseRest?} asked {mv3.mouseHoverAsked} hover {mv3.hover?.map (·.sig)}"
  let (mc, _) :=
      update { mv3 with nowMs := 7_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 15, row := t.y + 1 })
  let (mc2, _) := update mc (.tick 7_100)
  let (mc3, _) := update mc2 (.tick 8_000)
  check "hover: events over a concealed span (after another hover) open its source"
    (mc3.hover?.any (·.sig == "$x^2$"))
        s!"rest {mc.mouseRest?} asked {mc3.mouseHoverAsked} hover {mc3.hover?.map (·.sig)}"
  -- after a rest on an identifier (an engine hover request), over a formula
  let (me, _) :=
      update { mc3 with nowMs := 9_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 1, row := t.y })
  let (me2, _) := update me (.tick 10_000)
  let (mf, _) :=
      update { me2 with nowMs := 11_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 15, row := t.y + 1 })
  let (mf2, _) := update mf (.tick 11_100)
  let (mf3, _) := update mf2 (.tick 12_000)
  check "hover: over a formula after an engine hover request"
    (mf3.hover?.any (·.sig == "$x^2$"))
        s!"req {me2.navReq?.isSome} rest {mf.mouseRest?} asked {mf3.mouseHoverAsked} hover \
              {mf3.hover?.map (·.sig)}"
  -- keystrokes in code lay out nothing; typing in a formula lays out the new one only
  let k1 := key (at' s2 ⟨0, 10⟩) (.char '2')
  check "keystroke: an edit outside the formulas lays out none"
      (k1.texCache.size == s2.texCache.size) s!"{k1.texCache.size} {s2.texCache.size}"
  let k2 := key (at' k1 ⟨1, 18⟩) (.char '3')
  let added := k2.texCache.toList.filter fun (k, _) => !k1.texCache.contains k
  check "keystroke: an edit in a formula lays out its new TeX only"
      (added.map (·.1) == [TexMath.key "x^23" false]) s!"{added.map (·.1)}"
  check "math rendered: the counts of rendered and failed formulas"
      (s2.mathCounts == (2, 1)) s!"{s2.mathCounts}"

private def markdownChecks (check : Check) : IO Unit := do
  let th := Theme.gui
  let md := "Inline $e^{i\\pi}$ here.\n\n$$\n\\sum_k k\n$$\n\nCode `$x$` stays.\n"
  let look : Markdown.MathLook := fun tex d =>
      .drawn s!"k{tex.length}" (if d then 9 else 4) (if d then 3 else 1)
  let ls := Markdown.render md 60 th {} (some look)
  let b := Infoview.layoutLines ls 60
  let spans := b.spans.flatMap id
  check "preview: an inline formula's no-break spaces under a `math` span"
    (spans.any (fun (a, z, r) => r.kind == "math" && z - a == 4) &&
        has (Infoview.rowStrings b.rows)[0]! "Inline      here.") s!"{Infoview.rowStrings b.rows}"
  check "preview: a display paragraph → a block of its rows (`mathBlock`, 3 rows)"
    (spans.any (fun (_, _, r) => r.kind == "mathBlock" && r.line == 3)) ""
  check "preview: code spans keep their `$`"
      (has ("\n".intercalate (Infoview.rowStrings b.rows).toList) "$x$") ""
  let ls0 := Markdown.render md 60 th {} (some fun _ _ => .pending)
  check "preview: the approximation where a formula is not drawn (the terminal)"
      (has ("\n".intercalate (Infoview.rowStrings (Infoview.layoutLines ls0 60).rows).toList) "∑")
      ""
  let plain := Markdown.render md 60 th
  check "preview: math off → unchanged rows"
      ((Infoview.rowStrings (Infoview.layoutLines plain 60).rows).any (has · "$e^{i\\pi}$")) ""
  check "preview: formulas listed for the layout"
      ((Markdown.formulas (md.splitOn "\n").toArray).size == 2) ""

private def miscChecks (check : Check) : IO Unit := do
  -- the run override is not saved
  let s := gui src
  let ov := { s with mathPreview := true, mathOverride := true, configSaved :=
                       { mathPreview := some false } }
  check "config: IDEIL_MATH_PREVIEW=on for the run, the stored `off` stays"
      (ov.uiConfig.mathPreview == some false) s!"{repr ov.uiConfig.mathPreview}"
  let (tg, _) := update ov (.app (.command .toggleMathPreview))
  let (tg2, _) := update tg (.app (.command .toggleMathPreview))
  check "config: the toggle is the user's choice (saved)"
      (!tg.mathOverride && tg2.uiConfig.mathPreview == some true) ""
  let none0 := { s with mathPreview := true, mathOverride := true, configSaved := {} }
  check "config: with no stored value nothing is written" (none0.uiConfig.mathPreview == none)
      ""
  -- vertical moves landing on a formula: the column of its source
  let s2 := gui "-- abcdefghijklmnopqrst\n-- the square $x^2$ here\n"
  let d0 := at' s2 ⟨0, 16⟩
  let d1 := key d0 .down
  check "down onto a formula: the caret keeps its column in the revealed source"
      (d1.buf.cur == ⟨1, 16⟩) s!"{repr d1.buf.cur}"
  let one := gui "# T\n$$a + b$$\nafter\n" (path := "/w/N.md")
  let o1 := key (at' one ⟨0, 2⟩) .down
  check "down onto a line holding only a display formula: into its source at the column"
      (o1.buf.cur == ⟨1, 2⟩) s!"{repr o1.buf.cur}"
  -- typing TeX in a formula: no abbreviation (`\sum` stays); outside a formula and with the preview
  -- off it still expands
  let ty (st : State) (txt : String) : State := txt.foldl (fun st c => key st (.char c)) st
  let tx := ty (at' (gui "-- see \n") ⟨0, 7⟩) "$\\sum_i$ \\to "
  check "typing TeX: no abbreviation inside `$…$` in a comment, one after it"
    (tx.buf.getLine 0 == "-- see $\\sum_i$ → ") (tx.buf.getLine 0)
  -- keys faster than frames: no `prepareFrame` between them (the spans stale)
  let fast := "/-- $\\sum_i$".foldl (fun st c => (update st (.key (.char c) {})).1)
      (at' (gui "\ndef x := 1\n") ⟨0, 0⟩)
  check "typing TeX: keys faster than frames, a new docstring: no abbreviation"
      (fast.buf.getLine 0 == "/-- $\\sum_i$") (fast.buf.getLine 0)
  let tOff := ty (at' (gui "-- see \n" (on := false)) ⟨0, 7⟩) "$\\sum_i$"
  check "typing TeX: the preview off → abbreviations as before"
      (tOff.buf.getLine 0 != "-- see $\\sum_i$") (tOff.buf.getLine 0)
  let tCode := ty (at' (gui "def f := 1\n") ⟨0, 10⟩) " $ \\to "
  check "typing TeX: `$` in code is not math (the abbreviation expands)"
      (has (tCode.buf.getLine 0) "→") (tCode.buf.getLine 0)
  -- Page Down counts the block rows
  let many := "\n".intercalate
      ((List.range 80).map fun i => if i % 4 == 0 then s!"-- $$x_\{{i}}$$" else s!"def d{i} := {i}")
  let pm := gui many
  let h := (layout pm).text.h
  let pd := key pm .pageDown
  let rows := (List.range pd.buf.cur.line).foldl (fun n l => n + 1 + pm.mathExtraRows l) 0
  check "Page Down: a page of rows (blocks counted), not of lines"
      (pd.buf.cur.line < h && rows ≤ h && rows + 3 > h)
    s!"line {pd.buf.cur.line} rows {rows} h {h}"

/-- The keystroke frame with the formulas drawn, timed (a timing unit: the timing stage of
`scripts/qa.sh` runs it). -/
def timing (check : Check) : IO Unit := do
  let body := (List.range 2000).map fun i =>
    if i % 2 ==
        0 then s!"-- $\\alpha_\{{i % 7}}$ and $x^2 + \\beta$ {i}" else s!"def d{i} : Nat := {i}"
  let txt := "\n".intercalate body
  let mut res : Array LeanTests.Support.Note := #[]
  let mut times : Array LeanTests.Support.Span := #[]
  for on in [false, true] do
    let s := at' (gui txt (on := on)) ⟨21, 5⟩
    let drawn := (frame s).formulas.size
    let n := 40
    let (_, all) ← LeanTests.Support.timeOf do
      let mut st := s
      let mut k := 0
      for _ in [0:n] do
        st := (update st (.key (.char 'x') {})).1
        st := st.prepareFrame
        let scr := frame st
        k := k + scr.formulas.size
      return k
    let one := all / n
    times := times.push one
    res := res.push note!"{if on then "on" else "off"} {one.usText} µs ({drawn} formulas)"
  -- the named targets (set every frame of a scripted run, `Backend.setTargets`) with the
  -- formulas' `math:<i>` among them
  for on in [false, true] do
    let s := at' (gui txt (on := on)) ⟨21, 5⟩
    let (_, all) ← LeanTests.Support.timeOf do
      let mut n := 0
      for _ in [0:20] do n := n + (PxTargets.lines s).size
      return n
    res := res.push note!"targets {if on then "on" else "off"} {(all / 20).usText} µs"
  LeanTests.Support.say
      note!"keystroke frame (update + prepareFrame + render + composition, 1200×800 \
            pt, 2000 lines, drawn formulas): {LeanTests.Support.Note.join ", " res}"
  LeanTests.Support.boundCheck check
      "timing: a keystroke frame with the formulas drawn stays under 9 ms"
    (times.getD 1 .zero) (.ofMs 9) (LeanTests.Support.Note.join ", " res) (strict := true)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  reducerChecks check
  markdownChecks check
  miscChecks check

end MathRendered
