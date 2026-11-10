import Ideil.UI.Commands
import Ideil.UI.Layout
import Ideil.UI.KeyMap
import Ideil.UI.Panel  -- round 4 M3: `MenuAction.panelTab`

/-!
# Context menus (WP3-U2)

What a right-click (or Shift-F10) offers, as data: the menu items for each region (text, file
tree row, tab, panel row, infoview) and the menu itself (`ContextMenu`), which `State` keeps as
`Overlay.contextMenu`. The reducer (`Ideil/UI/RunMenu.lean`) opens it, moves its selection and
runs the chosen `MenuAction`; `View.drawContextMenu` draws it in the completion popup's style.
This file only depends on the command list and the key map, so `State` can hold a menu.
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
  /-- Tab bar: close / close the others / save tab `i`. -/
  | closeTab (i : Nat) | closeOthers (i : Nat) | saveTab (i : Nat)
  /-- Round 5 F-3 (QA8-319): VS Code's Close to the Right / Close Saved / Close All (unsaved tabs stay). -/
  | closeRight (i : Nat) | closeSaved | closeAll
  /-- Panel: jump to row `i` of the list tab. -/
  | panelJump (i : Nat)
  /-- Panel: hide it. -/
  | panelClear
  /-- WP4-P1: close the menu, nothing else (the quick pick's `Close`). -/
  | dismiss
  /-- WP4-W1: make folder `p` the workspace (the tree's `Open as Workspace`). -/
  | openFolder (p : System.FilePath)
  /-- Round 4 W3: the palette's `Forget "<title>"`: drop `key` from the recently used commands. -/
  | forgetMru (key : String)
  /-- Round 4 C2: the Markdown preview of tab `i` (`side`: to the side). -/
  | previewTab (i : Nat) (side : Bool)
  /-- Round 4 C4: tab `i` to the other editor group (`Open to the Side`, `Move to Other Group`). -/
  | openToSide (i : Nat) | moveTabToOther (i : Nat)
  -- M2 begin
  /-- Round 4 M2: switch to tab `i`, then run `c` (the tab menu's Revert / Diff with HEAD / Compare
  With…; the status bar's file menu uses the active tab). -/
  | tabThen (i : Nat) (c : Command)
  /-- Round 4 M2: the tree's New File… / New Folder… in directory `dir` (a name prompt). -/
  | treeNew (dir : System.FilePath) (isDir : Bool)
  /-- Round 4 M2: the tree's Rename… (a name prompt) and Delete… (a dialog) of `p`. -/
  | treeRename (p : System.FilePath) | treeDelete (p : System.FilePath)
  /-- Round 4 M2: the gutter's git bar menu on 0-based buffer `line`: the hunk's summary, revert
  it (the HEAD text is fetched first). -/
  | hunkShow (line : Nat) | hunkRevert (line : Nat)
  -- M2 end
  -- M3 begin
  /-- Round 4 M3: open menu `name` of the menu tree (`MenuTree.items`) as a submenu beside this
  row (the `≡` menu's top level). -/
  | submenu (name : String)
  /-- Round 4 M3: show panel tab `t` (the status bar's panel menu); the terminal and the
  scratchpad through their commands, so a shell is spawned / the history loaded. -/
  | panelTab (t : PanelTab)
  -- M3 end
  /-- F-3 (QA7-303): open the menu tree (`RunMenu.openMenuBar`) hanging from screen cell
  (col, row): the status bar's panel menu's `Menu ▸` row when the command bar (and its `≡`) is
  not shown, so the tree is reachable by mouse at any width. -/
  | menuTree (col row : Nat)
deriving Repr, BEq, Inhabited

structure MenuItem where
  title : String
  /-- The first key of the command in this shell (`""`: none). -/
  keys : String := ""
  action : MenuAction
deriving Repr, BEq, Inhabited

/-- Round 4 M3: the level a submenu hangs from (the `≡` menu's top level), kept drawn beside it
with its row selected; Left (or a press on another of its rows) goes back to it. -/
structure MenuParent where
  items : Array MenuItem
  rect : Rect := {}
  sel : Nat := 0
deriving Repr, BEq, Inhabited

structure ContextMenu where
  items : Array MenuItem
  sel : Nat := 0
  /-- Screen cells of the menu box (one row per item). -/
  rect : Rect := {}
  /-- The region the menu was opened on. -/
  «from» : Region
  /-- Round 4 M3: the parent level of a submenu (`none`: a one-level menu). -/
  parent? : Option MenuParent := none
  /-- F-3 (QA7-302): the first item shown when the items outnumber the box's rows (the box then
  spends its first and last row on the `▲` / `▼` indicator rows; `bodyRows` items in between). -/
  scroll : Nat := 0
deriving Repr, BEq, Inhabited

namespace ContextMenu

/-- The first key of `c` as the shell shows it (`KeyMap.shellKeysFor`; in the macOS GUI `Ctrl-`
is written `Cmd-` except for the keys macOS owns, `KeyMap.macLabel`). -/
def keyOf (isGui : Bool) (c : Command) : String := ((KeyMap.shellKeysFor isGui c)[0]?).getD ""

/-- A row that runs `c`. -/
def cmdItem (isGui : Bool) (c : Command) (title : String := c.title) : MenuItem :=
  { title, keys := keyOf isGui c, action := .command c }

/-- The text area: Cut / Copy (with a selection; Cut only when writable), Paste (writable), the
identifier commands (an identifier under the click, outside comments and strings), Toggle Line
Comment (writable), Select All. -/
def forText (hasSel identUnder isGui writable : Bool) (quickFix : Bool := false) (markdown : Bool := false)
    (reveal : Bool := false) : Array MenuItem := Id.run do
  let c := cmdItem isGui
  let mut out : Array MenuItem := #[]
  if hasSel && writable then out := out.push (c .cut)
  if hasSel then out := out.push (c .copy)
  if writable then out := out.push (c .paste)
  if identUnder then
    out := out ++ #[c .gotoDefinition, c .hover, c .references]
    if writable then out := out.push (c .rename)
    out := out.push (cmdItem isGui .openDocs "Open Documentation")  -- round 4 B4
  if quickFix && writable then out := out.push (c .quickFix)  -- E3: the cursor line has code actions
  if writable then out := out.push (c .toggleComment)
  -- round 4 C2: a Markdown tab's preview
  if markdown then out := out ++ #[cmdItem isGui .mdPreview "Open Preview", cmdItem isGui .mdPreviewSide "Open Preview to the Side"]
  -- round 5 B8: a Lean file in a workspace with a blueprint
  if reveal then out := out.push (cmdItem isGui .blueprintReveal "Reveal in Blueprint")
  return out.push (c .selectAll)

/-- Round 4 M2: the tree's New File… / New Folder… / Rename… / Delete… rows for `p` (`dir`: the
directory a new entry goes into: `p` itself for a directory row, its parent for a file). -/
def treeOps (p : System.FilePath) (isDir : Bool) : Array MenuItem :=
  let dir := if isDir then p else p.parent.getD p
  #[{ title := "New File…", action := .treeNew dir false },
    { title := "New Folder…", action := .treeNew dir true },
    { title := "Rename…", action := .treeRename p },
    { title := "Delete…", action := .treeDelete p }]

/-- A file tree row (round 4 M2: with New File… / New Folder… / Rename… / Delete…). -/
def forTree (p : System.FilePath) (isDir : Bool) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := if isDir then "Open / Close Folder" else "Open", action := .openPath p }] ++
  (if isDir then #[{ title := "Open as Workspace", action := .openFolder p }] else #[]) ++  -- WP4-W1
  treeOps p isDir ++
  #[{ title := "Reveal in Sidebar", action := .revealPath p },
    { title := "Copy Path", action := .copyPath p },
    cmdItem isGui .refreshTree "Refresh"]

/-- The sidebar below its last row (round 4 M2: New File… / New Folder… in `root` when there is one). -/
def forTreeEmpty (isGui : Bool := false) (root : System.FilePath := "") : Array MenuItem :=
  (if root.toString.isEmpty then #[] else
    #[{ title := "New File…", action := .treeNew root false }, { title := "New Folder…", action := .treeNew root true }]) ++
  #[cmdItem isGui .refreshTree "Refresh"]

/-- Tab `i` (`active`: it is the active tab, so the Ctrl-W / Ctrl-S keys apply to it). -/
def forTab (i : Nat) (active : Bool) (isGui : Bool := false) (writable : Bool := true) (markdown : Bool := false)
    (path : Option System.FilePath := none) : Array MenuItem :=
  #[{ title := "Close", keys := if active then keyOf isGui .closeTab else "", action := .closeTab i },
    { title := "Close Others", action := .closeOthers i }] ++
  -- F-1 (QA6-113): no Save on a read-only tab
  (if writable then #[{ title := "Save", keys := if active then keyOf isGui .save else "", action := .saveTab i }]
   else #[]) ++
  -- round 4 C2: a Markdown tab's preview
  (if markdown then #[{ title := "Open Preview", keys := if active then keyOf isGui .mdPreview else "", action := .previewTab i false },
    { title := "Open Preview to the Side", keys := if active then keyOf isGui .mdPreviewSide else "", action := .previewTab i true }]
   else #[]) ++
  -- round 4 C4: the split editor
  #[{ title := "Open to the Side", action := .openToSide i },
    { title := "Move to Other Group", action := .moveTabToOther i }] ++
  -- round 4 M2: the file commands (a tab without a file on disk: `path = none`)
  (match path with
   | some p => #[{ title := "Copy Path", action := .copyPath p }, { title := "Reveal in Sidebar", action := .revealPath p }]
   | none => #[]) ++
  (if writable then #[{ title := "Revert", action := .tabThen i .revertFile }] else #[]) ++
  #[{ title := "Diff with HEAD", action := .tabThen i .gitDiffHead },
    { title := "Compare With…", action := .tabThen i .compareWith },
    -- F-3 (QA8-319): VS Code's other close rows (last, so the rows above keep their places)
    { title := "Close to the Right", action := .closeRight i }, { title := "Close Saved", action := .closeSaved },
    { title := "Close All", action := .closeAll }]

/-- Round 5 F-3 (QA8-304): the activity bar gear's Manage menu (VS Code's: Command Palette,
Settings, Keyboard Shortcuts, Themes; IDEIL's equivalents). -/
def forManage (isGui : Bool) : Array MenuItem :=
  #[{ title := "Command Palette…", keys := keyOf isGui .palette, action := .command .palette },
    { title := "Keyboard Shortcuts", keys := keyOf isGui .help, action := .command .help },
    { title := "Color Theme…", keys := keyOf isGui .colorTheme, action := .command .colorTheme },
    { title := "Color Theme Editor", action := .command .openThemeEditor }]

/-- F-12 (QA8-108): a web tab's menu: the tab rows and Move Web Page to New Window, none of the
file rows (Save, Revert, Diff with HEAD, Compare With…: a page has no file; Open in Browser is
on its toolbar). -/
def forWebTab (i : Nat) (active : Bool) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := "Close", keys := if active then keyOf isGui .closeTab else "", action := .closeTab i },
    { title := "Close Others", action := .closeOthers i },
    { title := "Open to the Side", action := .openToSide i },
    { title := "Move to Other Group", action := .moveTabToOther i },
    { title := "Move to New Window", action := .tabThen i .webDetach }]

/-- A panel row `i` (`none`: the header, the Build tab or below the last row). -/
def forPanel (i : Option Nat) : Array MenuItem :=
  (match i with | some i => #[{ title := "Jump", keys := "Enter", action := .panelJump i }] | none => #[]) ++
  #[{ title := "Hide Panel", action := .panelClear }]

/-- WP3-T3: the terminal tab of the panel. -/
def forTerminal (isGui : Bool := false) (hasSel : Bool := false) : Array MenuItem :=
  -- F-1 (QA6-107): Copy (with a selection) and Paste
  (if hasSel then #[cmdItem isGui .copy] else #[]) ++ #[cmdItem isGui .paste,
  cmdItem isGui .killTerminal "Kill Shell", { title := "Hide Panel", action := .panelClear }]

/-- The infoview. -/
def forInfoview (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .pinInfoview "Pin / Unpin", cmdItem isGui .toggleInfoview "Toggle Infoview"]

/-- WP4-P1: a right press on the command bar's centre box: the quick-pick entry points (a mouse
path to the palette in the TUI, which has no menu bar). -/
def forBar (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .palette "Command Palette…", cmdItem isGui .quickOpen "Go to File…",
    cmdItem isGui .outline "Go to Symbol…", cmdItem isGui .gotoLine "Go to Line…"]

/-- WP4-P1: a right press inside the command palette. Round 4 W3: `Clear recently used` and,
when the press was on a recently used row (`forget? = some (title, key)`), `Forget "<title>"`;
both reopen the palette. -/
def forPalette (forget? : Option (String × String) := none) : Array MenuItem :=
  #[{ title := "Clear recently used", action := .command .clearCommandMru }] ++
  (match forget? with
   | some (t, k) => #[{ title := s!"Forget \"{t}\"", action := .forgetMru k }]
   | none => #[]) ++
  #[{ title := "Close", keys := "Esc", action := .dismiss }]

-- M2 begin: the status bar's, the gutter's and the breadcrumbs' menus

/-- Round 4 M2: the status bar's file name: Reveal in Sidebar / Copy Path / Revert (the active tab). -/
def forStatusFile (i : Nat) (p : System.FilePath) (isGui writable : Bool) : Array MenuItem :=
  #[{ title := "Reveal in Sidebar", keys := keyOf isGui .revealInSidebar, action := .revealPath p },
    { title := "Copy Path", keys := keyOf isGui .copyPath, action := .copyPath p }] ++
  (if writable then #[{ title := "Revert", action := .tabThen i .revertFile }] else #[])

/-- Round 4 M2: the status bar's `⑂ branch`: Commit… / Stash / Diff with HEAD / Refresh. -/
def forStatusBranch (isGui : Bool := false) : Array MenuItem :=
  #[cmdItem isGui .gitCommit "Commit…", cmdItem isGui .gitStash "Stash",
    cmdItem isGui .gitDiffHead "Diff with HEAD", cmdItem isGui .gitRefresh "Refresh"]

/-- Round 4 M2: the status bar's kernel / check items: the labels in full, Restart Engine, Build. -/
def forStatusKernel (kernel check : String) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := kernel, action := .dismiss }, { title := check, action := .dismiss },
    cmdItem isGui .restartEngine "Restart Engine", cmdItem isGui .build "Build Project"]

/-- Round 4 M2: the gutter's git bar on 0-based `line`: Show diff / Revert hunk / Diff with HEAD. -/
def forGitHunk (line : Nat) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := "Show diff", action := .hunkShow line }, { title := "Revert hunk", action := .hunkRevert line },
    cmdItem isGui .gitDiffHead "Diff with HEAD"]

/-- Round 4 M2: the breadcrumbs' file segment: Reveal in Sidebar / Copy Path, then the files next to
it in its directory (`siblings`, the file itself left out; at most 12). -/
def forCrumbFile (p : System.FilePath) (siblings : Array System.FilePath) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := "Reveal in Sidebar", keys := keyOf isGui .revealInSidebar, action := .revealPath p },
    { title := "Copy Path", keys := keyOf isGui .copyPath, action := .copyPath p }] ++
  ((siblings.filter (· != p)).extract 0 12).map fun q => { title := q.fileName.getD q.toString, action := .openPath q }

-- M2 end

-- M3 begin: the status bar's panel menu

/-- Round 4 M3: a right press on the status bar: the panel's tabs (Problems / Build / Terminal /
Search / Audit / Sorries / Scratchpad) and the key reference (both shells; the
terminal's mouse path to the panel without the command bar). -/
def forStatusPanel (isGui : Bool := false) (menuAt? : Option (Nat × Nat) := none) : Array MenuItem :=
  -- F-3 (QA7-303): without the command bar (and its `≡`) a first row opens the menu tree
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

-- M3 end

/-- Width of the box: a blank, the longest title, two blanks, the longest key, a blank. -/
def width (items : Array MenuItem) : Nat :=
  let w (t : String) := Ideil.Term.listWidth t.toList
  let tw := items.foldl (fun m it => max m (w it.title)) 0
  let kw := items.foldl (fun m it => max m (w it.keys)) 0
  1 + tw + (if kw > 0 then 2 + kw else 0) + 1

/-- The selected item. -/
def selected? (m : ContextMenu) : Option MenuItem := m.items[m.sel]?

-- F-3 (QA7-302) begin: a menu taller than its box scrolls (the View menu on a 24-row terminal)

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
  let scroll := if m.sel < scroll then m.sel else if m.sel ≥ scroll + rows then m.sel + 1 - rows else scroll
  { m with scroll := min scroll maxScroll }

/-- Select item `i` (clamped), scrolling it into the window. -/
def select (m : ContextMenu) (i : Nat) : ContextMenu :=
  { m with sel := min (m.items.size - 1) i }.normScroll

/-- Scroll by `d` rows (a wheel notch, the indicator rows); the selection follows into the
window, as `QuickPickState.scrollBy`. -/
def scrollBy (m : ContextMenu) (d : Int) : ContextMenu :=
  if !m.overflow then m else
  let rows := max 1 m.bodyRows
  let maxScroll := m.items.size - min m.items.size rows
  let scroll := min maxScroll (Int.toNat (max 0 (Int.ofNat m.scroll + d)))
  let sel := if m.sel < scroll then scroll else if m.sel ≥ scroll + rows then scroll + rows - 1 else m.sel
  { m with scroll, sel }

/-- The indicator row under screen cell (col, row): `some false` the `▲` row, `some true` the
`▼` row; `none` elsewhere (or a menu that does not scroll). -/
def indicatorAt (m : ContextMenu) (col row : Nat) : Option Bool :=
  if !m.overflow || !m.rect.contains col row then none
  else if row == m.rect.y then some false
  else if row + 1 == m.rect.y + m.rect.h then some true
  else none

/-- More items above / below the window (the indicator rows are dim when not). -/
def canScrollUp (m : ContextMenu) : Bool := m.overflow && m.scroll > 0
def canScrollDown (m : ContextMenu) : Bool := m.overflow && m.scroll + m.bodyRows < m.items.size

/-- The item shown on the `i`-th row of the body. -/
def itemAtBodyRow (m : ContextMenu) (i : Nat) : Option MenuItem := m.items[m.scroll + i]?

-- F-3 end

/-- Move the selection by `d`, clamped to the items (F-3: the window follows). -/
def move (m : ContextMenu) (d : Int) : ContextMenu :=
  m.select (Int.toNat (max 0 (Int.ofNat m.sel + d)))

/-- The item (index into `items`) under screen cell (col, row), if any (F-3: through the
scroll; the indicator rows are no item). -/
def rowAt (m : ContextMenu) (col row : Nat) : Option Nat :=
  if !m.rect.contains col row then none else
  let y := m.bodyY
  if row < y || row - y ≥ m.bodyRows then none else
  let i := m.scroll + (row - y)
  if i < m.items.size then some i else none

/-- Round 4 M3: the parent level's row under screen cell (col, row), if any. -/
def parentRowAt (m : ContextMenu) (col row : Nat) : Option Nat :=
  match m.parent? with
  | some p => if p.rect.contains col row && row - p.rect.y < p.items.size then some (row - p.rect.y) else none
  | none => none

/-- Round 4 M3: the parent level's box (empty for a one-level menu). -/
def parentRect (m : ContextMenu) : Rect := (m.parent?.map (·.rect)).getD {}

/-- Round 4 M3: the parent level as a menu of its own (Left / Esc in a submenu go back to it). -/
def toParent? (m : ContextMenu) : Option ContextMenu :=
  m.parent?.map fun p => { items := p.items, sel := p.sel, rect := p.rect, «from» := m.«from» }

end ContextMenu

end Ideil.UI
