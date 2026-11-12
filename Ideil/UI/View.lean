/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scrollbar
import Ideil.UI.View.StatusBar
import Ideil.UI.View.Editor
import Ideil.UI.View.Bars
import Ideil.UI.View.Panes
import Ideil.UI.View.Overlays

/-!
# View

`render` draws the state into a fresh `Screen`, every pane in the rectangle `layout s` gives
it (`Ideil.UI.Layout`), every style from `s.theme`:

```
| sidebar | gutter(5) | marker(1) | text ...          | goals pane (40, F9) |
|         |-- build panel ---------------------------------------------------- |
| message line (diagnostic on cursor line, or transient message)               |
| status bar                                                                    |
```

Then the overlays: the key reference (`Mode.help`), a quick pick, a prompt or a popup.

## Modules

The cell painters live in the parts this module imports (importing it imports them all; every
name stays in the namespace `Ideil.UI`):

* `View/StatusBar.lean`: the status bar's text and drawing, the message line.
* `View/Editor.lean`: the editor area per tab kind (text rows, math rows, diff, image, Markdown).
* `View/Bars.lean`: the tab bar, the breadcrumbs, the command bar.
* `View/Panes.lean`: the infoview, the side bar, the bottom panel, the split editor.
* `View/Overlays.lean`: the find bar, dialogs, popups, hover, completion, the context menu.

This module composes them: `renderCells` paints every pane and overlay in order, `decorations`
gives the GUI's lines in points (`tabDecos` for one tab bar), and `render` returns the screen
with both.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

open Ideil.Core.Text (padLeft oneLine)

/-- WP3-U1: the tab bar `r`'s lines: its bottom line split around the active tab, which is lifted
(a box with rounded top corners and an accent line on top). Round 4 C4: factored out of
`decorations` so the split editor's other group gets its own. -/
def tabDecos (s : State) (r : Rect) : Array Deco := Id.run do
  let th := s.theme
  let mut out : Array Deco := #[]
  if !r.isEmpty then
    let (_, more, items) := s.tabBarItems r.w
    -- F-1 (QA6-119): the `›` marker's cell is outside the active tab's box
    let edge := r.x + r.w - (if more then 1 else 0)
    let act := (items.find? (·.1 == s.active)).map fun (_, dx, label) =>
      let x := r.x + dx
      (x, min (Ideil.Term.listWidth label.toList) (edge - min edge x))
    match act with
    | some (x, w) =>
      if x > r.x then out := out.push (.hline r.y r.x (x - r.x) .bottom th.borderLine)
      if x + w < r.x + r.w then out := out.push (.hline r.y (x + w) (r.x + r.w - x - w) .bottom th.borderLine)
      if w > 0 then
        out := out.push (.box x r.y w r.h th.borderLine th.radiusPx .top)
        out := out.push (.hline r.y x w .top th.tabUnderline)
    | none => out := out.push (.hline r.y r.x r.w .bottom th.borderLine)
  return out

/-- WP3-U1: the GUI's decorations for `l` (the terminal gets none): the sidebar's and the
infoview's border lines, the tab bar's bottom line split around the active tab, which is lifted
(a box with rounded top corners and an accent line on top), the panel's and the find bar's top
edges. None under the help box or a modal overlay (prompt, popup, quick pick); the hover box
and the completion popup stay inside the text area, which no line crosses. -/
def decorations (s : State) (l : Layout) : Array Deco := Id.run do
  -- the help box and the modal overlays are drawn in cells over the panes: no lines through them
  -- WP3-U2: the context menu is a box over the panes (their lines cut out under it)
  let menu? := match s.overlay with | some (.contextMenu m) => some m | _ => none
  -- WP3-U9: the quick pick is a box over the panes too (rounded outline, lines cut out under it)
  let pick? := match s.overlay with | some (.quickPick q) => some q | _ => none
  let dialog? := s.dialog?  -- M1: the dialog is a rounded box over the panes too
  -- F (QA6-111): the key reference keeps the pane lines (clipped under its rounded box)
  if !s.isGui || l.tooSmall || (s.overlay.isSome && menu?.isNone && pick?.isNone && dialog?.isNone) then return #[]
  let th := s.theme
  let mut out : Array Deco := #[]
  -- WP3-U9: the border being dragged is a thick accent line
  let line (d : Drag) : Color × Bool := if s.drag == some d then (th.accent.fg, true) else (th.borderLine, false)
  -- round 5 V3: with pixel chrome the side bar is a card (`PxSide`, the sashes `PxFrame`)
  if !l.sidebar.isEmpty && s.pxGeom.isNone then
    let (c, t) := line .sidebarBorder
    out := out.push (.vline (l.sidebar.x + l.sidebar.w - 1) l.sidebar.y l.sidebar.h .right c t)
  if !l.infoview.isEmpty then
    let (c, t) := line .infoBorder
    out := out.push (.vline l.infoview.x l.infoview.y l.infoview.h .left c t)
  -- round 5 V3: with pixel chrome the tab strips are `PxTabs`'
  let px := s.pxGeom.isSome
  if !px then out := out ++ tabDecos s l.tabBar
  -- round 4 C4: the other group's tab bar, the border between the groups (thick accent while
  -- dragged), a dragged tab's drop target (a thick accent line on that tab bar)
  if !l.splitBorder.isEmpty then
    let s2 := s.inactiveLook
    if !px then out := out ++ tabDecos s2 (layout s2).tabBar
    let (c, t) := line .splitBorder
    out := out.push (.vline l.splitBorder.x l.splitBorder.y l.splitBorder.h .left c t)
  if s.splitDropHover then
    let r := if l.tabBar2.isEmpty then l.tabBar else l.tabBar2
    if !r.isEmpty then out := out.push (.hline r.y r.x r.w .bottom th.accent.fg true)
  if !l.panel.isEmpty && !px then  -- round 5 V3: the panel card and `PxPanel` in pixels
    let (c, t) := if s.drag == some .panelHeader then (th.accent.fg, true) else (th.panelEdge, false)
    out := out.push (.hline l.panel.y l.panel.x l.panel.w .top c t)
    -- WP3-U8: the active panel tab underlined in accent
    if s.prefs.chrome.panelButtons then
      if let some (_, _, a, z) := (s.panel.tabLabels s.build s.problems.size).find? (·.1 == s.panel.tab) then
        out := out.push (.hline l.panel.y (l.panel.x + a) (z - a) .bottom th.accent.fg)
  if !l.find.isEmpty && !px then  -- round 5 V3: `PxFind`
    out := out.push (.hline l.find.y l.find.x l.find.w .top th.findEdge)
  -- WP3-U9: rounded outlines: the command bar's centre box, the hover box, the completion popup
  let b := l.barBox
  if !b.isEmpty && pick?.isNone && !px then out := out.push (.box b.x b.y b.w b.h th.borderLine th.radiusPx .all)
  if s.overlay.isNone && !px then  -- round 5 V5: `PxHover` in pixels
    if let some h := s.hover? then
      let r := hoverRect s l h
      -- E2b: a goal-term hover can cross the infoview border: clip the pane lines under it
      if !r.isEmpty then
        out := (if h.infoAt?.isSome then clipDecos out r else out).push
          (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
    if let some c := s.completion? then
      let r := completionRect s l c
      if !r.isEmpty then out := out.push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some q := pick?.filter (fun _ => !px) then
    let r := quickPickRect s l q
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some d := dialog?.filter (fun _ => !px) then  -- M1
    let r := d.rect s.cols s.rows
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  out := out ++ ThemeEditor.decos s l  -- WP3-U10b: the colour picker's outline
  out := out ++ RunMarkdown.decos s l  -- round 4 C2: lines under the preview's H1 / H2
  if !px then out := out ++ s.scrollbarDecosView  -- round 4 M2: the scrollbar thumbs (V3: `PxScroll`)
  -- F (QA6-111): the key reference's rounded outline over the pane lines
  if let some r := (helpRect? s).filter (fun _ => s.isGui && !px) then  -- round 5 V5: `PxHelp` in pixels
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  if let some m := menu?.filter (fun _ => !px) then
    -- round 4 M3: a submenu's parent box too
    if let some p := m.toParent? then
      let r := contextMenuRect s p
      if !r.isEmpty then out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
    let r := contextMenuRect s m
    if !r.isEmpty then
      out := (clipDecos out r).push (.box r.x r.y r.w r.h th.borderLine th.radiusPx .all)
  return out

/-- The cells of `render` (`s` already has `cols`/`rows`). -/
private def renderCells (s : State) (cols rows : Nat) : Screen := Id.run do
  let l := layout s
  let mut scr := Screen.blank cols rows
  if l.tooSmall then
    return scr.putStr 0 0 "IDEiL: window too small"
  scr := drawTabBar scr s l
  scr := drawBreadcrumbs scr s l  -- WP3-U8
  scr := drawSidebar scr s l
  scr := drawEditor scr s l
  scr := drawSplit scr s l  -- round 4 C4
  scr := drawInfoview scr s l
  scr := drawPanel scr s l
  let (scrF, findCursor) := drawFind scr s l
  scr := scrF
  scr := drawMessage scr s l
  scr := drawStatus scr s l
  scr := drawDragHighlight (drawCommandBar scr s l) s l  -- WP3-U9
  if let some vm := VM.Help.compute s then
    scr := (CellHelp.cells scr vm (CellHelp.rect vm cols rows) s.theme s.isGui).1
    return { scr with cursor := none }
  let p := s.buf.cur
  -- the editor cursor, unless the wheel scrolled it out of view
  let t := l.text
  -- x in cells: the width of the line from `scrollCol` to the cursor (WP2-D), through the
  -- display map (`State.editorCellOff?`, shared with `cellOf`)
  let cursor := match s.editorCellOff? t.h p with
    | some (cx, ry) => if cx > t.w then none else some (t.y + ry, t.x + cx)
    | none => none
  -- WP3-U7: in a diff tab the cursor is on the right half
  let cursor := if !s.cur.kind.isDiff then cursor else
    cursor.bind fun (y, x) => let x := x + t.w / 2 + 1; if x < t.x + t.w then some (y, x) else none
  let cursor := if s.cur.kind == .themeEditor || s.cur.kind == .welcome || s.cur.kind.isImage || s.cur.kind.isMarkdown || s.cur.kind.isWeb then none else cursor  -- WP3-U10b, WP4-W1, C3, C2, B8
  -- WP3-T3: the focused terminal shows the shell's cursor (none when DECTCEM hid it)
  let cursor := if s.focus == .panel && s.panel.tab == .terminal then
      Terminal.cursor? s.term (Terminal.bodyRect l) else cursor
  -- round 4 B6: the focused scratchpad shows its cursor in the input line
  let cursor := if s.focus == .panel && s.panel.tab == .scratch then
      s.scratch.cursor? l.panel (Panel.buttonRows .scratch) else cursor
  match s.overlay with
  | some (.prompt d) =>
    if s.pxGeom.isSome then return { scr with cursor := none }  -- round 5 V3: `PxDialog` draws it
    return { drawDialog scr s d with cursor := none }  -- M1: modal, no text cursor
  | some (.popup pp) => return { drawPopup scr s pp with cursor }
  -- P1: the quick pick overlay hook
  | some (.quickPick q) =>
    if s.pxGeom.isSome then return { scr with cursor := none }  -- round 5 V3: `PxPick` draws it
    let (scr', c) := q.drawCursor scr s.theme cols rows (barAnchor l); return { scr' with cursor := c }
  | none => return { drawNavPopups scr s l with cursor := findCursor.orElse fun _ => cursor }  -- P7
  | some (.contextMenu m) =>  -- WP3-U2: over the panes; the cursor is hidden under the box
    let rc := contextMenuRect s m
    let pr := m.parentRect  -- round 4 M3: and under a submenu's parent box
    let cursor := cursor.filter fun (r, c) => !rc.contains c r && !pr.contains c r
    if s.pxGeom.isSome then return { drawNavPopups scr s l with cursor }  -- round 5 V3: `PxMenu` draws it
    return { drawContextMenu (drawNavPopups scr s l) s m with cursor }

/-- Draw the whole UI for a terminal of `cols × rows`; every cell is placed by `layout`; in the
GUI the screen also carries `decorations` (WP3-U1). -/
def render (s : State) (cols rows : Nat) : Screen :=
  let s := { s with cols, rows }
  let l := layout s
  let c := renderCells s cols rows
  -- round 5 V4: the cells' own decorations (the pixel indent guides) first, none under the hover
  -- or the completion list (they are cells over the text)
  let pops : Array Rect := if s.pxGeom.isSome then #[] else (s.hover?.map (hoverRect s l)).toArray ++ (s.completion?.map (completionRect s l)).toArray  -- V5: pixel popups are over the guides
  let own := c.decos.filter fun | .vline x y _ _ _ _ => !pops.any (·.contains x y) | _ => true
  { c.fillDefaults s.theme.editor with
    decos := own ++ decorations s l, images := c.images ++ images s l ++ splitImages s l,  -- U10a: light; C3; C4; round 6 M2: the formulas
    webs := s.webDrawsGroup l ++ (if l.splitBorder.isEmpty then #[] else let s2 := s.inactiveLook; s2.webDrawsGroup (layout s2)) }  -- B8

end Ideil.UI
