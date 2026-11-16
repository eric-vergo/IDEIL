/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Commands
import Ideil.UI.Layout.Cells
import Ideil.UI.KeyMap
import Ideil.UI.Panel  -- `MenuAction.panelTab`
import Ideil.UI.Panel

/-!
# Context menus

What a right-click (or Shift-F10) offers, as data: the menu items for each region (text, file
tree row, tab, panel row, infoview) and the menu itself (`ContextMenu`), which `State` keeps as
`Overlay.contextMenu`. The reducer (`Ideil/UI/RunMenu.lean`) opens it, moves its selection and
runs the chosen `MenuAction`; `View.drawContextMenu` draws it in the completion popup's style.
This file only depends on the command list and the key map, so `State` can hold a menu.

A menu taller than its box scrolls (the View menu on a 24-row terminal): the box then spends its
first and last row on `▲` / `▼` indicator rows. The `≡` menu's levels are a parent menu kept
drawn beside its submenu (`MenuParent`).
-/

namespace Ideil.UI

/-- What a menu row does when chosen. -/
inductive MenuAction where
  /-- Run a command, as its key would (after the menu closed). -/
  | command (c : Command)
  /-- File tree: open a file (a directory expands / collapses). -/
  | openPath (p : System.FilePath)
  /-- File tree: expand the tree down to `p` and select its row. -/
  | revealPath (p : System.FilePath)
  /-- Put `p` on the clipboard. -/
  | copyPath (p : System.FilePath)
  /-- Tab bar: close tab `i`. -/
  | closeTab (i : Nat)
  /-- Tab bar: close every tab but `i`. -/
  | closeOthers (i : Nat)
  /-- Tab bar: save tab `i`. -/
  | saveTab (i : Nat)
  /-- Tab bar: VS Code's Close to the Right (of tab `i`; unsaved tabs stay). -/
  | closeRight (i : Nat)
  /-- Tab bar: VS Code's Close Saved. -/
  | closeSaved
  /-- Tab bar: VS Code's Close All (unsaved tabs stay). -/
  | closeAll
  /-- Panel: jump to row `i` of the list tab. -/
  | panelJump (i : Nat)
  /-- Panel: hide it. -/
  | panelClear
  /-- Close the menu, nothing else (the quick pick's `Close`, the status items' label rows). -/
  | dismiss
  /-- Make folder `p` the workspace (the tree's `Open as Workspace`). -/
  | openFolder (p : System.FilePath)
  /-- The palette's `Forget "<title>"`: drop `key` from the recently used commands. -/
  | forgetMru (key : String)
  /-- The Markdown preview of tab `i` (`side`: to the side). -/
  | previewTab (i : Nat) (side : Bool)
  /-- `Open to the Side` for tab `i`: its document opens in the other editor group. -/
  | openToSide (i : Nat)
  /-- Tab `i` moved to the other editor group (`Move to Other Group`). -/
  | moveTabToOther (i : Nat)
  /-- Switch to tab `i`, then run `c` (the tab menu's Revert / Diff with HEAD / Compare With…;
  the status bar's file menu uses the active tab). -/
  | tabThen (i : Nat) (c : Command)
  /-- The tree's New File… / New Folder… (`isDir`) in directory `dir` (a name prompt). -/
  | treeNew (dir : System.FilePath) (isDir : Bool)
  /-- The tree's Rename… of `p` (a name prompt). -/
  | treeRename (p : System.FilePath)
  /-- The tree's Delete… of `p` (a dialog). -/
  | treeDelete (p : System.FilePath)
  /-- The gutter's git bar menu on 0-based buffer `line`: the hunk's summary. -/
  | hunkShow (line : Nat)
  /-- The gutter's git bar menu on 0-based buffer `line`: revert the hunk (the HEAD text is
  fetched first). -/
  | hunkRevert (line : Nat)
  /-- Open menu `name` of the menu tree (`MenuTree.items`) as a submenu beside this row (the `≡`
  menu's top level). -/
  | submenu (name : String)
  /-- Show panel tab `t` (the status bar's panel menu); the terminal and the scratchpad through
  their commands, so a shell is spawned / the history loaded. -/
  | panelTab (t : PanelTab)
  /-- Open the menu tree (`RunMenu.openMenuBar`) hanging from screen cell (col, row): the status
  bar's panel menu's `Menu ▸` row when the command bar (and its `≡`) is not shown, so the tree is
  reachable by mouse at any width. -/
  | menuTree (col row : Nat)
deriving Repr, BEq, Inhabited

/-- One row of a menu. -/
structure MenuItem where
  /-- The row's text. -/
  title : String
  /-- The first key of the command in this shell (`""`: none). -/
  keys : String := ""
  /-- What choosing the row does. -/
  action : MenuAction
  /-- The row starts a group of the menu: the GUI draws a separator line above it (VS Code's
  menu groups). -/
  groupStart : Bool := false
deriving Repr, BEq, Inhabited

/-- `items` appended to `out` as a group of their own: the first one starts a group unless `out`
is empty. -/
def MenuItem.group (out items : Array MenuItem) : Array MenuItem :=
  match items[0]? with
  | some first => out ++ (items.set! 0 { first with groupStart := !out.isEmpty })
  | none => out

/-- The level a submenu hangs from (the `≡` menu's top level), kept drawn beside it
with its row selected; Left (or a press on another of its rows) goes back to it. -/
structure MenuParent where
  /-- The parent level's rows. -/
  items : Array MenuItem
  /-- Its box, in screen cells. -/
  rect : Rect := {}
  /-- Its selected row (the one the submenu opened from). -/
  sel : Nat := 0
deriving Repr, BEq, Inhabited

/-- An open context menu. -/
structure ContextMenu where
  /-- The rows. -/
  items : Array MenuItem
  /-- The selected row, an index into `items`. -/
  sel : Nat := 0
  /-- Screen cells of the menu box (one row per item). -/
  rect : Rect := {}
  /-- The region the menu was opened on. -/
  «from» : Region
  /-- The parent level of a submenu (`none`: a one-level menu). -/
  parent? : Option MenuParent := none
  /-- The first item shown when the items outnumber the box's rows (the box then
  spends its first and last row on the `▲` / `▼` indicator rows; `bodyRows` items in between). -/
  scroll : Nat := 0
deriving Repr, BEq, Inhabited

namespace ContextMenu

/-- The first key of `c` as the shell shows it (`KeyMap.shellKeysFor`; in the macOS GUI `Ctrl-`
is written `Cmd-` except for the keys macOS owns, `KeyMap.macLabel`). -/
def keyOf (isGui : Bool) (c : Command) : String :=
  ((KeyMap.shellKeysFor isGui c)[0]?).getD ""

/-- A row that runs `c`. -/
def cmdItem (isGui : Bool) (c : Command) (title : String := c.title) : MenuItem :=
  { title, keys := keyOf isGui c, action := .command c }

/-- The text area: Cut / Copy (with a selection; Cut only when writable), Paste (writable), the
identifier commands (an identifier under the click, outside comments and strings), Toggle Line
Comment (writable), Select All. `quickFix`: Quick Fix… (the cursor line has code actions);
`markdown`: the preview rows; `reveal`: Reveal in Blueprint (a Lean file in a workspace with a
blueprint). -/
def forText (hasSel identUnder isGui writable : Bool) (quickFix : Bool := false)
    (markdown : Bool := false) (reveal : Bool := false) : Array MenuItem := Id.run do
  let c := cmdItem isGui
  let mut out : Array MenuItem := #[]
  if hasSel && writable then out := out.push (c .cut)
  if hasSel then out := out.push (c .copy)
  if writable then out := out.push (c .paste)
  -- the groups after the clipboard's, each set off by a separator in the GUI
  if identUnder then
    out := MenuItem.group out (#[c .gotoDefinition, c .hover, c .references] ++
      (if writable then #[c .rename] else #[]) ++ #[cmdItem isGui .openDocs "Open Documentation"])
  -- the cursor line has code actions
  out := MenuItem.group out ((if quickFix && writable then #[c .quickFix] else #[]) ++
    (if writable then #[c .toggleComment] else #[]))
  -- a Markdown tab's preview
  if markdown then
    out := MenuItem.group out #[cmdItem isGui .mdPreview "Open Preview",
      cmdItem isGui .mdPreviewSide "Open Preview to the Side"]
  -- a Lean file in a workspace with a blueprint
  if reveal then out := MenuItem.group out #[cmdItem isGui .blueprintReveal "Reveal in Blueprint"]
  return MenuItem.group out #[c .selectAll]

/-- The tree's New File… / New Folder… / Rename… / Delete… rows for `p` (`dir`: the
directory a new entry goes into: `p` itself for a directory row, its parent for a file). -/
def treeOps (p : System.FilePath) (isDir : Bool) : Array MenuItem :=
  let dir := if isDir then p else p.parent.getD p
  #[{ title := "New File…", action := .treeNew dir false },
    { title := "New Folder…", action := .treeNew dir true },
    { title := "Rename…", action := .treeRename p },
    { title := "Delete…", action := .treeDelete p }]

/-- A file tree row: Open, Open as Workspace (a directory), New File… / New Folder… / Rename… /
Delete…, Reveal in Sidebar, Copy Path, Refresh. -/
def forTree (p : System.FilePath) (isDir : Bool) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := if isDir then "Open / Close Folder" else "Open", action := .openPath p }] ++
  (if isDir then #[{ title := "Open as Workspace", action := .openFolder p }] else #[]) ++
  treeOps p isDir ++
  #[{ title := "Reveal in Sidebar", action := .revealPath p },
    { title := "Copy Path", action := .copyPath p },
    cmdItem isGui .refreshTree "Refresh"]

/-- The sidebar below its last row: New File… / New Folder… in `root` when there is one, then
Refresh. -/
def forTreeEmpty (isGui : Bool := false) (root : System.FilePath := "") : Array MenuItem :=
  (if root.toString.isEmpty then #[] else
    #[{ title := "New File…", action := .treeNew root false },
      { title := "New Folder…", action := .treeNew root true }]) ++
  #[cmdItem isGui .refreshTree "Refresh"]

/-- Tab `i` (`active`: it is the active tab, so the Ctrl-W / Ctrl-S keys apply to it; `writable`:
Save and Revert; `markdown`: the preview rows; `path`: the file rows, `none` for a tab without a
file on disk). -/
def forTab (i : Nat) (active : Bool) (isGui : Bool := false) (writable : Bool := true)
    (markdown : Bool := false) (path : Option System.FilePath := none) : Array MenuItem :=
  #[{ title := "Close", keys := if active then keyOf isGui .closeTab else "",
      action := .closeTab i },
    { title := "Close Others", action := .closeOthers i }] ++
  -- no Save on a read-only tab
  (if writable then
    #[{ title := "Save", keys := if active then keyOf isGui .save else "", action := .saveTab i }]
   else #[]) ++
  -- a Markdown tab's preview
  (if markdown then
    #[{ title := "Open Preview", keys := if active then keyOf isGui .mdPreview else "",
        action := .previewTab i false },
      { title := "Open Preview to the Side",
        keys := if active then keyOf isGui .mdPreviewSide else "", action := .previewTab i true }]
   else #[]) ++
  -- the split editor
  #[{ title := "Open to the Side", action := .openToSide i },
    { title := "Move to Other Group", action := .moveTabToOther i }] ++
  -- the file commands (a tab without a file on disk: `path = none`)
  (match path with
   | some p =>
     #[{ title := "Copy Path", action := .copyPath p },
       { title := "Reveal in Sidebar", action := .revealPath p }]
   | none => #[]) ++
  (if writable then #[{ title := "Revert", action := .tabThen i .revertFile }] else #[]) ++
  #[{ title := "Diff with HEAD", action := .tabThen i .gitDiffHead },
    { title := "Compare With…", action := .tabThen i .compareWith },
    -- VS Code's other close rows (last, so the rows above keep their places)
    { title := "Close to the Right", action := .closeRight i },
    { title := "Close Saved", action := .closeSaved },
    { title := "Close All", action := .closeAll }]

/-- The activity bar gear's Manage menu (VS Code's: Command Palette,
Settings, Keyboard Shortcuts, Themes; IDEiL's equivalents). -/
def forManage (isGui : Bool) : Array MenuItem :=
  #[{ title := "Command Palette…", keys := keyOf isGui .palette, action := .command .palette },
    { title := "Keyboard Shortcuts", keys := keyOf isGui .help, action := .command .help },
    { title := "Color Theme…", keys := keyOf isGui .colorTheme, action := .command .colorTheme },
    { title := "Color Theme Editor", action := .command .openThemeEditor }]

/-- A web tab's menu: the tab rows, Open in Browser and Move to New Window (the slim row of
IDEiL's own sites has neither on it), none of the file rows (Save, Revert, Diff with HEAD,
Compare With…: a page has no file). -/
def forWebTab (i : Nat) (active : Bool) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := "Close", keys := if active then keyOf isGui .closeTab else "",
      action := .closeTab i },
    { title := "Close Others", action := .closeOthers i },
    { title := "Open to the Side", action := .openToSide i },
    { title := "Move to Other Group", action := .moveTabToOther i },
    { title := "Open in Browser", action := .tabThen i .webOpenBrowser },
    { title := "Move to New Window", action := .tabThen i .webDetach }]

/-- A panel row `i` (`none`: the header, the Build tab or below the last row). -/
def forPanel (i : Option Nat) : Array MenuItem :=
  (match i with
   | some i => #[{ title := "Jump", keys := "Enter", action := .panelJump i }]
   | none => #[]) ++
  #[{ title := "Hide Panel", action := .panelClear }]

/-- The terminal tab of the panel: Copy (with a selection), Paste, Kill Shell, Hide Panel. -/
def forTerminal (isGui : Bool := false) (hasSel : Bool := false) : Array MenuItem :=
  (if hasSel then #[cmdItem isGui .copy] else #[]) ++ #[cmdItem isGui .paste,
  cmdItem isGui .killTerminal "Kill Shell", { title := "Hide Panel", action := .panelClear }]

/-- The infoview. -/
def forInfoview (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .pinInfoview "Pin / Unpin", cmdItem isGui .toggleInfoview "Toggle Infoview"]

/-- A right press on the command bar's centre box: the quick-pick entry points (a mouse
path to the palette in the TUI, which has no menu bar). -/
def forBar (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .palette "Command Palette…", cmdItem isGui .quickOpen "Go to File…",
    cmdItem isGui .outline "Go to Symbol…", cmdItem isGui .gotoLine "Go to Line…"]

/-- A right press inside the command palette: `Clear recently used` and, when the press was on a
recently used row (`forget? = some (title, key)`), `Forget "<title>"`; both reopen the palette. -/
def forPalette (forget? : Option (String × String) := none) : Array MenuItem :=
  #[{ title := "Clear recently used", action := .command .clearCommandMru }] ++
  (match forget? with
   | some (t, k) => #[{ title := s!"Forget \"{t}\"", action := .forgetMru k }]
   | none => #[]) ++
  #[{ title := "Close", keys := "Esc", action := .dismiss }]

/-! ### The status bar's, the gutter's and the breadcrumbs' menus -/

/-- The status bar's file name: Reveal in Sidebar / Copy Path / Revert (the active tab). -/
def forStatusFile (i : Nat) (p : System.FilePath) (isGui writable : Bool) : Array MenuItem :=
  #[{ title := "Reveal in Sidebar", keys := keyOf isGui .revealInSidebar, action := .revealPath p },
    { title := "Copy Path", keys := keyOf isGui .copyPath, action := .copyPath p }] ++
  (if writable then #[{ title := "Revert", action := .tabThen i .revertFile }] else #[])

/-- The status bar's `⑂ branch`: Commit… / Stash / Diff with HEAD / Refresh. -/
def forStatusBranch (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .gitCommit "Commit…", cmdItem isGui .gitStash "Stash",
    cmdItem isGui .gitDiffHead "Diff with HEAD", cmdItem isGui .gitRefresh "Refresh"]

/-- The status bar's kernel / check items: the labels in full, Restart Engine, Build. -/
def forStatusKernel (kernel check : String) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := kernel, action := .dismiss }, { title := check, action := .dismiss },
    cmdItem isGui .restartEngine "Restart Engine", cmdItem isGui .build "Build Project"]

/-- The gutter's git bar on 0-based `line`: Show diff / Revert hunk / Diff with HEAD. -/
def forGitHunk (line : Nat) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := "Show diff", action := .hunkShow line },
    { title := "Revert hunk", action := .hunkRevert line },
    cmdItem isGui .gitDiffHead "Diff with HEAD"]

/-- The breadcrumbs' file segment: Reveal in Sidebar / Copy Path, then the files next to it in its
directory (`siblings`, the file itself left out; at most 12). -/
def forCrumbFile (p : System.FilePath) (siblings : Array System.FilePath) (isGui : Bool := false) :
    Array MenuItem :=
  #[{ title := "Reveal in Sidebar", keys := keyOf isGui .revealInSidebar, action := .revealPath p },
    { title := "Copy Path", keys := keyOf isGui .copyPath, action := .copyPath p }] ++
  ((siblings.filter (· != p)).extract 0 12).map fun q =>
    { title := q.fileName.getD q.toString, action := .openPath q }

/-! ### The status bar's panel menu -/

/-- A right press on the status bar: the panel's tabs (Problems / Build / Terminal /
Search / Audit / Sorries / Scratchpad) and the key reference (both shells; the
terminal's mouse path to the panel without the command bar). A right press on the panel's header
lists the same after its own rows (`RunMenu`), for when the status bar is hidden. -/
def forStatusPanel (isGui : Bool := false) (menuAt? : Option (Nat × Nat) := none) :
    Array MenuItem :=
  -- without the command bar (and its `≡`) a first row opens the menu tree
  (match menuAt? with
   | some (c, r) => #[{ title := "Menu", keys := "▸", action := .menuTree c r }]
   | none => #[]) ++
  #[{ title := "Problems", keys := keyOf isGui .problems, action := .panelTab .problems },
    { title := "Build", action := .panelTab .build },
    { title := "Terminal", keys := keyOf isGui .toggleTerminal, action := .panelTab .terminal },
    { title := "Search", keys := keyOf isGui .findInFiles, action := .panelTab .search },
    { title := "Audit", action := .panelTab .audit },
    { title := "Sorries", action := .panelTab .sorries },
    { title := "Scratchpad", action := .panelTab .scratch },
    cmdItem isGui .help "Key Reference"]

/-- Width of the box: a blank, the longest title, two blanks, the longest key, a blank. -/
def width (items : Array MenuItem) : Nat :=
  let w (t : String) := Ideil.Term.listWidth t.toList
  let tw := items.foldl (fun m it => max m (w it.title)) 0
  let kw := items.foldl (fun m it => max m (w it.keys)) 0
  1 + tw + (if kw > 0 then 2 + kw else 0) + 1

/-- The selected item. -/
def selected? (m : ContextMenu) : Option MenuItem := m.items[m.sel]?

/-! ### Scrolling a menu taller than its box -/

/-- The items outnumber the box's rows: the box scrolls. -/
def overflow (m : ContextMenu) : Bool := m.items.size > m.rect.h

/-- Item rows of the box: all of them, or (overflowing) all but the two indicator rows. -/
def bodyRows (m : ContextMenu) : Nat :=
  if m.overflow then m.rect.h - min m.rect.h 2 else m.rect.h

/-- The screen row of the first item shown. -/
def bodyY (m : ContextMenu) : Nat := if m.overflow then m.rect.y + 1 else m.rect.y

/-- The scroll clamped so that the window is full, with the selection kept inside it. -/
def normScroll (m : ContextMenu) : ContextMenu :=
  let rows := max 1 m.bodyRows
  let maxScroll := m.items.size - min m.items.size rows
  let scroll := min m.scroll maxScroll
  let scroll :=
    if m.sel < scroll then m.sel else if m.sel ≥ scroll + rows then m.sel + 1 - rows else scroll
  { m with scroll := min scroll maxScroll }

/-- Select item `i` (clamped), scrolling it into the window. -/
def select (m : ContextMenu) (i : Nat) : ContextMenu :=
  { m with sel := min (m.items.size - 1) i }.normScroll

/-- Scroll by `d` rows (the wheel, the indicator rows); the selection stays where it is, as
`QuickPickState.scrollBy` (the pointer's motion selects the row under it). -/
def scrollBy (m : ContextMenu) (d : Int) : ContextMenu :=
  if !m.overflow then m else
  let rows := max 1 m.bodyRows
  let maxScroll := m.items.size - min m.items.size rows
  { m with scroll := min maxScroll (Int.toNat (max 0 (Int.ofNat m.scroll + d))) }

/-- The indicator row under screen cell (col, row): `some false` the `▲` row, `some true` the
`▼` row; `none` elsewhere (or a menu that does not scroll). -/
def indicatorAt (m : ContextMenu) (col row : Nat) : Option Bool :=
  if !m.overflow || !m.rect.contains col row then none
  else if row == m.rect.y then some false
  else if row + 1 == m.rect.y + m.rect.h then some true
  else none

/-- More items above the window (the `▲` row is dim when not). -/
def canScrollUp (m : ContextMenu) : Bool := m.overflow && m.scroll > 0
/-- More items below the window (the `▼` row is dim when not). -/
def canScrollDown (m : ContextMenu) : Bool := m.overflow && m.scroll + m.bodyRows < m.items.size

/-- Move the selection by `d`, clamped to the items (the window follows). -/
def move (m : ContextMenu) (d : Int) : ContextMenu :=
  m.select (Int.toNat (max 0 (Int.ofNat m.sel + d)))

/-- The item (index into `items`) under screen cell (col, row), if any (through the scroll; the
indicator rows are no item). -/
def rowAt (m : ContextMenu) (col row : Nat) : Option Nat :=
  if !m.rect.contains col row then none else
  let y := m.bodyY
  if row < y || row - y ≥ m.bodyRows then none else
  let i := m.scroll + (row - y)
  if i < m.items.size then some i else none

/-- The parent level's row under screen cell (col, row), if any. -/
def parentRowAt (m : ContextMenu) (col row : Nat) : Option Nat :=
  match m.parent? with
  | some p =>
    if p.rect.contains col row && row - p.rect.y < p.items.size then some (row - p.rect.y)
    else none
  | none => none

/-- The parent level's box (empty for a one-level menu). -/
def parentRect (m : ContextMenu) : Rect := (m.parent?.map (·.rect)).getD {}

/-- The parent level as a menu of its own (Left / Esc in a submenu go back to it). -/
def toParent? (m : ContextMenu) : Option ContextMenu :=
  m.parent?.map fun p => { items := p.items, sel := p.sel, rect := p.rect, «from» := m.«from» }

end ContextMenu

end Ideil.UI
