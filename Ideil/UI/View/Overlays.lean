/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunNav

/-!
# Overlays

The cell painters of what is drawn over the panes:

* the find bar (`drawFind`, through the view model of the find bar);
* the box of the key reference (`helpRect?`);
* the dialog (`drawDialog`);
* the popups anchored in the text (`drawHover`, `drawCompletion`, `drawNavPopups`);
* the context menu (`drawContextMenu`, `contextMenuRect`, and `clipDecos`, which cuts the lines of
  the panes under its box).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

open Ideil.Core.Text (padLeft oneLine)

/-- The find bar above the message line, and its cursor when it has the focus. -/
def drawFind (scr : Screen) (s : State) (l : Layout) : Screen × Option (Nat × Nat) :=
  match VM.Find.compute s with
  | some vm => let (scr, c, _) := CellFind.cells scr vm l.find s.theme; (scr, c)
  | none => (scr, none)

/-- The box of the key reference (with the status bar kept visible). It is `none` when the reference
is closed. -/
def helpRect? (s : State) : Option Rect :=
  (VM.Help.compute s).map (CellHelp.rect · s.cols s.rows)

/-- The shared dialog (`Overlay.prompt`), centered (`Dialog.rect`). In the GUI, the frame cells are
blank and `decorations` draws the rounded outline. -/
def drawDialog (scr : Screen) (s : State) (d : Dialog) : Screen :=
  let d := if s.isGui then d else d.offered s.cols s.rows
  d.draw scr (d.rect s.cols s.rows) s.theme s.isGui

/-! ### Hover box and completion popup (`Ideil/UI/Hover.lean`, `Ideil/UI/Completion.lean`)

`cellOf`, `hoverRect` and `completionRect` are in `Ideil/UI/RunNav.lean`, because the mouse code
uses them.
-/

/-- The hover box. The signature rows are bold, and the docstring rows have the Markdown style. The
`Go to Definition` link row is last. `h.scroll` rows are scrolled. -/
def drawHover (scr : Screen) (s : State) (l : Layout) (h : HoverState) : Screen := Id.run do
  let rc := hoverRect s l h
  if rc.isEmpty then return scr
  let th := s.theme
  -- the docstring rows styled by `Markdown.render` (code spans, bold, links) where
  -- a rich row has the same text as the plain one (else, e.g. the `…` row, the plain row)
  let w := rc.w - min rc.w 2
  let rich := if h.doc.isEmpty then {} else Infoview.layoutLines (Markdown.render h.doc w th) w
  let richText := Infoview.rowStrings rich.rows
  let mut scr := scr
  let vis := h.visible  -- the wheel's window into `all`
  let textRows := rc.h - (if h.hasLink then min rc.h 1 else 0)
  for i in [0:textRows] do
    let k := i + h.scroll  -- the row's index in `all` (the signature rows are its first ones)
    let st : Style := if k < h.sigRows then { th.popup with bold := true } else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := th.popup }
    let plain := vis.getD i ""
    match (if k < h.sigRows then none else (rich.rows[k - h.sigRows]?).filter fun _ =>
        richText[k - h.sigRows]? == some plain) with
    | some row =>
      for x in [0:min row.size (rc.w - min rc.w 1)] do
        let c := row[x]!
        let cs := c.style
        scr := scr.set (rc.y + i) (rc.x + 1 + x) { c with style := { cs with
          fg := if cs.fg == .default then th.popup.fg else cs.fg
          bg := if cs.bg == .default then th.popup.bg else cs.bg } }
    | none => scr := scr.putStr (rc.y + i) (rc.x + 1) plain st (rc.w - 1)
  -- the `Go to Definition` link row (a hand in the GUI; a click runs it)
  if h.hasLink && textRows < rc.h then
    scr := scr.fill (rc.y + textRows) rc.x rc.w { ch := ' ', style := th.popup }
    scr :=
      scr.putStr (rc.y + textRows) (rc.x + 1) HoverState.linkText
        { th.accent with bg := th.popup.bg, underline := true } (rc.w - 1)
  return scr

/-- The completion popup: one row for each item from `c.scroll`, with the selected row in
`popupSel`. The label is in the color of the popup, and the rest of the row (the detail) is dim. -/
def drawCompletion (scr : Screen) (s : State) (l : Layout) (c : CompletionState) : Screen :=
  Id.run do
  let rc := completionRect s l c
  if rc.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  let texts := c.rowTexts rc.w
  for i in [0:rc.h] do
    let isSel := c.scroll + i == c.sel
    let st := if isSel then th.popupSel else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
    let (t, n) := texts.getD i ("", 0)
    let label := String.ofList (t.toList.take n)
    let rest := String.ofList (t.toList.drop n)
    scr := scr.putStr (rc.y + i) (rc.x + 1) label st (rc.w - 1)
    let dst : Style := if isSel then st else { th.popup with fg := th.dim.fg }
    scr := scr.putStr (rc.y + i) (rc.x + 1 + n) rest dst (rc.w - 1 - min (rc.w - 1) n)
  return scr

/-! ### The context menu (`Ideil/UI/ContextMenu.lean`, `Ideil/UI/RunMenu.lean`) -/

/-- The context menu's box, clipped to the screen. -/
def contextMenuRect (s : State) (m : ContextMenu) : Rect :=
  let r := m.rect
  if r.x ≥ s.cols || r.y ≥ s.rows then {} else
  ⟨r.x, r.y, min r.w (s.cols - r.x), min (min r.h m.items.size) (s.rows - r.y)⟩

/-- The context menu, in the style of the completion popup. It has `popup` rows, with the selected
row in `popupSel`, the title on the left and the key dim on the right. A submenu is over its parent.
-/
partial def drawContextMenu (scr : Screen) (s : State) (m : ContextMenu) : Screen := Id.run do
  -- a submenu's parent level first (its row selected), then the submenu over it
  let scr := match m.toParent? with
    | some p => drawContextMenu scr s p
    | none => scr
  let rc := contextMenuRect s m
  if rc.isEmpty then return scr
  let th := s.theme
  let mut scr := scr
  -- a menu taller than its box scrolls: its first and last row are the `▲` / `▼`
  -- indicators (dim when nothing is that way), the rows between show `scroll` onwards
  let ov := m.overflow
  for i in [0:rc.h] do
    if ov && (i == 0 || i + 1 == rc.h) then
      let down := i != 0
      let on := if down then m.canScrollDown else m.canScrollUp
      let st : Style := if on then th.popup else { th.popup with fg := th.dim.fg }
      scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
      let t := if down then s!"▼ {m.items.size - m.scroll - m.bodyRows} more" else
        s!"▲ {m.scroll} more"
      let t := if on then t else (if down then "▼" else "▲")
      scr := scr.putStr (rc.y + i) (rc.x + 1) t st (rc.w - min rc.w 1)
      continue
    let k := if ov then m.scroll + i - 1 else i
    let it := m.items.getD k default
    let st := if k == m.sel then th.popupSel else th.popup
    scr := scr.fill (rc.y + i) rc.x rc.w { ch := ' ', style := st }
    scr := scr.putStr (rc.y + i) (rc.x + 1) it.title st (rc.w - min rc.w 1)
    let kw := listWidth it.keys.toList
    if kw > 0 && kw + 2 ≤ rc.w then
      let dst : Style := if k == m.sel then st else { th.popup with fg := th.dim.fg }
      scr := scr.putStr (rc.y + i) (rc.x + rc.w - 1 - kw) it.keys dst kw
  return scr

/-- The GUI: the pane decorations with the parts under the box `r` cut out. Else a line over a menu,
dialog or popup crosses its rows. The caller adds the rounded outline of the box. -/
def clipDecos (ds : Array Deco) (r : Rect) : Array Deco :=
  ds.foldl (init := #[]) fun out d =>
    match d with
    | .hline row col len e c t =>
      if row < r.y || row ≥ r.y + r.h || col + len ≤ r.x || col ≥ r.x + r.w then out.push d else
      let out := if col < r.x then out.push (.hline row col (r.x - col) e c t) else out
      if col + len > r.x + r.w then
        out.push (.hline row (r.x + r.w) (col + len - r.x - r.w) e c t) else out
    | .vline col row len e c t =>
      if col < r.x || col ≥ r.x + r.w || row + len ≤ r.y || row ≥ r.y + r.h then out.push d else
      let out := if row < r.y then out.push (.vline col row (r.y - row) e c t) else out
      if row + len > r.y + r.h then
        out.push (.vline col (r.y + r.h) (row + len - r.y - r.h) e c t) else out
    | .box x y w h .. | .boxFill x y w h .. =>
      if x + w ≤ r.x || x ≥ r.x + r.w || y + h ≤ r.y || y ≥ r.y + r.h then out.push d else out

/-- The editor's popups, hover under completion. -/
def drawNavPopups (scr : Screen) (s : State) (l : Layout) : Screen :=
  -- with pixel chrome `PxHover` draws them
  if s.pxGeom.isSome then scr else
  let scr := match s.hover? with | some h => drawHover scr s l h | none => scr
  match s.completion? with | some c => drawCompletion scr s l c | none => scr

end Ideil.UI
