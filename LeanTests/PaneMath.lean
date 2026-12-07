/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PaneScroll
import LeanTests.TexBackend
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# Formulas in hovers and the infoview, and the panes' layout cache

Run from `LeanTests/Gui.lean`'s `main` (`IDEIL_PANE_MATH_ONLY=1`: these checks alone;
`docs/design/math-renderer.md`):

1. **infoview**: a message's inline formula is drawn by LeAnTeX over its cells, a display formula is
   a block of its rows; a formula LeAnTeX rejects shows its source; the terminal shows the text as
   it is; a theme change recolours them in the same frame.
2. **hover**: a docstring's formulas are inline boxes on the text's baseline, a line as high as its
   tallest formula, a display formula a centred block, drawn as glyph ops inside the box with their
   masks for the shell; recoloured in the same frame; a formula LeAnTeX rejects shows its source.
3. **links**: a press on the hover's `Go to Definition` row runs it at every scroll offset of a
   docstring whose lines have formulas of different heights; a press on the contents does not.
4. **cache**: a cached layout equals a fresh one (the infoview over generated states, contents,
   widths and themes; the preview at every width; the hover); an unchanged pane hands the frame
   the very layout it kept; scrolling the infoview, the preview or the hover lays nothing out, so
   a frame's layout cost does not grow with the content's length while it is only scrolled.
5. **a block scrolled partly out**: a display formula whose head row is scrolled above the first
   shown row of the Markdown preview or the infoview is still drawn, once, placed in its whole
   block (`FormulaDraw.above`) and cut at the pane, at every offset into its rows; a formula taller
   than the view keeps the pane drawn; once all its rows are out it is not drawn.
6. **timing** (`scrollTiming`, a timing unit): a scrolled frame's cost against the content's length;
   with `IDEIL_PANE_MATH_TIMING=1` printed: opening a hover with ten formulas and an infoview
   update with fifty, against the same contents without formulas.
-/

namespace LeanTests.PaneMath

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- A GUI state (pixel chrome, the math preview on) with the infoview shown on `msgs` at line 0. -/
def infoState (msgs : Array String) : State :=
  let s := LeanTests.TexBackend.lean "def a := 1\ndef b := 2"
  let diags := msgs.map fun m =>
    ({ start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .info, message := m } : Diag)
  PixelHitPath.run1 (s.setDiagnostics diags) .toggleInfoview

/-- The rows of the infoview as text. -/
def rowText (s : State) : Array String :=
  Infoview.rowStrings (Infoview.buildAll s.infoState s.theme s.infoWidth).rows

/-- The formulas of a frame inside the infoview's rectangle. -/
def infoFormulas (s : State) : Array FormulaDraw :=
  let rc := (layout s).infoview
  (render s s.cols s.rows).formulas.filter fun d => rc.x ≤ d.x && d.x < rc.x + rc.w

private def infoChecks (check : Check) : IO Unit := do
  let msg := "the square $x^2$ and the sum\n$$\\sum_{i<n} i = \\frac{n(n-1)}{2}$$\nthat is all"
  let s := infoState #[msg]
  let fs := infoFormulas s
  check "infoview: an inline and a display formula of a message drawn by LeAnTeX"
    (fs.size == 2 && fs.any (·.place == 1) && fs.any (·.place == 2) &&
      fs.all (·.color == s.theme.editor.fg)) s!"{fs.map (·.place)}"
  let rows := rowText s
  check "infoview: the inline formula over no-break spaces, the source gone"
    (rows.any (has · "the square \u00A0") && !rows.any (has · "$x^2$") &&
      rows.any (has · "that is all")) s!"{rows}"
  let blk := fs.find? (·.place == 2)
  check "infoview: the display formula takes rows of its own (its laid-out height)"
    (blk.any (·.h ≥ 2)) s!"{blk.map (·.h)}"
  -- a formula LeAnTeX rejects: its source
  let bad := "broken $\\frac{a}$ here and $y$"
  let sl := infoState #[bad]
  check "infoview: a formula LeAnTeX rejects shows its source, the others drawn"
    ((rowText sl).any (has · "$\\frac{a}$") && (infoFormulas sl).size == 1) s!"{rowText sl}"
  -- the terminal: the message as it is
  let st := { s with pxGeom := none }
  let plain := (Infoview.messageLines s.theme
    { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .info, message := msg }).size
  check "terminal: the infoview's message text as it is (no formulas)"
    ((rowText st).any (has · "$x^2$") && st.infoState.look?.isNone && plain == 3) ""
  -- a theme change recolours them in the same frame
  let light := PixelHitPath.settle (s.setTheme ThemeSpec.light2026)
  check "infoview: a theme change recolours the formulas in the same frame"
    (light.theme.editor.fg != s.theme.editor.fg && (infoFormulas light).size == 2 &&
      (infoFormulas light).all (·.color == light.theme.editor.fg)) ""
  -- the composed frame draws glyphs inside the infoview's tile
  let fr := PxFrame.screen s (render s s.cols s.rows)
  let some p := (layout s).px | check "infoview: geometry" false ""; return
  let some t := p.tiles.find? (·.name == "infoview") | check "infoview: tile" false ""; return
  let r := p.tileRect t
  check "infoview: the formulas are glyph ops inside the infoview's tile"
    (fr.chrome.any fun | .glyph x y _ _ _ _ _ _ => r.x * 100 ≤ x && x < (r.x + r.w) * 100 &&
      r.y * 100 ≤ y && y < (r.y + r.h) * 100 | _ => false) ""

/-! ## The hover -/

/-- A docstring with formulas of different heights (inline, a tall fraction, a display block). -/
def mathDoc : String :=
  "The sum of $n$ odd numbers, with $\\frac{\\sqrt{a}}{\\sum_{i}^{n} b_i}$ in a line.\n\n" ++
  "$$\\sum_{i<n} (2i+1) = n^2$$\n\n" ++
  String.intercalate "\n\n" ((List.range 12).map fun i =>
    if i % 3 == 0 then s!"Line {i} with $\\dfrac\{a_{i}}\{b}$ in it."
    else s!"Line {i}: plain words and $x_{i}$.")

/-- The scene of `PaneScroll` with a mouse hover on `doc` (its link row when `link`). -/
def hoverScene (doc : String) (link : Bool := true) (s0 : State := PaneScroll.base) : State :=
  let s0 := { s0 with mathPreview := true }
  let h := Hover.ofAnswer { signature := "oddSum (n : Nat) : Nat", doc } ⟨0, 4⟩ (byMouse := true)
  PixelHitPath.settle { s0 with hover? := some { h with gotoAnchor := link } }

/-- The formula items of a flow. -/
def formulaItems (f : PxHover.Flow) : Array (Nat × Nat × TexMath.Sized × Bool) :=
  f.items.filterMap fun | .formula x y z c => some (x, y, z, c) | _ => none

/-- A flow as text (to compare two flows). -/
def flowText (f : PxHover.Flow) : String :=
  s!"{f.y} {f.w} " ++ " ".intercalate (f.items.toList.map fun
    | .text x y t z _ wt => s!"t{x},{y},{t},{z},{wt}"
    | .rect x y w h _ r => s!"r{x},{y},{w},{h},{r}"
    | .rule y => s!"h{y}"
    | .formula x y z c => s!"f{x},{y},{z.width},{z.ascent},{z.descent},{z.ops.size},{c}")

private def hoverChecks (check : Check) : IO Unit := do
  let s := hoverScene mathDoc
  let some hg := PxHover.hoverGeo? s | check "hover: geometry" false ""; return
  let fs := formulaItems hg.flow
  check "hover: the docstring's formulas laid out by LeAnTeX (inline, tall, display)"
    (fs.size ≥ 14 && fs.any (·.2.2.2)) s!"{fs.size}"
  -- the tall fraction's line is higher than the same line with a short formula, its text lower
  let lineOf (f : String) : Option (Nat × Nat) := do
    let g ← PxHover.hoverGeo? (hoverScene s!"The sum, with {f} in a line.")
    let y ← g.flow.items.findSome? fun | .text _ y "The" .. => some y | _ => none
    return (y, g.flow.y)
  let short := lineOf "$x$"
  let tallL := lineOf "$\\frac{\\sqrt{a}}{\\sum_{i}^{n} b_i}$"
  check "hover: a line is as high as its tallest formula (the text on its baseline, lower)"
    (match short, tallL with
      | some (y0, h0), some (y1, h1) => y1 > y0 && h1 > h0 + 4
      | _, _ => false) s!"{short} {tallL}"
  let texts := hg.flow.items.filterMap fun | .text _ y t .. => some (y, t) | _ => none
  let words := texts.filter fun (_, t) => t == "odd"
  let inl := fs.find? fun (_, _, z, c) => !c && z.ascent < 1500
  check "hover: an inline formula's baseline is the line's text baseline"
    (match words[0]?, inl with
      | some (ty, _), some (_, by_, _, _) => by_ > ty * 100 && by_ < ty * 100 + 1900
      | _, _ => false) ""
  let ops := PxHover.hoverOps s
  let b := hg.box
  let glyphs := ops.filter fun | .glyph .. => true | _ => false
  let fg := s.theme.fgOr .hover s.theme.popup.fg
  check "hover: the formulas are glyph ops in the hover's ink, inside the box"
    (glyphs.size ≥ 4 && glyphs.all fun
      | .glyph x y _ _ _ c _ _ => c == fg && b.x * 100 ≤ x && x < (b.x + b.w) * 100 &&
        b.y * 100 ≤ y + 2000 && y < (b.y + b.h) * 100 + 2000
      | _ => false) s!"{glyphs.size}"
  check "hover: the surd's mask goes to the shell with the frame"
    ((PxFrame.screen s (render s s.cols s.rows)).formulas.any (!·.masks.isEmpty)) ""
  -- recoloured in the same frame
  let light := PixelHitPath.settle (s.setTheme ThemeSpec.light2026)
  let fgL := light.theme.fgOr .hover light.theme.popup.fg
  let gl := (PxHover.hoverOps light).filter fun | .glyph .. => true | _ => false
  check "hover: a theme change recolours its formulas in the same frame"
    (fgL != fg && gl.size == glyphs.size &&
      gl.all fun | .glyph _ _ _ _ _ c _ _ => c == fgL | _ => false) ""
  -- a formula LeAnTeX rejects: its source
  let sb := hoverScene "Broken $\\frac{a}$ here."
  let some hb := PxHover.hoverGeo? sb | check "hover: geometry 2" false ""; return
  check "hover: a formula LeAnTeX rejects shows its source"
    ((formulaItems hb.flow).isEmpty && hb.flow.items.any fun
      | .text _ _ t .. => has t "\\frac{a}" | _ => false) ""
  -- the math preview off: the docstring as before (no formula)
  let so := PixelHitPath.settle { hoverScene mathDoc with mathPreview := false }
  check "hover: with the math preview off its text is as written"
    ((PxHover.hoverGeo? so).any fun g => (formulaItems g.flow).isEmpty) ""

/-! ## Links in the hover -/

private def linkChecks (check : Check) : IO Unit := do
  let s0 := hoverScene mathDoc
  let some hg := PxHover.hoverGeo? s0 | check "links: geometry" false ""; return
  let some st := hg.status? | check "links: a status row" false ""; return
  let mx := hg.flow.y - min hg.flow.y hg.view.h
  let mut bad : Array String := #[]
  let mut n := 0
  let mut off := 0
  while off ≤ mx do
    let h := (s0.hover?.get!)
    let s := PixelHitPath.settle { s0 with hover? := some { h with scrollPt := off, maxPt := mx } }
    let some g := PxHover.hoverGeo? s | bad := bad.push s!"{off}: no geometry"; off := off + 7
                                        continue
    -- the link where it is drawn
    let sl := PaneScroll.press s (st.x + 30) (g.status?.get!.y + 11)
    n := n + 1
    if sl.hover?.isSome || sl.focus != .editor then bad := bad.push s!"{off}: link not run"
    -- the contents: the press is swallowed, the hover stays
    let sc := PaneScroll.press s (g.view.x + 20) (g.view.y + g.view.h / 2)
    if sc.hover?.isNone then bad := bad.push s!"{off}: a press on the contents closed it"
    off := off + 7
  check s!"links: the hover's link lands where it is drawn at every scroll offset over lines \
    with formulas of different heights ({n} offsets)" (bad.isEmpty && n ≥ 4 && mx > 100)
    s!"{bad.extract 0 6} {mx}"

/-! ## The layout cache -/

/-- A small deterministic generator. -/
private def lcg (x : Nat) : Nat := (x * 1103515245 + 12345) % 2147483648

/-- A generated infoview: goals, messages (some with formulas), collapsed parts, title fields. -/
private def genInfo (seed : Nat) : Infoview.InfoviewState := Id.run do
  let mut r := lcg seed
  let ng := r % 4
  r := lcg r
  let goals := (Array.range ng).map fun i =>
    ({ userName? := if i % 2 == 0 then some s!"c{i}" else none, type := s!"n + {i} = {i} + n",
       hyps := #[{ names := #["n", "m"], type := "Nat" },
         { names := #["h"], type := s!"n = {i}" }] }
      : UIGoal)
  let nm := r % 5
  r := lcg r
  let msgs := (Array.range nm).map fun i =>
    ({ start := ⟨i, 0⟩, stop := ⟨i, 2⟩, severity := if i % 2 == 0 then .error else .warning,
       message := if (seed + i) % 3 == 0 then s!"value $x_{i}^2$ is\n$$\\frac\{a}\{b_{i}}$$\nok"
         else if (seed + i) % 3 == 1 then s!"a sign $\\text\{日}_{i} + y$ to measure"
         else s!"plain message {i} with a long tail of words to wrap around the pane" } : Diag)
  let collapsed : Array Infoview.Toggle :=
    if r % 3 == 0 then #[.section .allMessages, .goal 0] else #[.section .allMessages]
  r := lcg r
  return { goals := { goals }, messagesAt := msgs, allMessages := msgs, collapsed,
           pinned := if r % 5 == 0 then some ⟨1, 2⟩ else none, stale := r % 7 == 0,
           buttons := r % 2 == 0, gui := true, file := "a.lean" }

/-- The formulas' drawing of three states: the base, another zoom and backing scale (the cell and
the em follow), and one advance measured (`日`, which the generated messages use): each with its
own `look?` and `mathSig`. -/
private def drawings (s : State) : Array (Option Infoview.MathLook × UInt64) :=
  let g := s.pxGeom.get!
  let z := { s with pxGeom := some { g with fontPt := 16, cellW := 722 * 16 / 12,
                                             cellH := 150 * 16, dpi := 100 } }
  let m := s.texMeasured #[(("Main-Regular", '日'), some 180000)]
  #[s, z, m].map fun t => (t.infoState.look?, t.mathSig)

private def cacheChecks (check : Check) : IO Unit := do
  -- the infoview: a layout made for one state, asked about many others (contents, width, theme
  -- and the formulas' drawing varied)
  let s := infoState #[]
  let dr := drawings s
  let themes := #[s.theme, (s.setTheme ThemeSpec.light2026).theme]
  let mut bad : Array String := #[]
  let mut hits := 0
  let mut n := 0
  for a in [0:24] do
    let (lka, siga) := dr[a % 3]!
    let sa := { genInfo a with look? := lka, mathSig := siga }
    let wa := 30 + (a * 7) % 50
    let lay := Infoview.Lay.make sa themes[a % 2]! wa #[] 0
    for b in [0:24] do
      let (lkb, sigb) := dr[(a + b / 2) % 3]!
      let sb := { genInfo (if b % 4 == 0 then a else b) with look? := lkb, mathSig := sigb }
      let sb := if b % 5 == 1 then Infoview.toggle sb (.section .tacticState) else sb
      let wb := if b % 3 == 0 then wa else 30 + (b * 11) % 50
      let th := themes[(a + b / 7) % 2]!
      let sb := { sb with lay? := some lay }
      n := n + 1
      let cached := Infoview.buildAll sb th wb
      if cached != Infoview.buildFresh sb th wb then bad := bad.push s!"{a}/{b}"
      let sh := Infoview.buildShape sb wb
      let fr := Infoview.buildFresh sb {} wb
      if !(sh.toggles == fr.toggles && sh.targets == fr.targets && sh.spans == fr.spans &&
          sh.roles == fr.roles && sh.lines == fr.lines && sh.rows.size == fr.rows.size) then
        bad := bad.push s!"shape {a}/{b}"
      if samePtr cached lay.built then hits := hits + 1
  check s!"cache: a cached infoview layout equals a fresh one ({n} generated pairs, {hits} hits)"
    (bad.isEmpty && hits > 0) s!"{bad.extract 0 6}"
  -- the hover: the kept flow equals a fresh one, and is the one kept while it fits
  let sh := hoverScene mathDoc
  let some p := (layout sh).px | check "cache: geometry" false ""; return
  let w := PxHover.innerOf (PxHover.area p)
  let h := sh.hover?.get!
  check "cache: the hover's kept flow equals a fresh one and is handed to the frame"
    (flowText (PxHover.contentsCached sh p.geom h w) == flowText (PxHover.contents sh p.geom h w) &&
      (sh.hoverFlow.any fun (_, f) => samePtr f (PxHover.contentsCached sh p.geom h w))) ""
  check "cache: the hover's kept flow is not used for other contents"
    (flowText (PxHover.contentsCached sh p.geom { h with doc := "other $y$" } w) ==
      flowText (PxHover.contents sh p.geom { h with doc := "other $y$" } w)) ""
  -- the preview: at its width the render's rows, at any other a fresh layout
  let md := "\n".intercalate ((List.range 300).map fun i => s!"- item {i} with $x_{i}$ in it")
  let sp := LeanTests.TexBackend.lean md "/w/n.md"
  let (sp, _) := sp.openPreview false
  let sp := PixelHitPath.settle sp
  let d := sp.cur
  let wsOk := (List.range 12).all fun k =>
    let w := 20 + k * 9
    RunMarkdown.layoutAt d w == Infoview.layoutLines d.md.rows w
  check "cache: the preview's kept layout equals a fresh one at every width"
    (wsOk && samePtr (RunMarkdown.layoutOf d) d.md.built && d.md.built.rows.size ≥ 300)
    s!"{wsOk} {d.md.built.rows.size}"
  let light := (sp.setTheme ThemeSpec.light2026).refreshPreviews
  check "cache: a theme change renders the preview again"
    (!samePtr light.cur.md.built d.md.built && samePtr light.cur.md.theme light.theme) ""

/-! ## Scrolling lays nothing out -/

/-- The infoview scene on one message of `n` numbers (an `#eval` of `List.range n`). -/
def evalScene (n : Nat) : State :=
  let msg := "[" ++ ", ".intercalate ((List.range n).map toString) ++ "]"
  let diags := #[({ start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .info, message := msg } : Diag)]
  PixelHitPath.run1 (PaneScroll.base.modifyDoc fun d => { d with diagnostics := diags })
    .toggleInfoview

/-- The composed frame of `s` (the work a frame does in Lean). -/
private def frameOf (s : State) : Screen := PxFrame.screen s (render s s.cols s.rows)

private def scrollChecks (check : Check) : IO Unit := do
  let s0 := evalScene 6000
  let some p := (layout s0).px | check "scroll: geometry" false ""; return
  let some t := p.tiles.find? (·.name == "infoview") | check "scroll: tile" false ""; return
  let r := p.tileRect t
  let lay0 := s0.cur.info.lay?
  let mut s := s0
  let mut same := lay0.isSome
  for _ in [0:20] do
    s := PaneScroll.wheel s (r.x + 60) (r.y + 40)
    same := same && (match s.cur.info.lay?, lay0 with
      | some a, some b => samePtr a b | _, _ => false)
  check "scroll: wheeling the infoview lays nothing out (the kept layout, 20 notches)"
    (same && s.infoState.scroll > 0 &&
      samePtr (Infoview.buildAll s.infoState s.theme s.infoWidth) lay0.get!.built) ""
  -- the preview
  let md := "\n".intercalate ((List.range 900).map fun i => s!"- item {i} of the list")
  let sp := PixelHitPath.settle ((PaneScroll.base.modifyDoc fun d =>
    ({ d with buf := Buffer.ofString md, doc := { path := "/w/l.md" } } : EditorDoc).withLang)
    |>.openPreview false).1
  let b0 := sp.cur.md.built
  let tx := (layout sp).text
  let some pp := (layout sp).px | check "scroll: geometry 2" false ""; return
  let (px, py) := pp.cellPt pp.tiles (tx.x + 10) (tx.y + 5)
  let mut sq := sp
  for _ in [0:20] do sq := PaneScroll.wheel sq px py
  check "scroll: wheeling the Markdown preview lays nothing out (the render's rows)"
    (sq.cur.scrollLine > 0 && samePtr sq.cur.md.built b0 &&
      samePtr (RunMarkdown.layoutAt sq.cur tx.w) b0) s!"{sq.cur.scrollLine}"
  -- the hover
  let sh := hoverScene mathDoc
  let f0 := sh.hoverFlow
  let some hg := PxHover.hoverGeo? sh | check "scroll: hover" false ""; return
  let mut sv := sh
  for _ in [0:5] do sv := PaneScroll.wheel sv (hg.box.x + 30) (hg.box.y + 30)
  check "scroll: wheeling the hover lays nothing out (the kept flow)"
    ((sv.hover?.any (·.scrollPt > 0)) && match sv.hoverFlow, f0 with
      | some (_, a), some (_, b) => samePtr a b | _, _ => false) ""

/-! ## A block scrolled partly out of its pane -/

/-- The fixture of the preview's scrolled formula: a heading, a paragraph, a display formula of
`em` ems, a paragraph and `fill` paragraphs after it. -/
def blockDoc (em fill : Nat) : String :=
  "\n\n".intercalate (["# T", "line a", s!"$$\\left(\\rule\{1pt}\{{em}em}\\right)$$", "line b"] ++
    (List.range fill).map fun i => s!"filler {i}")

/-- The display formulas a frame of `s` draws whose rectangle starts in the pane whose first shown
row is screen row `top` and which spans columns `x0` to `x0 + w`: `(above, clip, origin y)`. -/
def blocksIn (s : State) (top x0 w : Nat) : Array (Nat × Option (Nat × Nat × Nat × Nat) × Int) :=
  let l := layout s
  let scr := render s s.cols s.rows
  (scr.formulas.filter fun d => d.place == 2 && d.y ≥ top && x0 ≤ d.x && d.x < x0 + w).map fun d =>
    let a := PxFrame.rectPt l.px.get! (PxFrame.tiles s) ⟨d.x, d.y, d.w, d.h⟩
    (d.above, d.clip, (PxFrame.formulaOrigin s.pxGeom.get! a d).2)

/-- The head row of the first display formula among a pane's rows' spans, and its rows. -/
def blockHead? (spans : Array (Array (Nat × Nat × SpanRef))) : Option (Nat × Nat) := Id.run do
  for h : i in [0:spans.size] do
    for (_, _, ref) in spans[i] do
      if ref.kind == "mathBlock" then return some (i, ref.line)
  return none

/-- At every offset `k` from 0 to `rows`, `at k` (the pane scrolled `k` rows past the block's head
row) draws the block once with `above = k` (none at `rows`), cut at the pane's top, and its origin
`k` rows higher than at offset 0 (within a point of snapping); the offsets that fail. -/
def offsetsFailing (rows cellH top : Nat)
    (at_ : Nat → Array (Nat × Option (Nat × Nat × Nat × Nat) × Int)) : List Nat := Id.run do
  let y0 := ((at_ 0)[0]?.map (·.2.2)).getD 0
  let mut bad := []
  for k in [0:rows + 1] do
    let fs := at_ k
    let ok := if k == rows then fs.isEmpty else
      fs.size == 1 && fs.all fun (ab, cl, oy) =>
        ab == k && (cl.any fun (_, cy, _, _) => cy == top) &&
          (oy - (y0 - (k * cellH : Nat))).natAbs ≤ 100
    if !ok then bad := bad ++ [k]
  return bad

private def scrolledBlockChecks (check : Check) : IO Unit := do
  -- the preview: the re-check's fixture, a 10 em formula
  let sp := LeanTests.TexBackend.lean (blockDoc 10 60) "/w/t2.md"
  let sp := PixelHitPath.settle (sp.openPreview false).1
  let l := layout sp
  let a := RunMarkdown.area l
  let tx := l.text
  let cellH := sp.pxGeom.get!.cellH
  let b := RunMarkdown.layoutAt sp.cur tx.w
  let some (head, rows) := blockHead? b.spans
    | check "scrolled block: the preview has the display formula" false ""; return
  let at_ (k : Nat) := blocksIn ((sp.modifyDoc fun d => { d with scrollLine := head + k })
    |>.prepareFrame) (a.y + 1) tx.x tx.w
  let bad := offsetsFailing rows cellH (a.y + 1) at_
  check s!"scrolled block: the preview draws a display formula scrolled 0 to {rows - 1} rows past \
      its head row, once, in its whole block cut at the pane, and not once all its {rows} rows \
      are out"
    (rows ≥ 3 && bad.isEmpty) s!"failing offsets {bad} of {rows} rows (head {head})"
  -- taller than the view: some of it is drawn at every offset while its rows fill the pane
  let tall := LeanTests.TexBackend.lean (blockDoc 100 60) "/w/t3.md"
  let tall := PixelHitPath.settle (tall.openPreview false).1
  let bt := RunMarkdown.layoutAt tall.cur tx.w
  let some (th, tr) := blockHead? bt.spans
    | check "scrolled block: the tall formula's preview" false ""; return
  let blank := (List.range tr).filter fun k =>
    (blocksIn ((tall.modifyDoc fun d => { d with scrollLine := th + k }) |>.prepareFrame)
      (a.y + 1) tx.x tx.w).size != 1
  check s!"scrolled block: a formula taller than the preview ({tr} rows, the pane {a.h - 1}) is \
      drawn at every offset into it"
    (tr > a.h && blank.isEmpty) s!"not drawn at offsets {blank.take 10}"
  -- the infoview: a message holding the same formula and lines after it
  let msg := "\n".intercalate (["a", s!"$$\\left(\\rule\{1pt}\{10em}\\right)$$", "b"] ++
    (List.range 60).map fun i => s!"filler {i}")
  let si := (infoState #[msg]).prepareFrame
  let rc := (layout si).infoview
  let bi := Infoview.buildAll si.infoState si.theme si.infoWidth
  let some (ih, ir) := blockHead? bi.spans
    | check "scrolled block: the infoview has the display formula" false ""; return
  let atI (k : Nat) := blocksIn ((si.modifyDoc fun d =>
    { d with info := { d.info with scroll := ih - 1 + k } }).prepareFrame) (rc.y + 1) rc.x rc.w
  let badI := offsetsFailing ir cellH (rc.y + 1) atI
  check s!"scrolled block: the infoview draws a message's display formula scrolled 0 to {ir - 1} \
      rows past its head row, once, in its whole block cut at the pane"
    (ir ≥ 3 && ih ≥ 1 && badI.isEmpty) s!"failing offsets {badI} of {ir} rows (head {ih})"

/-! ## Timing -/

/-- The time of `f` (forced through `k`), median of `n` runs. -/
private def timeUs {α : Type} (n : Nat) (f : Unit → α) (k : α → Nat) :
    IO LeanTests.Support.Span := do
  let mut xs := #[]
  for _ in [0:n] do
    let (v, t) ← LeanTests.Support.timeOfPure fun _ => k (f ())
    xs := xs.push (t + .ofNs (v % 1))
  return .median xs

private def timingRun : IO Unit := do
  -- a hover with ten formulas, and the same words without them
  let withF := String.intercalate "\n\n" ((List.range 10).map fun i =>
    s!"Paragraph {i}: the value $\\frac\{a_{i}}\{b+{i}}$ is used here.")
  let without := String.intercalate "\n\n" ((List.range 10).map fun i =>
    s!"Paragraph {i}: the value a{i} over b plus {i} is used here.")
  let opened (doc : String) : State :=
    let s := { PaneScroll.base with mathPreview := true }
    let h := Hover.ofAnswer { signature := "f (n : Nat) : Nat", doc } ⟨0, 4⟩ (byMouse := true)
    { s with hover? := some h }
  -- a fresh state each run: the formulas' layouts too (the first time they are seen)
  let hF ← timeUs 15 (fun _ => let s := (opened withF).prepareFrame; frameOf s)
    (·.chrome.size)
  let hN ← timeUs 15 (fun _ => let s := (opened without).prepareFrame; frameOf s)
    (·.chrome.size)
  -- an infoview update with fifty formulas, and the same messages without them
  let msgs (f : Bool) : Array Diag := (Array.range 50).map fun i =>
    { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .info,
      message := if f then s!"m{i}: $x_{i}^2 + \\sqrt\{y_{i}}$" else s!"m{i}: x{i}^2 + sqrt y{i}" }
  let s0 := { infoState #[] with texCache := {} }
  let iF ← timeUs 15 (fun _ =>
    let s := ({ s0 with texCache := {} }.setDiagnostics (msgs true)).prepareFrame; frameOf s)
    (·.chrome.size)
  let iN ← timeUs 15 (fun _ =>
    let s := ({ s0 with texCache := {} }.setDiagnostics (msgs false)).prepareFrame; frameOf s)
    (·.chrome.size)
  LeanTests.Support.say
    note!"tx6 timing: hover open (prepareFrame + frame) with 10 formulas {hF.usText} µs, \
    without {hN.usText} µs; infoview update with 50 formulas {iF.usText} µs, without \
    {iN.usText} µs (medians of 15)"

/-- The frame's cost while the infoview is only scrolled does not follow the content's length (a
timing unit: run in the gate's timing stage under the timing lock). -/
def scrollTiming (check : Check) : IO Unit := do
  let s0 := evalScene 6000
  let some p := (layout s0).px | check "scroll timing: geometry" false ""; return
  let some t := p.tiles.find? (·.name == "infoview") | check "scroll timing: tile" false ""; return
  let r := p.tileRect t
  -- the frame's cost does not follow the content's length while scrolled
  let time (s : State) : IO LeanTests.Support.Span := do
    let (acc, t) ← LeanTests.Support.timeOf do
      let mut s := s
      let mut acc := 0
      for _ in [0:10] do
        s := PaneScroll.wheel s (r.x + 60) (r.y + 40)
        acc := acc + (frameOf s).chrome.size
      return acc
    return t / 10 + .ofNs (acc % 1)
  let small ← time (evalScene 600)
  let big ← time s0
  LeanTests.Support.say
    note!"tx6: infoview frame while scrolled: 600 numbers {small.usText} µs, 6000 numbers \
    {big.usText} µs"
  LeanTests.Support.boundCheck check
      "scroll: a scrolled infoview frame costs about what it costs on a tenth of the content"
    big (3 * small + .ofMs 3) note!"a tenth of the content {small.usText} µs"
  if (← IO.getEnv "IDEIL_PANE_MATH_TIMING").isSome then timingRun

/-- Every check of the module (the timing checks: `scrollTiming`). -/
def run (check : Check) : IO Unit := do
  infoChecks check
  hoverChecks check
  linkChecks check
  cacheChecks check
  scrollChecks check
  scrolledBlockChecks check

end LeanTests.PaneMath
