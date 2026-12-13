/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.MathEdges
import LeanTests.PaneMath
import LeanTests.ThCompose
import IdeilGui.MaskStore
import LeanTests.Support.TempDir

/-!
# What looking at a formula may cost

A formula comes from any file the user opens and from the docstrings of dependencies shown in
hovers and the infoview, so merely looking at one must cost a bounded amount of time and memory.
These checks (`IDEIL_MATH_COST_ONLY=1`) feed the formulas of the review of the math preview to
every place a formula is drawn and check the bounds:

1. **store**: the mask store (`IdeilGui.MaskStore`, the store the app keeps its masks in) through
   the review's eviction scenarios: every put returns, the store stays within its caps, and the
   counts are the recorded ones of each scenario. The app runs the same scenarios in the GUI flow
   `math_masks` (`scripts/gui-smoke.sh`). A frame after an eviction fills the masks it draws
   again, and so does the first frame on a backend made after another one drew the same masks
   (`Render.masksShown`).
2. **masks**: `\sqrt{\hspace{100000em}}` and `\left(\rule{1pt}{100000em}\right)` give masks within
   `TexMath.maskMaxPx` (LeAnTeX's `maxSize`); a formula wider, higher or with more items than the
   limits is rejected with a reason, and so is one past LeAnTeX's own limits (macros expanding
   past `maxTokens`, arguments read past `argumentTokens`, groups nested past `maxNesting`), with
   IDEiL's reason rather than as KaTeX's error; a mask larger than `maskClipPx` is cut to what is
   shown (`TexMath.fitShown`) with a key that a small scroll keeps.
3. **places**: the editor, the Markdown preview, a hover and an infoview message with those
   formulas: masks within the caps, rows within `State.mathRowsMax`, the rejected formula's
   reason, the hover's formulas within `PxHover.opsMax` (a docstring whose formula expands to
   270,000 glyphs, eight formulas of 6,000); their wall times (the eviction scenarios, the
   rejection of the 270,000-token macros, the hover's first frame, a frame through the stub shell
   within the keystroke budget and a bounded growth of memory, `Laid.extent` against making the
   ops) are the timing unit `costTiming`, under the timing lock.
4. **per frame**: the panes' formulas on screen are laid out before the frame (after the formula
   cache starts over, and in a preview of more than half of `texKeep` formulas); equal
   diagnostics sent again are taken into the kept infoview layout; `Laid.extent` makes no ops;
   the missing-advance bookkeeping, the pane wrap and the TeX approximation are linear.
5. **layout cache**: zooming re-lays the infoview, the hover and the preview with formulas.
6. **tools**: `tests/gui/math_parity.sh` refuses an output folder it did not make.
-/

namespace LeanTests.MathCost

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def has (s sub : String) : Bool := (s.splitOn sub).length > 1

/-- `s` repeated `n` times. -/
private def rep (s : String) (n : Nat) : String := String.join (List.replicate n s)

/-- `a`, as a value the compiler cannot see through: a measured input made from it is computed
when it is measured, not once as a constant of the program. -/
@[noinline] private def keep {α : Type} (a : α) : IO α := pure a

/-- The time `f` takes (its result's size kept so the work is done). -/
private def ms (f : Unit → Nat) : IO (LeanTests.Support.Span × Nat) := do
  let (n, t) ← LeanTests.Support.timeOfPure f
  return (t, n)

/-- The formulas of the review: a surd over a space of 100,000 em, delimiters around a rule of
100,000 em, and formulas past the limits (wider, higher, more items than allowed). -/
def wide : String := "\\sqrt{\\hspace{100000em}}"

/-- Delimiters around a rule 100,000 em high (display). -/
def tall : String := "\\left(\\rule{1pt}{100000em}\\right)"

/-- A formula 1,100 em wide (eleven spaces of 100 em, each within `maxSize`). -/
def tooWide : String := "\\def\\a{\\hspace{100em}}\\def\\b{\\a\\a\\a\\a\\a\\a\\a\\a\\a\\a\\a}\\b"

/-- A formula about 1,100 em high (eleven rows of a rule of 100 em). -/
def tooHigh : String := "\\begin{matrix}" ++ rep "\\rule{1pt}{100em}\\\\" 11 ++ "\\end{matrix}"

/-- A formula of 12,000 glyphs (macros, 666 expansions). -/
def tooMany : String :=
  "\\def\\a{" ++ rep "x" 20 ++ "}\\def\\b{" ++ rep "\\a" 10 ++ "}\\def\\c{" ++ rep "\\b" 10 ++
    "}" ++ rep "\\c" 6

/-- A formula of 6,000 glyphs (within `maxItems`), 300 rows of 20 so that it fits `maxExtentEm`,
its macros within `maxTokens`. -/
def sixThousand : String :=
  "\\def\\a{" ++ rep "x" 20 ++ "}\\def\\b{" ++ rep "\\a\\\\" 10 ++ "}\\def\\c{" ++
    rep "\\b" 10 ++ "}\\begin{matrix}" ++ rep "\\c" 3 ++ "\\end{matrix}"

/-! ## 1. The mask store -/

/-- `n` puts of `bytes` each under keys `p<k>` from `k0`. -/
private def puts (st : MaskStore.Store) (k0 n bytes : Nat) : MaskStore.Store :=
  (List.range n).foldl (fun st j => st.put s!"p{k0 + j}" bytes) st

/-- The review's scenarios on the store, by number: the store after them. -/
private def scenario : Nat → MaskStore.Store
  | 1 => puts {} 0 3 (2800 * 2804 * 4)
  | 2 => puts {} 0 2000 40000
  | 3 => ((puts {} 0 2048 20000).put "p2048" (2800 * 2804 * 4)).put "p2049" 16000000
  | 4 => puts {} 0 5000 20000
  | 5 => (({} : MaskStore.Store).put "p0" (3388028 * 36 * 4)).put "p1" (48 * 36 * 4)
  | 6 => puts {} 0 1000 40000
  | 7 => (puts {} 0 2048 32000).put "p2048" 1600000
  | 8 => (puts {} 0 2048 32000).put "p2048" 1640000
  | _ => puts {} 0 10 16000000

/-- The recorded result of each scenario (masks, bytes, evicted, refused). -/
private def cResults : Array (Nat × Nat × Nat × Nat × Nat) :=
  #[(1, 0, 0, 0, 3), (2, 1677, 67080000, 323, 0), (3, 2048, 56940000, 1, 1),
    (4, 2048, 40960000, 2952, 0), (5, 1, 6912, 0, 1), (6, 1000, 40000000, 0, 0),
    (7, 2048, 67104000, 1, 0), (8, 2046, 67080000, 3, 0), (9, 4, 64000000, 6, 0)]

/-- The eviction scenarios of `rs` (`cResults`) whose stats differ from the recorded ones or that
leave the store past its caps. -/
private def storeBad (rs : Array (Nat × Nat × Nat × Nat × Nat)) : Array String := Id.run do
  let mut bad : Array String := #[]
  for (n, ents, bytes, ev, refused) in rs do
    let st := scenario n
    let got := st.stats
    if got != (ents, bytes, ev, refused) || st.bytes > MaskStore.capBytes ||
        st.ents.size > MaskStore.entries then
      bad := bad.push s!"{n}: {got}"
  return bad

private def storeChecks (check : Check) : IO Unit := do
  check "store: a mask's cap is 4 bytes a pixel of the largest mask, below the store's cap"
    (TexMath.maskMaxPx * 4 == MaskStore.maskMaxBytes &&
      MaskStore.maskMaxBytes < MaskStore.capBytes) s!"{MaskStore.maskMaxBytes}"
  let bad := storeBad cResults
  check "store: the review's nine eviction scenarios return, the store within its caps, the counts \
      recorded for each (their time: `costTiming`)"
    bad.isEmpty s!"{bad}"
  -- a refused mask changes nothing but the count; a put over an old key replaces it
  let st := (({} : MaskStore.Store).put "a" 100).put "b" 0 (px := false)
  let st := st.put "a" 200
  check "store: a mask without pixels is refused, one under an old key replaces it"
    (st.stats == (1, 200, 0, 1)) s!"{st.stats}"

/-- A frame after the store evicted the masks of the last frame fills them again (they are not
taken as stored because the last frame drew them). -/
private def shownChecks (check : Check) : IO Unit := do
  let (r, b) ← PixelChrome.pxShell 1200 800
  let st := MathRendered.gui "-- a root $\\sqrt{x}$ here\ndef a := 1"
  let some sh ← step b {} { st } | check "shown: shell step" false ""; return
  let log ← Stub.take r
  let key := ((log.filter (·.startsWith "mem put")).map fun l => (l.splitOn " ")[2]!)[0]?
  -- other masks fill the store (the surd's mask evicted), then a frame that draws the surd
  let px := ByteArray.mk (Array.replicate (4 * 1000 * 1000) 0)
  for i in [0:70] do b.memPut s!"filler{i}" px 1000 1000 200
  let gone := !(← r.memRef.get).ents.contains (key.getD "")
  r.keys.set #[.char 'z']
  let some _ ← step b {} { sh with st := sh.st.setBuf (sh.st.buf.setCursor ⟨1, 0⟩) }
    | check "shown: shell step 2" false ""; return
  let log2 ← Stub.take r
  check "shown: after an eviction, the next frame fills the mask it draws again"
    (key.isSome && gone && log2.any fun l => l.startsWith "mem put" && has l (key.getD "?"))
    s!"{key} {gone} {log2.filter (·.startsWith "mem")}"
  -- a backend made afterwards in the same process holds none of the masks the last one drew, even
  -- when that one evicted nothing (its counts are a fresh store's): its first frame stores them
  let (r2, b2) ← PixelChrome.pxShell 1200 800
  let some _ ← step b2 {} { st } | check "shown: shell step 3" false ""; return
  let _ ← Stub.take r2
  let (r3, b3) ← PixelChrome.pxShell 1200 800
  let some _ ← step b3 {} { st } | check "shown: shell step 4" false ""; return
  let log3 ← Stub.take r3
  check "shown: the first frame on a new backend fills the masks the last backend drew"
    (log3.any fun l => l.startsWith "mem put" && has l (key.getD "?"))
    s!"{key} {log3.filter (·.startsWith "mem")}"

/-! ## 2. Masks bounded -/

/-- The masks of formula `tex` at 14 points (an em of 1694) and 2x. -/
private def masksOf (tex : String) (display : Bool) : Option (Array MaskSpec) :=
  match TexMath.layout tex display with
  | .ok l => some (l.at 1694 200).masks
  | .error _ => none

/-- The message of a rejected formula. -/
private def errOf (tex : String) : String :=
  match TexMath.layout tex true with
  | .error e => e
  | .ok _ => ""

private def maskChecks (check : Check) : IO Unit := do
  let (mw, mt) := (masksOf wide false, masksOf tall true)
  let fits (ms : Option (Array MaskSpec)) : Bool :=
    ms.any fun ms => !ms.isEmpty && ms.all fun m => TexMath.fillable m && m.w * m.h ≤ 400000
  check "masks: the review's \\sqrt{\\hspace{100000em}} and \\left(\\rule{1pt}{100000em}\\right) \
      give masks within the caps (LeAnTeX's maxSize, 100 em)"
    (fits mw && fits mt)
    s!"{(mw.getD #[]).map (fun m => (m.w, m.h))} {(mt.getD #[]).map (fun m => (m.w, m.h))}"
  check "masks: a formula 1,100 em wide is rejected with its reason"
    ((errOf tooWide).startsWith "IDEiL: formula too large to draw (1,1" &&
      has (errOf tooWide) "em wide; at most 1,000") (errOf tooWide)
  check "masks: a formula about 1,100 em high is rejected with its reason"
    (has (errOf tooHigh) "em high; at most 1,000") (errOf tooHigh)
  check "masks: a formula of 12,000 glyphs is rejected with its reason"
    (has (errOf tooMany) "12,000 parts; at most 10,000") (errOf tooMany)
  let long := "x+" ++ rep "y+" 5000
  check "masks: a source of 10,002 characters is rejected with its reason, before it is parsed"
    (has (errOf long) "10,002 characters; at most 10,000") (errOf long)
  let bombTex := "\\def\\a{" ++ rep "x" 300 ++ "}\\def\\b{" ++ rep "\\a" 30 ++ "}\\def\\c{" ++
    rep "\\b" 30 ++ "}\\c"
  check "masks: macros expanding to 270,000 tokens are rejected with IDEiL's reason (LeAnTeX's \
      maxTokens; their time: `costTiming`)"
    (has (errOf bombTex) "its macros expand past 20,000 tokens") (errOf bombTex)
  let deep := rep "{" 1001 ++ "x" ++ rep "}" 1001
  check "masks: groups nested 1,001 deep are rejected with IDEiL's reason (LeAnTeX's maxNesting), \
      not as KaTeX's error"
    (errOf deep == TexMath.tooLarge "nested more than 1,000 levels deep") (errOf deep)
  let shallow := rep "{" 999 ++ "x" ++ rep "}" 999
  check "masks: groups nested 999 deep are laid out" (errOf shallow == "") (errOf shallow)
  let reread := rep "\\frac{" 300 ++ rep "x" 6000 ++ rep "}{}" 300
  check "masks: arguments nested in each other and read as more than 1,000,000 tokens are \
      rejected with IDEiL's reason (LeAnTeX's argument budget), not as macros expanding"
    (errOf reread ==
      TexMath.tooLarge "its arguments nested in each other read past 1,000,000 tokens")
    (errOf reread)
  check "masks: the hover and the block row show IDEiL's reason as it is (no `KaTeX: `)"
    (State.mathErrorText (errOf tooWide) == errOf tooWide &&
      State.mathErrorText "KaTeX parse error: x" == "KaTeX: x") ""
  -- a large mask cut to what is shown, its key kept by a small scroll
  let m : MaskSpec :=
    { key := "pbig", data := "M0 0H10V10z", viewBox := "0 0 10 10", aspect := "none",
      w := 10000, h := 40, vx := 0, vy := 0, vw := 10000, vh := 40, dpi := 200 }
  let op (x : Int) : ChromeOp := .bitmap "pbig" x 0 500000 2000 .default 255
  let vis : Int × Int × Int × Int := (0, 0, 2000, 1000)
  let (o1, m1) := TexMath.fitShown #[op 0] #[m] 200 vis
  let (o2, m2) := TexMath.fitShown #[op (-500)] #[m] 200 vis
  let (o3, m3) := TexMath.fitShown #[op 200000000] #[m] 200 vis
  let small : MaskSpec := { m with key := "psmall", w := 300, h := 40, vw := 300 }
  let (o4, m4) := TexMath.fitShown #[.bitmap "psmall" (-10000) 0 15000 2000 .default 255]
    #[small] 200 vis
  let glyphs : Array ChromeOp :=
    #[.glyph 100 100 'x' 0 1200 .default, .glyph 99000000 100 'y' 0 1200 .default]
  let (o5, _) := TexMath.fitShown glyphs #[] 200 vis
  check "masks: a 10,000 × 40 mask cut to the shown 2,000 pixels (edges on the 256-pixel grid), \
      the same key after a 5-pixel scroll; wholly outside: no op, no mask; a small one kept whole"
    (m1.size == 1 && m1[0]!.w == 2048 && m1[0]!.h == 40 && m1[0]!.key != "pbig" && o1.size == 1 &&
      m2.size == 1 && o2.size == 1 && m2[0]!.key == m1[0]!.key &&
      o3.isEmpty && m3.isEmpty && m4.size == 1 && m4[0]!.key == "psmall" && o4.size == 1 &&
      o5.size == 1)
    s!"{m1.map (fun m => (m.key, m.w, m.vx))} {m2.map (fun m => (m.key, m.w, m.vx))} \
      {o3.size} {m4.map (·.key)} {o5.size}"

/-! ## 3. Every place a formula is drawn -/

/-- The masks a composed frame fills (every formula's, the hover's). -/
private def frameMasks (s : State) : Array MaskSpec :=
  (PxFrame.screen s (render s s.cols s.rows)).formulas.flatMap (·.masks)

/-- Whether every mask is filled within the caps and all of them within twice the window's
device pixels. -/
private def masksBounded (s : State) (ms : Array MaskSpec) : Bool :=
  let g := s.pxGeom.getD { winW := 0, winH := 0, cellW := 0, cellH := 0 }
  let win := g.winW * g.winH * g.dpi * g.dpi / 10000
  ms.all TexMath.fillable && ms.foldl (fun n m => n + m.w * m.h) 0 ≤ 2 * win

/-- A Lean file whose comments hold the review's formulas. -/
private def leanDoc : String :=
  s!"-- wide ${wide}$ x\n-- tall\n-- $${tall}$$\n-- too wide ${tooWide}$\ndef a := 1"

/-- A Markdown file with wide and tall formulas, a rule and a formula cut at the rows. -/
private def mdDoc : String :=
  s!"Wide ${wide}$ here.\n\n$${tall}$$\n\n$$\\rule\{1pt}\{10000em}$$\n\n" ++
    s!"$$\\begin\{matrix}{rep "\\rule{1pt}{80em}\\\\" 11}\\end\{matrix}$$\n\n" ++
    s!"Too wide ${tooWide}$ and many ${tooMany}$.\n\nAfter."

/-- The resident set size of this process in KiB (`ps`), 0 when unknown. -/
private def rssKiB : IO Nat := do
  let pid ← IO.Process.getPID
  let out ← IO.Process.output { cmd := "ps", args := #["-o", "rss=", "-p", toString pid] }
  return out.stdout.trimAscii.toString.toNat?.getD 0

/-- The times of the stub shell's frames of `st` (the first, then the median of a few keystroke
frames: a key typed, the frame drawn and its masks filled), and the growth of the resident set over
them in MiB. A frame that ends the shell counts as 1,000 s. -/
private def shellCost (st : State) (w h : Nat) :
    IO (LeanTests.Support.Span × LeanTests.Support.Span × Nat) := do
  let never := LeanTests.Support.Span.ofMs 1000000
  let (r, b) ← PixelChrome.pxShell w h
  let m0 ← rssKiB
  let (sh?, first) ← LeanTests.Support.timeOf (step b {} { st })
  let some sh := sh? | return (never, never, 0)
  let mut sh := sh
  let mut times : Array LeanTests.Support.Span := #[]
  for _ in [0:5] do
    r.keys.set #[.char 'x']
    let (sh?, t) ← LeanTests.Support.timeOf (step b {} sh)
    let some sh' := sh? | return (first, never, 0)
    times := times.push t
    sh := sh'
  let _ ← Stub.take r
  waitMaskTasks
  let m1 ← rssKiB
  return (first, .median times, (m1 - min m1 m0) / 1024)

private def placeChecks (check : Check) : IO Unit := do
  -- the editor
  let s := MathEdges.gui leanDoc "/w/W.lean" 1440 900 (fontPt := 14)
  let spans := (s.cur.math.on 3)
  let tooWideErr := spans.findSome? s.mathError?
  check "editor: the masks of the review's formulas within the caps, the formula past the limits \
      shows its source with the reason"
    (masksBounded s (frameMasks s) &&
      (tooWideErr.any (·.startsWith "IDEiL: formula too large to draw")))
    s!"{(frameMasks s).map (fun m => (m.w, m.h))} {tooWideErr}"
  let blocks := ((s.cur.math.on 2).filter (·.display)).map s.mathBlockRows
  check "editor: the display formula's block rows within the cap"
    (!blocks.isEmpty && blocks.all (· ≤ State.mathRowsMax)) s!"{blocks}"
  -- the Markdown preview
  let sp := LeanTests.TexBackend.lean mdDoc "/w/W.md"
  let (sp, _) := sp.openPreview false
  let sp := PixelHitPath.settle sp
  let rows := sp.cur.md.built.rows.size
  let look := sp.mathLook?
  let failed (tex : String) : Bool := match look with
    | some f => match f tex false with | .failed e => e.startsWith "IDEiL: " | _ => false
    | none => false
  check "preview: the masks within the caps, the rows within the formulas' cap, the formulas past \
      the limits marked rejected with the reason"
    (masksBounded sp (frameMasks sp) && rows ≤ 3 * State.mathRowsMax && failed tooWide &&
      failed tooMany)
    s!"{rows} rows, {(frameMasks sp).map (fun m => (m.w, m.h))}"
  -- a hover
  let doc := s!"Wide ${wide}$, tall $${tall}$$ and too wide ${tooWide}$."
  let sh := PaneMath.hoverScene doc
  let hm := PxHover.formulaMasks sh
  let viewDev := 2 * 600 + TexMath.maskClipGrid
  check "hover: the masks within the caps, a large one cut to the hover's view"
    (!hm.isEmpty && masksBounded sh (hm.flatMap (·.masks)) &&
      (hm.flatMap (·.masks)).all fun m =>
        m.w * m.h ≤ TexMath.maskClipPx || (m.w ≤ viewDev && m.h ≤ viewDev))
    s!"{(hm.flatMap (·.masks)).map (fun m => (m.w, m.h))}"
  -- an infoview message
  let si := PaneMath.infoState #[s!"wide ${wide}$ and\n$${tall}$$\nand ${tooWide}$"]
  let ib := Infoview.buildAll si.infoState si.theme si.infoWidth
  check "infoview: the masks within the caps, the rows within the formulas' cap"
    (masksBounded si (frameMasks si) && ib.rows.size ≤ 2 * State.mathRowsMax)
    s!"{ib.rows.size} {(frameMasks si).map (fun m => (m.w, m.h))}"

/-- A docstring whose one formula expands (931 expansions) to `900 × leaf` letters. -/
private def bombDoc (leaf : Nat) : String :=
  "Expands: $\\def\\a{" ++ rep "x" leaf ++ "}\\def\\b{" ++ rep "\\a" 30 ++ "}\\def\\c{" ++
    rep "\\b" 30 ++ "}\\c$ end."

private def hoverBudgetChecks (check : Check) : IO Unit := do
  -- the review's 462-character docstring: 270,000 glyphs, rejected (its macros expand past
  -- `maxTokens`); the hover's first frame (its flow laid out) timed
  let s := PaneMath.hoverScene (bombDoc 300)
  let f := PxFrame.screen s (render s s.cols s.rows)
  let n := (PxHover.hoverOps s).size
  check "hover: a docstring whose formula expands to 270,000 glyphs shows its source; the frame \
      fits the op store whole (its time: `costTiming`)"
    ((bombDoc 300).length > 400 && n < 2000 && PxFrame.storeUse f.chrome ≤ PxFrame.opMax &&
      f.formulasCut == 0)
    s!"{n} ops, {PxFrame.storeUse f.chrome} entries"
  -- eight formulas of 6,000 glyphs: drawn within the hover's budget, the rest their source
  let s := PaneMath.hoverScene (" ".intercalate ((List.range 8).map fun _ => s!"${sixThousand}$"))
  let ops := (PxHover.hoverOps s).size
  let drawn := match s.hoverFlow with
    | some (_, fl) => (PaneMath.formulaItems fl).size
    | none => 0
  check "hover: eight formulas of 6,000 glyphs: those within its budget drawn, the others their \
      source; its ops within the budget and its chrome"
    (drawn ≥ 1 && drawn < 8 && ops ≤ PxHover.opsMax + 200) s!"{drawn} drawn, {ops} ops"

/-- The macros of the review that expand to `900 × leaf` tokens (270,000 at 300). -/
private def bombTexOf (leaf : Nat) : String :=
  "\\def\\a{" ++ rep "x" leaf ++ "}\\def\\b{" ++ rep "\\a" 30 ++ "}\\def\\c{" ++
    rep "\\b" 30 ++ "}\\c"

/-- The timing unit: the wall-time bounds of looking at a formula, measured under the timing
lock (`LeanTests/Support/Units.lean`: one retry, not comparable above the load limit): the
eviction scenarios within 10 s, the 270,000-token macros rejected within 1 s, the hover over the
docstring of 270,000 glyphs at its first frame within 250 ms, `Laid.extent` at less than a fifth
of the cost of making the ops, and a keystroke frame through the stub shell within 25 ms (with
under 200 MiB more memory) in the editor, the preview, a hover and an infoview message with the
review's formulas. Their functional halves are checks of `run`. -/
def costTiming (check : Check) : IO Unit := do
  -- the inputs are made from values read at run time, so that the work is done when measured
  let rs ← keep cResults
  let leaf ← keep 300
  let (tStore, nBad) ← ms fun _ => (storeBad rs).size
  LeanTests.Support.boundCheck check
      "store: the review's nine eviction scenarios return within 10 s" tStore (.ofMs 10000)
    (strict := true)
  check "store: the review's nine eviction scenarios end as they should" (nBad == 0) s!"{nBad}"
  let bombTex := bombTexOf leaf
  let (tBomb, n) ← ms fun _ => (errOf bombTex).length
  LeanTests.Support.boundCheck check
      "masks: macros expanding to 270,000 tokens are rejected within 1 s" tBomb (.ofMs 1000)
    (strict := true)
  check "masks: macros expanding to 270,000 tokens are rejected with a message" (n > 0) ""
  let (n0, tHover) ← LeanTests.Support.timeOfPure fun _ =>
    (PxHover.hoverOps (PaneMath.hoverScene (bombDoc leaf))).size
  LeanTests.Support.say
    note!"math cost: a hover over the 462-character docstring of 270,000 glyphs: \
    {tHover.msText} ms to its first frame ({n0} ops)"
  let hoverTex := ((bombDoc leaf).drop 10).dropEnd 6 |>.toString
  let (tb, _) ← ms fun _ => match TexMath.layout hoverTex false with | .ok _ => 1 | .error _ => 0
  let (tp, _) ← ms fun _ =>
    match (LeAnTeX.parse hoverTex).result with | .ok t => t.size | .error _ => 0
  let (t6, _) ← ms fun _ =>
    match TexMath.layout sixThousand false with | .ok _ => 1 | .error _ => 0
  LeanTests.Support.say
    note!"math cost: the 270,000-glyph formula laid out (and rejected) in {tb.msText} ms, \
    parsed in {tp.msText} ms; a formula of 6,000 glyphs laid out in {t6.msText} ms"
  LeanTests.Support.boundCheck check
      "hover: a docstring whose formula expands to 270,000 glyphs reaches its first frame \
    within 250 ms" tHover (.ofMs 250) (strict := true)
  check "hover: a docstring whose formula expands to 270,000 glyphs draws its first frame"
    (n0 > 0) ""
  -- `Laid.extent` makes no ops: 2,000 calls cost less than a fifth of making the ops 2,000 times
  let .ok l := TexMath.layout (← keep "\\begin{pmatrix}a\\\\b\\\\c\\\\d\\end{pmatrix}") false
    | check "per frame: matrix" false ""; return
  let lo := l.ensure 900 200
  let (a1, tExt) ← LeanTests.Support.timeOf do
    let mut acc := 0
    for _ in [0:2000] do acc := acc + lo.extent 1452
    return acc
  let (a2, tOps) ← LeanTests.Support.timeOf do
    let mut acc := 0
    for _ in [0:2000] do acc := acc + (lo.at 1452 100).ops.size
    return acc
  let acc := a1 + a2
  LeanTests.Support.boundCheck check
      "per frame: Laid.extent makes no ops (2,000 calls under a fifth of making the ops)"
    (tExt * 5) tOps
    note!"2,000 calls {tExt.usText} µs, making the ops {tOps.usText} µs" (strict := true)
  check "per frame: the 2,000 extents and ops were made" (acc > 0) ""
  -- a keystroke frame through the stub shell in each place a formula is drawn
  let ed := MathEdges.gui leanDoc "/w/W.lean" 1440 900 (fontPt := 14)
  let (sp, _) := (LeanTests.TexBackend.lean mdDoc "/w/W.md").openPreview false
  let sh := PaneMath.hoverScene s!"Wide ${wide}$, tall $${tall}$$ and too wide ${tooWide}$."
  let si := PaneMath.infoState #[s!"wide ${wide}$ and\n$${tall}$$\nand ${tooWide}$"]
  for (name, st) in [("editor", ed), ("preview", PixelHitPath.settle sp), ("hover", sh),
      ("infoview", si)] do
    let (first, key, mem) ← shellCost st 1440 900
    LeanTests.Support.say
      note!"math cost: {name} with the review's formulas: first frame {first.msText} ms, \
      keystroke frame {key.msText} ms, resident set +{mem} MiB"
    LeanTests.Support.boundCheck check
        s!"{name}: through the stub shell a keystroke frame under 25 ms" key (.ofMs 25)
      note!"first frame {first.msText} ms" (strict := true)
    LeanTests.Support.countBound check
        s!"{name}: through the stub shell a keystroke frame under 200 MiB more memory" mem
      199 "MiB"

/-! ## 4. Per-frame work -/

/-- Whether every formula on the preview's rows on screen is in `texCache`. -/
private def previewCached (s : State) : Bool × Nat := Id.run do
  let b := s.cur.md.built
  let h := (layout s).text.h
  let mut n := 0
  for i in [s.scrollLine:s.scrollLine + h] do
    for (_, _, ref) in b.spans.getD i #[] do
      if ref.isMath then
        if let some (t, d) := ref.name?.bind TexMath.ofKey? then
          n := n + 1
          if !s.texCache.contains (TexMath.key t d) then return (false, n)
  return (true, n)

/-- A Markdown document of `n` lines of three distinct formulas each. -/
private def manyDoc (n : Nat) : String :=
  "\n\n".intercalate ((List.range n).map fun i =>
    s!"line {i}: $\\alpha_\{{i}}$ and $\\frac\{{i}}\{{i + 1}}$ and $x^\{{i}} + \\sqrt\{y_\{{i}}}$")

private def frameChecks (check : Check) : IO Unit := do
  -- the preview's formulas on screen after the cache started over
  let md := MathRendered.gui (manyDoc 100) (path := "/w/n.md")
  let (md, _) := md.openPreview false
  let md := md.prepareFrame
  let junk := (List.range (State.texKeep + 1)).foldl
    (fun m i => m.insert s!"tIjunk{i}" (TexMath.Entry.error "")) md.texCache
  let md2 := { md with texCache := junk }.prepareFrame
  let (ok2, n2) := previewCached md2
  check "per frame: after the formula cache starts over, the preview's formulas on screen are laid \
      out before the frame" (ok2 && n2 > 10) s!"{n2}"
  -- a preview of more than half of `texKeep` formulas, scrolled to its middle
  let big := MathRendered.gui (manyDoc 700) (path := "/w/b.md")
  let (big, _) := big.openPreview false
  let big := (big.prepareFrame.modifyDoc fun d => { d with scrollLine := 700 }).prepareFrame
  let (ok3, n3) := previewCached big
  check "per frame: a preview of 2,100 formulas scrolled to its middle has its formulas on screen \
      laid out" (ok3 && n3 > 10 && big.cur.md.math.size > State.texKeep / 2) s!"{n3}"
  -- equal diagnostics sent again as a new array: the kept infoview layout takes it
  let si := (PaneMath.infoState #["a message $x^2$"]).prepareFrame
  let again := (si.diagnostics.push si.diagnostics[0]!).pop
  let si2 := (si.setDiagnostics again).prepareFrame
  let kept := si2.cur.info.lay?.any fun c => samePtr c.diags si2.diagnostics
  check "per frame: equal diagnostics sent again are taken into the kept infoview layout (later \
      frames compare pointers)"
    (!samePtr again si.diagnostics && kept) ""
  -- `Laid.extent` at another em than the kept ops': as `Laid.at` gives it, without making ops
  let texs := #[("\\begin{pmatrix}a\\\\b\\\\c\\\\d\\end{pmatrix}", false), ("a\\\\b\\\\c", true),
    ("\\frac{x}{y}", false), ("\\sum_i x_i \\tag{1}", true)]
  let mut same := true
  for (t, d) in texs do
    if let .ok l := TexMath.layout t d then
      let l := l.ensure 900 200
      for em in [900, 1452, 2000] do
        let z := l.at em 100
        if l.extent em != z.ascent + z.descent then same := false
  check "per frame: Laid.extent equals Laid.at's height plus depth (its cost against making the \
      ops: `costTiming`)" same ""

/-- `n` distinct CJK characters (none in KaTeX's faces) in rows of 20, so that the formula fits
the limits. -/
private def cjk (n : Nat) : String :=
  let row (r : Nat) : String :=
    "\\text{" ++ String.ofList ((List.range 20).map fun i => Char.ofNat (0x4E00 + 20 * r + i)) ++
      "}\\\\"
  "\\begin{matrix}" ++ String.join ((List.range (n / 20)).map row) ++ "\\end{matrix}"

/-- `wrapItems` as it was written before it read an array by index (the reference: the same
pieces). -/
private partial def wrapRef {α : Type} (w : Nat) (pad : α) (isSpace : α → Bool) (cs : List α)
    (indent : Nat := 4) (joined : α → α → Bool := fun _ _ => false)
    (breakBefore : α → Bool := fun _ => false) : Array (List α) :=
  let w := max w 8
  let indent := min indent (w / 2)
  let runEnd (xs : Array α) (i : Nat) : Nat := Id.run do
    let mut j := i + 1
    while h : j < xs.size do
      if joined (xs.getD (j - 1) pad) xs[j] then j := j + 1 else break
    return j
  let rec go (acc : Array (List α)) (cs : List α) (first : Bool) : Array (List α) :=
    let ind := if first then [] else List.replicate indent pad
    let room := w - ind.length
    if cs.length ≤ room then acc.push (ind ++ cs) else
    let xs := cs.toArray
    let head := cs.take room
    let cut := match (head.zipIdx.filter fun (c, i) => isSpace c && i > 0).getLast? with
      | some (_, i) => i
      | none => room
    let brk := ((List.range room).map (· + 1)).filter fun p => p < xs.size &&
      breakBefore (xs.getD p pad)
    let cut := match brk.getLast? with
      | some p => if p > cut || cut == room then p else cut
      | none => cut
    let cut :=
      if cut == room && room < xs.size && room > 0 &&
          joined (xs.getD (room - 1) pad) (xs.getD room pad) then
        let start := Id.run do
          let mut s := room - 1
          while s > 0 && joined (xs.getD (s - 1) pad) (xs.getD s pad) do s := s - 1
          return s
        if (xs.extract 0 start).all isSpace then runEnd xs start else start
      else cut
    let piece := ind ++ cs.take cut
    let rest := (cs.drop cut).dropWhile isSpace
    if rest.isEmpty then acc.push piece else go (acc.push piece) rest false
  go #[] cs true

private def linearChecks (check : Check) : IO Unit := do
  -- the pane wrap: the same pieces as before, in time linear in the line
  let mut r := 12345
  let mut diff : Array Nat := #[]
  for k in [0:300] do
    r := (r * 1103515245 + 12345) % 2147483648
    let len := r % 400
    let s := String.ofList ((List.range len).map fun i =>
      let v := (r / (i + 1) + i * 7) % 11
      if v < 3 then ' ' else if v < 5 then 'm' else if v < 6 then 'B' else 'a')
    let w := 8 + r % 50
    let joined (a b : Char) : Bool := a == 'm' && b == 'm'
    let brk (c : Char) : Bool := c == 'B'
    if wrapItems w ' ' (· == ' ') s.toList 4 joined brk !=
        wrapRef w ' ' (· == ' ') s.toList 4 joined brk then diff := diff.push k
  check "linear: the pane wrap gives the pieces it gave before (300 generated lines with spaces, \
      joined runs and break places)" diff.isEmpty s!"{diff.extract 0 5}"
  check "linear: the approximation of an ordinary root index is unchanged"
    (Ideil.Lang.TexUnicode.approx "\\sqrt[3]{x} + \\sqrt[n]{y}" == "∛x + ⁿ√y")
    (Ideil.Lang.TexUnicode.approx "\\sqrt[3]{x} + \\sqrt[n]{y}")

/-- The timing unit: work that must stay linear in its input, measured as the time of an input four
times as large against the time of the smaller one (at most 8 × plus 40 ms): the missing-advance
bookkeeping of a formula, the wrap of a long line, the TeX approximation of nested root indices.
Wall times, so it runs in the timing stage, under the timing lock. -/
def linearTiming (check : Check) : IO Unit := do
  -- the missing-advance bookkeeping
  let (t2, _) ← ms fun _ => match TexMath.layout (cjk 1500) false with
    | .ok l => l.missing.size | .error _ => 0
  let (t8, n8) ← ms fun _ => match TexMath.layout (cjk 6000) false with
    | .ok l => l.missing.size | .error _ => 0
  LeanTests.Support.boundCheck check
      "linear: 6,000 distinct characters without an advance take about four times 1,500's"
    t8 (8 * t2 + .ofMs 40) note!"{t8.msText} ms against {t2.msText} ms"
  check "linear: 6,000 distinct characters without an advance are each noted as missing"
    (n8 == 6000) s!"{n8}"
  let evalLine (n : Nat) : String := "[" ++ ", ".intercalate ((List.range n).map toString) ++ "]"
  let (w1, _) ← ms fun _ => (wrapLine 80 (evalLine 20000)).size
  let (w4, _) ← ms fun _ => (wrapLine 80 (evalLine 80000)).size
  LeanTests.Support.boundCheck check
      "linear: wrapping a line of 80,000 numbers takes about four times 20,000's" w4
    (8 * w1 + .ofMs 40) note!"{w4.msText} ms against {w1.msText} ms"
  -- the TeX approximation of nested root indices
  let roots (n : Nat) : String := rep "\\sqrt[" n ++ "x" ++ rep "]{y}" n
  let (a1, _) ← ms fun _ => (Ideil.Lang.TexUnicode.approx (roots 10000)).length
  let (a4, _) ← ms fun _ => (Ideil.Lang.TexUnicode.approx (roots 40000)).length
  let (c4, _) ← ms fun _ => (Ideil.Lang.TexUnicode.approx (rep "\\sqrt" 40000 ++ "x")).length
  LeanTests.Support.boundCheck check
      "linear: the TeX approximation of 40,000 nested root indices takes about four times \
    10,000's" a4 (8 * a1 + .ofMs 40) note!"{a4.msText} ms against {a1.msText} ms"
  LeanTests.Support.boundCheck check
      "linear: the TeX approximation of 40,000 nested `\\sqrt` takes under 2 s" c4 (.ofMs 2000)
    (strict := true)

/-! ## 5. The layout cache follows a zoom -/

/-- `s` with the editor font at `pt` points (the cell and the formulas' em follow, as a zoom
step does) and the backing scale `dpi`, settled. -/
private def regeom (s : State) (pt dpi : Nat) : State :=
  match s.pxGeom with
  | some g =>
    PixelHitPath.settle
      { s with pxGeom := some { g with fontPt := pt, cellW := 722 * pt / 12, cellH := 150 * pt,
                                       dpi } }
  | none => s

private def zoomChecks (check : Check) : IO Unit := do
  -- the infoview
  let si := (PaneMath.infoState #["the square $x^2$ and\n$$\\frac{a}{b}$$\nok"]).prepareFrame
  for (pt, dpi) in [(16, 200), (12, 100)] do
    let zi := regeom si pt dpi
    let w := zi.infoWidth
    check s!"zoom: the infoview's kept layout with formulas equals a fresh one at {pt} points, \
        {dpi} %"
      (zi.mathSig != si.mathSig &&
        Infoview.buildAll zi.infoState zi.theme w == Infoview.buildFresh zi.infoState zi.theme w) ""
  -- the hover
  let sh := PaneMath.hoverScene PaneMath.mathDoc
  for (pt, dpi) in [(16, 200), (12, 100)] do
    let zh := regeom sh pt dpi
    let ok := match (layout zh).px, zh.hover? with
      | some p, some h =>
        let w := PxHover.innerOf (PxHover.area p)
        PaneMath.flowText (PxHover.contentsCached zh p.geom h w) ==
          PaneMath.flowText (PxHover.contents zh p.geom h w)
      | _, _ => false
    check s!"zoom: the hover's kept flow with formulas equals a fresh one at {pt} points, {dpi} %"
      ok ""
  -- the preview (an inline matrix: drawn at 2x, its approximation at 1x, `State.mathTooTall`)
  let sp := LeanTests.TexBackend.lean
    ("Some $x^2$ and $\\begin{pmatrix}a\\\\b\\\\c\\\\d\\end{pmatrix}$\n\n" ++
      "$$\\frac{a}{b}$$\n\nend") "/w/z.md"
  let (sp, _) := sp.openPreview false
  let sp := PixelHitPath.settle sp
  for (pt, dpi) in [(16, 200), (12, 100)] do
    let zp := regeom sp pt dpi
    let fresh :=
      (State.mdRender zp.theme zp.cur zp.cur.md.width zp.mathLook? zp.mathGen).md.built.spans
    check s!"zoom: the preview's formulas take their cells at {pt} points, {dpi} %"
      (zp.mathSig != sp.mathSig && zp.cur.md.built.spans == fresh) ""

/-! ## 6. Tools -/

private def toolChecks (check : Check) : IO Unit := do
  let (out, kept) ← LeanTests.Support.withDirAt "/tmp/ideil-math-cost-keep" fun dir => do
    IO.FS.writeFile (dir / "precious.txt") "kept"
    let out ← IO.Process.output
      { cmd := "bash", args := #["tests/gui/math_parity.sh", dir.toString] }
    return (out, ← IO.FS.readFile (dir / "precious.txt"))
  check "tools: math_parity.sh refuses an output folder it did not make, and deletes nothing"
    (out.exitCode == 2 && kept == "kept" && has out.stderr "refused") out.stderr

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  storeChecks check
  shownChecks check
  maskChecks check
  placeChecks check
  hoverBudgetChecks check
  frameChecks check
  linearChecks check
  zoomChecks check
  toolChecks check

end LeanTests.MathCost
