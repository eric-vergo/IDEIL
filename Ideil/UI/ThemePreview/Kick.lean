/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene
import Ideil.UI.Paint.Pairs
import Ideil.UI.Panel

/-!
# Filling the theme designer's preview cache

`kick` runs at the end of the reducer's step (`update`) and in the GUI's live resize. It does
nothing unless the active tab is the theme designer; then, when the visible scene's key is stale,
it re-themes the built scene, draws it, and decodes it with the value probe (`Paint.valueProbe`,
`Paint.decode`), keeping the previous map when the probe keys are unchanged (a colour edit). It
draws the selection's reach (the elements that change when it, and the values that follow it
through a link, are nudged: where an edit of it shows) when the selection or the keys changed,
and re-scores the measured pairs from their provenance (`Paint.Pair.ratio`)
after a colour edit. In a live resize (`live`) it only draws the scene at the new size; the probes,
the reach and the jobs wait for the reducer's next step. With the Pair view it also draws the scene
in the recipe's other mode at the same size (`otherStep`), for display only.

In the GUI with pixel chrome the scene is composed by the app's own pipeline (`render` and
`PxFrame.screen`) at the preview's size in points, with the window's cell metrics and UI metrics,
and resolved with the scene's own palette for the window frame to embed (`Cache.shown`); its map
and reach are in scene points. In the terminal and the GUI drawn in cells it is the scene's cells.

Two pure computations run off the main thread through the job runner, carrying plain data only
(scene ids, size, front end, spec, colour depth, UI metrics and the keys they were made for); the
runner rebuilds the scenes, which is exact because scenes are pure and independent of the theme:

- `runOwner` (`AppJob.themeOwner`): the visible scene's owner column (`Paint.decodeOwners`) with
  the real frame's shape digest; merged only into a map of the same shape, while its owner key is
  current (`ownerMsg`);
- `runProbe` (`AppJob.themeProbe`): the measured pairs of every scene at the reference size of the
  front end in use (GUI pairs from the composed GUI scene, `guiCells` pairs from the cell rendition
  under the GUI palette, terminal pairs otherwise); kept while its keys are current
  (`pairsMsg`);
- `runReach` (`AppJob.themeReach`): the selection's reach when the step already drew the visible
  frame again (a colour edit, another scene, a map decoded again), so that no step pays for both;
  until it answers the outlines are pending (none drawn, never another slot's); kept while it is
  what the visible cache needs (`reachMsg`).

The scenes shown before at the visible size stay parked with their port and cache
(`ThemeEditorState.parked`): showing one again draws it under the theme of the moment and keeps
its map, owners and reach while their keys hold.

## References

* `docs/decisions/WP7-TH5-designer.md`: the designer in cells.
-/

namespace Ideil.UI.ThemePreview

open Ideil.Term Ideil.UI.Scene

/-- Scene `id` built for front end `fe` at `size`: the GUI with pixel chrome (`Size.px`), the GUI
drawn in cells (a GUI state without pixel geometry), or the terminal. -/
def buildFor (id : Scene.Id) (fe : ThemeSlot.FrontEnd) (size : Size) (m : UiMetrics) : State :=
  let sc := Scene.get id
  match fe with
  | .gui => sc.build m size
  | .guiCells => Build.settle { sc.build {} size with isGui := true }
  | .terminal => sc.build {} size

/-- A state's frame as its front end draws it: composed with pixel chrome, the cells otherwise. -/
def frameOf (st : State) : Screen :=
  let scr := render st st.cols st.rows
  if st.pxGeom.isSome then PxFrame.screen st scr else scr

/-- The palette a front end resolves a themed state with (empty in the terminal). -/
def palFor (fe : ThemeSlot.FrontEnd) (st : State) : Array UInt32 :=
  if fe == .terminal then #[] else ThemePalette.ofTheme st.theme

/-- Where the terminal panel's program writes, when the panel shows the terminal. -/
def programOf (st : State) : Array Paint.Box :=
  if st.panel.tab != .terminal then #[] else
  let r := Ideil.UI.Terminal.bodyRect (layout st)
  if r.isEmpty then #[] else #[⟨r.x, r.y, r.w, r.h⟩]

/-- A frame's placement for the decode: the UI metrics and the GUI's cell size. -/
def placementOf (st : State) : Paint.Frame :=
  { ui := st.uiMetrics, cellW := (st.pxGeom.map (·.cellW)).getD 0,
    cellH := (st.pxGeom.map (·.cellH)).getD 0 }

/-- The port of scene `id` built for `fe` at `size`. -/
def portOf (id : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (m : UiMetrics) : Port :=
  let base := buildFor id fe size m
  { scene := id, size, fe, frame := fun sp => frameOf (themed base sp {}),
    pal := fun sp => palFor fe (themed base sp {}), regions := regionsOf base,
    program := programOf base, placement := placementOf base }

/-- The owner job's work: build the scene, draw it real and with the owner probe, decode the owner
column. Returns the real frame's shape digest, so that the column is merged only into a map of the
same shape (an empty column when the shape gate refuses the probe frame). -/
def runOwner (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec)
    (caps : Ansi.Caps) (m : UiMetrics) : UInt64 × Paint.OwnerColumn :=
  let base := buildFor scene fe size m
  let st := themed base sp caps
  let real := frameOf st
  let (osp, ob) := Paint.ownerProbe sp
  let ost := themed base osp caps
  match Paint.decodeOwners real (frameOf ost) ob (palFor fe ost) (programOf st) with
  | .ok o => (Paint.shapeDigest real, o)
  | .error _ => (Paint.shapeDigest real, #[])

/-- The pairs of one scene built for `fe` at `size` under `sp`: real, value and owner frames,
decoded and paired (none when the shape gate refuses a probe frame). -/
def scenePairs (id : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec)
    (caps : Ansi.Caps) (m : UiMetrics) : Array Paint.Pair :=
  let base := buildFor id fe size m
  let st := themed base sp caps
  let real := frameOf st
  let (vsp, vb) := Paint.valueProbe sp
  let vst := themed base vsp caps
  let (osp, ob) := Paint.ownerProbe sp
  let ost := themed base osp caps
  match Paint.decode real (frameOf vst) vb (palFor fe st) (palFor fe vst) (placementOf st),
      Paint.decodeOwners real (frameOf ost) ob (palFor fe ost) (programOf st) with
  | .ok mp, .ok o => (mp.withOwners o).pairs id (regionsOf base)
  | _, _ => #[]

/-- The pair job's work: build every scene at `size`, probe, decode and pair it. -/
def runProbe (ids : Array Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec)
    (caps : Ansi.Caps) (m : UiMetrics) : Array Paint.Pair :=
  ids.flatMap fun id => scenePairs id size fe sp caps m

/-- The pairs' ratios under `sp` from their provenance (`Paint.Pair.ratio` with the styles and the
palette computed once): the GUI palette of `sp` unless the front end is the terminal, where the
terminal's own colours come from `term?` (what it answered at start-up; `none`: not measurable). -/
def score (ps : Array Paint.Pair) (sp : ThemeSpec) (fe : ThemeSlot.FrontEnd)
    (term? : Option (Array UInt32) := none) : Array (Option Float) :=
  let sts := Paint.stylesOf sp
  let pal := if fe == .terminal then #[] else ThemePalette.ofTheme (Theme.ofSpec sp {})
  ps.map fun p =>
    match p.fg.drawn.rgb? sts pal term? .fg, p.bg.drawn.rgb? sts pal term? .bg with
    | some a, some b => some (Ideil.Core.Color.contrast a b)
    | _, _ => none

/-- The terminal's answered colours the designer measures with on front end `fe`: the state's in
the terminal, none in the GUI (which resolves every colour with its own palette). -/
def termFor (s : State) (fe : ThemeSlot.FrontEnd) : Option (Array UInt32) :=
  if fe == .terminal then s.termColors? else none

/-- The slot channels a seed's colour is carried by (`ThemeRules.carries`): what its reach
nudges. -/
def seedChannels (sd : ThemeRules.Seed) : Array (ThemeSlot × Paint.Channel) :=
  (ThemeRules.feeds sd).flatMap fun sl =>
    (if (ThemeRules.carries ThemeRules.fuelSlots sl .fg).contains sd then #[(sl, .fg)] else #[]) ++
    (if (ThemeRules.carries ThemeRules.fuelSlots sl .bg).contains sd then #[(sl, .bg)] else #[])

/-- The recipe whose links the reach follows: the designer's, unless an imported theme is in the
preview (the recipe is the replaced theme's then). -/
def reachRecipe? (te : ThemeEditorState) : Option ThemeRecipe :=
  if te.importing?.isSome then none else te.recipe?

/-- The slot channels an edit of the selection changes: its own (every channel a seed feeds, for a
seed) and, with the designer's recipe `r?`, every channel that follows one of them through a link
of the recipe or of the rules (`ThemeRecipe.followers`). Without a recipe (while it is prepared, or
for an imported theme in the preview) the selection's own channels. -/
def reachChannels (r? : Option ThemeRecipe) (sel : Selection) :
    Array (ThemeSlot × Paint.Channel) :=
  let start := match sel with
    | .slot k ch => #[(k, ch)]
    | .seed sd => seedChannels sd
  let toCh (ch : Paint.Channel) : ThemeRules.Ch := if ch == .fg then .fg else .bg
  match r? with
  | none => start
  | some r =>
    (r.followers r.mode (start.map fun (k, ch) => (k, toCh ch))).map fun (k, c) =>
      (k, if c == .fg then Paint.Channel.fg else .bg)

/-- A digest of the channels a reach nudges (`ReachKey.follow`). -/
def channelsKey (chs : Array (ThemeSlot × Paint.Channel)) : UInt64 :=
  chs.foldl (init := 7) fun h (k, ch) =>
    mixHash h (hash (2 * k.index + (if ch == .fg then 0 else 1)))

/-- The spec with the slot channels `chs` alone nudged (`Paint.nudgeAll`). -/
def nudged (sp : ThemeSpec) (chs : Array (ThemeSlot × Paint.Channel)) : ThemeSpec :=
  Paint.nudgeAll sp chs

/-- The reach of the slot channels `chs` (`reachChannels`) in the visible scene: the merged boxes
of the elements that change when they alone are nudged. -/
def reachOf (p : Port) (sp : ThemeSpec) (real : Screen) (chs : Array (ThemeSlot × Paint.Channel)) :
    Array Paint.Box :=
  let n := nudged sp chs
  match Paint.diffBoxes real (p.frame n) (p.pal sp) (p.pal n) p.placement with
  | .ok bs => bs
  | .error _ => #[]

/-- What a map job decodes: the scene, its size, the front end, the spec's digest and its
value-probe key (`AppJob.themeMap`, `mapMsg`). -/
def mapDigest (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (spec vk : UInt64) :
    UInt64 :=
  mixHash (mixHash (hash scene) (hash size)) (mixHash (hash (reprStr fe)) (mixHash spec vk))

/-- Whether a port (or a cache) was made for the scene, size and front end of `key`. -/
def Port.fits (p : Port) (key : Key) : Bool := p.scene == key.scene && p.size == key.size &&
  p.fe == key.fe

/-- The most scenes kept parked (`ThemeEditorState.parked`): every scene. -/
def parkedMax : Nat := Scene.Id.all.size

/-- The designer state with the visible scene's port and cache parked when `key` shows another
scene (or size, or rendition): parked entries of another size are dropped, and so is the one
for `key`, which becomes the visible scene's. Returns that entry, when there was one. -/
def park (te : ThemeEditorState) (key : Key) :
    ThemeEditorState × Option (Port × Cache) :=
  let out : Array (Port × Cache) := match te.port, te.preview with
    | some p, some c => if p.fits key || c.frame.cols == 0 then #[] else #[(p, c)]
    | _, _ => #[]
  let rest := te.parked.filter fun (p, _) => p.size == key.size && !p.fits key &&
    !out.any (fun (q, _) => q.scene == p.scene && q.fe == p.fe)
  let back := te.parked.find? fun (p, c) => p.fits key && c.key.size == key.size
  let kept := (out ++ rest).filter fun (p, _) => p.size == key.size
  ({ te with parked := kept.extract 0 parkedMax }, back)

/-- The visible frame and its map for `key`: the port taken from the visible scene, else from a
parked one (`park`), else built; the scene's previous map kept when the value-probe key is
unchanged (only colours changed), else the value probe decoded again, with the owner column merged
again when the owner key and the shape are unchanged; with `defer` the decode is left to the map
job (`runMap`: the map pending, empty, until it answers). The measured pairs and their scores are
the visible cache's (they are every scene's). The flag says whether the frame changed in more than
its colours (another scene, size or rendition, or a map decoded again). -/
def refresh (te : ThemeEditorState) (key : Key) (sp : ThemeSpec) (vk ok : UInt64)
    (m : UiMetrics) (live : Bool := false) (defer : Bool := false) :
    ThemeEditorState × Cache × Bool :=
  let rfe := key.fe
  let keep (c : Cache) : Cache :=
    { key, frame := Screen.blank 0 0, map := default, mapKeys := (vk, ok), shape := 0,
      owners := c.owners, pairs := c.pairs, pairsKeys := c.pairsKeys, ratios := c.ratios,
      scored := c.scored, termMeasured := c.termMeasured, reach := none }
  match key.size with
  | .cells 0 _ | .cells _ 0 => (te, keep (te.preview.getD default), true)
  | _ =>
    let cur := te.preview.getD default
    let (te, back?) := park te key
    -- the scene's own previous cache: the visible one, or the parked one
    let (port, old?) := match te.port, back? with
      | some p, _ =>
        if p.fits key then (p, te.preview) else
        match back? with
        | some (q, c) => (q, some c)
        | none => (portOf key.scene key.size rfe m, none)
      | none, some (q, c) => (q, some c)
      | none, none => (portOf key.scene key.size rfe m, none)
    let moved := !(te.port.any (·.fits key))
    let frame := port.frame sp
    let realPal := port.pal sp
    let shown := if rfe == .gui then frame.resolve realPal else Screen.blank 0 0
    -- every scene's pairs and scores: the visible cache's
    let base := cur
    -- a live resize: the scene at its new size, its map and reach after the resize
    if live then
      ({ te with port := some port },
        { key, frame, shown, map := default, mapKeys := (0, ok), shape := 0, owners := base.owners,
          pairs := base.pairs, pairsKeys := base.pairsKeys, ratios := base.ratios,
          scored := base.scored, termMeasured := base.termMeasured, reach := none }, true) else
    let same := old?.any fun c => c.key.scene == key.scene && c.key.size == key.size &&
      c.key.fe == key.fe && c.mapKeys.1 == vk && c.frame.cols > 0 && !c.mapPending
    let own := old?.getD default
    let (map, shape) := match old?, same with
      | some c, true => (c.map, c.shape)
      | _, _ =>
        -- (the job gives the frame's shape digest with the map)
        if defer then (default, 0) else
        let (vsp, vb) := Paint.valueProbe sp
        let shape := Paint.shapeDigest frame
        let mp := match Paint.decode frame (port.frame vsp) vb realPal (port.pal vsp)
            port.placement with
          | .ok mp => mp
          | .error _ => default
        let mp := match old?.bind (·.owners) with
          | some (ok', sh', col) => if ok' == ok && sh' == shape then mp.withOwners col else mp
          | none => mp
        (mp, shape)
    ({ te with port := some port },
      { key, frame, shown, map, mapKeys := (vk, ok), shape, owners := own.owners,
        mapPending := !same && defer,
        pairs := base.pairs, pairsKeys := base.pairsKeys, ratios := base.ratios,
        scored := base.scored, termMeasured := base.termMeasured,
        reach := if same then own.reach else none }, moved || !same)

/-- The size the visible scene is laid out at: in the GUI with pixel chrome the preview's points
with the window's cell metrics (its geometry otherwise, in focus: a scene is frozen), else the
preview's cells; zero while the preview is hidden. -/
def previewSize (s : State) (l : Layout := layout s) : Size :=
  let rg := s.themeRegions l
  match s.frontEnd, s.pxGeom, ThemeEditor.previewPt? s l with
  | .gui, some g, some p => .px { g with winW := p.w, winH := p.h, focused := true }
  | .gui, _, _ => .cells 0 0
  | _, _, _ => .cells rg.preview.w rg.preview.h

/-- The Pair view's second preview for the designer state `te` of `s`, whose visible scene's key
is `key`: the scene themed with the recipe's other mode (`ThemeEditor.otherSpec`, derived again
only where the recipe changed for that mode) and drawn by the same port, so at the same size,
then resolved with the other mode's own palette (the terminal keeps its colours). Kept while its
key is unchanged; none without the Pair view, its region, the recipe or the port. -/
def otherStep (s : State) (te : ThemeEditorState) (key : Key) : ThemeEditorState :=
  let rg := s.themeRegions
  match te.pairView && !rg.other.isEmpty, te.recipe?, te.port with
  | true, some r, some port =>
    if te.recipeFor != key.spec || port.size != key.size || port.scene != key.scene then
      { te with other? := none } else
    let held@(_, osp, _) := ThemeEditor.otherSpec r te.otherFor?
    let okey := { key with spec := specHash osp }
    if te.other?.any (·.key == okey) then { te with otherFor? := some held } else
    let frame := port.frame osp
    let shown := if port.fe == .terminal then frame else frame.resolve (port.pal osp)
    { te with otherFor? := some held,
              other? := some { key := okey, mode := r.mode.other, frame, shown } }
  | _, _, _ => { te with other? := none }

/-- The preview's step: refresh the visible frame when its key is stale, draw the selection's reach
when it changed, re-score the measured pairs after a colour edit, and issue the owner job and the
pair job when their keys are stale and no job for the same keys is running. Nothing unless the
active tab is the theme designer. In a live resize (`live`: the GUI's, where no command runs) only
the visible frame is drawn again, at its new size. -/
def kick (s : State) (live : Bool := false) : State × Array Cmd := Id.run do
  if s.cur.kind != .themeEditor then return (s, #[])
  let te := s.cur.themeEd
  let sp := s.themeSpec
  let fe := s.frontEnd
  let rfe := fe
  let size := previewSize s
  let key : Key :=
    { spec := specHash sp, scene := te.scene, size, fe, caps := s.caps, metrics := 0,
      view := .normal }
  let vk := Paint.valueKey sp {}
  let ok := Paint.ownerKey sp {}
  if live then
    if te.preview.any (·.key == key) then return (s, #[])
    let (te, c, _) := refresh te key sp vk ok s.uiMetrics (live := true)
    return (s.setThemeEd (otherStep s { te with preview := some c } key), #[])
  -- `redrawn`: the visible frame was drawn again this step
  -- a map that must be decoded again (another scene, or a value-key change) is the map job's
  let (te, c, redrawn) := match te.preview with
    | some c =>
      if c.key == key && c.mapKeys.1 == vk then (te, c, false)
      else refresh te key sp vk ok s.uiMetrics (defer := true)
    | none => refresh te key sp vk ok s.uiMetrics (defer := true)
  let mut te := te
  let mut c := c
  let mut cmds : Array Cmd := #[]
  -- an imported theme in the preview: a theme set from outside meanwhile ends the import; while
  -- it is shown no recipe job is issued (the designer keeps the recipe of the theme it replaced)
  if let some v := te.importing? then
    if v.spec != sp then te := { te with importing? := none }
  -- the theme designer's recipe begin
  -- the designer's recipe, prepared off the main thread when the theme in use has none (a theme
  -- set from outside the designer makes the one it holds stale); edits queued for a theme that
  -- is no longer the one in use are dropped
  if te.importing?.isNone then
    if te.recipe?.isSome && te.recipeFor != key.spec then
      te := { te with recipe? := none, env? := none }
    if te.recipe?.isNone && te.recipeWant? != some key.spec then
      if te.recipeWant?.isSome && (!te.pending.isEmpty || te.saveWanted) then
        te := { te with pending := #[], saveWanted := false,
                        hint := "The theme changed: the edits waiting for its recipe were dropped" }
      te := { te with recipeWant? := some key.spec }
      -- (`F` asks for a fit of the theme as it is, never the theme file's recipe)
      -- (`F` keeps the Contrast control's level it was pressed at)
      cmds := cmds.push (.io (.themeRecipe sp (s.themeCustom? == some sp && !te.fitAsked) key.spec
        (if te.fitAsked then te.fitContrast? else none)))
  -- the theme designer's recipe end
  -- the reach of the selection: drawn now when the visible frame is the one already shown, else
  -- (another scene, a map decoded again, a colour edit) by the reach job, its outlines pending
  -- until it answers, so that one step never pays for both
  if c.frame.cols > 0 then
    let chs := reachChannels (reachRecipe? te) te.sel
    let rk : ReachKey := { sel := te.sel, scene := te.scene, size, valueKey := vk, ownerKey := ok,
                           follow := channelsKey chs }
    if (c.reach.map (·.1)) != some rk then
      c := { c with reach := none }
      if !redrawn then
        if let some p := te.port then
          c := { c with reach := some (rk, reachOf p sp c.frame chs) }
      else if te.reachWant? != some rk then
        te := { te with reachWant? := some rk }
        cmds := cmds.push (.io (.themeReach te.scene size rfe sp (nudged sp chs) s.uiMetrics
          rk.digest))
    -- the owner column of the visible scene
    if !c.map.owned && te.ownerWant? != some (ok, te.scene, c.shape) && c.map.paints.size > 0 then
      te := { te with ownerWant? := some (ok, te.scene, c.shape) }
      cmds := cmds.push (.io (.themeOwner te.scene size rfe sp {} s.uiMetrics ok))
  -- the visible scene's map, decoded off the main thread; pointing waits for it
  if c.mapPending && c.frame.cols > 0 then
    let mk := mapDigest te.scene size rfe key.spec vk
    if te.mapWant? != some mk then
      te := { te with mapWant? := some mk }
      cmds := cmds.push (.io (.themeMap te.scene size rfe sp s.uiMetrics mk))
  -- the measured pairs of every scene
  if c.pairsKeys != (vk, ok) then c := { c with pairs := none, ratios := #[], scored := 0 }
  if c.pairs.isNone && te.pairsWant? != some (vk, ok) then
    te := { te with pairsWant? := some (vk, ok) }
    let ref := Scene.refSize (if fe == .gui then s.pxGeom else none)
    cmds := cmds.push (.io (.themeProbe Scene.Id.all ref fe sp {} s.uiMetrics (vk, ok)))
  if let some ps := c.pairs then
    -- the terminal's colours are part of what the ratios were scored under
    let term? := termFor s fe
    let scoreKey := if term?.isSome then mixHash key.spec (hash term?) else key.spec
    if c.scored != scoreKey then
      let ratios := score ps sp fe term?
      let viaTerm := term?.isSome &&
        ((score ps sp fe).zip ratios).any fun (a, b) => a.isNone && b.isSome
      c := { c with ratios, scored := scoreKey, termMeasured := viaTerm }
  -- the Pair view's other mode
  return (s.setThemeEd (otherStep s { te with preview := some c } key), cmds)

/-- `AppMsg.themeOwner`: merge the owner column into the visible map when its owner key, scene and
shape are the cache's; drop it otherwise. -/
def ownerMsg (s : State) (ownerKey : UInt64) (scene : Scene.Id) (shape : UInt64)
    (owners : Paint.OwnerColumn) : State × Array Cmd :=
  (s.mapAllDocs fun d =>
    if d.kind != .themeEditor then d else
    let te := d.themeEd
    let te := if te.ownerWant? == some (ownerKey, scene, shape) then { te with ownerWant? := none }
      else te
    match te.preview with
    | some c =>
      if c.mapKeys.2 == ownerKey && c.key.scene == scene && c.shape == shape && !owners.isEmpty
          && !c.map.owned then
        { d with themeEd := { te with preview := some { c with
            map := c.map.withOwners owners, owners := some (ownerKey, shape, owners) } } }
      else { d with themeEd := te }
    | none => { d with themeEd := te }, #[])

/-- The map job's work: the scene built for `fe` at `size`, drawn under `sp` and under its value
probe, decoded (`Paint.decode`), with the real frame's shape digest. -/
def runMap (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec)
    (m : UiMetrics) : Paint.SlotMap × UInt64 :=
  let p := portOf scene size fe m
  let frame := p.frame sp
  let (vsp, vb) := Paint.valueProbe sp
  let mp := match Paint.decode frame (p.frame vsp) vb (p.pal sp) (p.pal vsp) p.placement with
    | .ok mp => mp
    | .error _ => default
  (mp, Paint.shapeDigest frame)

/-- `AppMsg.themeMap`: the visible scene's decoded map and its frame's shape digest, taken when the
visible cache still waits for the map it was made for (`mapDigest`), with the owner column merged
again when it was made for the same owner key and shape; dropped otherwise (the next step asks
again). -/
def mapMsg (s : State) (key : UInt64) (map : Paint.SlotMap) (shape : UInt64) :
    State × Array Cmd :=
  (s.mapAllDocs fun d =>
    if d.kind != .themeEditor then d else
    let te := d.themeEd
    let te := if te.mapWant? == some key then { te with mapWant? := none } else te
    match te.preview with
    | some c =>
      let now := mapDigest c.key.scene c.key.size c.key.fe c.key.spec c.mapKeys.1
      if !c.mapPending || now != key then { d with themeEd := te } else
      let map := match c.owners with
        | some (ok', sh', col) => if ok' == c.mapKeys.2 && sh' == shape then map.withOwners col
            else map
        | none => map
      { d with themeEd := { te with preview := some { c with map, shape, mapPending := false } } }
    | none => { d with themeEd := te }, #[])

/-- The reach job's work: the scene built for `fe` at `size`, drawn under `sp` and under `nudged`
(`sp` with the reach's channels nudged, `reachChannels`), and the merged boxes of what differs
(`reachOf`). -/
def runReach (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp nudged : ThemeSpec)
    (m : UiMetrics) : Array Paint.Box :=
  let p := portOf scene size fe m
  match Paint.diffBoxes (p.frame sp) (p.frame nudged) (p.pal sp) (p.pal nudged) p.placement with
  | .ok bs => bs
  | .error _ => #[]

/-- `AppMsg.themeReach`: keep the selection's reach when it was made for what the visible cache
needs now (`key`, `ReachKey.digest`); drop it otherwise (the next step asks again). -/
def reachMsg (s : State) (key : UInt64) (boxes : Array Paint.Box) : State × Array Cmd :=
  (s.mapAllDocs fun d =>
    if d.kind != .themeEditor then d else
    let te := d.themeEd
    match te.reachWant? with
    | none => d
    | some rk =>
      if rk.digest != key then d else
      let te := { te with reachWant? := none }
      match te.preview with
      | some c =>
        let now : ReachKey :=
          { sel := te.sel, scene := te.scene, size := c.key.size, valueKey := c.mapKeys.1,
            ownerKey := c.mapKeys.2,
            follow := channelsKey (reachChannels (reachRecipe? te) te.sel) }
        if now == rk && c.key.scene == rk.scene && c.frame.cols > 0 then
          { d with themeEd := { te with preview := some { c with reach := some (rk, boxes) } } }
        else { d with themeEd := te }
      | none => { d with themeEd := te }, #[])

/-- `AppMsg.themePairs`: keep the measured pairs when their keys are the edited theme's; drop them
otherwise (the theme changed while the job ran: the next step issues a new one). -/
def pairsMsg (s : State) (keys : UInt64 × UInt64) (pairs : Array Paint.Pair) :
    State × Array Cmd :=
  let now := (Paint.valueKey s.themeSpec {}, Paint.ownerKey s.themeSpec {})
  (s.mapAllDocs fun d =>
    if d.kind != .themeEditor then d else
    let te := d.themeEd
    let te := if te.pairsWant? == some keys then { te with pairsWant? := none } else te
    if keys != now then { d with themeEd := te } else
    let c := te.preview.getD default
    { d with themeEd := { te with preview := some { c with
        pairs := some pairs, pairsKeys := keys, ratios := #[], scored := 0 } } }, #[])

end Ideil.UI.ThemePreview
