/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Preview

/-!
# The theme designer's Check page

Page 9 lists the contrast failures of the theme (`ThemeCheck`). These are the judged measured pairs
below their WCAG 2 target, worst first, then the declared pairs of the slots that no scene draws.
Contrast failures are flagged and can be fixed. They never block a save.

The list column shows the heading of the page and its controls: `[q 24-bit]` the color depth,
`[a Fix all]` and `[F Fit]`. Under them, it shows two lines for each failure:

1. the ratio now and after Fix, with the name of the ink;
2. the surface, where the pair is seen, and the `[Fix]` button.

A failure that Fix leaves alone tells why on a third line. It is pinned, or no lightness reaches the
target on that surface. Or Fix all cannot meet all the surfaces of the ink at one lightness. A Fix
that gives a default color its own color says so before it is applied.

Under the failures is what is measured but not judged:

* pairs in the colors of the terminal program itself;
* outlines in the color of their own fill;
* fixed colors and computed colors;
* the pairs drawn in the colors of the terminal itself ("N pairs use your terminal's own colours").
  These are measured against those colors when the terminal reports them.

The keys on the page are these:

* `↑` `↓`: the failures;
* `f`, or a press on `[Fix]`: fixes the selected failure. It changes only the lightness of the ink,
  on the channel that is really drawn, and never a pin;
* `a`: fixes all failures on the page;
* `Enter`: shows the value of the ink on its page, with its card.

On each page, these keys apply:

* `q` steps the color depth (24-bit, 256, 16). The preview shows the terminal rendition of the scene
  at that depth, with the caption "as a 256-colour terminal shows it". The Check page lists the
  pairs of that rendition, and labels the 16-color border swap "16-colour fallback";
* `F` fits the recipe to the theme again.

There is no color-blindness view: `c` says that the view is not there.

## References

* `docs/design/theme-designer.md`: the Check page.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- The label of the color depth: `24-bit`, `256`, `16`. -/
def depthLabel : Option Ansi.Caps → String
  | none => "24-bit"
  | some c => if c.has256 then "256" else "16"

/-- The caption of the view of a color depth: `as a 256-colour terminal shows it`. -/
def depthCaption (c : Ansi.Caps) : String := s!"as a {depthLabel (some c)}-colour terminal shows it"

/-- The next color depth of `q`: 24-bit, 256, 16, then 24-bit again. -/
def nextDepth : Option Ansi.Caps → Option Ansi.Caps
  | none => some Ansi.Caps.c256
  | some c => if c.has256 then some Ansi.Caps.c16 else none

/-- A control of the Check page's controls row. -/
inductive Control
  /-- `q`: the next color depth. -/
  | depth
  /-- `a`: fix all on the page. -/
  | fixAll
  /-- `F`: fit the recipe to the theme. -/
  | fit
deriving BEq, Repr, Inhabited

/-- The controls row's buttons in cells: (x offset in the list column, label, control). -/
def controls (te : ThemeEditorState) : Array (Nat × String × Control) :=
  let d := s!"[q {depthLabel te.depthCaps?}]"
  #[(1, d, .depth), (d.length + 2, "[a Fix all]", .fixAll), (d.length + 14, "[F Fit]", .fit)]

/-- The `[Fix]` button's width and its offset from the right edge of a row of width `w`. -/
def fixButton (w : Nat) : Nat × Nat := (5, w - min w 6)

/-- The failure `i` of the report, its Fix, and if Fix all leaves it. -/
def failureAt? (te : ThemeEditorState) (i : Nat) :
    Option (ThemeCheck.Failure × Option ThemeCheck.Preview × Bool) := do
  let rp ← te.check?
  let f ← rp.failures[i]?
  return (f, rp.preview? i, rp.apartAt i)

/-- The first line of failure `i`: `2.34 → 4.54  chrome.inputPlaceholder` (the ratio now, after Fix,
the ink). At a reduced depth the ratio there and the depth. -/
def checkLine (te : ThemeEditorState) (i : Nat) : String :=
  match failureAt? te i with
  | none => ""
  | some (f, pv?, _) =>
    let now := ratioText f.ratio
    let after := match te.depthCaps?, pv?.bind (·.ratio? f) with
      | some c, _ => s!" at {depthLabel (some c)}"
      | none, some r => s!" → {ratioText r}"
      | none, none => " → —"
    s!"{now}{after}  {f.inkName}"

/-- The second line of failure `i`: `on chrome.input · search: quick pick`. -/
def checkOnLine (te : ThemeEditorState) (i : Nat) : String :=
  match failureAt? te i with
  | none => ""
  | some (f, _, _) =>
    let fb := if f.fallback then "16-colour fallback · " else ""
    s!"{fb}on {f.surfaceName} · {f.place}"

/-- True if failure `i` has a Fix to apply (24 bits, a slot holds its ink, Fix moves it). -/
def fixable (te : ThemeEditorState) (i : Nat) : Bool :=
  te.depthCaps?.isNone && (failureAt? te i).any fun (_, pv?, _) =>
    pv?.any fun pv => pv.result matches .fixed ..

/-- Draws a Check page row (`row`) at screen row `y` of the list column `r`. `sel` means that it
belongs to the selected failure. -/
def drawCheckRow (scr : Screen) (s : State) (r : Rect) (y : Nat) (row : Row) (sel : Bool) :
    Screen := Id.run do
  let th := s.theme
  let te := s.cur.themeEd
  let base : Style := if sel then th.popupSel else th.editor
  let dim : Style := { th.dim with bg := base.bg }
  let err : Style := { base with fg := th.messageFg .error, bold := true }
  let mut scr := scr.fill y r.x r.w { ch := ' ', style := base }
  match row with
  | .check i =>
    scr := scr.set y r.x { ch := '✗', style := err }
    scr := scr.putStr y (r.x + 2) (ellipsize (checkLine te i) (r.w - min r.w 3)) base
      (r.w - min r.w 3)
  | .checkOn i =>
    let (bw, bx) := fixButton r.w
    scr := scr.putStr y (r.x + 2) (ellipsize (checkOnLine te i) (bx - min bx 3)) dim
      (bx - min bx 3)
    if fixable te i then
      scr := scr.putStr y (r.x + bx) "[Fix]" { th.accent with bg := base.bg, bold := true } bw
  | .note t =>
    scr := scr.putStr y (r.x + 1) (ellipsize t (r.w - min r.w 2)) dim (r.w - min r.w 2)
  | .controls =>
    for (x, label, _) in controls te do
      scr := scr.putStr y (r.x + x) label { th.accent with bg := base.bg, bold := true }
        (r.w - min r.w x)
  | _ => pure ()
  return scr

end ThemeEditor

namespace State

open Ideil.Core Ideil.Term ThemeEditor ThemeRules ThemePreview

/-- Selects failure `i` of the Check list. The slot of its ink becomes the selection of the
designer, and the preview outlines where it paints. The preview shows the scene of the failure. -/
def selectCheck (s : State) (i : Nat) : State :=
  let te := s.cur.themeEd
  match failureAt? te i with
  | none => s
  | some (f, _, _) =>
    let sel := match f.ink? with
      | some (k, inkBg) => Selection.slot k (if inkBg then .bg else .fg)
      | none => te.sel
    let scene := (f.pair?.map (·.scene)).getD te.scene
    s.setThemeEd { te with checkSel := i, sel, scene, wheelTop? := none, probe? := none,
                           step? := none, hint := "" }

/-- Moves the selection of the Check page by `d` failures. -/
def moveCheck (s : State) (d : Int) : State :=
  let te := s.cur.themeEd
  let n := (te.check?.map (·.failures.size)).getD 0
  if n == 0 then s else
  s.selectCheck ((max 0 (min (Int.ofNat n - 1) (Int.ofNat te.checkSel + d))).toNat)

/-- The words for what Fix did to failure `f` (`pv`: its preview before it was applied). -/
def fixedNote (f : ThemeCheck.Failure) (pv : ThemeCheck.Preview) : String :=
  let after := (pv.ratio? f).map fun r => s!" ({ratioText f.ratio} → {ratioText r})"
  let side := match pv.result with
    | .fixed _ _ true => ", to the other side of the surface"
    | _ => ""
  let own := if pv.makesOverride then "; it gets its own colour, an override" else ""
  s!"Fixed {f.inkName} on {f.surfaceName}: lightness only{side}{after.getD ""}{own}"

/-- Fixes failure `f`: the lightness of the ink on the channel that is really drawn, from the
measured colors (`ThemeCheck.preview`). It never changes a pin. A default color becomes an override,
and the hint row says so. When the recipe is in preparation, the fix is kept until the recipe
arrives. -/
def fixFailure (s : State) (f : ThemeCheck.Failure) : State × Array Cmd :=
  if s.cur.themeEd.depthCaps?.isSome then
    (s.hintMsg "Fix acts on the 24-bit colours: q returns to them", #[]) else
  match ThemeCheck.edit? f with
  | none => (s.hintMsg s!"{f.inkName}: no slot holds this colour, so there is nothing to move", #[])
  | some ed =>
    match s.recipeNow? with
    | none => (s.queueEdit ed s!"Fix {f.inkName} on {f.surfaceName}", #[])
    | some r =>
      let pv := ThemeCheck.preview r s.themeSpec f
      match ThemeCheck.reason? pv.result with
      | some why => (s.hintMsg s!"{f.inkName} on {f.surfaceName}: {why}", #[])
      | none =>
        let (s, cmds) := s.applyEdit r ed
        (s.hintMsg (fixedNote f pv), cmds)

/-- Fix failure `i` of the Check list. -/
def fixCheck (s : State) (i : Nat) : State × Array Cmd :=
  match failureAt? s.cur.themeEd i with
  | some (f, _, _) => (s.selectCheck i).fixFailure f
  | none => (s.hintMsg "No failure to fix", #[])

/-- The measured pairs with their ratios under `sp` (`pal`: the front end's palette of `sp`). -/
def rescore (ps : Array Paint.Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Array (Paint.Pair × Option Float) :=
  let sts := Paint.stylesOf sp
  ps.map fun p =>
    (p, (ThemeCheck.coloursIn p sts pal term?).map fun (f, b) => Ideil.Core.Color.contrast f b)

/-- The most passes Fix all makes over a page (a fix can move the surface of another ink). -/
def fixAllPasses : Nat := 3

/-- `a`: fixes each failure on the page as one edit. Each failing ink (slot and channel) is fixed
one time, against all its judged pairs and its failures together (`ThemeCheck.joint`, `fixJointOn`).
Only the lightness changes, never a pin, and the pairs that already meet their targets are kept. The
hint row counts what was fixed and what Fix all cannot fix. The Check page tells why for each. -/
def fixAll (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  if te.depthCaps?.isSome then
    (s.hintMsg "Fix acts on the 24-bit colours: q returns to them", #[]) else
  match te.preview.bind (·.pairs) with
  | none => (s.hintMsg "The scenes are being measured; try again in a moment", #[])
  | some ps =>
    let fe := s.frontEnd
    let term? := if fe == .terminal then s.termColors? else none
    let jobsIn (sp : ThemeSpec) :=
      let pal := ThemeCheck.palFor fe sp
      let scored := rescore ps sp pal term?
      let high := s.contrastHigh
      let fs := failuresOn (ThemeCheck.failuresOf ps scored sp pal term? high) te.page
      ThemeCheck.joint fs scored sp pal term? high
    let jobs0 := jobsIn s.themeSpec
    if jobs0.isEmpty then (s.hintMsg s!"{te.page.label}: no failing pair", #[]) else
    match s.recipeNow? with
    | none =>
      let s := jobs0.foldl (init := s) fun s (k, inkBg, ink, bs) =>
        s.queueEdit (.fixOn k inkBg ink bs) s!"Fix all on {te.page.label}"
      (s, #[])
    | some r0 => Id.run do
      -- one re-derive per fix, of what it reaches; the theme set once, as one undo entry
      let mut r := r0
      let mut (sp, e) := (s.themeSpec, te.env?.getD (ThemeRecipe.env r0 r0.mode))
      let mut fixed : Array (ThemeSlot × Bool) := #[]
      let mut left := 0
      for pass in [0:fixAllPasses] do
        let jobs := if pass == 0 then jobs0 else jobsIn sp
        let mut moved := false
        left := 0
        for (k, inkBg, ink, bs) in jobs do
          match r.fixJointOn sp k inkBg ink bs with
          | .fixed r' _ _ =>
            let (sp', e') := rederive r' e sp (.slot k)
            r := r'
            sp := sp'
            e := e'
            moved := true
            unless fixed.contains (k, inkBg) do fixed := fixed.push (k, inkBg)
          | .meets => pure ()
          | _ => left := left + 1
        if !moved then break
      let plural (n : Nat) := if n == 1 then "value" else "values"
      if fixed.isEmpty then
        return (s.hintMsg s!"{te.page.label}: Fix all can fix none of its {jobs0.size} failing \
          {plural jobs0.size} (the Check page says why)", #[])
      let (s, c) := s.applyDerived r0 r sp e
      let tail := if left == 0 then "" else
        s!"; {left} it cannot fix (the Check page says why)"
      return (s.hintMsg s!"{te.page.label}: fixed {fixed.size} {plural fixed.size}, lightness \
        only{tail}", c)

/-- `f` outside the Check page: fix the worst failure of the selected slot channel. -/
def fixSelected (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.sel with
  | .seed _ => (s.hintMsg "f fixes a slot's failing pair", #[])
  | .slot k ch =>
    match failuresNow? s with
    | none => (s.hintMsg "The scenes are being measured; try again in a moment", #[])
    | some fs =>
      match fs.find? (·.ink? == some (k, ch == .bg)) with
      | some f => s.fixFailure f
      | none => (s.hintMsg s!"{te.sel.name}: no failing pair", #[])

/-- `q`: the next color depth of the preview and the Check page. -/
def stepDepth (s : State) : State :=
  let te := s.cur.themeEd
  let d := nextDepth te.depthCaps?
  let msg := match d with
    | some c => s!"q: the preview {depthCaption c} (its terminal rendition)"
    | none => "q: back to 24-bit colour"
  (s.setThemeEd { te with depthCaps? := d, checkSel := 0, probe? := none, step? := none }).hintMsg
    msg

/-- `F`: fits the recipe to the theme as it is now (seeds read from it, overrides only where
necessary), in the recipe job. The colors do not change, and `z` takes the old recipe back. -/
def fitToTheme (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match s.recipeNow? with
  | none => (s.hintMsg "The recipe is being prepared; F fits it again once it is ready", #[])
  | some _ =>
    let undo := (if te.undo.size ≥ 100 then te.undo.extract 1 te.undo.size else te.undo).push
      s.themeSnap
    (s.setThemeEd { te with recipe? := none, env? := none, recipeWant? := none, undo,
                            redo := #[], fitAsked := true, fitContrast? := some s.contrastNow,
                            hint := "F: fitting the recipe to the theme as it is…" }, #[])

end State

end Ideil.UI
