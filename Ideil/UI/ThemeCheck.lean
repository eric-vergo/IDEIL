/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemePreview.Cache
import Ideil.UI.Paint.Pairs
import Std.Data.HashSet

/-!
# The contrast check

What the Check page of the theme designer lists, as pure data over the measured pairs. These are
`ThemePreview.Cache.pairs`, the foreground and background pairs that the built-in scenes really
draw.

**Which pairs are judged** (`kindOf`). A measured pair is judged against its WCAG 2 target
(`Paint.Role.target`). This is 4.5 for text, and 3 for large text, icons, lines and the ink of a
mark slot in cells. This is not so when the theme does not decide the pair. These pairs are
information, and IDEiL never counts or fixes them:

* a side that the program in the terminal chose (the colors of its output, the background swatches
  that it writes). The program, not the theme, picks the pair.
* ink drawn in the color of its own surface (an outline in the color of its fill);
* a color that the drawing code calculates (a blend, a tint, a translucent fill);
* a fixed color that is not part of the theme;
* the own colors of the terminal, which IDEiL does not know unless the terminal reports them.

**The list** (`failuresOf`): the judged pairs below their target, distinct, worst first. Then come
the declared pairs (the `surfaces` of the slot table) below their target, of the slots that no scene
draws.

**Fix** (`preview`): the one-click Fix of a failure, as `ThemeRecipe.fixOn` makes it.

* It changes only the lightness of the ink, on the channel that is really drawn. The ink of a
  reversed cell is the background of its slot.
* It starts from the measured color.
* It never pins.
* A slot whose color was the default becomes an override.

The preview gives the ratio after the fix, or the reason that Fix leaves the pair as it is.

**Fix all** (`joint`): each failing ink one time, at one lightness (`ThemeRecipe.fixJointOn`). This
is against each judged pair that it draws (failing or not) and the declared pairs of its slot.

## References

* `docs/design/theme-designer.md`: the Check page.
* `docs/design/theme-designer.md`: paint provenance.
-/

namespace Ideil.UI.ThemeCheck

open Ideil.Term (Color)
open Ideil.Core.Color (Rgb contrast)
open ThemePreview (paintSlot?)

/-- What a measured pair is for the Check page. -/
inductive Kind
  /-- Judged against its target. Fix acts on it. -/
  | judged
  /-- A side is the own color of the program in the terminal (its output, a background swatch that
  it writes). -/
  | program
  /-- The ink is drawn in the color of its own surface (an outline in the color of its fill). -/
  | ownColour
  /-- A side is a color that the drawing code calculates (a blend, a tint, a translucent fill). -/
  | computed
  /-- A side is a fixed color that is not part of the theme. -/
  | constant
  /-- A side is the own color of the terminal, which IDEiL does not know unless the terminal reports
  it. -/
  | terminal
deriving BEq, Repr, Inhabited

/-- True if paint `p` is an ANSI palette color. In the GUI, this is the `terminal.ansi*` slot
through which it is drawn. In the terminal, it is the own entry of the terminal. -/
def isAnsi (p : Paint.Paint) : Bool :=
  match p.drawn with
  | .ansi _ | .termAnsi _ => true
  | .slot k .fg => ThemePalette.ansiSlots.contains k
  | _ => false

/-- What a measured pair is (`r?` is its ratio under the edited theme). A surface in an ANSI color
is a background that the program wrote. The ANSI colors of the theme occur as backgrounds in no
other place. -/
def kindOf (p : Paint.Pair) (r? : Option Float) : Kind :=
  let site (q : Paint.Paint) (s : Paint.KnownSite) : Bool := q.site? == some s
  if site p.fg .program || site p.bg .program || isAnsi p.bg then .program else
  let own := match p.fg.drawn with
    | .slot .. | .viaDefault .. => p.fg.drawn == p.bg.drawn
    | _ => false
  if own then .ownColour else
  let computed (q : Paint.Paint) : Bool := q.drawn matches .derived _
  if computed p.fg || computed p.bg then .computed else
  let constant (q : Paint.Paint) : Bool := q.drawn matches .fixed _
  if constant p.fg || constant p.bg then .constant else
  if r?.isNone then .terminal else .judged

/-- The slot and channel that Fix moves for the ink of a measured pair. This is its owner (the slot
that takes over the element when it is given a color), or otherwise the slot whose value is drawn.
The value also has `true` if the ink is the background of that slot (a reversed cell). -/
def inkSlot? (p : Paint.Pair) : Option (ThemeSlot × Bool) :=
  (paintSlot? p.fg).map fun (k, ch) => (k, ch == .bg)

/-- The slot whose color a surface is, for its name: its owner, or otherwise the drawn slot. -/
def surfaceSlot? (p : Paint.Pair) : Option ThemeSlot :=
  (paintSlot? p.bg).map (·.1) <|> match p.bg.drawn with
    | .viaDefault k _ => some k
    | _ => none

/-- A failed pair of the Check list. -/
structure Failure where
  /-- The measured pair, or `none` for a declared pair. -/
  pair? : Option Paint.Pair
  /-- The slot that Fix moves, and `true` if its background is the ink (a reversed cell). The value
  is `none` when no slot holds the ink. -/
  ink? : Option (ThemeSlot × Bool)
  /-- The slot that has the color of the surface, for its name. -/
  surface? : Option ThemeSlot
  /-- The color of the ink, as measured. -/
  inkRgb : Rgb
  /-- The color of the surface, as measured. -/
  surfRgb : Rgb
  /-- The ratio of the two. -/
  ratio : Float
  /-- The target. -/
  target : Float
  /-- True if the color of the pair comes from a source other than at 24 bits, at a reduced color
  depth (the 16-color border swap). -/
  fallback : Bool := false
deriving Inhabited

/-- The page on which a failure is: the page of its ink slot (where Fix acts). -/
def Failure.page? (f : Failure) : Option ThemeSlot.Tab := f.ink?.map (·.1.tab)

/-- True if the failure is a declared pair (no scene draws its slot). -/
def Failure.declared (f : Failure) : Bool := f.pair?.isNone

/-- The identity of a pair across scenes: its paints and role. -/
def pairId (p : Paint.Pair) : UInt64 := mixHash (mixHash p.fg.key p.bg.key) (hash p.role)

/-- The palette with which a front end resolves colors: the palette of `sp` in the GUI, and none in
the terminal (which never resolves). -/
def palFor (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec) : Array UInt32 :=
  if fe == .terminal then #[] else ThemePalette.ofTheme (Theme.ofSpec sp {})

/-- The colors (ink, surface) of a measured pair under the styles `sts` (`Paint.stylesOf`) and the
palette `pal`, when both are known. -/
def coloursIn (p : Paint.Pair) (sts : Array Ideil.Term.Style) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option (Rgb × Rgb) := do
  let f ← p.fg.drawn.rgb? sts pal term? .fg
  let b ← p.bg.drawn.rgb? sts pal term? .bg
  return (f, b)

/-- The colors of a measured pair under `sp` (ink, surface), when both are known. -/
def colours? (p : Paint.Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option (Rgb × Rgb) := do
  let sts := Paint.stylesOf sp
  let f ← p.fg.drawn.rgb? sts pal term? .fg
  let b ← p.bg.drawn.rgb? sts pal term? .bg
  return (f, b)

/-- The judged measured pairs below their target, distinct, worst first. `scored` is the measured
pairs with their ratios under `sp`. -/
def measuredFailures (scored : Array (Paint.Pair × Option Float)) (sp : ThemeSpec)
    (pal : Array UInt32) (term? : Option (Array UInt32) := none) (high : Bool := false) :
    Array Failure := Id.run do
  let sts := Paint.stylesOf sp
  let mut seen : Std.HashSet UInt64 := {}
  let mut out : Array Failure := #[]
  for (p, r?) in scored do
    if p.role == .surface || kindOf p r? != .judged then continue
    let some r := r? | continue
    if r ≥ p.role.target high then continue
    let k := pairId p
    if seen.contains k then continue
    seen := seen.insert k
    let (f, b) := (coloursIn p sts pal term?).getD (⟨0, 0, 0⟩, ⟨0, 0, 0⟩)
    out := out.push { pair? := some p, ink? := inkSlot? p, surface? := surfaceSlot? p,
                      inkRgb := f, surfRgb := b, ratio := r, target := p.role.target high }
  return out.qsort fun a b => a.ratio < b.ratio

/-- The slots (by `ThemeSlot.index`) that a measured pair draws or is owned by, on either side. -/
def drawnSlots (ps : Array Paint.Pair) : Array Bool := Id.run do
  let mut t := Array.replicate ThemeSlot.all.size false
  for p in ps do
    for q in #[p.fg, p.bg] do
      if let some (k, _) := q.owner? then t := t.setIfInBounds k.index true
      match q.drawn with
      | .slot k _ | .viaDefault k _ => t := t.setIfInBounds k.index true
      | _ => pure ()
  return t

/-- The shadows. A shadow is on the dark side of what it is under. It is a cue of depth, not a mark
to read, so no contrast target applies to it. -/
def shadows : Array ThemeSlot := #[.scrollbarShadow, .widgetShadow]

/-- The declared pairs below their target (`ThemeRules.failures`), of the slots that no front end
draws (`ThemeSlot.drawn`) and no measured pair shows (`drawn`: `drawnSlots`). Shadows are not
included. The worst comes first. -/
def declaredFailures (sp : ThemeSpec) (drawn : Array Bool) (high : Bool := false) :
    Array Failure :=
  let fs := (ThemeRules.failures sp high).filter fun d =>
    !d.fg.drawn && !drawn.getD d.fg.index false && !shadows.contains d.fg
  (fs.filterMap fun d => do
    let f ← ThemeRules.drawnFg? sp d.fg
    let b ← ThemeRules.rgbOf? (sp.get d.surface).bg
    return { pair? := none, ink? := some (d.fg, false), surface? := some d.surface, inkRgb := f,
             surfRgb := b, ratio := d.ratio, target := d.target }).qsort
    fun a b => a.ratio < b.ratio

/-- The Check list: the judged measured pairs below their target, worst first, then the declared
pairs of the slots that no scene draws. -/
def failuresOf (ps : Array Paint.Pair) (scored : Array (Paint.Pair × Option Float))
    (sp : ThemeSpec) (pal : Array UInt32) (term? : Option (Array UInt32) := none)
    (high : Bool := false) : Array Failure :=
  measuredFailures scored sp pal term? high ++ declaredFailures sp (drawnSlots ps) high

/-- The failures on page `tb` (on the Check page, all of them). -/
def failuresOn (fs : Array Failure) (tb : ThemeSlot.Tab) : Array Failure :=
  if tb == .check then fs else fs.filter (·.page? == some tb)

/-! ### What the list says besides the failures -/

/-- The measured pairs that the Check page lists as information, by what they are: distinct pairs
for each kind. The `computed` pairs are listed one by one, and the others are counted. -/
structure Notes where
  /-- The pairs with a computed side, distinct. -/
  computed : Array Paint.Pair := #[]
  /-- How many distinct pairs are the own colors of the program. -/
  program : Nat := 0
  /-- How many distinct pairs draw ink in the color of their surface. -/
  ownColour : Nat := 0
  /-- How many distinct pairs have a fixed color that is not part of the theme. -/
  constant : Nat := 0
  /-- How many distinct pairs use the own colors of the terminal (measured when the terminal
  reported them). -/
  terminal : Nat := 0
deriving Inhabited

/-- The information about the measured pairs that are not judged. -/
def notesOf (scored : Array (Paint.Pair × Option Float)) : Notes := Id.run do
  let mut seen : Std.HashSet UInt64 := {}
  let mut n : Notes := {}
  for (p, r?) in scored do
    if p.role == .surface then continue
    let k := pairId p
    if seen.contains k then continue
    seen := seen.insert k
    let term (q : Paint.Paint) : Bool := q.drawn matches .termDefault | .termAnsi _
    match kindOf p r? with
    | .judged => if term p.fg || term p.bg then n := { n with terminal := n.terminal + 1 }
    | .program => n := { n with program := n.program + 1 }
    | .ownColour => n := { n with ownColour := n.ownColour + 1 }
    | .computed => n := { n with computed := n.computed.push p }
    | .constant => n := { n with constant := n.constant + 1 }
    | .terminal => n := { n with terminal := n.terminal + 1 }
  return n

/-! ### Fix -/

/-- What Fix does to a failure, before it is applied. -/
structure Preview where
  /-- What `ThemeRecipe.fixOn` answers (the recipe inside is the recipe that Fix will make). -/
  result : ThemeRecipe.FixResult
  /-- The color of the ink after Fix, when Fix moves it. -/
  after? : Option Rgb := none
  /-- True if the slot of the ink now holds the default color. Then Fix gives it its own color, an
  override.
  -/
  makesOverride : Bool := false
deriving Inhabited

/-- The ratio after Fix, when it moves the ink. -/
def Preview.ratio? (pv : Preview) (f : Failure) : Option Float :=
  pv.after?.map (contrast · f.surfRgb)

/-- True if the ink channel of slot `sl` holds the default color in `sp`. -/
def isDefault (sp : ThemeSpec) (sl : ThemeSlot) (inkBg : Bool) : Bool :=
  (if inkBg then (sp.get sl).bg else (sp.get sl).fg) == .default

/-- The ink color that recipe `r` gives to the channel of slot `sl` (its override). -/
def inkOfRecipe? (r : ThemeRecipe) (sl : ThemeSlot) (inkBg : Bool) : Option Rgb :=
  (r.override? r.mode sl).bind fun st => ThemeRules.rgbOf? (if inkBg then st.bg else st.fg)

/-- The one-click Fix of failure `f` with recipe `r` on spec `sp`: `ThemeRecipe.fixOn` from the
measured colors. The result is `notExplicit` when no slot holds the ink. -/
def preview (r : ThemeRecipe) (sp : ThemeSpec) (f : Failure) : Preview :=
  match f.ink? with
  | none => { result := .notExplicit }
  | some (k, inkBg) =>
    let res := r.fixOn sp k inkBg f.inkRgb f.surfRgb f.target
    let after? := match res with
      | .fixed r' _ _ => inkOfRecipe? r' k inkBg
      | _ => none
    { result := res, after?, makesOverride := isDefault sp k inkBg }

/-- The edit Fix makes for failure `f` (`none`: no slot holds the ink). -/
def edit? (f : Failure) : Option ThemeRecipe.Edit :=
  f.ink?.map fun (k, inkBg) => .fixOn k inkBg f.inkRgb #[(f.surfRgb, f.target)]

/-- Fix all, for the failures `fs` of a page. Each failing ink (slot and channel) occurs one time,
with each pair that it draws and must keep or reach. These are its judged measured pairs (failing or
not, from `scored`) and its failures. The color of the ink is the color measured on its worst
failure. -/
def joint (fs : Array Failure) (scored : Array (Paint.Pair × Option Float)) (sp : ThemeSpec)
    (pal : Array UInt32) (term? : Option (Array UInt32) := none) (high : Bool := false) :
    Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := Id.run do
  let sts := Paint.stylesOf sp
  let inkKey (k : ThemeSlot) (inkBg : Bool) : Nat := 2 * k.index + (if inkBg then 1 else 0)
  -- the failing inks
  let mut want : Std.HashSet Nat := {}
  for f in fs do
    if let some (k, inkBg) := f.ink? then want := want.insert (inkKey k inkBg)
  -- the surfaces of each failing ink's judged pairs, in one pass
  let mut bySlot : Std.HashMap Nat (Array (Rgb × Float)) := {}
  for (p, r?) in scored do
    let some (k, inkBg) := inkSlot? p | continue
    if !want.contains (inkKey k inkBg) || p.role == .surface || kindOf p r? != .judged then
      continue
    if let some (_, b) := coloursIn p sts pal term? then
      let e := (b, p.role.target high)
      let cur := bySlot.getD (inkKey k inkBg) #[]
      unless cur.any (· == e) do bySlot := bySlot.insert (inkKey k inkBg) (cur.push e)
  let mut out : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := #[]
  for f in fs do
    let some (k, inkBg) := f.ink? | continue
    if out.any fun (k', b', _) => k' == k && b' == inkBg then continue
    let mut surfaces : Array (Rgb × Float) := bySlot.getD (inkKey k inkBg) #[]
    for g in fs do
      if g.ink? == some (k, inkBg) then
        let e := (g.surfRgb, g.target)
        unless surfaces.any (· == e) do surfaces := surfaces.push e
    out := out.push (k, inkBg, f.inkRgb, surfaces)
  return out

/-- A ratio as the designer shows it: `4.52`. -/
def ratioStr (r : Float) : String :=
  let n := (r * 100 + 0.5).floor.toUInt64.toNat
  s!"{n / 100}.{if n % 100 < 10 then "0" else ""}{n % 100}"

/-- The reason that Fix leaves a failure as it is, in words (`none`: Fix fixes it). -/
def reason? : ThemeRecipe.FixResult → Option String
  | .fixed .. => none
  | .meets => some "meets its target already"
  | .pinned => some "pinned: Fix never moves a pin (p unpins it)"
  | .notExplicit => some "no slot holds this colour, so there is nothing to move"
  | .unreachable w b =>
    some s!"no lightness of its hue reaches the target on this surface (white gives \
      {ratioStr w}, black {ratioStr b}): change the surface"

/-! ### Names -/

/-- The name of a slot channel: the key of the slot, with ` bg` for the background. -/
def chanName (k : ThemeSlot) (bg : Bool) : String := if bg then s!"{k.key} bg" else k.key

/-- The short name of a paint: the slot that owns it, or otherwise the drawn value. -/
def paintName (p : Paint.Paint) : String :=
  match p.owner?, p.drawn with
  | some (k, ch), _ => chanName k (ch == .bg)
  | none, .slot k ch | none, .viaDefault k ch => chanName k (ch == .bg)
  | none, .ansi n => s!"ANSI colour {n}"
  | none, .termAnsi n => s!"terminal colour {n}"
  | none, .termDefault => "terminal default"
  | none, .derived s => s.label
  | none, .fixed _ => Paint.KnownSite.constant.label

/-- The ink of a failure, in words. -/
def Failure.inkName (f : Failure) : String :=
  match f.pair?, f.ink? with
  | some p, _ => paintName p.fg
  | none, some (k, bg) => chanName k bg
  | none, none => "?"

/-- The surface of a failure, in words. -/
def Failure.surfaceName (f : Failure) : String :=
  match f.pair?, f.surface? with
  | some p, _ => paintName p.bg
  | none, some k => k.key
  | none, none => "?"

/-- Where a failure is seen: its scene and region, or `declared` for a slot that no scene draws. -/
def Failure.place (f : Failure) : String :=
  match f.pair? with
  | some p => if p.where_.isEmpty then p.scene.key else s!"{p.scene.key}: {p.where_}"
  | none => "declared, not drawn by any scene"

/-! ### Depth -/

/-- A pair as a terminal of reduced color depth draws it. It has these values:

* the provenance of the pair (from the truecolor terminal rendition, by position);
* its colors at that depth, when both are known;
* `true` if the color of a side comes from a source other than at 24 bits (the 16-color border
  swap). -/
structure DepthPair where
  /-- The pair, attributed by position. -/
  pair : Paint.Pair
  /-- Its ink and surface colors at that depth (`none`: the own colors of the terminal). -/
  colours? : Option (Rgb × Rgb)
  /-- The source of the color of a side changed at that depth (labeled "16-colour fallback"). -/
  fallback : Bool
deriving Inhabited, BEq, Repr

/-- The failures at a reduced depth: the judged pairs below their target, worst first. -/
def depthFailures (dps : Array DepthPair) (high : Bool := false) : Array Failure := Id.run do
  let mut out : Array Failure := #[]
  for d in dps do
    let p := d.pair
    let r? := d.colours?.map fun (f, b) => contrast f b
    if p.role == .surface || kindOf p r? != .judged then continue
    let some (f, b) := d.colours? | continue
    let r := contrast f b
    if r ≥ p.role.target high then continue
    out := out.push { pair? := some p, ink? := inkSlot? p, surface? := surfaceSlot? p,
                      inkRgb := f, surfRgb := b, ratio := r, target := p.role.target high,
                      fallback := d.fallback }
  return out.qsort fun a b => a.ratio < b.ratio

/-! ### The report that the Check page shows -/

/-- What the Check page shows. It is built when it is shown, and kept when its inputs do not change.
The Fix of each failure is calculated when its row comes into view (`fill`). A solve for each
failure costs more than the rest of the report together. -/
structure Report where
  /-- What it was built from (`ThemePreview.specHash`, the probe keys, the recipe, the depth). -/
  key : UInt64
  /-- The Check list. -/
  failures : Array Failure
  /-- What Fix does to each failure, after its row was in view. There are none at a reduced depth,
  because Fix acts on the 24-bit colors. There are none when the recipe is prepared. -/
  previews : Array (Option Preview)
  /-- For each failure, after its row was in view: Fix all cannot fix its ink together with the
  other surfaces of the ink. -/
  apart : Array (Option Bool)
  /-- The work of Fix all for each failing ink (`joint`), for `apart`. -/
  jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)) := #[]
  /-- The measured pairs that are not judged. -/
  notes : Notes
  /-- The checked color depth (`none`: 24 bits). -/
  depth? : Option Ideil.Term.Ansi.Caps := none
  /-- At a reduced depth: the pairs drawn with the 16-color fallback, with their ratio there. -/
  fallbacks : Array (Paint.Pair × Option Float) := #[]
  /-- True if IDEiL still measures its pairs at a reduced depth. -/
  measuring : Bool := false
  /-- True if the own colors of the terminal were known (the terminal reported them). -/
  termKnown : Bool := false
  /-- The Fix previews and Fix all verdicts calculated so far, by what they depend on (`previewKey`,
  `jointKey`). They are carried into the next report, so that an edit solves again only what it
  changed. -/
  memo : Std.HashMap UInt64 (Option Preview × Option Bool) := {}
deriving Inhabited

/-- The digest of an 8-bit color. -/
def rgbKey (c : Rgb) : UInt64 := hash (c.r.toNat * 65536 + c.g.toNat * 256 + c.b.toNat)

/-- What the Fix of failure `f` depends on. These are the slot and channel of its ink, and if that
slot is pinned and holds the default color. Also its colors and its target. -/
def previewKey (r : ThemeRecipe) (sp : ThemeSpec) (f : Failure) : UInt64 :=
  let ink := match f.ink? with
    | some (k, b) => mixHash (hash k.index) (mixHash (hash b)
        (mixHash (hash (r.isPinned k)) (hash (isDefault sp k b))))
    | none => 0
  mixHash 1 (mixHash ink (mixHash (rgbKey f.inkRgb)
    (mixHash (rgbKey f.surfRgb) (hash (f.target * 100).toUInt64))))

/-- What the verdict of Fix all on the ink of failure `f` depends on. This is the ink, if it is
pinned, and its job (its color and each surface with its target). -/
def jointKey (r : ThemeRecipe) (jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float)))
    (f : Failure) : UInt64 :=
  match f.ink? with
  | none => 2
  | some (k, b) =>
    let job := jobs.find? fun (k', b', _) => k' == k && b' == b
    let jh := match job with
      | some (_, _, ink, bs) => bs.foldl (init := rgbKey ink) fun h (c, t) =>
          mixHash h (mixHash (rgbKey c) (hash (t * 100).toUInt64))
      | none => 3
    mixHash 2 (mixHash (hash k.index) (mixHash (hash b) (mixHash (hash (r.isPinned k)) jh)))

/-- The Fix of failure `i`, when it was calculated. -/
def Report.preview? (rp : Report) (i : Nat) : Option Preview := rp.previews[i]?.join

/-- True if Fix all leaves failure `i` as it is, when this was calculated. -/
def Report.apartAt (rp : Report) (i : Nat) : Bool := (rp.apart[i]?.join).getD false

/-- True if Fix all leaves failure `f` as it is. That is, its ink, at one lightness, cannot meet all
its surfaces together, or it is pinned. `jobs` are the jobs of `joint`. -/
def apartOf (r : ThemeRecipe) (sp : ThemeSpec)
    (jobs : Array (ThemeSlot × Bool × Rgb × Array (Rgb × Float))) (f : Failure) : Bool :=
  match f.ink? with
  | none => true
  | some (k, inkBg) =>
    match jobs.find? fun (k', b', _) => k' == k && b' == inkBg with
    | some (_, _, ink, bs) =>
      match r.fixJointOn sp k inkBg ink bs with
      | .fixed .. | .meets => false
      | _ => true
    | none => true

/-- The report at 24 bits: the Check list, the work of Fix all and the notes. The Fix of each
failure is filled in by `fill` when its row comes into view. -/
def build (key : UInt64) (ps : Array Paint.Pair) (scored : Array (Paint.Pair × Option Float))
    (sp : ThemeSpec) (pal : Array UInt32) (term? : Option (Array UInt32) := none)
    (high : Bool := false) : Report :=
  let fs := failuresOf ps scored sp pal term? high
  { key, failures := fs, previews := fs.map fun _ => none, apart := fs.map fun _ => none,
    jobs := joint fs scored sp pal term? high, notes := notesOf scored, termKnown := term?.isSome }

/-- The report with the Fix of failures `ids` calculated (with recipe `r` on spec `sp`), and if
Fix all leaves them as they are. That second value is only calculated where Fix alone fixes one,
because otherwise its row already tells why. The failures of each ink share its joint solve. Nothing
changes at a reduced depth. -/
def fill (rp : Report) (r : ThemeRecipe) (sp : ThemeSpec) (ids : Array Nat) : Report := Id.run do
  if rp.depth?.isSome then return rp
  let mut rp := rp
  for i in ids do
    let some f := rp.failures[i]? | continue
    if (rp.previews[i]?.join).isSome then continue
    let pk := previewKey r sp f
    let pv := match rp.memo[pk]? with
      | some (some pv, _) => pv
      | _ => preview r sp f
    rp := { rp with previews := rp.previews.setIfInBounds i (some pv),
                    memo := rp.memo.insert pk (some pv, none) }
    let mut apart := false
    if pv.result matches .fixed .. then
      let jk := jointKey r rp.jobs f
      match rp.memo[jk]? with
      | some (_, some v) => apart := v
      | _ =>
        apart := apartOf r sp rp.jobs f
        rp := { rp with memo := rp.memo.insert jk (none, some apart) }
    rp := { rp with apart := rp.apart.setIfInBounds i (some apart) }
  return rp

/-- The report at a reduced depth `caps` from the pairs of the depth job (`none` when that job
runs). -/
def buildDepth (key : UInt64) (caps : Ideil.Term.Ansi.Caps) (dps? : Option (Array DepthPair))
    (term? : Option (Array UInt32) := none) (high : Bool := false) : Report :=
  match dps? with
  | none =>
    { key, failures := #[], previews := #[], apart := #[], notes := {}, depth? := some caps,
      measuring := true, termKnown := term?.isSome }
  | some dps =>
    let scored := dps.map fun d => (d.pair, d.colours?.map fun (f, b) => contrast f b)
    let fb := (dps.filter (·.fallback)).map fun d =>
      (d.pair, d.colours?.map fun (f, b) => contrast f b)
    { key, failures := depthFailures dps high, previews := #[], apart := #[],
      notes := notesOf scored,
      depth? := some caps, fallbacks := fb, termKnown := term?.isSome }

/-- The visible scene of the depth view, built one time for each scene and size. It is reached
through a closure over the built state, so that this type names no `State`. This is its terminal
rendition, drawn with a spec at a color depth. -/
structure DepthPort where
  /-- The scene. -/
  scene : Scene.Id
  /-- Its size. -/
  size : Scene.Size
  /-- The rendition drawn with a spec at a depth, with each color as that depth shows it. -/
  frame : ThemeSpec → Ideil.Term.Ansi.Caps → Ideil.Term.Screen

instance : Inhabited DepthPort :=
  ⟨{ scene := .workbench, size := .cells 0 0, frame := fun _ _ => Ideil.Term.Screen.blank 0 0 }⟩

end Ideil.UI.ThemeCheck
