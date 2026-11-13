/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.UI.MathView
import Ideil.Core.PathFill
import Ideil.Core.CssColor
import Ideil.Lang.TexUnicode
import LeanTests.R6M2Math
import LeanTests.Support

/-!
# The math preview's LeAnTeX back end

Formulas laid out in Lean by LeAnTeX and drawn as the GUI's chrome ops (run from
`LeanTests/Gui.lean`'s `main`; `docs/decisions/WP7-TX4-lean-math.md`):

1. The path fill (`Ideil.Core.PathFill`): coverage of simple shapes, half pixels, holes, a path
   much wider than its mask, overlapping parts counted once (KaTeX's surd draws its vinculum
   twice), arcs, the viewport rules, malformed data.
2. CSS colours (`Ideil.Core.CssColor`).
3. Display-list items as ops (`TexMath`): glyphs in KaTeX's faces at scaled positions, rules,
   paths as masks, mirrored material, colours, errors as KaTeX's messages, stacked lines.
4. The reducer: with the engine `auto` a formula LeAnTeX lays out takes its cells at once and is
   never asked of KaTeX; one it rejects, or with a glyph it has no metrics for, goes to KaTeX; the
   engine `lean` shows LeAnTeX's message; `katex` the bitmaps; the Markdown preview's formulas.
5. The frame: formulas placed on the row's baseline, on whole device pixels, in the ink of the
   theme (a theme change recolours them in the same frame); the bitmap path keeps a formula's
   previous picture while the one for a new ink is on its way.
6. The stub shell: masks filled once and stored (`mem put`), drawn as `ui bitmap`; the twenty
   faces registered from the fonts directory.
7. Cost: `prepareFrame` lays out only what is on screen (a long document costs what a short one
   does); the cache is bounded; the keystroke frame with 420 formulas on screen and a new
   formula's layout (printed, with the first formula's).
8. The TeX approximation (the terminal's) is linear on nested unclosed `\frac{`.
-/

namespace LeanTests.TexBackend

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- The sum of a mask's bytes. -/
private def total (b : ByteArray) : Nat := b.data.foldl (fun a x => a + x.toNat) 0

/-! ## 1. The path fill -/

private def fillChecks (check : Check) : IO Unit := do
  let sq := "M0 0 L10 0 L10 10 L0 10 Z"
  let v : PathFill.Viewport := { vbW := 10, vbH := 10, w := 10, h := 10 }
  let m := (PathFill.mask sq v 10 10).getD .empty
  check "fill: a square covering its mask is opaque" (total m == 255 * 100) s!"{total m}"
  let m := (PathFill.mask sq { v with x := 0.5 } 11 10).getD .empty
  check "fill: half a pixel off, the edge pixels are half covered"
    (m.data.toList.take 11 == [128, 255, 255, 255, 255, 255, 255, 255, 255, 255, 128])
    s!"{m.data.toList.take 11}"
  let m := (PathFill.mask "m0 0 h10 v10 h-10 z m2 2 v6 h6 v-6 z" v 10 10).getD .empty
  check "fill: an opposite subpath is a hole" (total m == 255 * 64) s!"{total m}"
  let m := (PathFill.mask "M-100 0 H100 V10 H-100 Z"
    { minX := -100, vbW := 200, vbH := 10, x := -95, w := 200, h := 10, aspect := "none" } 10 10)
  check "fill: a path much wider than its mask fills it" ((m.map total) == some (255 * 100)) ""
  -- the same bar twice (as KaTeX's surd draws its vinculum): counted once, edges included
  let bar := "M0 2.3 H10 V3.5 H0 Z"
  let one := (PathFill.mask bar v 10 6).getD .empty
  let two := (PathFill.mask (bar ++ " " ++ bar) v 10 6).getD .empty
  check "fill: overlapping parts count once (non-zero rule), at their anti-aliased edges too"
    (one.data == two.data && one.data.any (fun b => 0 < b && b < 200))
    s!"{one.data.toList} {two.data.toList}"
  let circ := "M50 0 A50 50 0 1 1 50 100 A50 50 0 1 1 50 0 Z"
  let m := (PathFill.mask circ { vbW := 100, vbH := 100, w := 100, h := 100 } 100 100).getD .empty
  let area := (total m).toFloat / 255
  check "fill: arcs (a circle's area within 0.05 %)" ((area - 7853.98).abs < 4) s!"{area}"
  check "fill: malformed path data draws nothing"
    ((PathFill.mask "M1 L" v 4 4).isNone && (PathFill.mask "1 2" v 4 4).isNone) ""
  check "fill: numbers as SVG reads them (`1.5.5`, `1-2`, exponents)"
    (PathFill.parse "M1.5.5-2e1,3" == some #[.move 1.5 0.5, .line (-20) 3]) ""
  -- viewport rules: `none` stretches, `xMinYMin slice` scales by the larger ratio at the top left
  let t := ({ vbW := 100, vbH := 10, w := 50, h := 20, aspect := "none" } :
    PathFill.Viewport).transform
  check "viewport: none" (t == (0.5, 2, 0, 0)) s!"{t}"
  let t := ({ vbW := 400000, vbH := 1080, w := 40, h := 30, aspect := "xMinYMin slice" } :
    PathFill.Viewport).transform
  check "viewport: xMinYMin slice (a stretchy image)" (t.1 == 30 / 1080 && t.2.2 == (0, 0)) s!"{t}"
  let t := ({ vbW := 10, vbH := 10, x := 2, w := 10, h := 10, mirror := true } :
    PathFill.Viewport).transform
  check "viewport: mirrored within the rectangle" (t == (-1, 1, 12, 0)) s!"{t}"
  let rgba := PathFill.rgba (ByteArray.mk #[0, 200])
  check "fill: the mask as white pixels with its alpha" (rgba.data == #[255, 255, 255, 0, 255, 255,
    255, 200]) ""

/-! ## 2. CSS colours -/

private def colorChecks (check : Check) : IO Unit := do
  let p := CssColor.parse
  check "css: names in any case, the hex forms, KaTeX's bare six digits"
    (p "Teal" == some (.rgba 0 128 128 255) && p "#f9c" == some (.rgba 255 153 204 255) &&
      p "#ff000080" == some (.rgba 255 0 0 128) && p "00FF00" == some (.rgba 0 255 0 255) &&
      p "rebeccapurple" == some (.rgba 102 51 153 255)) ""
  check "css: unknown words and malformed hex are ignored; transparent; currentcolor"
    (p "blah" == none && p "#12" == none && p "transparent" == some (.rgba 0 0 0 0) &&
      p "currentColor" == some .ink) ""
  check "css: the table is sorted (binary search) and has CSS's 148 names"
    (CssColor.table.size == 148 &&
      (CssColor.table.toList.zip CssColor.table.toList.tail).all fun (a, b) => a.1 < b.1) ""

/-! ## 3. Display lists as ops -/

/-- The ops of `tex` at an em of 14.52 points (12-point text) and 2x. -/
def opsOf (tex : String) (display : Bool := false) : Option TexMath.Sized :=
  match TexMath.layout tex display with
  | .ok l => some (l.at 1452 200)
  | .error _ => none

private def opsChecks (check : Check) : IO Unit := do
  match opsOf "\\frac{a}{b}" with
  | some z =>
    let glyphs := z.ops.filterMap fun
      | .glyph x y c f _ col _ _ => some (x, y, c, f, col)
      | _ => none
    let rules := z.ops.filter fun | .rule .. => true | _ => false
    check "ops: a fraction is two glyphs of Math-Italic and a rule, in the ink"
      (glyphs.size == 2 && rules.size == 1 &&
        glyphs.all (fun (_, _, _, f, c) => f == TexMath.faceOf "Math-Italic" && c == .default))
      s!"{repr z.ops}"
    check "ops: the numerator above the baseline, the denominator below"
      (match glyphs.find? (·.2.2.1 == 'a'), glyphs.find? (·.2.2.1 == 'b') with
        | some (_, ya, _), some (_, yb, _) => ya < 0 && yb > 0
        | _, _ => false) s!"{repr glyphs}"
    check "ops: the extent and width in hundredths of a point" (z.width > 500 && z.ascent > 900 &&
      z.descent > 400) s!"{z.width} {z.ascent} {z.descent}"
  | none => check "ops: \\frac{a}{b} lays out" false ""
  match opsOf "\\sqrt{x}" with
  | some z =>
    let bm := z.ops.filterMap fun | .bitmap k x y w h .. => some (k, x, y, w, h) | _ => none
    check "ops: the surd is a mask drawn by a bitmap op on whole device pixels"
      (bm.size == 1 && z.masks.size == 1 && bm.all (fun (k, x, y, _, _) =>
        k == z.masks[0]!.key && x % 50 == 0 && y % 50 == 0)) s!"{bm}"
    let m := z.masks[0]!
    check "ops: the mask's path, view box and slice; filled, it has ink"
      (m.viewBox == "0 0 400000 1080" && m.aspect == "xMinYMin slice" &&
        ((PathFill.parseViewBox m.viewBox).bind fun (a, b, c, d) => PathFill.mask m.data
          { minX := a, minY := b, vbW := c, vbH := d, x := m.vx, y := m.vy, w := m.vw, h := m.vh,
            aspect := m.aspect } m.w m.h).any (total · > 0)) s!"{repr m}"
    check "ops: the mask's key is the same for the same formula, another at 1x"
      ((opsOf "\\sqrt{x}").map (·.masks.map (·.key)) == some #[m.key] &&
        (match TexMath.layout "\\sqrt{x}" false with
          | .ok l => (l.at 1452 100).masks.all (·.key != m.key) | _ => false)) ""
  | none => check "ops: \\sqrt{x} lays out" false ""
  check "ops: every path kind gives masks"
    (["\\overbrace{a+b}", "\\xrightarrow{f}", "\\widehat{abc}", "\\cancel{x}",
      "\\left(\\begin{matrix}a\\\\b\\\\c\\\\d\\end{matrix}\\right)", "\\phase{x}", "\\oiint"].all
      fun t => (opsOf t (display := true)).any (!·.masks.isEmpty)) ""
  match opsOf "\\reflectbox{R}", opsOf "\\color{red}{x}", opsOf "\\colorbox{#f9c}{x}" with
  | some r, some c, some b =>
    check "ops: mirrored material is drawn mirrored"
      (r.ops.any fun | .glyph _ _ 'R' _ _ _ true _ => true | _ => false) s!"{repr r.ops}"
    check "ops: a formula's colours are kept; a background before the material"
      ((c.ops.any fun | .glyph _ _ 'x' _ _ (.rgb 255 0 0) _ _ => true | _ => false) &&
        (match b.ops[0]? with
          | some (ChromeOp.rule _ _ _ _ (.rgb 255 153 204) _) => true | _ => false))
      s!"{repr c.ops} {repr b.ops}"
  | _, _, _ => check "ops: mirrored and coloured formulas lay out" false ""
  match TexMath.layout "\\frac{a}" false, TexMath.layout "x^2" false with
  | .error e, .ok l =>
    check "ops: a formula KaTeX rejects gives KaTeX's message; a good one has exact glyphs"
      (e.startsWith "KaTeX parse error:" && l.exact) e
  | _, _ => check "ops: errors" false ""
  match opsOf "a \\\\ b" with
  | some z =>
    let ys := z.ops.filterMap fun | .glyph _ y _ _ _ _ _ _ => some y | _ => none
    check "ops: lines broken by \\\\ are stacked at least 1.2 em apart"
      (ys.size == 2 && ys[1]! - ys[0]! ≥ 1742) s!"{ys}"
  | none => check "ops: lines" false ""
  check "ops: the twenty faces as glyph faces 3 to 22, in KaTeX's file names"
    (TexMath.faces.size == 20 && TexMath.faces[0]! == (3, "KaTeX_AMS-Regular.woff2") &&
      TexMath.faceOf "Main-Regular" == 11) s!"{TexMath.faces}"
  check "ops: keys carry their formula"
    (TexMath.ofKey? (TexMath.key "x^2" true) == some ("x^2", true))
    ""

/-! ## 4. The reducer -/

/-- A pixel-chrome GUI state on `txt` with the math preview on and engine `engine`. -/
def lean (txt : String) (engine : MathEngine := .auto) (path : String := "/w/M.lean") : State :=
  R6M2Math.gui txt path (engine := engine)

private def src : String :=
  "-- the square $x^2$ here\n-- broken $\\frac{a}$ there\n/-- a block\n$$\\sum_i i$$ -/\ndef a := 1"

private def reducerChecks (check : Check) : IO Unit := do
  let s := lean src
  let sp0 := (s.cur.math.on 0)[0]!
  check "auto: a formula LeAnTeX lays out is drawn at once, never asked of KaTeX"
    ((s.mathShown? sp0) matches some (.tex ..) &&
      !(s.mathRequests.2.any (·.tex == "x^2"))) s!"{s.mathRequests.2.map (·.tex)}"
  check "auto: its cells come from its laid-out width (`x²` is two cells' worth)"
    (s.mathCells sp0 == 2 && (s.lineMap 0).cells < "-- the square $x^2$ here".length)
    s!"{s.mathCells sp0}"
  check "auto: a formula LeAnTeX rejects goes to KaTeX"
    (s.mathRequests.2.map (·.tex) == #["\\frac{a}"]) s!"{s.mathRequests.2.map (·.tex)}"
  let sb := (s.cur.math.on 3).find? (·.display)
  check "auto: a display block takes the rows of its laid-out height"
    (sb.any fun sp => s.mathBlockRows sp == 2 && (s.mathShown? sp) matches some (.tex ..)) ""
  let sn := lean "-- $\\text{ж}$ and $y$"
  check "auto: a glyph LeAnTeX has no metrics for (another script) goes to KaTeX"
    (sn.mathRequests.2.map (·.tex) == #["\\text{ж}"]) s!"{sn.mathRequests.2.map (·.tex)}"
  let sl := lean src (engine := .lean)
  let sp1 := (sl.cur.math.on 1)[0]!
  check "lean: nothing is asked of KaTeX; LeAnTeX's message on a formula it rejects"
    (sl.mathRequests.2.isEmpty && (sl.mathError? sp1).any (·.startsWith "KaTeX parse error"))
    s!"{sl.mathError? sp1}"
  check "lean: the counts (the probe's `math`)" (sl.mathCounts == (2, 0, 1)) s!"{sl.mathCounts}"
  let sk := lean src (engine := .katex)
  check "katex: every formula on screen is asked of KaTeX"
    (sk.mathRequests.2.size == 3 && sk.texCache.isEmpty) s!"{sk.mathRequests.2.size}"
  check "terminal: no LeAnTeX (no pixel geometry), the approximation"
    (!({ s with pxGeom := none }).mathLeanOn) ""
  check "engine: IDEIL_MATH_ENGINE" (MathEngine.ofEnv (some "lean") == .lean &&
    MathEngine.ofEnv (some "katex") == .katex && MathEngine.ofEnv none == .auto) ""
  -- the Markdown preview
  let md := lean "a $x^2$ b\n\n$$\\int_0^1 f$$\n" (path := "/w/n.md")
  let (md, _) := md.openPreview false
  let md := md.prepareFrame
  let fr := R6M2Math.frame md
  check "preview: its formulas laid out once after the render, drawn without KaTeX"
    (md.cur.md.texWarm && md.mathRequests.2.isEmpty &&
      (render md md.cols md.rows).formulas.size == 2 && fr.chrome.any (· matches .glyph ..))
    s!"{(render md md.cols md.rows).formulas.size}"

/-! ## 5. The frame -/

/-- The glyph ops of a composed frame. -/
private def glyphOps (scr : Screen) : Array ChromeOp :=
  scr.chrome.filter fun | .glyph .. => true | _ => false

private def frameChecks (check : Check) : IO Unit := do
  let s := lean src
  let scr := R6M2Math.frame s
  let t := (layout s).text
  let gs := glyphOps scr
  check "frame: the formulas are glyph ops in the editor's ink, inside the text area"
    (gs.size ≥ 4 && gs.all fun
      | .glyph x y _ _ _ c _ _ => c == s.theme.editor.fg && x > 0 && y > 0
      | _ => false) s!"{gs.size}"
  check "frame: on whole device pixels (2x: half points) at their origin"
    (scr.formulas.all fun d => (PxFrame.formulaOrigin (s.pxGeom.get!)
      (PxFrame.rectPt (layout s).px.get! (PxFrame.tiles s) ⟨d.x, d.y, d.w, d.h⟩) d).1 % 50 == 0) ""
  -- the inline `x²` sits on the row's text baseline
  let row0 := PxFrame.rectPt (layout s).px.get! (PxFrame.tiles s) ⟨t.x, t.y, 1, 1⟩
  let g := s.pxGeom.get!
  let base : Int := row0.y * 100 + (g.cellH / 2 + g.fontPt * 35 : Nat)
  check "frame: an inline formula's baseline is the row's text baseline"
    (gs.any fun | .glyph _ y 'x' .. => (y - base).natAbs ≤ 50 | _ => false) s!"{base}"
  -- a theme change recolours the formulas in the same frame, nothing asked
  let light := (s.setTheme ThemeSpec.light2026).prepareFrame
  let gl := glyphOps (R6M2Math.frame light)
  check "recolour: a theme change recolours LeAnTeX's formulas in the same frame"
    (gl.size == gs.size && light.theme.editor.fg != s.theme.editor.fg &&
      gl.all (fun | .glyph _ _ _ _ _ c _ _ => c == light.theme.editor.fg | _ => false) &&
      !(light.mathRequests.2.any (·.tex == "x^2"))) ""
  -- the bitmap path: the old picture stays until the one for the new ink arrives
  let k := lean "-- the square $x^2$ here" (engine := .katex)
  let (k, _) := R6M2Math.answer k
  let sp := (k.cur.math.on 0)[0]!
  let old := k.mathReadyKey? sp
  let kl := (k.setTheme ThemeSpec.light2026).prepareFrame
  let (kl, rq) := kl.mathRequests
  check "recolour: a KaTeX bitmap for the new ink is asked, the old picture shown meanwhile"
    (old.isSome && rq.size == 1 && kl.mathReadyKey? sp == old &&
      (R6M2Math.mems (R6M2Math.frame kl)).size == 1) s!"{old} {kl.mathReadyKey? sp}"
  let (kl2, _) := (kl.mathResults (rq.map fun q => Stub.stubMath q.key q.tex q.display), ())
  check "recolour: once it arrives the new picture is shown"
    (kl2.mathReadyKey? sp == some rq[0]!.key) ""

/-! ## 6. The stub shell -/

private def shellChecks (check : Check) : IO Unit := do
  let (r, b) ← V3Chrome.pxShell 1200 800
  let st := lean "-- a root $\\sqrt{x}$ here\ndef a := 1"
  let some sh ← step b {} { st } | check "shell step" false ""; return
  let log ← Stub.take r
  let puts := log.filter (·.startsWith "mem put")
  let draws := log.filter (·.startsWith "ui bitmap")
  check "shell: the surd's mask is filled and stored once, then drawn"
    (puts.size == 1 && draws.size == 1 && has puts[0]! " 200") s!"{puts} {draws}"
  r.keys.set #[.char 'z']
  let some _ ← step b {} { sh with st := sh.st.setBuf (sh.st.buf.setCursor ⟨1, 0⟩) }
    | check "shell step 2" false ""; return
  let log2 ← Stub.take r
  check "shell: a frame that draws the same mask again stores nothing"
    (!log2.any (·.startsWith "mem put")) s!"{log2.filter (·.startsWith "mem")}"
  let fonts := (TexMath.faces.map (·.2)).all fun f => f.endsWith ".woff2"
  check "shell: KaTeX's faces are its woff2 files, shipped unmodified (vendor/katex/fonts)" fonts ""
  for (_, f) in TexMath.faces do
    let there ← (System.FilePath.mk "vendor/katex/fonts" / f).pathExists
    check s!"shell: vendor/katex/fonts/{f} exists" there ""

/-! ## 7. Cost -/

/-- `n` lines, every other one a comment with three formulas. -/
private def mathDoc (n : Nat) : String :=
  "\n".intercalate ((List.range n).map fun i =>
    if i % 2 == 0 then s!"-- $\\alpha_\{{i}}$, $x^\{{i % 9}} + \\sqrt\{y}$ and $\\frac\{{i}}\{2}$"
    else s!"def d{i} : Nat := {i}")

private def costChecks (check : Check) : IO Unit := do
  let short := lean (mathDoc 200)
  let long := lean (mathDoc 20000)
  check "cost: prepareFrame lays out the formulas on screen only (a long document as a short one)"
    (short.texCache.size == long.texCache.size && short.texCache.size > 20 &&
      short.texCache.size < 200) s!"{short.texCache.size} {long.texCache.size}"
  -- bounded: past `texKeep` the cache starts over with what the frame needs
  let many : Std.HashMap String TexMath.Entry :=
    (List.range (State.texKeep + 1)).foldl (fun m i => m.insert s!"tIx{i}" (.error "")) {}
  let full := { short with texCache := many }
  check "cost: the cache is bounded" (full.prepareFrame.texCache.size < 200) ""
  -- timings (printed): the keystroke frame with 420 formulas on screen, a new formula's layout,
  -- the first formula
  let body := (List.range 140).map fun i =>
    s!"-- $\\alpha_\{{i}}$ $x^2$ $\\beta$ $\\sqrt\{z}$ $a+b$ $c_1$ $\\gamma$ $\\frac\{1}\{2}$ \
      $e^x$ $\\pi$ $y$ $k$"
  let big := R6M2Math.gui ("\n".intercalate body) (engine := .auto)
  let big := { big with pxGeom := big.pxGeom.map fun g => { g with winW := 2560, winH := 1400 } }
  let (cols, rows) := PxFrame.gridFor big big.pxGeom.get!
  let big := ({ big with cols, rows }.setBuf (big.buf.setCursor ⟨0, 2⟩)).prepareFrame
  let shown := (render big big.cols big.rows).formulas.size
  let mut st := big
  let n := 30
  let t0 ← IO.monoNanosNow
  let mut k := 0
  for _ in [0:n] do
    st := (update st (.key (.char 'x') {})).1
    st := st.prepareFrame
    let scr := PxFrame.screen st (render st st.cols st.rows)
    k := k + scr.chrome.size
  let t1 ← IO.monoNanosNow
  let frameUs := (t1 - t0) / n / 1000
  let fresh := (List.range 200).map fun i => s!"\\alpha_\{{i}} + \\frac\{x}\{{i + 1}}"
  let t2 ← IO.monoNanosNow
  let mut ok := 0
  for f in fresh do
    if let .ok l := TexMath.layout f false then ok := ok + (l.at 1452 200).ops.size
  let t3 ← IO.monoNanosNow
  let newUs := (t3 - t2) / 200 / 100
  IO.println s!"TeX back end: keystroke frame (update + prepareFrame + render + composition, \
    2560×1400 pt, {shown} formulas drawn) {frameUs} µs; a new formula laid out and made into ops \
    {newUs.toFloat / 10} µs (load average in the run's report)"
  check "cost: the keystroke frame draws the 420 formulas" (shown ≥ 420 && k > 0) s!"{shown}"
  check "cost: the keystroke frame with 420 formulas under 25 ms on the stub (a loaded machine)"
    (frameUs < 25000) s!"{frameUs} µs"

/-! ## 8. The TeX approximation -/

private def approxChecks (check : Check) : IO Unit := do
  let deep (n : Nat) : String := String.join (List.replicate n "\\frac{")
  let t0 ← IO.monoNanosNow
  let a := Ideil.Lang.TexUnicode.approx (deep 1000)
  let t1 ← IO.monoNanosNow
  let b := Ideil.Lang.TexUnicode.approx (deep 4000)
  let t2 ← IO.monoNanosNow
  let (d1, d2) := ((t1 - t0).toFloat, (t2 - t1).toFloat)
  check "approx: nested unclosed \\frac{ is linear (4 times the input, under 10 times the time)"
    (a.length > 0 && b.length > 0 && d2 < 10 * d1 + 2e6) s!"{d1} {d2}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  fillChecks check
  colorChecks check
  opsChecks check
  reducerChecks check
  frameChecks check
  shellChecks check
  costChecks check
  approxChecks check

end LeanTests.TexBackend
