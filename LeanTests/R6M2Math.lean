/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.UI.MathView
import LeanTests.V1Pixel
import LeanTests.V3Chrome
import LeanTests.Support

/-!
# Rendered math in the GUI

Rendered math in the GUI (`docs/decisions/WP6-M2-renderer.md`; run from
`LeanTests/Gui.lean`'s `main`), on the stub backend (its renderer answers deterministically,
`Stub.stubMath`):

1. `MathImg`: the key (stable, one per TeX / display / size / colour / scale), the result lines,
   cells and rows from points.
2. The reducer with bitmaps: requests once per distinct key (none on a keystroke that changes no
   formula), answers → the bitmap's cells (blank) and an `image mem` draw at the span, display
   blocks of the bitmap's rows, a theme change → new keys, `lost` → asked again; an error → the
   source with the error squiggle (not while the caret is inside) and KaTeX's message in the hover
   and the block row; the hover over a concealed span shows its source.
3. The stub shell (`Loop.step`): `math render` lines once per key, `image mem` lines after the
   answers.
4. The Markdown preview: bitmaps in its rows (`math` / `mathBlock` spans), the approximation
   before.
5. `IDEIL_MATH_PREVIEW` is a run override (the config keeps the stored value); up / down landing
   on a formula keep the column of its source; Page Down counts block rows.
6. The keystroke frame with 50 drawn formulas (printed; ≤ 9 ms).
-/

namespace R6M2Math

open Ideil.Core Ideil.Term Ideil.UI IdeilGui Ideil.Lang
open LeanTests.Support (Check)
open Ideil.Lang.MathScan

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- A pixel-chrome GUI state on one Lean file `txt` with the preview and the bitmap renderer on
(`MathEngine.katex`: the KaTeX bitmaps these checks are about; `engine` another). -/
def gui (txt : String) (path : String := "/w/M.lean") (on : Bool := true) (render : Bool := true)
    (engine : MathEngine := .katex) : State :=
  let s := V1Pixel.guiPx 1200 800
  let d : EditorDoc :=
      ({ buf := Buffer.ofString txt, doc := { path := path } } : EditorDoc).withLang
  let s := { s with docs := #[d], active := 0, mathPreview := on, mathRender := render,
                    mathEngine := engine }
  s.prepareFrame

/-- Answer every request the way the stub renderer does. -/
def answer (s : State) : State × Array MathReq :=
  let (s, rq) := s.mathRequests
  (s.mathResults (rq.map fun q => Stub.stubMath q.key q.tex q.display), rq)

/-- The composed frame. -/
def frame (s : State) : Screen := PxFrame.screen s (render s s.cols s.rows)

/-- The in-memory image draws of a screen. -/
def mems (scr : Screen) : Array ImageDraw := scr.images.filter fun d =>
    match d.src with | .mem _ => true | _ => false

private def textRow (s : State) (scr : Screen) (r : Nat) : String :=
  let t := (layout s).text
  String.ofList ((scr.rowText (t.y + r)).toList.drop t.x)

private def at' (s : State) (p : Pos) : State := (s.setBuf (s.buf.setCursor p)).prepareFrame

private def key (s : State) (k : Key) (m : Mods := {}) : State :=
    ((update s (.key k m)).1).prepareFrame

private def keyChecks (check : Check) : IO Unit := do
  let k := MathImg.key "x^2" false 12 (.rgb 1 2 3) 200
  check "R6M2 key: stable and 17 characters"
      (k == MathImg.key "x^2" false 12 (.rgb 1 2 3) 200 && k.length == 17 && k.startsWith "m") k
  let others := #[MathImg.key "x^3" false 12 (.rgb 1 2 3) 200,
      MathImg.key "x^2" true 12 (.rgb 1 2 3) 200,
    MathImg.key "x^2" false 13 (.rgb 1 2 3) 200, MathImg.key "x^2" false 12 (.rgb 1 2 4) 200,
    MathImg.key "x^2" false 12 (.rgb 1 2 3) 100]
  check "R6M2 key: TeX, display, size, colour and scale each change it"
      (others.all (· != k) && (others.toList.eraseDups.length == 5)) ""
  check "R6M2 result lines"
      (MathImg.parseLine "mabc\t1\t40\t14\t" ==
        some { key := "mabc", ok := true, w := 40, h := 14 } &&
    MathImg.parseLine "mabc\t0\t0\t0\tKaTeX parse error: x" ==
    some { key := "mabc", ok := false, err := "KaTeX parse error: x" } &&
    (MathImg.parseLine "mabc\t2\t0\t0\t").map (·.lost) == some true && MathImg.parseLine "junk" ==
    none) ""
  check "R6M2 cells and rows from points (7.22 × 18 pt cells)"
    (MathImg.cellsFor 40 722 == 6 && MathImg.cellsFor 1 722 == 1 && MathImg.rowsFor 36 1800 == 2 &&
        MathImg.rowsFor 37 1800 == 3) ""

private def src : String :=
    "def a := 1\n-- the square $x^2$ here\n/-- $$\\sum_i i$$ -/\ndef b := 2\n-- bad $\\frac{1$ \
          end\n"

private def reducerChecks (check : Check) : IO Unit := do
  let s := gui src
  let (s1, rq) := s.mathRequests
  check "R6M2 requests: one per formula on screen, marked pending" (rq.size == 3 &&
    rq.all (fun q => s1.mathImgs[q.key]? matches some (.pending _)) && rq.any (·.display) &&
    rq.all (·.sizePt == 12)) s!"{rq.map (·.tex)}"
  let (_, rq2) := s1.mathRequests
  check "R6M2 requests: a pending key is not asked again" rq2.isEmpty s!"{rq2.size}"
  let (off, rqOff) := (gui src (render := false)).mathRequests
  check "R6M2 requests: none without the renderer (terminal, IDEIL_KATEX=off)"
      (rqOff.isEmpty && off.mathImgs.isEmpty) ""
  check "R6M2 requests: none with the preview off" ((gui src (on := false)).mathRequests.2.isEmpty)
      ""
  let (s2, _) := answer s
  let scr := frame s2
  let ims := mems scr
  let t := (layout s2).text
  -- `$x^2$` (3 characters): 5 × 3 + 4 = 19 pt → 3 cells of 7.22 pt; the block: 36 pt → 2 rows
  check "R6M2 view: the concealed span's cells are blank, the bitmap drawn over them"
    ((textRow s2 (render s2 s2.cols s2.rows) 1).startsWith "-- the square     here")
        (textRow s2 (render s2 s2.cols s2.rows) 1)
  check
      "R6M2 view: an inline image (place 1) and a display block image (place 2), clipped to the \
            text area"
    (ims.size == 2 && ims.any (·.place == 1) && ims.any (·.place == 2) && ims.all (·.pt) &&
        ims.all (·.clip.isSome)) s!"{repr ims}"
  let raw := (render s2 s2.cols s2.rows).images
  check
      "R6M2 view: the inline image covers the span's 3 cells on its row, the block 2 rows below \
            line 3"
    (raw.any (fun d => d.place == 1 && d.x == t.x + 14 && d.y == t.y + 1 && d.w == 3 && d.h == 1) &&
     raw.any (fun d => d.place == 2 && d.y == t.y + 3 && d.h == 2)) s!"{repr raw}"
  check "R6M2 rows: the block takes its bitmap's rows (line 4 two rows further down)"
    ((s2.viewRows t.h).rowOf? 3 == some 5 && s2.mathExtraRows 2 == 2)
        s!"{(s2.viewRows t.h).rowOf? 3}"
  -- the error: the source, squiggled, KaTeX's message in the hover
  let bad := (s2.cur.math.on 4)[0]!
  check "R6M2 error: KaTeX's message kept, the span shows its source"
      ((s2.mathError? bad).any (has · "KaTeX parse error") &&
    (textRow s2 (render s2 s2.cols s2.rows) 6).startsWith "-- bad $\\frac{1$ end")
    (textRow s2 (render s2 s2.cols s2.rows) 6)
  let cells := (render s2 s2.cols s2.rows).cells[t.y + 6]!
  check "R6M2 error: the squiggle (underline in the error colour) on the span only"
    ((cells[t.x + 7]!).style.underline && (cells[t.x + 7]!).style.fg == (s2.theme.diag .error).fg &&
        !(cells[t.x + 3]!).style.underline) ""
  let inBad := at' s2 ⟨4, 10⟩
  check "R6M2 error: no squiggle while the caret is inside"
      (!((render inBad inBad.cols inBad.rows).cells[t.y + 6]![t.x + 7]!).style.underline) ""
  let hv := s2.mathHover? (t.x + 8) (t.y + 6)
  check "R6M2 hover: KaTeX's message over a failed span"
      (hv.any fun h =>
        h.sig == "$\\frac{1$" && h.doc.startsWith "KaTeX: " && !has h.doc "KaTeX parse error")
        s!"{hv.map (·.doc)}"
  let hv2 := s2.mathHover? (t.x + 15) (t.y + 1)
  check "R6M2 hover: the source over a concealed span"
      (hv2.any fun h => h.sig == "$x^2$" && h.doc.isEmpty && h.byMouse) s!"{hv2.map (·.sig)}"
  check "R6M2 hover: the source over a display block's row"
      ((s2.mathHover? (t.x + 4) (t.y + 4)).any (·.sig == "$$\\sum_i i$$")) ""
  check "R6M2 hover: nothing over plain text" ((s2.mathHover? (t.x + 2) (t.y + 1)).isNone) ""
  -- the mouse rests over the span: the hover comes from the reducer, no engine request
  let rest := { s2 with mouseRest? := some (t.x + 15, t.y + 1, 0), nowMs := 10_000 }
  let (rested, _) := rest.navTick
  check "R6M2 hover: a resting mouse over a formula opens it"
      (rested.hover?.any (·.sig == "$x^2$") && rested.navReq?.isNone) ""
  -- the same through the reducer's events: a motion, then ticks past the rest delay
  let (mv, _) :=
      update { s2 with nowMs := 5_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 8, row := t.y + 6 })
  let (mv2, _) := update mv (.tick 5_100)
  let (mv3, _) := update mv2 (.tick 6_000)
  check "R6M2 hover: events (motion, rest) over a failed span open KaTeX's message"
    (mv3.hover?.any (has ·.doc "KaTeX"))
        s!"rest {mv.mouseRest?} asked {mv3.mouseHoverAsked} hover {mv3.hover?.map (·.sig)}"
  let (mc, _) :=
      update { mv3 with nowMs := 7_000 }
      (.mouse { kind := .drag, button := .none, col := t.x + 15, row := t.y + 1 })
  let (mc2, _) := update mc (.tick 7_100)
  let (mc3, _) := update mc2 (.tick 8_000)
  check "R6M2 hover: events over a concealed span (after another hover) open its source"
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
  check "R6M2 hover: over a formula after an engine hover request"
    (mf3.hover?.any (·.sig == "$x^2$"))
        s!"req {me2.navReq?.isSome} rest {mf.mouseRest?} asked {mf3.mouseHoverAsked} hover \
              {mf3.hover?.map (·.sig)}"
  -- keystrokes in code ask for nothing; typing in a formula asks for the new one
  let (k1, rk1) := (key (at' s2 ⟨0, 10⟩) (.char '2')).mathRequests
  check "R6M2 keystroke: an edit outside the formulas asks for none" rk1.isEmpty
      s!"{rk1.map (·.tex)}"
  let (_, rk2) := (key (at' k1 ⟨1, 18⟩) (.char '3')).mathRequests
  check "R6M2 keystroke: an edit in a formula asks for its new TeX only"
      (rk2.map (·.tex) == #["x^23"]) s!"{rk2.map (·.tex)}"
  -- a theme change: new keys
  let light := s2.setTheme ThemeSpec.light2026
  let (_, rl) := light.mathRequests
  check "R6M2 theme change: the formulas are asked again (new colour, new keys)"
      (rl.size == 3 && rl.all (fun q => !s2.mathImgs.contains q.key)) s!"{rl.size}"
  -- lost: forgotten, asked again
  let k0 := (s2.mathRequests.1.mathImgs.toList.find? fun (_, v) => v matches .ready ..).map (·.1)
  let lost := s2.mathResults #[{ key := k0.getD "", ok := false, lost := true }]
  check "R6M2 lost: an evicted bitmap is forgotten and asked again"
      (!lost.mathImgs.contains (k0.getD "") && lost.mathRequests.2.size == 1) ""
  -- placeholder until the answer: M1's approximation and one block row
  check "R6M2 placeholder: the approximation while pending"
      ((textRow s1 (render s1 s1.cols s1.rows) 1).startsWith "-- the square x² here") ""
  check "R6M2 counts" (s2.mathCounts == (2, 0, 1)) s!"{s2.mathCounts}"

private def shellChecks (check : Check) : IO Unit := do
  let (r, b0) ← V3Chrome.pxShell 1200 800
  r.mathOn.set true
  let b := b0
  let st := { gui src with mathRender := ← b.mathAvailable }
  let some sh ← step b {} { st } | check "R6M2 shell step" false ""; return
  let log ← Stub.take r
  let renders := log.filter (·.startsWith "math render")
  check "R6M2 stub: one `math render` per formula on screen"
      (renders.size == 3 && renders.any (·.endsWith " true 12")) s!"{renders}"
  let some sh ← step b {} sh | check "R6M2 shell step 2" false ""; return
  let log2 ← Stub.take r
  check "R6M2 stub: the answers drawn as `image mem` (no render asked again)"
    (!log2.any (·.startsWith "math render") && (log2.filter (·.startsWith "image mem")).size == 2)
        s!"{log2.filter (·.startsWith "image")}"
  r.keys.set #[.char 'z']
  let some sh ← step b {}
      (sh.st |> fun st => { sh with st := (st.setBuf (st.buf.setCursor ⟨0, 0⟩)) })
    | check "R6M2 shell step 3" false ""; return
  let log3 ← Stub.take r
  check "R6M2 stub: a keystroke frame renders nothing" (!log3.any (·.startsWith "math render"))
      s!"{log3.filter (·.startsWith "math")}"
  let _ := sh
  -- without the renderer: no requests at all
  let (r2, b2) ← V3Chrome.pxShell 1200 800
  let st2 := { gui src with mathRender := ← b2.mathAvailable }
  let some _ ← step b2 {} { st := st2 } | check "R6M2 shell step 4" false ""; return
  let log4 ← Stub.take r2
  check "R6M2 stub: the renderer off → no `math` lines, M1's placeholder"
      (!log4.any (·.startsWith "math") && !log4.any (·.startsWith "image mem")) ""

private def markdownChecks (check : Check) : IO Unit := do
  let th := Theme.gui
  let md := "Inline $e^{i\\pi}$ here.\n\n$$\n\\sum_k k\n$$\n\nCode `$x$` stays.\n"
  let look : Markdown.MathLook := fun tex d =>
      .drawn s!"k{tex.length}" (if d then 9 else 4) (if d then 3 else 1)
  let ls := Markdown.render md 60 th {} (some look)
  let b := Infoview.layoutLines ls 60
  let spans := b.spans.flatMap id
  check "R6M2 preview: an inline bitmap's no-break spaces under a `math` span"
    (spans.any (fun (a, z, r) => r.kind == "math" && z - a == 4) &&
        has (Infoview.rowStrings b.rows)[0]! "Inline      here.") s!"{Infoview.rowStrings b.rows}"
  check "R6M2 preview: a display paragraph → a block of its rows (`mathBlock`, 3 rows)"
    (spans.any (fun (_, _, r) => r.kind == "mathBlock" && r.line == 3)) ""
  check "R6M2 preview: code spans keep their `$`"
      (has ("\n".intercalate (Infoview.rowStrings b.rows).toList) "$x$") ""
  let ls0 := Markdown.render md 60 th {} (some fun _ _ => .pending)
  check "R6M2 preview: the approximation before the bitmaps"
      (has ("\n".intercalate (Infoview.rowStrings (Infoview.layoutLines ls0 60).rows).toList) "∑")
      ""
  let plain := Markdown.render md 60 th
  check "R6M2 preview: math off → unchanged rows"
      ((Infoview.rowStrings (Infoview.layoutLines plain 60).rows).any (has · "$e^{i\\pi}$")) ""
  check "R6M2 preview: formulas listed for the requests"
      ((Markdown.formulas (md.splitOn "\n").toArray).size == 2) ""

private def miscChecks (check : Check) : IO Unit := do
  -- the run override is not saved
  let s := gui src
  let ov := { s with mathPreview := true, mathOverride := true, configSaved :=
                       { mathPreview := some false } }
  check "R6M2 config: IDEIL_MATH_PREVIEW=on for the run, the stored `off` stays"
      (ov.uiConfig.mathPreview == some false) s!"{repr ov.uiConfig.mathPreview}"
  let (tg, _) := update ov (.app (.command .toggleMathPreview))
  let (tg2, _) := update tg (.app (.command .toggleMathPreview))
  check "R6M2 config: the toggle is the user's choice (saved)"
      (!tg.mathOverride && tg2.uiConfig.mathPreview == some true) ""
  let none0 := { s with mathPreview := true, mathOverride := true, configSaved := {} }
  check "R6M2 config: with no stored value nothing is written" (none0.uiConfig.mathPreview == none)
      ""
  -- vertical moves landing on a formula: the column of its source
  let (s2, _) := answer (gui "-- abcdefghijklmnopqrst\n-- the square $x^2$ here\n")
  let d0 := at' s2 ⟨0, 16⟩
  let d1 := key d0 .down
  check "R6M2 down onto a formula: the caret keeps its column in the revealed source"
      (d1.buf.cur == ⟨1, 16⟩) s!"{repr d1.buf.cur}"
  let one := gui "# T\n$$a + b$$\nafter\n" (path := "/w/N.md")
  let (one, _) := answer one
  let o1 := key (at' one ⟨0, 2⟩) .down
  check "R6M2 down onto a line holding only a display formula: into its source at the column"
      (o1.buf.cur == ⟨1, 2⟩) s!"{repr o1.buf.cur}"
  -- typing TeX in a formula: no abbreviation (`\sum` stays); outside a formula and with the preview
  -- off it still expands
  let ty (st : State) (txt : String) : State := txt.foldl (fun st c => key st (.char c)) st
  let tx := ty (at' (gui "-- see \n") ⟨0, 7⟩) "$\\sum_i$ \\to "
  check "R6M2 typing TeX: no abbreviation inside `$…$` in a comment, one after it"
    (tx.buf.getLine 0 == "-- see $\\sum_i$ → ") (tx.buf.getLine 0)
  -- keys faster than frames: no `prepareFrame` between them (the spans stale)
  let fast := "/-- $\\sum_i$".foldl (fun st c => (update st (.key (.char c) {})).1)
      (at' (gui "\ndef x := 1\n") ⟨0, 0⟩)
  check "R6M2 typing TeX: keys faster than frames, a new docstring: no abbreviation"
      (fast.buf.getLine 0 == "/-- $\\sum_i$") (fast.buf.getLine 0)
  let tOff := ty (at' (gui "-- see \n" (on := false)) ⟨0, 7⟩) "$\\sum_i$"
  check "R6M2 typing TeX: the preview off → abbreviations as before"
      (tOff.buf.getLine 0 != "-- see $\\sum_i$") (tOff.buf.getLine 0)
  let tCode := ty (at' (gui "def f := 1\n") ⟨0, 10⟩) " $ \\to "
  check "R6M2 typing TeX: `$` in code is not math (the abbreviation expands)"
      (has (tCode.buf.getLine 0) "→") (tCode.buf.getLine 0)
  -- Page Down counts the block rows
  let many := "\n".intercalate
      ((List.range 80).map fun i => if i % 4 == 0 then s!"-- $$x_\{{i}}$$" else s!"def d{i} := {i}")
  let (pm, _) := answer (gui many)
  let h := (layout pm).text.h
  let pd := key pm .pageDown
  let rows := (List.range pd.buf.cur.line).foldl (fun n l => n + 1 + pm.mathExtraRows l) 0
  check "R6M2 Page Down: a page of rows (blocks counted), not of lines"
      (pd.buf.cur.line < h && rows ≤ h && rows + 3 > h)
    s!"line {pd.buf.cur.line} rows {rows} h {h}"

/-- The keystroke frame with the bitmaps drawn, timed (a timing unit: the timing stage of
`scripts/qa.sh` runs it). -/
def timing (check : Check) : IO Unit := do
  let body := (List.range 2000).map fun i =>
    if i % 2 ==
        0 then s!"-- $\\alpha_\{{i % 7}}$ and $x^2 + \\beta$ {i}" else s!"def d{i} : Nat := {i}"
  let txt := "\n".intercalate body
  let mut res : Array String := #[]
  let mut times : Array Nat := #[]
  for on in [false, true] do
    let s := gui txt (on := on)
    let (s, _) := answer s
    let s := at' s ⟨21, 5⟩
    let drawn := (mems (frame s)).size
    let mut st := s
    let t0 ← IO.monoNanosNow
    let n := 40
    let mut k := 0
    for _ in [0:n] do
      st := (update st (.key (.char 'x') {})).1
      st := st.prepareFrame
      let (st', _) := st.mathRequests
      st := st'
      let scr := frame st
      k := k + scr.images.size
    let t1 ← IO.monoNanosNow
    let us := (t1 - t0) / n / 1000
    times := times.push us
    res := res.push s!"{if on then "on" else "off"} {us} µs ({drawn} bitmaps)"
  -- the named targets (set every frame, `Backend.setTargets`) with the formulas' `math:<i>` among
  -- them
  for on in [false, true] do
    let (s, _) := answer (gui txt (on := on))
    let s := at' s ⟨21, 5⟩
    let t0 ← IO.monoNanosNow
    let mut n := 0
    for _ in [0:20] do n := n + (PxTargets.lines s).size
    let t1 ← IO.monoNanosNow
    res := res.push s!"targets {if on then "on" else "off"} {(t1 - t0) / 20 / 1000} µs"
  IO.println
      s!"R6M2 keystroke frame (update + prepareFrame + requests + render + composition, 1200×800 \
            pt, 2000 lines, drawn formulas): {", ".intercalate res.toList}"
  check "R6M2 timing: a keystroke frame with the bitmaps drawn stays under 9 ms"
      (times.getD 1 0 < 9000) s!"{res}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  keyChecks check
  reducerChecks check
  shellChecks check
  markdownChecks check
  miscChecks check

end R6M2Math
