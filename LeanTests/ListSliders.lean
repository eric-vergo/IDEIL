/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ScrollbarPoints

/-!
# The list slider: one model, four surfaces

`Ideil.UI.ListSlider` is the one model of the slider VS Code draws over a list. Checked here:

1. **the model**, at every position of a range of content and view sizes: the thumb inside the
   band and at least the smallest size, never moving against the position, exactly at the top at
   0 and at the bottom at the deepest position, every place of the thumb reached by a position
   (the drag's inverse), and the press: on the thumb it keeps the position, off it the thumb is
   centred on the press. A planted fault (a thumb formula that never reaches the bottom, one that
   moves against the position, one that cannot be inverted) must make these checks fail;
2. **the surfaces** with enough rows to scroll, the quick pick, the Library page and the theme
   designer's list: the slider is drawn at the list's right edge over its rows, only while the
   pointer is over the list, a drag moves the list with the pointer, a press in the track centres
   the thumb on it (VS Code's default) and the list is where the thumb says, the slider has its
   named targets, and none is drawn or named while every row fits.
-/

namespace LeanTests.ListSliders

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The three formulas the model checks take: the thumb's height, its offset, the inverse. -/
structure Formulas where
  /-- The thumb's height on a track for `content` seen through `view`. -/
  len : Nat → Nat → Nat → Nat
  /-- The thumb's offset in `room` points for position `pos` of at most `mx`. -/
  off : Nat → Nat → Nat → Nat
  /-- The position whose thumb is at `t` in `room` points of at most `mx`. -/
  at_ : Nat → Nat → Nat → Nat

/-- The model's own formulas. -/
def real : Formulas :=
  { len := ListSlider.thumbLen, off := ListSlider.thumbOff, at_ := ListSlider.posAt }

/-- The violations of the thumb's contract by formulas `f` for a list of `content` points seen
through `view` points on a track of `trackH`, over every position. -/
def violations (f : Formulas) (trackH content view : Nat) : Array String := Id.run do
  let mut bad : Array String := #[]
  let mx := content - view
  let th := f.len trackH content view
  let room := trackH - min trackH th
  let tag := s!"content {content} view {view} track {trackH}"
  if th < min 20 trackH || th > trackH then bad := bad.push s!"{tag}: thumb height {th}"
  let mut prev := 0
  for pos in [0:mx + 1] do
    let o := f.off room mx pos
    if o > room then bad := bad.push s!"{tag}: pos {pos} offset {o} past the room {room}"
    if o < prev then bad := bad.push s!"{tag}: pos {pos} offset {o} moved against the position"
    prev := o
  if f.off room mx 0 != 0 then bad := bad.push s!"{tag}: not at the top at 0"
  if f.off room mx mx != room then
    bad := bad.push s!"{tag}: at the deepest position {f.off room mx mx}, not the room {room}"
  -- every place of the thumb is some position's (the drag), when there are positions enough
  if mx ≥ room then
    for t in [0:room + 1] do
      let p := f.at_ room mx t
      if p > mx || f.off room mx p != t then
        bad := bad.push s!"{tag}: thumb place {t} gives position {p}, drawn at {f.off room mx p}"
  return bad

/-- The sizes the model is checked at: (track, content, view), the content from just over the
view to a thousand views, tracks from shorter than the smallest thumb to tall. -/
def sizes : List (Nat × Nat × Nat) := Id.run do
  let mut out := []
  for trackH in [10, 19, 20, 21, 66, 220, 600] do
    for view in [trackH, 44, 110, 330] do
      for extra in [1, 2, 7, 22, 100, 333, 1000] do
        out := (trackH, view + extra, view) :: out
  return out

/-- The model's contract over `sizes` with formulas `f`: the violations. -/
def allViolations (f : Formulas) : Array String :=
  sizes.foldl (fun acc (t, c, v) => acc ++ violations f t c v) #[]

/-- The planted faults: a thumb that never reaches the bottom, one that moves against the
position, one that cannot be inverted (a drag never lands where the thumb is drawn). -/
def planted : List (String × Formulas) :=
  [("never reaches the bottom",
     { real with off := fun room mx pos => min pos mx * room / (mx + 1) }),
   ("moves against the position",
     { real with off := fun room mx pos => (mx - min pos mx) * room / max mx 1 }),
   ("cannot be inverted",
     { real with at_ := fun room mx t => min mx (min t room * mx / max room 1 + 3) }),
   ("shorter than the smallest thumb", { real with len := fun trackH c v => trackH * v / c })]

/-- The model's checks on `ListSlider.of?` and the press. -/
def model (check : Check) : IO Unit := do
  let bad := allViolations real
  check s!"list slider model: the thumb's height, offset and inverse over {sizes.length} sizes at \
    every position" bad.isEmpty s!"{bad.size}: {bad.extract 0 4}"
  for (name, f) in planted do
    let bad := allViolations f
    check s!"list slider model: a planted fault ({name}) is caught by the checks" (!bad.isEmpty)
      "the checks passed"
  -- `of?`: the thumb inside the band at the list's right edge, at the ends exactly
  let view : PxRect := ⟨100, 50, 300, 220⟩
  let mut bad : Array String := #[]
  for content in [221, 300, 1000, 22000] do
    for pos in [0, 1, 7, 100, content - 220, content] do
      match ListSlider.of? view content pos with
      | none => bad := bad.push s!"{content}/{pos}: none"
      | some sl =>
        let inside := sl.thumb.y ≥ sl.band.y && sl.thumb.y + sl.thumb.h ≤ sl.band.y + sl.band.h
        let edge := sl.band.x + sl.band.w == view.x + view.w &&
          sl.thumb.x + sl.thumb.w == sl.band.x + sl.band.w && sl.band.w == 10 && sl.thumb.w == 8
        let ends := (pos == 0 → sl.thumb.y == sl.band.y) &&
          (pos ≥ content - 220 → sl.thumb.y + sl.thumb.h == sl.band.y + sl.band.h)
        if !inside || !edge || !ends then bad := bad.push s!"{content}/{pos}: {repr sl}"
  check "list slider model: the slider is at the view's right edge, its thumb inside the band, at \
    the ends exactly" bad.isEmpty s!"{bad.extract 0 3}"
  check "list slider model: none while the content fits the view" (
    (ListSlider.of? view 220 0).isNone && (ListSlider.of? view 100 0).isNone &&
    (ListSlider.of? { view with h := 0 } 500 0).isNone) ""
  -- presses on a slider of 1000 points in a 220 point view
  let some sl := ListSlider.of? view 1000 300 | check "list slider model: of?" false ""
  let mut bad2 : Array String := #[]
  for y in [view.y:view.y + view.h] do
    let (p, grab) := sl.press y
    if sl.onThumb y then
      if p != sl.pos || grab != y - sl.thumb.y then
        bad2 := bad2.push s!"y {y}: on the thumb {p} {grab}"
    else
      -- centred: the thumb's centre within 1 point of the press, clamped to where it can be
      let t := view.y + ListSlider.thumbOff sl.room sl.mx p
      let want := max (view.y + sl.thumb.h / 2) (min y (view.y + sl.room + sl.thumb.h / 2))
      let got := t + sl.thumb.h / 2
      if (got : Int) - want > 1 || (want : Int) - got > 1 || grab ≥ sl.thumb.h then
        bad2 := bad2.push s!"y {y}: centre {got} want {want} grab {grab}"
  check "list slider model: a press on the thumb holds it, one off it centres the thumb on the \
    press (within 1 point) and holds it" bad2.isEmpty s!"{bad2.extract 0 3}"

/-- `s` with the pointer at `(x, y)` (the frame that shows the slider), settled. -/
def hoverAt (s : State) (x y : Nat) : State :=
  PixelHitPath.settle (update { s with hoverPt := some (x, y) } (.tick 1000)).1

/-- Whether `ops` draw a translucent rect exactly at `r`. -/
def drawsThumb (ops : Array ChromeOp) (r : PxRect) : Bool :=
  ops.any fun
    | .rect x y w h _ _ a => x == r.x && y == r.y && w == r.w && h == r.h && a == 133
    | _ => false

/-- A surface's checks. `name`; the scene `s0` whose list scrolls; its slider; the painter's ops;
the named targets; the list's position in points (what the thumb must follow); the kind. -/
def surface (check : Check) (name : String) (s0 : State) (k : ListSlider.Kind)
    (sliderOf : State → Option ListSlider) (surfaceOf : State → Option PxRect)
    (opsOf : State → Array ChromeOp) (targetsOf : State → Array (String × PxRect))
    (posOf : State → Nat) (thumbName trackName : String) : IO Unit := do
  let some sl := sliderOf s0 | check s!"list slider {name}: a slider with enough rows" false ""
  let some list := surfaceOf s0 | return
  -- drawn at the list's right edge, over the rows, only while the pointer is over the list
  let sH := hoverAt s0 (list.x + list.w / 2) (list.y + list.h / 2)
  let sOut := hoverAt s0 0 0
  check s!"list slider {name}: drawn at the list's right edge, as high as the list" (
    sl.band.x + sl.band.w == list.x + list.w && sl.band.y == list.y && sl.band.h == list.h &&
    sl.mx > 0) s!"{repr sl.band} {repr list}"
  check s!"list slider {name}: drawn while the pointer is over the list, not while it is away" (
    drawsThumb (opsOf sH) (sliderOf sH |>.map (·.thumb) |>.getD {}) &&
    !(opsOf sOut).any fun | .rect x y w h _ _ a => x == sl.thumb.x && y == sl.thumb.y &&
      w == sl.thumb.w && h == sl.thumb.h && a == 133 | _ => false) ""
  let ts := targetsOf s0
  check s!"list slider {name}: its thumb and track are named targets" (
    ts.any (fun (n, r) => n == thumbName && r == sl.thumb) &&
    ts.any fun (n, r) => n == trackName && r == sl.band) s!"{ts.map (·.1) |>.size}"
  -- the thumb follows the position: the drawn offset is the position's share
  check s!"list slider {name}: the thumb is where the position says" (
    sl.pos == posOf s0 && sl.thumb.y == sl.band.y + ListSlider.thumbOff sl.room sl.mx sl.pos) ""
  -- drag and track presses through the point pass, the list moves with them
  ScrollbarPoints.overlay check s!"{name} (list slider)" s0 (.list k)
  let thumb := sl.thumb
  let x := thumb.x + thumb.w / 2
  let s1 := ScrollbarPoints.ovEv s0 .press x (thumb.y + thumb.h / 2)
  let s2 := ScrollbarPoints.ovEv s1 .drag x (thumb.y + thumb.h / 2 + 30)
  let s3 := ScrollbarPoints.ovEv s2 .release x (thumb.y + thumb.h / 2 + 30)
  check s!"list slider {name}: a drag of the thumb moves the list" (
    posOf s0 == 0 && posOf s3 > posOf s0 && (sliderOf s3).any (·.thumb.y > thumb.y)) s!"{posOf s3}"
  -- a press near the band's end pages to the end, near its start back to the start
  let bot := ScrollbarPoints.ovEv s0 .press x (sl.band.y + sl.band.h - 2)
  check s!"list slider {name}: a press at the track's end takes the list to its end" (
    posOf bot == sl.mx) s!"{posOf bot} of {sl.mx}"
  let top := ScrollbarPoints.ovEv bot .press x (sl.band.y + 1)
  check s!"list slider {name}: a press at the track's start takes it back to the start" (
    posOf top == 0) s!"{posOf top}"
  -- the press is the slider's, not the surface's
  let (_, rest) := pxEvents s0 #[ScrollbarPoints.raw .press x (sl.band.y + sl.band.h - 2)]
  check s!"list slider {name}: a press on the band is taken by the slider" rest.isEmpty ""

/-- The quick pick with sixty rows. -/
def pickSurface (check : Check) : IO Unit := do
  let s0 := ScrollbarPoints.pickScene
  surface check "quick pick" s0 .pick
    (fun s => (PxPick.geo? s).bind (·.slider?)) (fun s => (PxPick.geo? s).map (·.list))
    PxPick.ops PxPick.targets
    (fun s => match PaneScroll.pickOf s with | some q => q.scroll * 22 + q.scrollSub | none => 0)
    "pick.slider" "pick.slider.track"
  -- the wheel moves the thumb too
  let wheel := ScrollbarPoints.ev s0 .wheelDown 0 0
  check "list slider quick pick: no slider while every row fits" (
    match PaneScroll.pickOf s0 with
    | some q =>
      let few := { q with filtered := q.filtered.extract 0 3 }
      let s := PixelHitPath.settle { s0 with overlay := some (.quickPick few) }
      let none' := ((PxPick.geo? s).bind (·.slider?)).isNone
      none' && !(PxPick.targets s).any (·.1.startsWith "pick.slider")
    | none => false) s!"{(PaneScroll.pickOf wheel).isSome}"

/-- The Library page on the shipped catalogue. -/
def librarySurface (check : Check) : IO Unit := do
  let (items, _) ← LeanTests.Library.shipped
  let s := PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/a.lean"]) .libraryOpen
  let scan : LibraryScan := { items, dir := "/lib", lean := "4.35.0", books := #["reference"] }
  let s0 := PixelHitPath.settle (PixelHitPath.runE s [.app (.libraryScanned scan)])
  let posOf (s : State) : Nat := match PxLibrary.slider? s with | some sl => sl.pos | none => 0
  surface check "Library page" s0 .library (fun s => PxLibrary.slider? s)
    (fun s => PxLibrary.area? s) PxLibrary.ops PxLibrary.targets
    (fun s =>
      let rs := Library.rows s.library
      let h := (Library.area (layout s)).h
      let t0 := Library.top s h
      ((List.range t0).foldl (fun a j => a + max (PxLibrary.scrollH rs j) 1) 0) +
        Library.subShown s h) "library.slider" "library.slider.track"
  -- every item has its row: the page scrolls by what the thumb says (the press at the end shows
  -- the last row)
  let some sl := PxLibrary.slider? s0 | return
  let end_ := ScrollbarPoints.ovEv s0 .press (sl.band.x + 4) (sl.band.y + sl.band.h - 2)
  let some r := PxLibrary.area? end_ | return
  check "list slider Library page: at the end of the page its last row is drawn at the bottom" (
    match (PxLibrary.placed end_ r).back? with
    | some pl => pl.j + 1 == (Library.rows end_.library).size &&
        pl.box.y + pl.box.h == r.y + r.h
    | none => false) s!"{posOf end_}"
  -- no scan: the page fits, no slider and no target
  let e := PixelHitPath.settle
    (PixelHitPath.run1 (PixelHitPath.scene 1440 900 #["/w/a.lean"]) .libraryOpen)
  check "list slider Library page: no slider while the page fits" (
    (PxLibrary.slider? e).isNone && !(PxLibrary.targets e).any (·.1.startsWith "library.slider"))
    s!"{(PxLibrary.slider? e).map (·.mx)}"

/-- The theme designer's longest page. -/
def designerSurface (check : Check) : IO Unit := do
  let tabs := ThemeSlot.Tab.all
  let size (j : Nat) : Nat := (ThemeEditor.rows (tabs.getD j .palette)).size
  let i := (List.range tabs.size).foldl (init := 0) fun b j => if size j > size b then j else b
  let s0 := ThPixel.feedG (ThPixel.openAt 1440 900 .dark2026) [.key (.char (Char.ofNat (49 + i)))]
  let slider (s : State) : Option ListSlider := (PxThemeEd.geo? s).bind (PxThemeEd.slider? s)
  surface check "theme designer" s0 .designer slider
    (fun s => (PxThemeEd.geo? s).map fun G => G.pt G.rg.list) PxThemeEd.ops PxThemeEd.targets
    (fun s => let rg := s.themeRegions
              ThemeEditor.listTop s rg * ThemeEditor.listRowPt s + ThemeEditor.listSub s rg)
    "theme.slider" "theme.slider.track"
  -- a window tall enough for the whole page shows none
  let tall := ThPixel.feedG (ThPixel.openAt 1440 3000 .dark2026)
    [.key (.char (Char.ofNat (49 + i)))]
  check "list slider theme designer: no slider while every row fits" (
    (slider tall).isNone && !(PxThemeEd.targets tall).any (·.1.startsWith "theme.slider"))
    s!"{(slider tall).map (·.mx)}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  model check
  pickSurface check
  librarySurface check
  designerSurface check

end LeanTests.ListSliders
