import Ideil.UI.RunCore
import Ideil.UI.RunMru
import Ideil.UI.RunTree
import Ideil.UI.RunNav
import Ideil.UI.RunPanel
import Ideil.UI.RunWorkspace
import Ideil.UI.RunTreeOps  -- round 4 M2
import Ideil.UI.RunGit  -- round 4 M2: the gutter's Revert hunk
import Ideil.UI.MenuTree  -- round 4 M3: the `≡` menu

/-!
# Context menus: the reducer side (WP3-U2)

`openContextMenu s col row` builds the menu for the region under a screen cell
(`Layout.hit`) and opens it as `Overlay.contextMenu`: in the text and the gutter the cursor
moves to the cell first (`pressText`) unless the cell is inside the selection, which is kept;
an identifier under the cell (`Buffer.wordAt`, not in a comment or string) adds the
navigation commands. A file tree row, a tab, a panel row and the infoview get their own items
(`Ideil/UI/ContextMenu.lean`). `Command.contextMenu` (Shift-F10) opens it at the cursor cell.

While it is open, `menuKey` takes Up/Down/Home/End, Enter (runs the row), Esc (closes); any
other key closes it and is dispatched as usual (`Update.dispatchKey`). `menuMouse` takes every
mouse event except a press outside the box (which closes the menu and then acts as usual): a
left press on a row runs it, motion over the box (GUI) moves the selection.

The functions that run a `MenuAction` take the command runner (`Command.run`) as an argument:
`Run.lean` imports this file for `RunMenu.handle`, so this file cannot import it.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

-- `identAt` moved to `RunNav.lean` (final fix round, QA7-407: `renameCmd` uses it)

/-- Open `items` as a menu hanging from screen cell (col, row) (below the row when there is
room, else above; moved left to stay on the screen; rows that do not fit are dropped). The
hover and completion popups close. -/
def showMenu (s : State) (items : Array MenuItem) (col row : Nat) (from_ : Region) : State :=
  if items.isEmpty then s else
  let rc := Hover.place ⟨0, 0, s.cols, s.rows⟩ col row (ContextMenu.width items) items.size
  if rc.isEmpty then s else
  -- F-3 (QA7-302): every item is kept; a box shorter than the items scrolls (`ContextMenu.scroll`)
  { s with overlay := some (.contextMenu { items, rect := rc, «from» := from_ }),
           hover? := none, completion? := none, mouseRest? := none, chord? := none, drag := none }

/-- WP4-P1: open `items` as a context menu at screen cell (col, row), opened on region `from_`
(`showMenu`'s placement; the entry point for menus that are not a region's own: the command
bar box, the quick pick). -/
def openMenuWith (s : State) (items : Array MenuItem) (col row : Nat) (from_ : Region) : State :=
  s.showMenu items col row from_

/-- The text menu at buffer position `p` (shown hanging from screen cell (col, row)). -/
def textMenu (s : State) (p : Option Pos) (col row : Nat) (r : Region) : State :=
  let ident := match p with | some p => s.identAt p | none => false
  -- F-1 (QA6-113): a read-only tab has no engine, so no identifier commands
  s.showMenu (ContextMenu.forText s.selection?.isSome (ident && !s.readOnly) s.isGui (!s.readOnly)
    (quickFix := s.hasCodeActions) (markdown := s.cur.lang == .markdown && !s.cur.kind.isMarkdown)
    (reveal := s.cur.lang == .lean && s.cur.kind == .text && s.blueprint.detected)) col row r  -- E3; C2; B8

/-- A right press (or Shift-F10) at screen cell (col, row): the menu for the region there.
Nothing opens where there is nothing to offer (the status bar, the message line, borders). -/
def openContextMenu (s : State) (col row : Nat) : State :=
  let l := layout s
  match l.hit col row with
  | some .text | some .gutter =>
    let r := (l.hit col row).getD .text
    let tcol := if r == .gutter then l.text.x else col
    let p? := s.bufPosAt tcol row
    let inside := match p?, s.selection? with
      | some p, some (a, b) => a ≤ p && p < b
      | _, _ => false
    if inside then { s with focus := .editor }.textMenu p? col row r else
    let s := s.pressText { kind := .press, button := .left, col := tcol, row } tcol
    let s := { s with drag := none }
    s.textMenu (if p?.isSome then some s.buf.cur else none) col row r
  | some .sidebar =>
    let i := s.tree.scroll + (row - l.sidebar.y)
    let s := { s with focus := .sidebar }
    match s.tree.rows[i]? with
    | some tr => { s with tree := { s.tree with sel := i } }.showMenu
        (ContextMenu.forTree tr.path tr.node.isDir s.isGui) col row .sidebar
    | none => s.showMenu (ContextMenu.forTreeEmpty s.isGui s.tree.root) col row .sidebar  -- round 4 M2: New File… / New Folder…
  | some .tabBar =>
    match s.tabAt l.tabBar.x col with
    | some (i, _) =>
      let items := ContextMenu.forTab i (i == s.active) s.isGui (!((s.docs[i]?.map (·.readOnly)).getD false))
        (markdown := (s.docs[i]?.map fun d => d.lang == .markdown && !d.kind.isMarkdown).getD false)  -- round 4 C2
        -- round 4 M2: the file rows for a tab with a file
        (path := s.docs[i]?.bind fun d => if d.kind == .text && !d.untitled && !d.doc.path.toString.isEmpty then some (s.absPath d.doc.path) else none)
      -- WP3-U7: a diff tab's menu is Close only
      let items := if (s.docs[i]?.map fun d => d.kind.isDiff).getD false then items.extract 0 1 else items
      let items := if (s.docs[i]?.map (·.kind.isWeb)).getD false then ContextMenu.forWebTab i (i == s.active) s.isGui else items  -- F-12 (QA8-108)
      s.showMenu items col row .tabBar
    | none => s
  | some .panel =>
    let row? := match s.panel.listPos with
      | some (_, sc) =>
        let k := sc + (row - l.panel.y - 1)
        if k < s.panelListSize then some k else none
      | none => none
    let s := match row? with
      | some k => { s with panel := s.panel.select k s.panelListSize s.panelBody, focus := .panel }
      | none => { s with focus := .panel }
    s.showMenu (if s.panel.tab == .terminal then ContextMenu.forTerminal s.isGui (Terminal.selRange s.term).isSome else ContextMenu.forPanel row?)
      col row .panel  -- WP3-T3: Kill Shell on the terminal tab
  | some .panelHeader =>
    s.showMenu (if s.panel.tab == .terminal then ContextMenu.forTerminal s.isGui (Terminal.selRange s.term).isSome else ContextMenu.forPanel none)
      col row .panelHeader
  | some .infoview => s.showMenu (ContextMenu.forInfoview s.isGui) col row .infoview
  -- WP4-P1: the command bar's centre box: Command Palette… / Go to File… / Symbol… / Line…
  | some .commandBar => if l.barHit? col row == some .centre then s.openMenuWith (ContextMenu.forBar s.isGui) col row .commandBar else s
  -- round 4 M3: the status bar: the panel's tabs and the key reference
  -- F-3 (QA7-303): with the bar (and its `≡`) hidden, the menu's first row opens the menu tree
  | some .status => s.showMenu (ContextMenu.forStatusPanel s.isGui (if l.commandBar.isEmpty then some (col, row) else none)) col row .status
  | _ => s

/-- Shift-F10: the menu of the focused pane, at the cursor (editor), the selected row (tree,
panel) or the pane's first row (infoview). -/
def openContextMenuAtCursor (s : State) : State :=
  let l := layout s
  match s.focus with
  | .sidebar =>
    if l.sidebar.isEmpty then s else
    let row := l.sidebar.y + (s.tree.sel - min s.tree.sel s.tree.scroll)
    s.openContextMenu (l.sidebar.x + 2) (min row (l.sidebar.y + l.sidebar.h - 1))
  | .panel =>
    if l.panel.isEmpty then s else
    match s.panel.listPos with
    | some (sel, sc) =>
      if s.panelListSize == 0 || sel < sc then s.openContextMenu (l.panel.x + 2) l.panel.y else
      s.openContextMenu (l.panel.x + 2) (min (l.panel.y + 1 + sel - sc) (l.panel.y + l.panel.h - 1))
    | none => s.openContextMenu (l.panel.x + 2) l.panel.y
  | .infoview =>
    if l.infoview.isEmpty then s else s.openContextMenu (l.infoview.x + 2) l.infoview.y
  | .editor =>
    let p := s.buf.cur
    let t := l.text
    if p.line < s.scrollLine || p.line ≥ s.scrollLine + t.h || p.col < s.scrollCol then
      s.textMenu (some p) t.x t.y .text
    else
    let seg := ((s.buf.getLine p.line).toList.drop s.scrollCol).take (p.col - s.scrollCol)
    let cx := min (listWidth seg + (p.col - s.scrollCol - seg.length)) (t.w - min t.w 1)
    s.textMenu (some p) (t.x + cx) (t.y + p.line - s.scrollLine) .text

/-- Put `p` on the clipboard (internal and platform). -/
def copyPathText (s : State) (p : System.FilePath) : State × Array Cmd :=
  let t := (s.absPath p).toString
  ({ s with clipboard := t, message := s!"Copied {t}" }, #[.setClipboard t])

/-- Close every tab but `i` (which becomes active). Tabs with unsaved changes stay open. -/
def closeOthers (s : State) (i : Nat) : State × Array Cmd :=
  if i ≥ s.docs.size then (s, #[]) else
  let keep := s.docs.zipIdx.filter fun (d, j) => j == i || (d.doc.dirty && !d.readOnly)
  let active := (keep.findIdx? (·.2 == i)).getD 0
  let kept := keep.size - 1
  let message := if kept == 0 then "" else
    s!"{kept} tab{if kept == 1 then "" else "s"} with unsaved changes kept open"
  let s' := { s with docs := keep.map (·.1), active, mode := .normal, message, focus := .editor }
  (s', if i != s.active then #[.docSwitched] else #[])

/-- Round 5 F-3 (QA8-319): close the tabs `drop` selects except the unsaved ones (kept, with a
message as `closeOthers`); the active tab stays active when kept, else the nearest kept one. -/
def closeWhere (s : State) (drop : Nat → EditorDoc → Bool) : State × Array Cmd :=
  let keep := s.docs.zipIdx.filter fun (d, j) => !drop j d || (d.doc.dirty && !d.readOnly)
  if keep.size == s.docs.size then (s, #[]) else
  -- everything closed: as closing the last tab (`closeTabNow`)
  if keep.isEmpty then { s with docs := #[s.cur], active := 0, mode := .normal }.closeTabNow 0 else
  let active := (keep.findIdx? (·.2 == s.active)).getD ((keep.findIdx? (·.2 > s.active)).getD (keep.size - 1))
  let kept := (keep.filter fun (d, j) => drop j d).size
  let message := if kept == 0 then "" else
    s!"{kept} tab{if kept == 1 then "" else "s"} with unsaved changes kept open"
  let switched := keep[active]?.map (·.2) != some s.active
  ({ s with docs := keep.map (·.1), active, mode := .normal, message }, if switched then #[.docSwitched] else #[])

/-- Hide the bottom panel. -/
def hidePanel (s : State) : State × Array Cmd :=
  ({ s with build := { s.build with visible := false } }.normalizeFocus, #[])

-- M2 begin: the gutter's hunk menu (the apply step is `RunMouse.m2Msg`)

/-- Round 4 M2: `Show diff` on buffer `line`: the hunk's summary. -/
def hunkShowMsg (s : State) (line : Nat) : State :=
  match s.cur.gitHunks with
  | some hs =>
    match Git.hunkAt hs line s.buf.lineCount with
    | some i => { s with message := Git.hunkSummary hs i }
    | none => { s with message := "No git hunk on this line" }
  | none => { s with message := "No git information for this file yet" }

/-- Round 4 M2: `Revert hunk` on buffer `line`: ask for the HEAD text; the marks are for the saved
text, so a dirty tab is refused. -/
def hunkRevertAsk (s : State) (line : Nat) : State × Array Cmd :=
  if s.dirty then ({ s with message := "Revert hunk: save the file first (the marks are for the saved text)" }, #[]) else
  match s.gitRoot? with
  | .error e => ({ s with message := e }, #[])
  | .ok root =>
    let p := s.absPath s.doc.path
    ({ s with revertHunk? := some (p, line), message := "Reading HEAD…" }, #[.io (.gitShow root p)])

-- M2 end

-- M3 begin: the `≡` menu (the menu tree as a two-level context menu), the panel menu's tabs

/-- Round 4 M3: the `≡` button: the menu names hanging from the bar cell; a row opens its menu
beside it (`openSubmenu`). -/
def openMenuBar (s : State) (col row : Nat) : State :=
  s.showMenu MenuTree.topItems col row .commandBar

/-- Round 4 M3: the box of menu `name`'s rows beside the parent's row `i`: to the right of the
parent (to its left when that runs off the screen), its first row on the parent's row when the
rows fit below, else moved up (or clipped) so they fit the screen. -/
def submenuRect (s : State) (parent : Rect) (i : Nat) (items : Array MenuItem) : Rect :=
  let w := min (ContextMenu.width items) (s.cols - min s.cols 1)
  let h := min items.size s.rows
  let x := if parent.x + parent.w + w ≤ s.cols then parent.x + parent.w else parent.x - min parent.x w
  let y := min (parent.y + i) (s.rows - h)
  ⟨x, y, w, h⟩

/-- Round 4 M3: open menu `name` (`MenuTree.items`) as the submenu of the open menu `m`'s row
`i`, which becomes the parent level (kept drawn, its row selected). -/
def openSubmenu (s : State) (m : ContextMenu) (i : Nat) (name : String) : State :=
  let parentM := (m.toParent?.getD m)  -- from a sibling submenu: the same parent, another row
  let items := MenuTree.items s.isGui name
  if items.isEmpty then s else
  let rc := s.submenuRect parentM.rect i items
  if rc.isEmpty then s else
  let parent : MenuParent := { items := parentM.items, rect := parentM.rect, sel := i }
  -- F-3 (QA7-302): every item is kept; a box shorter than the items scrolls
  let sub : ContextMenu := { items, rect := rc, «from» := m.«from», parent? := some parent }
  { s with overlay := some (.contextMenu sub) }

/-- Round 4 M3: back from a submenu to its parent level (`none`: a one-level menu). -/
def menuBack? (s : State) (m : ContextMenu) : Option State :=
  m.toParent?.map fun p => { s with overlay := some (.contextMenu p) }

/-- Round 4 M3: the submenu of the parent's row `j` (clamped; a row that is no submenu is kept
selected on the parent level). -/
def menuSibling (s : State) (m : ContextMenu) (j : Int) : State :=
  match m.toParent? with
  | none => s
  | some p =>
    let j := Int.toNat (max 0 (min j (Int.ofNat (p.items.size - 1))))
    let a? : Option MenuAction := (p.items[j]?).map (·.action)
    match a? with
    | some (.submenu n) => s.openSubmenu m j n
    | _ => { s with overlay := some (.contextMenu { p with sel := j }) }

/-- Round 4 M3: show panel tab `t` from the status bar's menu (`run` is `Command.run`): the
terminal, the scratchpad and the problems through their commands (unless already shown), the
others by switching the tab. -/
def showPanelTab (run : Command → State → State × Array Cmd) (s : State) (t : PanelTab) : State × Array Cmd :=
  if s.build.visible && s.panel.tab == t && !(layout s).panel.isEmpty then ({ s with focus := .panel }, #[]) else
  match t with
  | .terminal => run .toggleTerminal s
  | .scratch => run .scratchpad s
  | .problems => run .problems s
  | _ =>
    let s := { s with build := { s.build with visible := true }, panel := { s.panel with tab := t } }
    if (layout s).panel.h ≤ 1 then ({ s with message := s.panelTooSmallMsg }, #[])
    else ({ s with focus := .panel }, #[])

-- M3 end

/-- Run a menu row's action (`run` is `Command.run`). -/
def runMenuAction (run : Command → State → State × Array Cmd) (s : State) (a : MenuAction) :
    State × Array Cmd :=
  match a with
  | .command c => run c s
  | .openPath p =>
    match s.tree.rowOf? p with
    | some i => (s.setTreeSel i).treeActivate
    | none => s.openPath p
  | .revealPath p =>
    let (s', cs) := { s with focus := .sidebar }.withTree (s.tree.expandPath p s.treeHeight)
    (s', cs)
  | .copyPath p => s.copyPathText p
  | .closeTab i => s.closeTab i
  | .closeOthers i => s.closeOthers i
  | .closeRight i => s.closeWhere fun j _ => j > i  -- F-3 (QA8-319)
  | .closeSaved => s.closeWhere fun _ d => !d.doc.dirty
  | .closeAll => s.closeWhere fun _ _ => true
  | .saveTab i =>
    let (s1, c1) := s.switchTab i
    let (s2, c2) := run .save s1
    (s2, c1 ++ c2)
  | .panelJump i =>
    let (s', cs) := match s.panel.tab with
      | .problems => s.problemJump i
      | .references => s.referenceJump i
      | .search => s.searchJump i  -- WP3-U5
      | .audit => s.auditJump i  -- WP3-U7
      | .sorries => s.sorryJump i  -- round 4 B5
      | .build | .terminal | .scratch => (s, #[])  -- round 4 B6
    ({ s' with focus := .editor }, cs)
  | .panelClear => s.hidePanel
  | .previewTab i side =>  -- round 4 C2
    let (s1, c1) := s.switchTab i
    let (s2, c2) := run (if side then .mdPreviewSide else .mdPreview) s1
    (s2, c1 ++ c2)
  | .dismiss => (s, #[])  -- WP4-P1
  | .openFolder p => s.setWorkspace p  -- WP4-W1: the tree's Open as Workspace
  | .forgetMru k => s.forgetMruReopen k  -- round 4 W3
  | .openToSide i | .moveTabToOther i =>  -- round 4 C4: the tab first, then the command
    let (s1, c1) := s.switchTab i
    let (s2, c2) := run (if a == .openToSide i then .openToSide else .moveTabToOther) s1
    (s2, c1 ++ c2)
  -- round 4 M2
  | .tabThen i c =>
    let (s1, c1) := s.switchTab i
    let (s2, c2) := run c s1
    (s2, c1 ++ c2)
  | .treeNew dir isDir => (s.treeNewPrompt dir isDir, #[])
  | .treeRename p => (s.treeRenamePrompt p, #[])
  | .treeDelete p => (s.treeDeleteDialog p ((s.tree.node? p).map (·.isDir) |>.getD false), #[])
  | .hunkShow line => (s.hunkShowMsg line, #[])
  | .hunkRevert line => s.hunkRevertAsk line
  -- round 4 M3
  | .submenu _ => (s, #[])  -- opened by `menuKey` / `menuMouse` while the menu is still up
  | .panelTab t => s.showPanelTab run t
  -- F-3 (QA7-303): the status menu's `Menu ▸`: the `≡` menu tree hanging from the pressed cell
  | .menuTree c r => (s.openMenuBar c r, #[])


/-- Close the context menu (nothing else changes). -/
def closeMenu (s : State) : State :=
  match s.overlay with
  | some (.contextMenu _) => { s with overlay := none }
  | _ => s

/-- Final fix round (QA7-401): run the action of a row of the open menu `m`. A command picked
in the `≡` menu tree (a submenu: only `MenuTree` menus have a parent level) is recorded in the
palette's recently used list, as the macOS menu bar's `menuCommand` does; context-menu rows are
not (W3). `recordCommand` skips `Command.noMru` (palette, quit) itself. -/
def runMenuItem (run : Command → State → State × Array Cmd) (s : State) (m : ContextMenu)
    (a : MenuAction) : State × Array Cmd :=
  match a with
  | .command c => if m.parent?.isSome then s.recordThen c true (run c) else run c s
  | a => s.runMenuAction run a

/-- Keys while the menu `m` is open; `none`: the key closes the menu and acts as usual. -/
def menuKey (run : Command → State → State × Array Cmd) (s : State) (m : ContextMenu) (k : Key)
    (mods : Mods) : Option (State × Array Cmd) :=
  let put (m : ContextMenu) := some ({ s with overlay := some (.contextMenu m) }, #[])
  if mods.ctrl || mods.alt then none else
  -- round 4 M3: the selected row's submenu, if it is one
  let a? : Option MenuAction := m.selected?.map (·.action)
  let sub? : Option String := match a? with | some (.submenu n) => some n | _ => none
  match k with
  | .up => put (m.move (-1))
  | .down => put (m.move 1)
  | .home | .pageUp => put (m.select 0)
  | .endKey | .pageDown => put (m.select (m.items.size - 1))  -- F-3: the window follows
  | .esc => some ({ s with overlay := none }, #[])
  | .enter =>
    match sub? with
    | some n => some (s.openSubmenu m m.sel n, #[])  -- round 4 M3
    | none =>
    let s := { s with overlay := none }
    match m.selected? with
    | some it => some (s.runMenuItem run m it.action)
    | none => some (s, #[])
  -- round 4 M3: Right opens the row's submenu, or the next menu of the bar; Left goes back to the
  -- parent level (the previous menu from a submenu's parent row); both are swallowed on the `≡` menu
  | .right =>
    match sub?, m.parent? with
    | some n, _ => some (s.openSubmenu m m.sel n, #[])
    | none, some p => some (s.menuSibling m (Int.ofNat p.sel + 1), #[])
    | none, none => if m.«from» == .commandBar then some (s, #[]) else none
  | .left =>
    match m.parent? with
    | some _ => (s.menuBack? m).map (·, #[])
    | none => if m.«from» == .commandBar then some (s, #[]) else none
  | _ => none

/-- Mouse events while a menu is open; `none` only for a press outside the box (the caller
closes the menu and handles the press as usual). A left press on a row runs it; motion (GUI)
and any other press over a row select it; everything else is swallowed. -/
def menuMouse (run : Command → State → State × Array Cmd) (s : State) (ms : Mouse) :
    Option (State × Array Cmd) :=
  match s.overlay with
  | some (.contextMenu m) =>
    let row? := m.rowAt ms.col ms.row
    let inside := m.rect.contains ms.col ms.row
    -- round 4 M3: the parent level of a submenu: a press (or the GUI's motion) on another of its
    -- rows opens that row's submenu; the `≡` button closes its own menu
    let prow? := m.parentRowAt ms.col ms.row
    let onBar := m.«from» == .commandBar && (layout s).barHit? ms.col ms.row == some .menu
    let put (m : ContextMenu) : Option (State × Array Cmd) := some ({ s with overlay := some (.contextMenu m) }, #[])
    match ms.kind with
    | .press =>
      if onBar then some ({ s with overlay := none }, #[]) else
      if let some j := prow? then some (s.menuSibling m (Int.ofNat j), #[]) else
      if !inside then none else
      -- F-3 (QA7-302): a press on the `▲` / `▼` row of a scrolling menu scrolls it by one
      if let some down := m.indicatorAt ms.col ms.row then put (m.scrollBy (if down then 1 else -1)) else
      match row? with
      | some i =>
        if ms.button == .left then
          match m.items[i]? with
          | some it =>
            match it.action with
            | .submenu n => some (s.openSubmenu m i n, #[])  -- round 4 M3
            | a => some ({ s with overlay := none }.runMenuItem run m a)
          | none => some (s, #[])
        else some ({ s with overlay := some (.contextMenu { m with sel := i }) }, #[])
      | none => some (s, #[])
    | .drag =>
      match row?, prow? with
      | some i, _ => some ({ s with overlay := some (.contextMenu { m with sel := i }) }, #[])
      | none, some j => if (m.parent?.map (·.sel)) == some j then some (s, #[]) else some (s.menuSibling m (Int.ofNat j), #[])
      | none, none => some (s, #[])
    -- F-3 (QA7-302): the wheel scrolls a menu taller than its box
    | .wheelUp => if inside then put (m.scrollBy (-1)) else some (s, #[])
    | .wheelDown => if inside then put (m.scrollBy 1) else some (s, #[])
    | _ => some (s, #[])
  | _ => none

end State

namespace RunMenu

/-- U2's commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .contextMenu =>
    let s' := s.openContextMenuAtCursor
    some (if s'.overlay.isSome then s' else { s' with message := "No context menu here" }, #[])
  | .closeOtherTabs => some (s.closeOthers s.active)
  -- F-3 (QA8-304): beside the gear (the activity bar's bottom-left), opening upwards
  | .manageMenu =>
    let l := layout s
    some (s.openMenuWith (ContextMenu.forManage s.isGui) 0 (l.message.y - min l.message.y 1) .sidebar, #[])
  | .copyPath =>
    some (if s.doc.path.toString.isEmpty then ({ s with message := "No file path" }, #[])
      else s.copyPathText s.doc.path)
  -- round 4 M3: View: Toggle Scrollbars (the GUI's chrome part; the terminal draws none)
  | .toggleScrollbars =>
    if !s.isGui then some ({ s with message := "Scrollbars are drawn in the GUI only (the terminal scrolls with the wheel)" }, #[]) else
    let on := !s.prefs.chrome.scrollbars
    some ({ s with prefs := { s.prefs with chrome := { s.prefs.chrome with scrollbars := on } },
                   message := if on then "Scrollbars on" else "Scrollbars off" }, #[.redraw])
  | _ => none

end RunMenu

end Ideil.UI
