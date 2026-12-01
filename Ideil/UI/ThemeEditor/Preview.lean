/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Pages

/-!
# The theme designer's preview

The preview shows a built-in scene, drawn by the code of the app itself from the cache
(`ThemePreview.Cache`). `ThemePreview.kick` fills the cache, never the designer.

- **GUI with pixel chrome**: the scene that the pipeline of the app composes (`render` and
  `PxFrame.screen`) at the size of the preview in points. It is resolved with the palette of the
  scene itself, and embedded in the window frame (`Draw.designerEmbed`). This module leaves the
  cells of the preview empty, and the embed writes the cells of the scene there. The pointer works
  by scene point (`SlotMap.at?`).
- **Terminal and the GUI drawn in cells**: the cells of the scene are copied into the preview
  region. Their colors relative to the palette are kept. Thus the palette of the terminal itself
  draws them. Where the selection paints (its reach, `Cache.reach`), the cells are underlined, which
  changes no color that is judged. The pointer works by scene cell (`SlotMap.atCell?`).
- **At a reduced color depth** (`q`, all front ends): the terminal rendition of the scene at that
  depth (`ThemeEditorState.depthFrame?`) in cells. Its caption is "as a 256-colour terminal shows
  it". In the GUI with pixel chrome, nothing is embedded then, and the preview takes no pointer. Its
  map is that of the composed scene, in points.

The probe line names what paints the element under the probe:

* its owner (the slot whose edit takes it over);
* the value drawn, when the value of a different slot is drawn there ("token.ident · follows
  editor.text");
* the surface under it;
* the ratio with its target.

A reversed element says so, and a known site names itself. Until the owner job answered, the probe
line names the drawn value ("drawn as editor.text").

A click selects the owner of the foreground when the element has one, else the owner of the
background. Before the owner column is merged, it selects the slot whose value is drawn.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Term ThemePreview

/-- The preview's cache on the active tab. -/
def cache? (s : State) : Option Cache := s.cur.themeEd.preview

/-- A slot channel's name: the slot's key, with `bg` for the background. -/
def chName (k : ThemeSlot) (ch : Paint.Channel) : String :=
  if ch == .fg then k.key else s!"{k.key} bg"

/-- What a drawn value is, in words. -/
def sourceText : Paint.Source → String
  | .slot k ch => chName k ch
  | .viaDefault k ch => s!"the default colour ({chName k ch})"
  | .ansi n => s!"ANSI colour {n}"
  | .termDefault => "terminal default"
  | .termAnsi n => s!"terminal colour {n}"
  | .derived site => site.label
  | .fixed _ => Paint.KnownSite.constant.label

/-- The slot channel whose value a drawn value is, if a slot's. -/
def drawnSlot? : Paint.Source → Option (ThemeSlot × Paint.Channel)
  | .slot k ch | .viaDefault k ch => some (k, ch)
  | _ => none

/-- A paint in words: the owner, then the value drawn when it is another slot's. -/
def paintText (p : Paint.Paint) : String :=
  match p.owner with
  | .slot k ch =>
    match drawnSlot? p.drawn with
    | some (k', ch') => if k' == k && ch' == ch then chName k ch
        else s!"{chName k ch} · follows {chName k' ch'}"
    | none => s!"{chName k ch} · {sourceText p.drawn}"
  | .site st => st.label
  | .pending => s!"drawn as {sourceText p.drawn}"
  | .none => sourceText p.drawn

/-- The selection that a click on mark `mk` makes: the owner of the foreground when it has one. Else
it is that of the background (`bgSide`: that of the background). Before the owner column is merged,
it is the slot whose value is drawn. Known sites and constants select nothing. -/
def pick? (mk : Paint.Mark) (bgSide : Bool := false) : Option Selection :=
  let choose (p : Paint.Paint) : Option Selection :=
    match p.owner with
    | .slot k ch => some (.slot k ch)
    | .pending => (drawnSlot? p.drawn).map fun (k, ch) => .slot k ch
    | _ => none
  if bgSide then choose mk.bg else (mk.fg?.bind choose).orElse fun _ => choose mk.bg

/-- A place in the map `m` where a click names slot channel `k`/`ch`, and if it takes `b` (the
background under a glyph). The map is in points with tiles (`inPoints`), else in cells. The places
are those that the channel owns: first the centers of their boxes, then each point of them on a
2-point grid (each cell). The value is `none` when no element of the scene is of the channel. -/
def clickPlace? (m : Paint.SlotMap) (inPoints : Bool) (k : ThemeSlot) (ch : Paint.Channel) :
    Option ((Nat × Nat) × Bool) := Id.run do
  let want : Selection := .slot k ch
  let bs := m.regions k ch
  let step := if inPoints then 2 else 1
  let mut places := bs.map (·.centre)
  for b in bs do
    for i in [0:(b.h + step - 1) / step] do
      for j in [0:(b.w + step - 1) / step] do
        if places.size < 4000 then places := places.push (b.x + j * step, b.y + i * step)
  for (x, y) in places do
    let mk? := if inPoints then m.at? x y else m.atCell? x y
    if let some mk := mk? then
      if pick? mk false == some want then return some ((x, y), false)
      if pick? mk true == some want then return some ((x, y), true)
  return none

/-- The cell rectangle `r` in window points. It goes from the corner of its first cell to that of
its last cell, plus the whole points of one cell. Thus each point of it stands for one of its cells.
-/
def rectPt (px : PxLayout) (r : Rect) : PxRect :=
  let (x, y) := px.cellPt px.tiles r.x r.y
  if r.w == 0 || r.h == 0 then ⟨x, y, 0, 0⟩ else
  let (x1, y1) := px.cellPt px.tiles (r.x + r.w - 1) (r.y + r.h - 1)
  ⟨x, y, x1 + px.geom.cellW / 100 - min (x1 + px.geom.cellW / 100) x,
    y1 + px.geom.cellH / 100 - min (y1 + px.geom.cellH / 100) y⟩

/-- The rectangle of the preview in window points with pixel chrome (`none` without it, or when the
preview is hidden). It is the points that its cells cover, the size that the scene is composed at.
-/
def previewPt? (s : State) (l : Layout := layout s) : Option PxRect := do
  let px ← l.px
  let rg := s.themeRegions l
  if rg.preview.isEmpty then none
  return rectPt px rg.preview

/-- The visible scene's cell under host cell (`col`, `row`), when the preview shows it there. -/
def sceneCell? (s : State) (col row : Nat) (l : Layout := layout s) : Option (Nat × Nat) := do
  let rg := s.themeRegions l
  if !rg.preview.contains col row then none
  let c ← cache? s
  let x := col - rg.preview.x
  let y := row - rg.preview.y
  if x < c.frame.cols && y < c.frame.rows then some (x, y) else none

/-- The place of the visible scene under a pointer at host cell (`col`, `row`) and window point
`pt?`. With the scene composed in points, it is the point less the origin of the preview. Else it is
the scene cell (`sceneCell?`). -/
def previewAt? (s : State) (col row : Nat) (pt? : Option (Nat × Nat))
    (l : Layout := layout s) : Option (Nat × Nat) := do
  let c ← cache? s
  if !c.inPoints then sceneCell? s col row l else
  if s.cur.themeEd.depthCaps?.isSome then none
  let (x, y) ← pt?
  let p ← previewPt? s l
  if p.x ≤ x && x < p.x + p.w && p.y ≤ y && y < p.y + p.h then some (x - p.x, y - p.y) else none

/-- What paints place (`x`, `y`) of the visible scene (a point of the composed scene, else a
cell). -/
def markAt? (s : State) (x y : Nat) : Option Paint.Mark :=
  (cache? s).bind fun c => if c.inPoints then c.map.at? x y else c.map.atCell? x y

/-- The cell of the visible scene's frame under place (`x`, `y`) when the cell itself paints there
(not an op over or under it). -/
def cellUnder? (c : Cache) (x y : Nat) : Option (Nat × Nat) :=
  if !c.inPoints then
    if x < c.frame.cols && y < c.frame.rows then some (x, y) else none
  else
    (c.map.cellAt? x y).filter fun (cc, rr) => c.map.at? x y == c.map.atCell? cc rr

/-- The palette that the visible rendition uses to resolve. It is that of the GUI for the composed
scene and for the GUI drawn in cells. It is none for the rendition of the terminal, which never
resolves. -/
def renditionPal (s : State) : Array UInt32 :=
  if s.frontEnd == .terminal then #[] else ThemePalette.ofTheme s.theme

/-- A mark's ink on its surface as a pair. -/
def markPair? (s : State) (mk : Paint.Mark) : Option Paint.Pair := do
  let fg ← mk.fg?
  return { fg, bg := mk.bg, role := mk.role, scene := s.cur.themeEd.scene, place := ⟨0, 0, 0, 0⟩,
           where_ := "", count := 1 }

/-- The ratio of a mark's ink on its surface under the edited theme (`none`: not measurable). -/
def markRatio? (s : State) (mk : Paint.Mark) : Option Float := do
  (← markPair? s mk).ratio s.themeSpec (renditionPal s) (renditionTerm s)

/-- The text of the probe line for scene cell (`x`, `y`): what paints it, the surface, the ratio and
its target. `b` (`probeBg`) describes the background. -/
def probeText (s : State) (x y : Nat) : String :=
  match cache? s, markAt? s x y with
  | some c, some mk =>
    let reversed := (cellUnder? c x y).any fun (cc, rr) => (c.frame.get rr cc).style.reverse
    let te := s.cur.themeEd
    let names := (te.port.map (·.regions)).getD #[]
    let region := ((names.reverse.find? (·.1.contains x y)).map (·.2)).getD "preview"
    if te.probeBg || mk.fg?.isNone then
      let rev := if reversed then " · reversed, paints the bar" else ""
      s!"{paintText mk.bg}{rev} · {region}"
    else
      let fg := mk.fg?.getD mk.bg
      let on := s!" · on {paintText mk.bg}"
      let rev := if reversed then " · reversed" else ""
      let viaTerm := (markPair? s mk).any fun p =>
        p.termMeasured s.themeSpec (renditionPal s) (renditionTerm s)
      let r := match markRatio? s mk with
        | some r =>
          let t := mk.role.target s.contrastHigh
          s!" · {verdict r t} target {ratioText t}" ++
            (if viaTerm then s!" · {termMark}" else "")
        | none => " · not measurable"
      s!"{paintText fg}{rev}{on}{r} · {region}"
  | _, _ => ""

/-- The cells of the preview copied into `scr` at the preview region, with the reach underlined.
With the scene composed in points, the region is left empty (the window frame embeds the scene
there). -/
def drawPreview (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let r := rg.preview
  if r.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  match cache? s with
  | none =>
    for i in [0:r.h] do scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.editor }
    scr := scr.putStr r.y r.x "…" th.dim r.w
    return scr
  | some c =>
    -- at a reduced colour depth, the scene's terminal rendition at that depth (in every front end)
    let depth := match s.cur.themeEd.depthCaps?, s.cur.themeEd.depthFrame? with
      | some _, some (_, f) => some f
      | _, _ => none
    if c.inPoints && depth.isNone then
      for i in [0:r.h] do scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.editor }
      return scr
    let fr := depth.getD c.frame
    let w := min fr.cols r.w
    let h := min fr.rows r.h
    -- the reach as a grid of underlined cells
    let mut under : Array Bool := Array.replicate (w * h) false
    -- (the reach of the composed scene is in points: not on the cells of the depth view)
    if let (some (_, bs), false) := (c.reach, c.inPoints) then
      for b in bs do
        for y in [b.y:min (b.y + b.h) h] do
          for x in [b.x:min (b.x + b.w) w] do
            under := under.set! (y * w + x) true
    for i in [0:r.h] do scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.editor }
    for y in [0:h] do
      for x in [0:w] do
        let cell := fr.get y x
        let cell := if under.getD (y * w + x) false then
          { cell with style := { cell.style with underline := true } } else cell
        scr := scr.set (r.y + y) (r.x + x) cell
    return scr

/-- The caption that the probe line starts with at a reduced color depth (`q`): "as a 256-colour
terminal shows it". -/
def caption (s : State) : String :=
  match s.cur.themeEd.depthCaps? with
  | some c => s!"as a {if c.has256 then "256" else "16"}-colour terminal shows it · "
  | none => ""

/-- The mode's name as the designer shows it. -/
def modeName (m : ThemeRules.ThemeMode) : String := if m == .light then "Light" else "Dark"

/-- The second preview of the Pair view, copied into `scr` at its region (the scene of the other
mode). Its cells are resolved with the palette of that mode, except in the terminal, whose palette
draws them. With the scene composed in points, the region is left empty for the second embed of the
window frame. It shows `…` until the recipe and the scene are ready. -/
def drawOther (scr : Screen) (s : State) (rg : Regions) : Screen := Id.run do
  let r := rg.other
  if r.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  -- the column between the two previews, and the region itself
  if r.x > 0 then
    for i in [0:r.h] do scr := scr.fill (r.y + i) (r.x - 1) 1 { ch := ' ', style := th.editor }
  for i in [0:r.h] do scr := scr.fill (r.y + i) r.x r.w { ch := ' ', style := th.editor }
  match s.cur.themeEd.other?, cache? s with
  | some o, some c =>
    if c.inPoints then return scr
    let fr := o.shown
    for y in [0:min fr.rows r.h] do
      for x in [0:min fr.cols r.w] do
        scr := scr.set (r.y + y) (r.x + x) (fr.get y x)
    return scr
  | _, _ => return scr.putStr r.y r.x "…" th.dim r.w

/-- The probe line's text: the probed element, else the selection and what to do. -/
def probeLine (s : State) : String :=
  let te := s.cur.themeEd
  let body := match te.probe? with
    | some (x, y) => probeText s x y
    | none => ""
  caption s ++ (if body.isEmpty then
    s!"{te.sel.name} · click the preview, or step with t, to see what paints it" else body)

end ThemeEditor

end Ideil.UI
