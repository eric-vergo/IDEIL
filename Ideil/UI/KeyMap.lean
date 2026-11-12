import Ideil.UI.Commands
import Ideil.UI.Layout
import Ideil.Term.Width  -- M1: `helpRect`
import Ideil.Term.Input
import Ideil.UI.Event

/-!
# Key map (WP2-P1)

The key map of docs/PLAN-2.md as data: `KeyMap.table` (single keys) and `KeyMap.chords` (the
second key after the `Ctrl-K` prefix). `lookup` is focus-aware: editing commands only bind in
the editor, `F5` only in the sidebar; everything else works from any pane. The GUI sends the
same `Event`s with its modifiers set (Ctrl-Shift-P is `.key (.ctrl 'p') {ctrl, shift}`), so
the GUI extras live in the same table, marked `gui` (shown with "(GUI)" in `keysFor`).

Matching: for `.ctrl c` keys only Shift and Alt are compared (the terminal sends a bare control
byte, the GUI sets `mods.ctrl` too); every other key compares all three modifiers.
`KeyMap.keysFor` gives the display strings for the palette and the key reference, so the
documentation is generated from the same table that dispatches.
-/

namespace Ideil.UI

open Ideil.Term

/-- Where a binding applies. -/
inductive Scope | any | editor | sidebar
deriving Repr, BEq, Inhabited

structure Binding where
  key : Key
  mods : Mods := {}
  cmd : Command
  /-- Display name (`Ctrl-S`, `F8`, `Alt-Up`). -/
  label : String
  scope : Scope := .any
  /-- Only the GUI can produce it (the terminal has no distinct byte sequence). -/
  gui : Bool := false
  -- F2 begin
  /-- Round 6 F-2: `some true` only in the macOS GUI, `some false` everywhere but the macOS GUI
  (the terminal and another platform's GUI keep it): where VS Code's macOS keys differ, or where
  the macOS text keys (`Update.macTextKey`) or Option's composed characters take the key there
  (`docs/decisions/WP6-F2-keys.md`). -/
  mac : Option Bool := none
  /-- Round 6 F-2: the Control key itself in the macOS GUI (VS Code's `Ctrl--` Go Back): its label
  keeps `Ctrl-` there (not `Cmd-`) and it matches only without Cmd. -/
  control : Bool := false
  -- F2 end
deriving Repr, Inhabited

namespace KeyMap

private def sh : Mods := { shift := true }
private def al : Mods := { alt := true }
private def ct : Mods := { ctrl := true }
private def cs : Mods := { ctrl := true, shift := true }
private def ca : Mods := { ctrl := true, alt := true }

/-- The `Ctrl-K` chord prefix key. -/
def chordPrefix : Key := .ctrl 'k'

/-- Single-key bindings (docs/PLAN-2.md "Key map"; editor.md section 3). -/
def table : Array Binding := #[
  { key := .ctrl 's', cmd := .save, label := "Ctrl-S" },
  { key := .ctrl 'q', cmd := .quit, label := "Ctrl-Q" },
  { key := .ctrl 'z', cmd := .undo, label := "Ctrl-Z" },
  { key := .ctrl 'y', cmd := .redo, label := "Ctrl-Y" },
  { key := .ctrl 'z', mods := sh, cmd := .redo, label := "Ctrl-Shift-Z", gui := true },
  { key := .ctrl 'x', cmd := .cut, label := "Ctrl-X" },
  { key := .ctrl 'c', cmd := .copy, label := "Ctrl-C" },
  { key := .ctrl 'v', cmd := .paste, label := "Ctrl-V" },
  { key := .ctrl 'a', cmd := .selectAll, label := "Ctrl-A" },
  { key := .ctrl 'f', cmd := .find, label := "Ctrl-F" },
  -- F-A (QA6-A05): Cmd-H hides the app on macOS, so the GUI's replace key is Ctrl-Alt-F
  -- (shown Cmd-Alt-F on macOS, VS Code's key); a real Ctrl-H still works in the GUI
  { key := .ctrl 'f', mods := ca, cmd := .findReplace, label := "Ctrl-Alt-F", gui := true },
  { key := .ctrl 'h', cmd := .findReplace, label := "Ctrl-H", gui := true },
  { key := .fn 3, cmd := .findNext, label := "F3" },
  { key := .fn 3, mods := sh, cmd := .findPrev, label := "Shift-F3" },
  -- E3: Alt-Enter is Quick Fix; with the replace row open it still replaces all
  -- (`CodeActions.handle`; the focused find bar handles Alt-Enter itself)
  { key := .enter, mods := al, cmd := .quickFix, label := "Alt-Enter" },
  { key := .enter, mods := ca, cmd := .replaceAll, label := "Ctrl-Alt-Enter", gui := true },
  { key := .ctrl 'g', cmd := .gotoLine, label := "Ctrl-G" },
  { key := .fn 1, cmd := .palette, label := "F1" },
  { key := .ctrl 'p', mods := sh, cmd := .palette, label := "Ctrl-Shift-P", gui := true },
  { key := .ctrl 'p', cmd := .quickOpen, label := "Ctrl-P" },
  { key := .ctrl 't', cmd := .outline, label := "Ctrl-T" },
  { key := .ctrl 'o', mods := sh, cmd := .outline, label := "Ctrl-Shift-O", gui := true },
  { key := .ctrl '/', cmd := .toggleComment, label := "Ctrl-/", scope := .editor },
  { key := .ctrl 'd', cmd := .duplicateLine, label := "Ctrl-D", scope := .editor },
  { key := .up, mods := al, cmd := .moveLineUp, label := "Alt-Up", scope := .editor },
  { key := .down, mods := al, cmd := .moveLineDown, label := "Alt-Down", scope := .editor },
  -- F-2: in the macOS GUI Cmd-Shift-Up / Down select to the file's top / bottom (`macTextKey`)
  { key := .up, mods := cs, cmd := .moveLineUp, label := "Ctrl-Shift-Up", scope := .editor, mac := some false },
  { key := .down, mods := cs, cmd := .moveLineDown, label := "Ctrl-Shift-Down", scope := .editor, mac := some false },
  -- F-2: VS Code on macOS moves by word with Option-Left / Right (Cmd-Left / Right: line start / end)
  { key := .left, mods := al, cmd := .wordLeft, label := "Alt-Left", scope := .editor, gui := true, mac := some true },
  { key := .right, mods := al, cmd := .wordRight, label := "Alt-Right", scope := .editor, gui := true, mac := some true },
  { key := .left, mods := ct, cmd := .wordLeft, label := "Ctrl-Left", scope := .editor, mac := some false },
  { key := .right, mods := ct, cmd := .wordRight, label := "Ctrl-Right", scope := .editor, mac := some false },
  -- the terminal's Alt-<letter> is ESC + letter; in the macOS GUI Option-<letter> types a character
  { key := .char 'b', mods := al, cmd := .wordLeft, label := "Esc b", scope := .editor, mac := some false },
  { key := .char 'f', mods := al, cmd := .wordRight, label := "Esc f", scope := .editor, mac := some false },
  { key := .backspace, mods := al, cmd := .deleteWordLeft, label := "Alt-Backspace", scope := .editor },
  { key := .char 'd', mods := al, cmd := .deleteWordRight, label := "Alt-D", scope := .editor, mac := some false },
  { key := .delete, mods := al, cmd := .deleteWordRight, label := "Alt-Delete", scope := .editor },
  -- F-2: Cmd-Backspace / Cmd-Delete delete to the line's start / end in the macOS GUI
  { key := .backspace, mods := ct, cmd := .deleteWordLeft, label := "Ctrl-Backspace", scope := .editor,
    gui := true, mac := some false },
  { key := .delete, mods := ct, cmd := .deleteWordRight, label := "Ctrl-Delete", scope := .editor,
    gui := true, mac := some false },
  { key := .fn 8, cmd := .nextDiag, label := "F8" },
  { key := .ctrl 'e', cmd := .nextDiag, label := "Ctrl-E" },
  { key := .fn 8, mods := sh, cmd := .prevDiag, label := "Shift-F8" },
  { key := .fn 10, cmd := .problems, label := "F10" },
  { key := .fn 10, mods := sh, cmd := .contextMenu, label := "Shift-F10" },  -- WP3-U2
  { key := .ctrl 'm', mods := sh, cmd := .problems, label := "Ctrl-Shift-M", gui := true },
  { key := .fn 7, cmd := .build, label := "F7" },
  { key := .ctrl 'b', mods := sh, cmd := .build, label := "Ctrl-Shift-B", gui := true },
  { key := .ctrl 'b', cmd := .toggleSidebar, label := "Ctrl-B" },
  { key := .fn 6, cmd := .focusNext, label := "F6" },
  { key := .fn 6, mods := sh, cmd := .focusPrev, label := "Shift-F6" },
  { key := .fn 9, cmd := .toggleInfoview, label := "F9" },
  -- round 5 F-3 (QA8-319): VS Code's Toggle Panel (Cmd-J in the GUI; Ctrl-J is Enter in a terminal)
  { key := .ctrl 'j', cmd := .togglePanel, label := "Ctrl-J", gui := true },
  { key := .enter, mods := cs, cmd := .toggleInfoview, label := "Ctrl-Shift-Enter", gui := true },
  { key := .fn 12, cmd := .gotoDefinition, label := "F12" },
  { key := .ctrl ']', cmd := .gotoDefinition, label := "Ctrl-]" },
  -- F-2: VS Code's macOS Go Back / Go Forward are Control-minus / Control-Shift-minus (any pane);
  -- Option-Left / Right move by word there, so Alt-Left / Right are the terminal's (and other GUIs')
  { key := .char '-', mods := ct, cmd := .back, label := "Ctrl--", gui := true, mac := some true, control := true },
  { key := .char '-', mods := cs, cmd := .forward, label := "Ctrl-Shift--", gui := true, mac := some true,
    control := true },
  { key := .left, mods := al, cmd := .back, label := "Alt-Left", mac := some false },
  { key := .right, mods := al, cmd := .forward, label := "Alt-Right", mac := some false },
  { key := .ctrl 'o', cmd := .back, label := "Ctrl-O" },
  { key := .fn 4, cmd := .hover, label := "F4" },
  { key := .fn 12, mods := sh, cmd := .references, label := "Shift-F12" },
  { key := .fn 2, cmd := .rename, label := "F2", scope := .editor },
  -- F-3 (QA8-313): F2 in the Explorer renames its selected file (VS Code's `renameFile`)
  { key := .fn 2, cmd := .treeRename, label := "F2", scope := .sidebar },
  { key := .ctrl ' ', cmd := .completion, label := "Ctrl-Space", scope := .editor },
  { key := .ctrl 'w', cmd := .closeTab, label := "Ctrl-W" },
  { key := .pageDown, mods := ct, cmd := .nextTab, label := "Ctrl-PgDn" },
  { key := .pageUp, mods := ct, cmd := .prevTab, label := "Ctrl-PgUp" },
  -- F-2: no key in the macOS GUI (Cmd-Shift-Left / Right select to the line's start / end there;
  -- VS Code has no default key): the View menu, the palette, the sash
  { key := .left, mods := cs, cmd := .sidebarNarrower, label := "Ctrl-Shift-Left", mac := some false },
  { key := .right, mods := cs, cmd := .sidebarWider, label := "Ctrl-Shift-Right", mac := some false },
  -- F-1 (QA6-110): the infoview border moves left (wider) / right (narrower)
  { key := .left, mods := ca, cmd := .infoviewWider, label := "Ctrl-Alt-Left" },
  { key := .right, mods := ca, cmd := .infoviewNarrower, label := "Ctrl-Alt-Right" },
  -- F-A (QA6-A09): from any pane (it was sidebar-only, so F5 in the editor did nothing)
  { key := .fn 5, cmd := .refreshTree, label := "F5" },
  { key := .char '=', mods := ct, cmd := .zoomIn, label := "Ctrl-=", gui := true },
  { key := .char '-', mods := ct, cmd := .zoomOut, label := "Ctrl--", gui := true },
  { key := .char '0', mods := ct, cmd := .zoomReset, label := "Ctrl-0", gui := true },
  { key := .ctrl 'l', cmd := .redraw, label := "Ctrl-L" },
  { key := .ctrl 'r', cmd := .restartEngine, label := "Ctrl-R" },
  -- WP3-T3: the terminal panel (Alt-backtick is ESC + backtick in a terminal, Ctrl-backtick is 0x00)
  { key := .char '`', mods := al, cmd := .toggleTerminal, label := "Alt-`" },
  { key := .char '`', mods := ct, cmd := .toggleTerminal, label := "Ctrl-`", gui := true },
  -- WP3-U5: find / replace in files (Alt-Shift-F is ESC F in a terminal)
  { key := .char 'F', mods := al, cmd := .findInFiles, label := "Alt-Shift-F", mac := some false },
  { key := .ctrl 'f', mods := cs, cmd := .findInFiles, label := "Ctrl-Shift-F", gui := true },
  { key := .ctrl 'h', mods := cs, cmd := .replaceInFiles, label := "Ctrl-Shift-H", gui := true },
  -- E3: code actions (Alt-Enter above; Cmd-. arrives as Ctrl-.)
  { key := .char '.', mods := ct, cmd := .quickFix, label := "Ctrl-.", gui := true },
  { key := .ctrl 'v', mods := sh, cmd := .mdPreview, label := "Ctrl-Shift-V", gui := true },  -- round 4 C2
  { key := .ctrl '\\', cmd := .splitEditor, label := "Ctrl-\\" },  -- round 4 C4 (0x1c in a terminal)
  { key := .char '1', mods := ct, cmd := .focusGroup1, label := "Ctrl-1", gui := true },
  { key := .char '2', mods := ct, cmd := .focusGroup2, label := "Ctrl-2", gui := true },
  { key := .ctrl 'd', mods := sh, cmd := .openDocs, label := "Ctrl-Shift-D", gui := true },  -- round 4 B4
  -- A3 begin: VS Code's find toggles (Cmd-Option-C / W / R; Alt-C / W / R in the TUI find bar)
  { key := .ctrl 'c', mods := ca, cmd := .findToggleCase, label := "Ctrl-Alt-C", gui := true },
  { key := .ctrl 'w', mods := ca, cmd := .findToggleWord, label := "Ctrl-Alt-W", gui := true },
  { key := .ctrl 'r', mods := ca, cmd := .findToggleRegex, label := "Ctrl-Alt-R", gui := true }]
  -- A3 end

/-- Second keys after `Ctrl-K` (`Ctrl-I` is the Tab byte in a terminal). -/
def chords : Array Binding := #[
  { key := .ctrl 'p', cmd := .pinInfoview, label := "Ctrl-K Ctrl-P" },
  { key := .tab, cmd := .hover, label := "Ctrl-K Ctrl-I" },
  { key := .ctrl 'i', cmd := .hover, label := "Ctrl-K Ctrl-I", gui := true },
  { key := .ctrl 'c', cmd := .toggleComment, label := "Ctrl-K Ctrl-C", scope := .editor },
  { key := .ctrl 'u', cmd := .toggleComment, label := "Ctrl-K Ctrl-U", scope := .editor },
  { key := .ctrl 'f', cmd := .findInFiles, label := "Ctrl-K Ctrl-F" },  -- WP3-U5
  { key := .char 'v', cmd := .mdPreviewSide, label := "Ctrl-K V" },  -- round 4 C2
  { key := .char '1', cmd := .focusGroup1, label := "Ctrl-K 1" },  -- round 4 C4
  { key := .char '2', cmd := .focusGroup2, label := "Ctrl-K 2" },
  { key := .char 'j', cmd := .joinEditors, label := "Ctrl-K J" },
  { key := .char 'o', cmd := .focusOtherGroup, label := "Ctrl-K O" }]

def _root_.Ideil.UI.Scope.allows : Scope → Focus → Bool
  | .any, _ => true
  | .editor, f => f == .editor
  | .sidebar, f => f == .sidebar

/-- Whether binding `b` matches key `k` with modifiers `m` (a `control` binding only without Cmd). -/
def _root_.Ideil.UI.Binding.matches (b : Binding) (k : Key) (m : Mods) : Bool :=
  b.key == k && b.mods.shift == m.shift && b.mods.alt == m.alt && !(b.control && m.cmd) &&
    (match k with | .ctrl _ => true | _ => b.mods.ctrl == m.ctrl)

-- F2 begin
/-- Round 6 F-2: whether a shell is the macOS GUI (the GUI on macOS; the terminal never is). -/
def macGui (gui : Bool) : Bool := gui && System.Platform.isOSX

/-- Round 6 F-2: whether binding `b` exists in a shell that is (`mac`) or is not the macOS GUI. -/
def _root_.Ideil.UI.Binding.inShell (b : Binding) (mac : Bool) : Bool :=
  match b.mac with
  | some m => m == mac
  | none => true
-- F2 end

/-- Normalise the legacy keys: `ctrlHome`/`ctrlEnd` are Home/End with Ctrl. -/
def normalize (k : Key) (m : Mods) : Key × Mods :=
  match k with
  | .ctrlHome => (.home, { m with ctrl := true })
  | .ctrlEnd => (.endKey, { m with ctrl := true })
  | _ => (k, m)

private def find? (bs : Array Binding) (f : Focus) (k : Key) (m : Mods) (mac : Bool) : Option Command :=
  let (k, m) := normalize k m
  (bs.find? fun b => b.inShell mac && b.scope.allows f && b.matches k m).map (·.cmd)

/-- The command bound to event `e` in focus `f`, if any (not the chord prefix itself); `mac`: the
macOS GUI's keys (`macGui`), else the terminal's and other GUIs'. -/
def lookup (f : Focus) (e : Event) (mac : Bool := false) : Option Command :=
  match e with
  | .key k m => find? table f k m mac
  | _ => none

/-- The command bound to the second key of a `Ctrl-K` chord. -/
def lookupChord (f : Focus) (e : Event) (mac : Bool := false) : Option Command :=
  match e with
  | .key k m => find? chords f k m mac
  | _ => none

/-- Whether `e` is the `Ctrl-K` chord prefix. -/
def isChordPrefix (e : Event) : Bool :=
  match e with
  | .key k m => k == chordPrefix && !m.shift && !m.alt
  | _ => false

/-- Display strings of the keys bound to `c` (GUI-only ones marked), table order. -/
def keysFor (c : Command) : Array String :=
  let one (b : Binding) := if b.gui then b.label ++ " (GUI)" else b.label
  let labels := ((table ++ chords).filter (·.cmd == c)).map one
  labels.foldl (fun acc l => if acc.contains l then acc else acc.push l) #[]

/-- Terminal keys only (the key reference in the TUI and the palette). -/
def tuiKeysFor (c : Command) : Array String :=
  let labels := ((table ++ chords).filter fun b => b.cmd == c && !b.gui && b.inShell false).map (·.label)
  labels.foldl (fun acc l => if acc.contains l then acc else acc.push l) #[]

/-- F-A (QA6-A05/A07): keys whose `Cmd-` form macOS keeps for itself (Hide, Spotlight, the
app switcher): the GUI never receives them, so they are shown with `Ctrl-`. -/
def macOwned (label : String) : Bool :=
  label == "Ctrl-H" || label == "Ctrl-Space" || label == "Ctrl-Tab" || label == "Ctrl-`"

/-- The GUI label of a key on macOS: `Ctrl-` written `Cmd-` (the GUI reads Cmd as Ctrl), except
for the keys macOS owns (`macOwned`). -/
def macLabel (l : String) : String := if macOwned l then l else l.replace "Ctrl-" "Cmd-"

/-- Round 6 F-2: the label of binding `b` in the macOS app, `none` when the app does not have it
(`Binding.mac`): `Ctrl-` written `Cmd-` (`macLabel`) except for a `control` binding. Platform
independent, so the manual's tables are the same wherever they are generated. -/
def appLabel (b : Binding) : Option String :=
  if !b.inShell true then none else some (if b.control then b.label else macLabel b.label)

/-- F1b (QA5-10): the keys the GUI shows: its own bindings first, then the shared ones, with
`Ctrl-` written `Cmd-` on macOS (`appLabel`; round 6 F-2: only the bindings the macOS GUI has). -/
def guiKeysFor (c : Command) : Array String :=
  let mac := macGui true
  let bs := (table ++ chords).filter fun b => b.cmd == c && b.inShell mac
  let label (b : Binding) : String := if mac then (appLabel b).getD b.label else b.label
  let labels := (bs.filter (·.gui) ++ bs.filter (!·.gui)).map label
  labels.foldl (fun acc l => if acc.contains l then acc else acc.push l) #[]

/-- F-1 (QA6-101/105): the binding whose key a GUI menu item shows as its key equivalent
(`guiKeysFor`'s first label, gui bindings first); `none` for chords. When the menu bar consumes
that key equivalent, the GUI turns the menu choice back into this key (`IdeilGui.Menu.eventOf`),
so a pending chord or a quit / close prompt sees the key. -/
def guiBindingFor (c : Command) : Option Binding :=
  let bs := (table ++ chords).filter fun b => b.cmd == c && b.inShell (macGui true)
  match (bs.filter (·.gui) ++ bs.filter (!·.gui))[0]? with
  | some b => if b.label.contains ' ' then none else some b
  | none => none

/-- The keys of `c` for the shell: `guiKeysFor` in the GUI, `tuiKeysFor` in the terminal. -/
def shellKeysFor (gui : Bool) (c : Command) : Array String :=
  if gui then guiKeysFor c else tuiKeysFor c

/-- One key-reference line per command that has terminal keys: `keys  title`. -/

def referenceLines (gui : Bool := false) : Array String :=
  Command.all.filterMap fun c =>
    -- F-1 (QA6-109): the GUI lists its own keys (`Cmd-S`), as its menus and palette do
    let ks := ", ".intercalate (shellKeysFor gui c).toList
    if ks.isEmpty then none else
    some (ks ++ String.ofList (List.replicate (22 - min 22 ks.length) ' ') ++ " " ++ c.title)

/-- The key reference (palette entry "Help: Key Reference"): the title row, then one line
per bound command (so it cannot drift from the dispatch), then the status-bar legend. -/
def helpLines (gui : Bool := false) : Array String :=
  #["IDEiL keys (Esc closes, Up/Down scroll)"] ++ referenceLines gui ++ #[
  "",
  "Arrows, Home/End, PgUp/PgDn  move (Shift selects)",
  "Enter / Tab                  new line / two spaces",
  -- F-2: Option-<digit> types a character in the macOS GUI; VS Code's key there is Control-<digit>
  if macGui gui then "Ctrl-1..9                    switch tab" else "Alt-1..9                     switch tab",
  "",
  "E / W / I            error / warning / info on the line",
  "engine ✓ / ⟳ / ✗     idle / checking / failed",
  "kernel / check       who type-checks; re-check on save"]

/-- Largest useful key-reference scroll in a window of `rows` rows (see `View.drawHelp`). -/
def helpMaxScroll (rows : Nat) (gui : Bool := false) : Nat :=
  let h := min ((helpLines gui).size + 2) (rows - 1)
  let body := (helpLines gui).size - 1
  body - min body (h - 3)

-- M1 begin: the key reference's geometry (was `View.helpRect`; the reducer's mouse needs it)

/-- The key reference box (status bar kept visible). -/
def helpRect (cols rows : Nat) (gui : Bool) : Rect :=
  let rows := rows - 1
  let helpLines := helpLines gui
  let inner := helpLines.foldl (fun m l => max m (Ideil.Term.listWidth l.toList)) 0 + 2
  let w := min (inner + 2) cols
  let h := min (helpLines.size + 2) rows
  ⟨(cols - w) / 2, (rows - h) / 2, w, h⟩

/-- Round 4 M1: the `[×]` close button on the title row: `(x, width)` (3 cells before the frame). -/
def helpCloseCells (r : Rect) : Nat × Nat := (r.x + r.w - 5, 3)

/-- Round 4 M1: whether (`col`, `row`) is on the key reference's `[×]`. -/
def helpCloseAt (cols rows : Nat) (gui : Bool) (col row : Nat) : Bool :=
  let r := helpRect cols rows gui
  let (x, w) := helpCloseCells r
  row == r.y + 1 && x ≤ col && col < x + w

-- M1 end

end KeyMap

end Ideil.UI
