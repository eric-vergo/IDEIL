/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Pages

/-!
# The theme designer's preview

The preview copies the visible scene's cells from the cache (`ThemePreview.Cache.frame`, drawn by
the app's own `render` from a built-in scene, never by the designer) into the preview region, with
their palette-relative colours kept, so the terminal's own palette draws them. At a reduced colour
depth (`q`) it copies the scene's terminal rendition at that depth instead
(`ThemeEditorState.depthFrame?`), captioned "as a 256-colour terminal shows it". Where the selection
paints (its reach, `Cache.reach`) the cells are underlined, which changes no colour being judged.
In the GUI the preview shows this cell rendition until the GUI compositor lands, and the probe line
says so.

Pointing is by scene cell (`SlotMap.atCell?`). The probe line names what paints the element under
the probe: its owner (the slot whose edit takes it over), the value drawn when another slot's
value is drawn there ("token.ident · follows editor.text"), the surface under it and the ratio
with its target; a reversed element says so, and a known site names itself. Until the owner job
has answered, it names the drawn value ("drawn as editor.text").

A click selects the owner of the foreground when the element has one, otherwise the owner of the
background; before the owner column is merged, the slot whose value is drawn.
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

/-- The selection a click on mark `mk` makes: the owner of the foreground when it has one, else of
the background (`bgSide`: the background's). Before the owner column is merged, the slot whose
value is drawn. Known sites and constants select nothing. -/
def pick? (mk : Paint.Mark) (bgSide : Bool := false) : Option Selection :=
  let choose (p : Paint.Paint) : Option Selection :=
    match p.owner with
    | .slot k ch => some (.slot k ch)
    | .pending => (drawnSlot? p.drawn).map fun (k, ch) => .slot k ch
    | _ => none
  if bgSide then choose mk.bg else (mk.fg?.bind choose).orElse fun _ => choose mk.bg

/-- The visible scene's cell under host cell (`col`, `row`), when the preview shows it there. -/
def sceneCell? (s : State) (col row : Nat) (l : Layout := layout s) : Option (Nat × Nat) := do
  let rg := s.themeRegions l
  if !rg.preview.contains col row then none
  let c ← cache? s
  let x := col - rg.preview.x
  let y := row - rg.preview.y
  if x < c.frame.cols && y < c.frame.rows then some (x, y) else none

/-- What paints scene cell (`x`, `y`) of the visible scene. -/
def markAt? (s : State) (x y : Nat) : Option Paint.Mark := (cache? s).bind (·.map.atCell? x y)

/-- The palette the visible rendition resolves with (empty for the terminal's). -/
def renditionPal (s : State) : Array UInt32 :=
  if s.frontEnd == .guiCells then ThemePalette.ofTheme s.theme else #[]

/-- The ratio of a mark's ink on its surface under the edited theme (`none`: not measurable). -/
def markRatio? (s : State) (mk : Paint.Mark) : Option Float := do
  let fg ← mk.fg?
  let p : Paint.Pair :=
    { fg, bg := mk.bg, role := mk.role, scene := s.cur.themeEd.scene, place := ⟨0, 0, 0, 0⟩,
      where_ := "", count := 1 }
  p.ratio s.themeSpec (renditionPal s)

/-- The probe line's text for scene cell (`x`, `y`): what paints it, the surface, the ratio and
its target; `b` (`probeBg`) describes the background. -/
def probeText (s : State) (x y : Nat) : String :=
  match cache? s, markAt? s x y with
  | some c, some mk =>
    let cell := c.frame.get y x
    let reversed := cell.style.reverse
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
      let r := match markRatio? s mk with
        | some r => s!" · {verdict r mk.role.target} target {ratioText mk.role.target}"
        | none => " · not measurable"
      s!"{paintText fg}{rev}{on}{r} · {region}"
  | _, _ => ""

/-- The caption the probe line starts with: at a reduced colour depth (`q`) "as a 256-colour
terminal shows it"; in the GUI, which shows the terminal's cells of the scene until the compositor
lands, "terminal rendition". -/
def caption (s : State) : String :=
  match s.cur.themeEd.depthCaps? with
  | some c => s!"as a {if c.has256 then "256" else "16"}-colour terminal shows it · "
  | none => if s.frontEnd == .gui then "terminal rendition · " else ""

/-- The preview's cells copied into `scr` at the preview region, the reach underlined. -/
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
    -- at a reduced colour depth, the scene's terminal rendition at that depth (same shape)
    let fr := match s.cur.themeEd.depthCaps?, s.cur.themeEd.depthFrame? with
      | some _, some (_, f) =>
        if f.cols == c.frame.cols && f.rows == c.frame.rows then f else c.frame
      | _, _ => c.frame
    let w := min fr.cols r.w
    let h := min fr.rows r.h
    -- the reach as a grid of underlined cells
    let mut under : Array Bool := Array.replicate (w * h) false
    if let some (_, bs) := c.reach then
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

/-- The probe line's text: the probed element, else the selection and what to do. -/
def probeLine (s : State) : String :=
  let te := s.cur.themeEd
  let body := match te.probe? with
    | some (x, y) => probeText s x y
    | none => ""
  let body := if body.isEmpty then
      s!"{te.sel.name} · click the preview, or step with t, to see what paints it" else body
  caption s ++ body

end ThemeEditor

end Ideil.UI
