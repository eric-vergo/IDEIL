/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemePreview.Kick

/-!
# The contrast check at a reduced color depth, and the step of the Check page

**Depth** (`q`) checks the scenes as a terminal of 256 or 16 colors draws them, in all front ends.
The reasons are these:

* Only a terminal draws at those depths.
* The GUI never quantizes its constants or the colors of the terminal panel.
* The light/dark tests of the GUI read a quantized color as dark.

Thus a GUI frame at reduced depth shows something that no front end draws, and IDEiL does not
measure it.

Each scene is built for the terminal at its reference size. IDEiL draws it two times with the real
theme:

* at 24 bits, decoded with the value and owner probes into its map;
* at the depth that is checked.

The depth frame keeps the shape. Thus each of its elements is attributed by position through the
24-bit map. Each element is measured with the color that the depth draws (`Ansi.quantize`). Entries
0 to 15 of the palette are the `terminal.ansi*` colors of the theme. If the terminal reports its own
colors, these are used. Else the entries are unknown.

Some elements have a color that is not the quantized value of the slot that the 24-bit map names.
These are labeled "16-colour fallback" (the 16-color border swap, the `edge` of `Theme.ofSpec`).
This work runs off the main thread (`AppJob.themeDepth`). The scene of the preview itself at that
depth is drawn on the step (one render).

**The step** (`kick`) comes after `ThemePreview.kick` at the end of the step of the reducer. When
the designer is the active tab, the step does these tasks:

* It issues the depth job when the depth or the theme changed.
* It draws the visible scene at the depth that is shown.
* When the Check page is shown, it builds the report of the page (`ThemeCheck.build` / `buildDepth`)
  if the input of the report changed.

## References

* `docs/design/theme-designer.md`: the Check page.
-/

namespace Ideil.UI.ThemeCheck

open Ideil.Term Ideil.UI.Scene ThemePreview
open Ideil.Core.Color (Rgb contrast)

/-- Each cell color of a frame, as a terminal of depth `caps` draws it. -/
def quantizeCells (caps : Ansi.Caps) (scr : Screen) : Screen :=
  { scr with cells := scr.cells.map fun row => row.map fun c =>
      { c with style := { c.style with fg := Ansi.quantize caps c.style.fg,
                                       bg := Ansi.quantize caps c.style.bg } } }

/-- The 8-bit color of a quantized color under spec `sp`. It comes from these sources:

* entries 0 to 15: the `terminal.ansi*` colors of the theme. When the colors of the theme are not
  explicit, the reported colors of the terminal in `term?` are used (`#[fg, bg, ansi 0 … 15]`);
* the other entries: the xterm table;
* the default color: only `term?` (`fg`: the foreground color). -/
def depthRgb (sp : ThemeSpec) (term? : Option (Array UInt32)) (c : Color) (fg : Bool) :
    Option Rgb :=
  let entry (n : Nat) : Option Rgb :=
    (ThemePalette.ansiSlots[n]?.bind fun sl => ThemeRules.rgbOf? (sp.get sl).fg).orElse fun _ =>
      term?.bind fun t => t[2 + n]?.map ThemePalette.rgbOf
  match c with
  | .rgb r g b => some ⟨r, g, b⟩
  | .idx n =>
    if n < 16 then entry n else
    let (r, g, b) := Ansi.idxRgb (n % 256)
    some ⟨r.toUInt8, g.toUInt8, b.toUInt8⟩
  | .std n => entry (n % 8)
  | .bright n => entry (8 + n % 8)
  | .default => term?.bind fun t => t[if fg then 0 else 1]?.map ThemePalette.rgbOf

/-- A slot channel's value in `sp`. -/
def chValue (sp : ThemeSpec) (k : ThemeSlot) (ch : Paint.Channel) : Color :=
  if ch == .fg then (sp.get k).fg else (sp.get k).bg

/-- The pairs of scene `id`, built for the terminal at `size`, as a terminal of depth `caps` draws
them under `sp`. There is one pair for each different pair of paints and role, with its worst colors
there. The result is empty when the probes of the scene or its depth frame fail the shape gate. -/
def depthScenePairs (id : Scene.Id) (size : Size) (sp : ThemeSpec) (caps : Ansi.Caps)
    (m : UiMetrics) (term? : Option (Array UInt32) := none) : Array DepthPair := Id.run do
  let base := buildFor id .terminal size m
  let st := themed base sp {}
  let real := frameOf st
  let (vsp, vb) := Paint.valueProbe sp
  let (osp, ob) := Paint.ownerProbe sp
  let mp := match Paint.decode real (frameOf (themed base vsp {})) vb #[] #[] (placementOf st),
      Paint.decodeOwners real (frameOf (themed base osp {})) ob #[] (programOf st) with
    | .ok mp, .ok o => some (mp.withOwners o)
    | _, _ => none
  let some mp := mp | return #[]
  let q := quantizeCells caps (frameOf (themed base sp caps))
  if (Paint.shapeError? real q false).isSome then return #[]
  let els := Paint.walk q q false fun a _ _ _ _ _ => a
  let names := regionsOf base
  -- a side's colour is not the quantised value of the slot the 24-bit map names
  let fellBack (i : Nat) : Bool :=
    match (mp.paints.getD i default).drawn with
    | .slot k ch => els.getD i .default != Ansi.quantize caps (chValue sp k ch)
    | _ => false
  let mut idx : Std.HashMap UInt64 Nat := {}
  let mut out : Array DepthPair := #[]
  for j in [0:mp.cols * mp.rows] do
    if !mp.shown.getD j false || !mp.ink.getD j false then continue
    let some b := mp.cellBox? (j / mp.cols) (j % mp.cols) | continue
    let fp := mp.paints.getD (2 * j + 1) default
    let bp := mp.paints.getD (2 * j) default
    let role := Paint.cellRole fp
    let cs := (depthRgb sp term? (els.getD (2 * j + 1) .default) true).bind fun f =>
      (depthRgb sp term? (els.getD (2 * j) .default) false).map (f, ·)
    let fb := fellBack (2 * j + 1) || fellBack (2 * j)
    let key := mixHash (mixHash fp.key bp.key) (hash role)
    match idx[key]? with
    | some i =>
      out := out.modify i fun d =>
        let worse : Bool := match d.colours?, cs with
          | some (f, b'), some (f', b'') => contrast f' b'' < contrast f b'
          | some _, none => true
          | none, _ => false
        { d with colours? := if worse then cs else d.colours?, fallback := d.fallback || fb,
                 pair := { d.pair with count := d.pair.count + 1 } }
    | none =>
      idx := idx.insert key out.size
      out := out.push
        { pair := { fg := fp, bg := bp, role, scene := id, place := b,
                    where_ := Paint.regionName names b, count := 1,
                    elems := (2 * j + 1, 2 * j) },
          colours? := cs, fallback := fb }
  return out

/-- The depth job's work: every scene's pairs at depth `caps`. -/
def runDepth (ids : Array Scene.Id) (size : Size) (sp : ThemeSpec) (caps : Ansi.Caps)
    (m : UiMetrics) (term? : Option (Array UInt32) := none) : Array DepthPair :=
  ids.flatMap fun id => depthScenePairs id size sp caps m term?

/-- What the depth job and the depth view are made for: the theme and the depth. -/
def depthKey (sp : ThemeSpec) (caps : Ansi.Caps) (term? : Option (Array UInt32) := none) :
    UInt64 :=
  mixHash (mixHash (specHash sp) (hash caps.colors)) (hash term?)

/-- The port of scene `id` at `size` for the depth view: its terminal rendition, built one time. -/
def depthPortOf (id : Scene.Id) (size : Size) (m : UiMetrics) : DepthPort :=
  let base := buildFor id .terminal size m
  { scene := id, size, frame := fun sp caps => quantizeCells caps (frameOf (themed base sp caps)) }

/-- The colors of the terminal itself that the Check page measures with, `#[fg, bg, ansi 0 … 15]`.
These are what the terminal answered at start-up (`State.termColors?`), only in the terminal. Else
the value is `none`, and IDEiL cannot measure the pairs drawn in these colors. -/
def termColours? (s : State) : Option (Array UInt32) := termFor s s.frontEnd

/-- The step of the Check page (after `ThemePreview.kick`). It does nothing unless the designer is
the active tab. When a reduced depth is shown, it runs the depth job and the frame of the depth
view. When the Check page is shown, it makes the report of the page. -/
def kick (s : State) : State × Array Cmd := Id.run do
  if s.cur.kind != .themeEditor then return (s, #[])
  let te0 := s.cur.themeEd
  let mut te := te0
  let mut cmds : Array Cmd := #[]
  let sp := s.themeSpec
  let term? := termColours? s
  -- the Contrast control's level: the targets judged against
  let high := s.contrastHigh
  -- `F`: the fitted recipe has arrived
  if te.fitAsked && te.recipe?.isSome then te := { te with fitAsked := false }
  match te.depthCaps? with
  | none => if te.depthFrame?.isSome then te := { te with depthFrame? := none }
  | some caps =>
    let dkey := depthKey sp caps term?
    if (te.depth?.map (·.1)) != some dkey && te.depthWant? != some dkey then
      te := { te with depthWant? := some dkey }
      cmds := cmds.push (.io (.themeDepth Scene.Id.all (Scene.refSize none) sp caps s.uiMetrics
        term? dkey))
    -- the visible scene at that depth
    let rg := s.themeRegions
    let size : Size := .cells rg.preview.w rg.preview.h
    if rg.preview.w > 0 && rg.preview.h > 0 then
      let fkey := mixHash dkey (mixHash (hash te.scene.key) (hash (rg.preview.w, rg.preview.h)))
      if (te.depthFrame?.map (·.1)) != some fkey then
        let port := match te.depthPort? with
          | some p => if p.scene == te.scene && p.size == size then p
              else depthPortOf te.scene size s.uiMetrics
          | none => depthPortOf te.scene size s.uiMetrics
        te := { te with depthPort? := some port, depthFrame? := some (fkey, port.frame sp caps) }
  -- the failing pairs every frame's counts read, once per step
  let fk := ThemeEditor.failuresKey (s.setThemeEd te)
  if (te.failsMemo.map (·.1)) != some fk then
    te := { te with failsMemo := (ThemeEditor.failuresFresh? (s.setThemeEd te)).map (fk, ·) }
  -- the Check page's report
  if te.page == .check then
    match te.depthCaps?, te.preview with
    | some caps, _ =>
      let dkey := depthKey sp caps term?
      let dps? := te.depth?.bind fun (k, ps) => if k == dkey then some ps else none
      let rkey := mixHash (mixHash dkey (if dps?.isSome then 1 else 0)) (if high then 7 else 3)
      if (te.check?.map (·.key)) != some rkey then
        te := { te with check? := some (buildDepth rkey caps dps? term? high) }
    | none, some c =>
      match c.pairs with
      | none => if te.check?.isSome then te := { te with check? := none }
      | some ps =>
        let r? := if te.recipe?.isSome && te.recipeFor == specHash sp then te.recipe? else none
        let rkey := mixHash (mixHash (specHash sp) (mixHash c.pairsKeys.1 c.pairsKeys.2))
          (mixHash (mixHash (hash (reprStr s.frontEnd)) (if r?.isSome then 1 else 0))
            (mixHash (hash term?) (if high then 7 else 3)))
        if (te.check?.map (·.key)) != some rkey then
          -- what was worked out for the previous report is kept (at most a few thousand entries)
          let memo := match te.check? with
            | some old => if old.memo.size > 4096 then {} else old.memo
            | none => {}
          te := { te with check? := some { build rkey ps c.scoredPairs sp
            (palFor s.frontEnd sp) term? high with memo } }
        -- each failure's Fix, worked out once its row is in view (and the selected one's)
        if let (some rp, some r) := (te.check?, r?) then
          let s' := s.setThemeEd te
          let rg := s'.themeRegions
          let top := ThemeEditor.listTop s' rg
          let rows := ThemeEditor.pageRows te .check
          let inView := ((rows.extract top (top + rg.list.h + 1)).filterMap fun
            | .check i | .checkOn i => some i
            | _ => none).push te.checkSel
          let ids := inView.filter fun i => (rp.preview? i).isNone
          if !ids.isEmpty then te := { te with check? := some (fill rp r sp ids) }
    | none, none => pure ()
  return ((s.setThemeEd te), cmds)

/-- `AppMsg.themeDepth`: keeps the pairs of the depth job when its key is the theme and the depth
that are shown. Else it drops them. -/
def depthMsg (s : State) (key : UInt64) (pairs : Array DepthPair) : State × Array Cmd :=
  let sp := s.themeSpec
  let term? := termColours? s
  (s.mapAllDocs fun d =>
    if d.kind != .themeEditor then d else
    let te := d.themeEd
    let te := if te.depthWant? == some key then { te with depthWant? := none } else te
    let current := te.depthCaps?.any fun caps => depthKey sp caps term? == key
    { d with themeEd := if current then { te with depth? := some (key, pairs) } else te }, #[])

end Ideil.UI.ThemeCheck
