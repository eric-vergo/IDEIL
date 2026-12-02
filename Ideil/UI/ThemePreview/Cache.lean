/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Paint.Decode
import Ideil.Core.Color

/-!
# The theme designer's preview cache

What the designer holds about its preview, as plain data that names no `State`. Thus the state of
the designer (`Ideil/UI/ColorPicker.lean`) can hold it:

- `PreviewView`: what the preview shows: the scene as drawn, as a person with a color-vision
  deficiency sees it, or at a reduced color depth. The designer does not offer the color-vision view
  yet;
- `Selection`: what the designer has selected (the channel of a slot, or a seed);
- `Key`, `ReachKey`: what the visible frame and the reach of the selection were made from;
- `Port`: the visible scene, built one time for each scene and size. It is reached through closures
  over the built state (the opaque handle of the record: the types of the closures name no `State`);
- `OtherView`: the second preview of the Pair view, the scene in the other mode;
- `Cache`: the cache itself.

The cache holds these items:

* the visible frame and its decoded map;
* the owner column, after the owner job returns;
* the measured pairs of each scene, after the pair job returns, and their scores under the edited
  theme;
* the reach of the selection.

`ThemePreview.kick` (`Ideil/UI/ThemePreview/Kick.lean`) fills the cache. It runs at the end of the
step of the reducer. The code that draws only reads the cache.

## References

* `docs/design/theme-designer.md`: the designer in cells.
-/

namespace Ideil.UI.ThemePreview

open Ideil.Term

/-- What the preview shows. -/
inductive PreviewView
  /-- The scene as the app draws it. -/
  | normal
  /-- The scene as a person with color-vision deficiency `k` sees it. -/
  | cvd (k : Ideil.Core.Color.Cvd)
  /-- The scene as a terminal of color depth `c` draws it. -/
  | depth (c : Ansi.Caps)
deriving BEq, Repr, Inhabited

/-- What the designer has selected: one channel of a slot, or a seed of the recipe. -/
inductive Selection
  /-- Channel `ch` of slot `k`. -/
  | slot (k : ThemeSlot) (ch : Paint.Channel)
  /-- Seed `s`. -/
  | seed (s : ThemeRules.Seed)
deriving BEq, Repr, Inhabited

/-- A digest of the colors and flags of a spec (the slots by position). -/
def specHash (sp : ThemeSpec) : UInt64 := Id.run do
  let mut h : UInt64 := mixHash (hash sp.name) (hash sp.radiusPx)
  for (_, st) in sp.styles do
    let fl := (if st.bold then 1 else 0) + (if st.italic then 2 else 0) +
      (if st.underline then 4 else 0) + (if st.reverse then 8 else 0)
    h := mixHash h (mixHash (mixHash (Scene.colorHash st.fg) (Scene.colorHash st.bg)) fl)
  return h

/-- What the visible preview was made from. -/
structure Key where
  /-- The edited spec's digest (`specHash`). -/
  spec : UInt64
  /-- The scene shown. -/
  scene : Scene.Id
  /-- The size it is laid out at (cells: zero when the preview is hidden). -/
  size : Scene.Size
  /-- The front end the designer runs in. -/
  fe : ThemeSlot.FrontEnd
  /-- The color depth of the host. -/
  caps : Ansi.Caps
  /-- A digest of the UI metrics. -/
  metrics : UInt64
  /-- What the preview shows. -/
  view : PreviewView
deriving BEq, Inhabited

/-- What the selection's reach was made for. -/
structure ReachKey where
  /-- The selection. -/
  sel : Selection
  /-- The scene shown. -/
  scene : Scene.Id
  /-- Its size. -/
  size : Scene.Size
  /-- The spec's value-probe key (`Paint.valueKey`). -/
  valueKey : UInt64
  /-- The spec's owner-probe key (`Paint.ownerKey`). -/
  ownerKey : UInt64
  /-- A digest of the slot channels that are nudged: the channel of the selection and those that
  follow it through a link. A link that is made or removed changes the reach, although no color
  changes. -/
  follow : UInt64 := 0
deriving BEq, Inhabited

/-- A digest of what a reach was made for (`AppJob.themeReach` carries it). -/
def ReachKey.digest (k : ReachKey) : UInt64 :=
  mixHash (mixHash (hash (reprStr k.sel)) (hash k.scene))
    (mixHash (hash k.size) (mixHash k.valueKey (mixHash k.ownerKey k.follow)))

/-- The visible scene, built and prepared one time for each scene, size and front end. It is reached
through closures over the built state, so that this type names no `State`. -/
structure Port where
  /-- The scene. -/
  scene : Scene.Id
  /-- Its size. -/
  size : Scene.Size
  /-- The front end of the rendition. -/
  fe : ThemeSlot.FrontEnd
  /-- The scene themed with a spec and drawn (truecolor caps: probes keep their codes). -/
  frame : ThemeSpec → Screen
  /-- The palette that the rendition uses to resolve a spec. It is empty in the terminal, which
  never resolves a spec. -/
  pal : ThemeSpec → Array UInt32
  /-- The scene's named regions (`Scene.regionsOf`). -/
  regions : Array (Paint.Box × String)
  /-- Where the terminal panel's program writes (`Terminal.bodyRect`), for the owner decode. -/
  program : Array Paint.Box
  /-- The placement of the frame's elements for the decode. -/
  placement : Paint.Frame

instance : Inhabited Port :=
  ⟨{ scene := .workbench, size := .cells 0 0, fe := .terminal, frame := fun _ => Screen.blank 0 0,
     pal := fun _ => #[], regions := #[], program := #[], placement := {} }⟩

/-- Held in `ThemeEditorState.preview`. Pure data: no `State` inside. -/
structure Cache where
  /-- What the visible frame was made from. -/
  key : Key
  /-- The frame of the visible scene as its front end draws it, with the colors relative to the
  palette. In the GUI with pixel chrome, it is the scene composed at the size of the preview in
  points (`render` and `PxFrame.screen`). Else it is the cells of the scene as `render` gives them.
  The frame is empty when the preview is hidden. -/
  frame : Screen
  /-- In the GUI with pixel chrome, `frame` resolved with the palette of the scene itself
  (`Screen.resolve`), as the window frame embeds it (`Draw.designerEmbed`). Else an empty frame. -/
  shown : Screen := Screen.blank 0 0
  /-- The provenance of the visible frame (in scene points for the composed scene, else in cells),
  valid for `mapKeys`. The owners are merged from the owner job when it returns. -/
  map : Paint.SlotMap
  /-- The value-probe and owner-probe keys `map` was decoded for. -/
  mapKeys : UInt64 × UInt64
  /-- True if the map job (`AppJob.themeMap`) decodes `map` now. In this time `map` is empty, so
  nothing in the preview is pointed at until the map arrives. -/
  mapPending : Bool := false
  /-- The visible frame's shape digest (`Paint.shapeDigest`): an owner column is merged only into a
  map of this shape. -/
  shape : UInt64
  /-- The owner column of the visible frame, after the owner job returned, with the owner key and
  shape that it was made for. These are kept so that a new decode of the values merges the column
  again without a job. -/
  owners : Option (UInt64 × UInt64 × Paint.OwnerColumn) := none
  /-- The measured pairs of each scene at the reference size for the front end in use. The value is
  `none` when the pair job runs. -/
  pairs : Option (Array Paint.Pair) := none
  /-- The probe keys the pairs were made for. -/
  pairsKeys : UInt64 × UInt64 := (0, 0)
  /-- The pairs' ratios under the edited spec (`Paint.Pair.ratio`), in `pairs` order. -/
  ratios : Array (Option Float) := #[]
  /-- The digest of the spec that the ratios were scored under (mixed with the colors of the
  terminal when they were used). -/
  scored : UInt64 := 0
  /-- True if some ratio is measured only because of the reported colors of the terminal. -/
  termMeasured : Bool := false
  /-- Where the selection paints in the visible scene: the merged boxes of the elements that change
  when it alone is nudged (`Paint.diffBoxes`). -/
  reach : Option (ReachKey × Array Paint.Box) := none

/-- The Pair view's second preview: the visible scene themed with the other mode, drawn at the
same size. -/
structure OtherView where
  /-- What it was made from: the other mode's spec digest (`Key.spec`), the scene, its size and
  the front end. -/
  key : Key
  /-- Its mode. -/
  mode : ThemeRules.ThemeMode
  /-- The frame as its front end draws it (with the colors relative to the palette). -/
  frame : Screen
  /-- The frame resolved with the palette of the other mode itself:

  * the GUI: the embed;
  * the GUI drawn in cells: the cells copied;
  * the terminal: it keeps the colors of `frame`, which its palette draws. -/
  shown : Screen
deriving Inhabited

instance : Inhabited Cache :=
  ⟨{ key := default, frame := Screen.blank 0 0, map := default, mapKeys := (0, 0), shape := 0 }⟩

/-- True if the cache holds the scene composed in points (the GUI with pixel chrome). Then its map,
its reach and the probe are in scene points. Else they are in scene cells. -/
def Cache.inPoints (c : Cache) : Bool := c.key.fe == .gui

/-- True if the map of the visible frame has its owner column. -/
def Cache.owned (c : Cache) : Bool := c.map.owned

/-- The scored pairs: each measured pair with its ratio under the edited spec. -/
def Cache.scoredPairs (c : Cache) : Array (Paint.Pair × Option Float) :=
  match c.pairs with
  | none => #[]
  | some ps => ps.zipIdx.map fun (p, i) => (p, c.ratios.getD i none)

/-- True if the scored pair `p` fails its target. This is so when the pair is measurable and has ink
(it is not a surface). Its ratio must also be below the target of its role (`high`: the high
targets). -/
def failing (p : Paint.Pair) (r : Option Float) (high : Bool := false) : Bool :=
  p.role != .surface && (r.any fun x => x < p.role.target high)

/-- The slot channel that a paint belongs to for the counts and for Fix: its owner, else the slot
whose value is drawn. -/
def paintSlot? (p : Paint.Paint) : Option (ThemeSlot × Paint.Channel) :=
  match p.owner? with
  | some kc => some kc
  | none =>
    match p.drawn with
    | .slot k ch => some (k, ch)
    | _ => none

end Ideil.UI.ThemePreview
