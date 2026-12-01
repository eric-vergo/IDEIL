/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene
import Ideil.UI.Paint.Pairs
import Ideil.UI.Panel

/-!
# Filling the theme designer's preview cache

`kick` runs at the end of the step of the reducer (`update`) and in the live resize of the GUI. It
does nothing unless the active tab is the theme designer. Then it does these tasks:

* When the key of the visible scene is stale, it themes the built scene again and draws it. It
  decodes it with the value probe (`Paint.valueProbe`, `Paint.decode`). It keeps the previous map
  when the probe keys did not change (a color edit).
* When the selection or the keys changed, it draws the reach of the selection. The reach is the
  elements that change when the selection, and the values that follow it through a link, are nudged.
  This is where an edit of the selection shows.
* After a color edit, it scores the measured pairs again from their provenance (`Paint.Pair.ratio`).

In a live resize (`live`), it only draws the scene at the new size. The probes, the reach and the
jobs wait for the next step of the reducer. With the Pair view, it also draws the scene in the other
mode of the recipe at the same size (`otherStep`), only to show it.

In the GUI with pixel chrome, the pipeline of the app composes the scene (`render` and
`PxFrame.screen`). The scene has the size of the preview in points, with the cell metrics and UI
metrics of the window. It is resolved with its own palette, for the window frame to embed
(`Cache.shown`). Its map and reach are in scene points. In the terminal and the GUI drawn in cells,
the preview is the cells of the scene.

Pure computations run off the main thread through the job runner. They carry only plain data: scene
ids, size, front end, spec, color depth, UI metrics and the keys that they were made for. The runner
builds the scenes again. This is exact, because scenes are pure and do not depend on the theme. The
jobs are these:

- `runOwner` (`AppJob.themeOwner`): the owner column of the visible scene (`Paint.decodeOwners`),
  with the shape digest of the real frame. It is merged only into a map of the same shape, when its
  owner key is current (`ownerMsg`);
- `runProbe` (`AppJob.themeProbe`): the measured pairs of each scene at the reference size of the
  front end in use. GUI pairs come from the composed GUI scene, and `guiCells` pairs come from the
  cell rendition under the GUI palette. Else they are terminal pairs. They are kept when their keys
  are current (`pairsMsg`);
- `runReach` (`AppJob.themeReach`): the reach of the selection, when the step already drew the
  visible frame again. This occurs after a color edit, a different scene, or a map decoded again.
  Thus no step pays for both. Until the job answers, the outlines are pending: none are drawn, and
  never those of a different slot. The reach is kept when it is what the visible cache must have
  (`reachMsg`).

The scenes shown before at the visible size stay parked with their port and cache
(`ThemeEditorState.parked`). When the designer shows one of these scenes again, it draws the scene
under the current theme. It keeps the map, owners and reach of the scene when their keys hold.

## References

* `docs/design/theme-designer.md`: the designer in cells.
-/

namespace Ideil.UI.ThemePreview

open Ideil.Term Ideil.UI.Scene

/-- Scene `id` built for front end `fe` at `size`. The front end is the GUI with pixel chrome
(`Size.px`), the GUI drawn in cells (a GUI state without pixel geometry), or the terminal. -/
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

/-- The palette that a front end uses to resolve a themed state (empty in the terminal). -/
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

/-- The work of the owner job: build the scene, draw it real and with the owner probe, and decode
the owner column. It returns the shape digest of the real frame, so that the column is merged only
into a map of the same shape. The column is empty when the shape gate refuses the probe frame. -/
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
decoded and paired. There are none when the shape gate refuses a probe frame. -/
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

/-- The ratios of the pairs under `sp` from their provenance (`Paint.Pair.ratio`, with the styles
and the palette computed one time). The palette is the GUI palette of `sp`, unless the front end is
the terminal. In the terminal, the colors of the terminal itself come from `term?`. These are what
the terminal answered at start-up, and `none` means that they cannot be measured. -/
def score (ps : Array Paint.Pair) (sp : ThemeSpec) (fe : ThemeSlot.FrontEnd)
    (term? : Option (Array UInt32) := none) : Array (Option Float) :=
  let sts := Paint.stylesOf sp
  let pal := if fe == .terminal then #[] else ThemePalette.ofTheme (Theme.ofSpec sp {})
  ps.map fun p =>
    match p.fg.drawn.rgb? sts pal term? .fg, p.bg.drawn.rgb? sts pal term? .bg with
    | some a, some b => some (Ideil.Core.Color.contrast a b)
    | _, _ => none

/-- The answered colors of the terminal that the designer measures with on front end `fe`. In the
terminal, these are the colors of the state. In the GUI there are none, because the GUI resolves
each color with its own palette. -/
def termFor (s : State) (fe : ThemeSlot.FrontEnd) : Option (Array UInt32) :=
  if fe == .terminal then s.termColors? else none

/-- The slot channels that carry the color of a seed (`ThemeRules.carries`): what its reach nudges.
-/
def seedChannels (sd : ThemeRules.Seed) : Array (ThemeSlot × Paint.Channel) :=
  (ThemeRules.feeds sd).flatMap fun sl =>
    (if (ThemeRules.carries ThemeRules.fuelSlots sl .fg).contains sd then #[(sl, .fg)] else #[]) ++
    (if (ThemeRules.carries ThemeRules.fuelSlots sl .bg).contains sd then #[(sl, .bg)] else #[])

/-- The recipe whose links the reach follows: the designer's, unless an imported theme is in the
preview (the recipe is the replaced theme's then). -/
def reachRecipe? (te : ThemeEditorState) : Option ThemeRecipe :=
  if te.importing?.isSome then none else te.recipe?

/-- The slot channels that an edit of the selection changes. These are its own channels (for a seed,
each channel that the seed feeds). With the recipe `r?` of the designer, they also include each
channel that follows one of them (`ThemeRecipe.followers`). The link is of the recipe or of the
rules. Without a recipe (when it is prepared, or for an imported theme in the preview), they are
only the channels of the selection itself. -/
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

/-- True if a port (or a cache) was made for the scene, size and front end of `key`. -/
def Port.fits (p : Port) (key : Key) : Bool := p.scene == key.scene && p.size == key.size &&
  p.fe == key.fe

/-- The most scenes kept parked (`ThemeEditorState.parked`): every scene. -/
def parkedMax : Nat := Scene.Id.all.size

/-- The designer state with the port and cache of the visible scene parked when `key` shows a
different scene (or size, or rendition). Parked entries of a different size are dropped. The entry
for `key` is also dropped, because it becomes the entry of the visible scene. Returns that entry,
when there was one. -/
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

/-- The visible frame and its map for `key`. It is made in these steps:

* The port comes from the visible scene, else from a parked scene (`park`). Else it is built.
* When the key of the value probe did not change (only colors changed), the previous map of the
  scene is kept. Else the value probe is decoded again. The owner column is then merged again when
  the owner key and the shape did not change.
* With `defer`, the decode is left to the map job (`runMap`). The map is pending, and empty, until
  the job answers.

The measured pairs and their scores are those of the visible cache, because they are of each scene.
The flag tells if the frame changed in more than its colors (a different scene, size or rendition,
or a map decoded again). -/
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

/-- The size that the visible scene is laid out at. In the GUI with pixel chrome, it is the points
of the preview with the other geometry of the window (with the cell metrics). It is in focus,
because a scene is frozen. In the terminal, it is the cells of the preview. In other cases, and when
the preview is hidden, the size is zero. -/
def previewSize (s : State) (l : Layout := layout s) : Size :=
  let rg := s.themeRegions l
  match s.frontEnd, s.pxGeom, ThemeEditor.previewPt? s l with
  | .gui, some g, some p => .px { g with winW := p.w, winH := p.h, focused := true }
  | .gui, _, _ => .cells 0 0
  | _, _, _ => .cells rg.preview.w rg.preview.h

/-- The second preview of the Pair view, for the designer state `te` of `s`. The key of the visible
scene of `te` is `key`. The second preview is the scene themed with the other mode of the recipe
(`ThemeEditor.otherSpec`). That mode is derived again only where the recipe changed for it. The same
port draws it, so it has the same size. Then it is resolved with the palette of the other mode
itself, and the terminal keeps its colors.

The preview is kept when its key did not change. There is none without the Pair view, its region,
the recipe or the port. -/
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

/-- The step of the preview. It does nothing unless the active tab is the theme designer. Else it
does these tasks:

* refresh the visible frame when its key is stale;
* draw the reach of the selection when it changed;
* score the measured pairs again after a color edit;
* issue the owner job and the pair job when their keys are stale and no job for the same keys runs.

In a live resize (`live`: that of the GUI, where no command runs), it only draws the visible frame
again, at its new size. -/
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

/-- `AppMsg.themeOwner`: merges the owner column into the visible map when its owner key, scene and
shape are those of the cache. Else it drops the column. -/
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

/-- The work of the map job: the scene built for `fe` at `size`, drawn under `sp` and under its
value probe. It is decoded (`Paint.decode`), with the shape digest of the real frame. -/
def runMap (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp : ThemeSpec)
    (m : UiMetrics) : Paint.SlotMap × UInt64 :=
  let p := portOf scene size fe m
  let frame := p.frame sp
  let (vsp, vb) := Paint.valueProbe sp
  let mp := match Paint.decode frame (p.frame vsp) vb (p.pal sp) (p.pal vsp) p.placement with
    | .ok mp => mp
    | .error _ => default
  (mp, Paint.shapeDigest frame)

/-- `AppMsg.themeMap`: the decoded map of the visible scene and the shape digest of its frame. They
are taken when the visible cache still waits for the map it was made for (`mapDigest`). The owner
column is merged again when it was made for the same owner key and shape. Else the map is dropped,
and the next step asks again. -/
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

/-- The work of the reach job: the scene built for `fe` at `size`, drawn under `sp` and under
`nudged`. `nudged` is `sp` with the channels of the reach nudged (`reachChannels`). The result is
the merged boxes of what is different (`reachOf`). -/
def runReach (scene : Scene.Id) (size : Size) (fe : ThemeSlot.FrontEnd) (sp nudged : ThemeSpec)
    (m : UiMetrics) : Array Paint.Box :=
  let p := portOf scene size fe m
  match Paint.diffBoxes (p.frame sp) (p.frame nudged) (p.pal sp) (p.pal nudged) p.placement with
  | .ok bs => bs
  | .error _ => #[]

/-- `AppMsg.themeReach`: keeps the reach of the selection when it was made for what the visible
cache must have now (`key`, `ReachKey.digest`). Else it drops the reach, and the next step asks
again.
-/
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

/-- `AppMsg.themePairs`: keeps the measured pairs when their keys are those of the edited theme.
Else it drops them, because the theme changed when the job ran, and the next step issues a new job.
-/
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
