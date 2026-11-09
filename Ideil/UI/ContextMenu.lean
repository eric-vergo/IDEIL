import Ideil.UI.Commands
import Ideil.UI.Layout
import Ideil.UI.KeyMap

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
deriving Repr, BEq, Inhabited

structure MenuItem where
  title : String
  /-- The first key of the command in this shell (`""`: none). -/
  keys : String := ""
  action : MenuAction
deriving Repr, BEq, Inhabited

structure ContextMenu where
  items : Array MenuItem
  sel : Nat := 0
  /-- Screen cells of the menu box (one row per item). -/
  rect : Rect := {}
  /-- The region the menu was opened on. -/
  «from» : Region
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
def forText (hasSel identUnder isGui writable : Bool) (quickFix : Bool := false) (markdown : Bool := false) : Array MenuItem := Id.run do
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
  return out.push (c .selectAll)

/-- A file tree row. -/
def forTree (p : System.FilePath) (isDir : Bool) (isGui : Bool := false) : Array MenuItem :=
  #[{ title := if isDir then "Open / Close Folder" else "Open", action := .openPath p }] ++
  (if isDir then #[{ title := "Open as Workspace", action := .openFolder p }] else #[]) ++  -- WP4-W1
  #[{ title := "Reveal in Sidebar", action := .revealPath p },
    { title := "Copy Path", action := .copyPath p },
    cmdItem isGui .refreshTree "Refresh"]

/-- The sidebar below its last row. -/
def forTreeEmpty (isGui : Bool := false) : Array MenuItem := #[cmdItem isGui .refreshTree "Refresh"]

/-- Tab `i` (`active`: it is the active tab, so the Ctrl-W / Ctrl-S keys apply to it). -/
def forTab (i : Nat) (active : Bool) (isGui : Bool := false) (writable : Bool := true) (markdown : Bool := false) : Array MenuItem :=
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
    { title := "Move to Other Group", action := .moveTabToOther i }]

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

/-- Width of the box: a blank, the longest title, two blanks, the longest key, a blank. -/
def width (items : Array MenuItem) : Nat :=
  let w (t : String) := Ideil.Term.listWidth t.toList
  let tw := items.foldl (fun m it => max m (w it.title)) 0
  let kw := items.foldl (fun m it => max m (w it.keys)) 0
  1 + tw + (if kw > 0 then 2 + kw else 0) + 1

/-- The selected item. -/
def selected? (m : ContextMenu) : Option MenuItem := m.items[m.sel]?

/-- Move the selection by `d`, clamped to the items. -/
def move (m : ContextMenu) (d : Int) : ContextMenu :=
  { m with sel := min (m.items.size - 1) (Int.toNat (max 0 (Int.ofNat m.sel + d))) }

/-- The item row under screen cell (col, row), if any. -/
def rowAt (m : ContextMenu) (col row : Nat) : Option Nat :=
  if m.rect.contains col row && row - m.rect.y < m.items.size then some (row - m.rect.y) else none

end ContextMenu

end Ideil.UI
