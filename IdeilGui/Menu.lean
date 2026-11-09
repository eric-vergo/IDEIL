import Ideil.UI.KeyMap

/-!
# macOS menu bar (WP3-U3)

The menu bar as data. `menus` lists the top-level menus and their entries; an entry either runs
an editor `Command` (the C side, `c/ideil_gui_menu.m`, queues the entry's id, which is its
index in `flat`, and `IdeilGui.readInput` turns it into `Event.app (.command c)`) or is a
native AppKit item (`native`: a selector sent to the responder chain, e.g. `hide:`).

Key equivalents are the GUI's own key labels (`KeyMap.guiKeysFor`, `Cmd-` for `Ctrl-` on macOS),
rendered by `keySpec`; chords (`Cmd-K Cmd-P`), `Esc b` and the keys macOS keeps for itself
(`Ctrl-H`, `Ctrl-Space`) get none. The equivalents of the command menus are shown only: the
key itself still reaches the editor through GLFW (the menus' delegate claims no key
equivalent, `menuHasKeyEquivalent:` in the C side), so Cmd-V in the find bar still pastes into
the query. The App and Window menus keep their native key equivalents (Cmd-H, Cmd-Q, Cmd-M).

`encode` is what the C side receives once, after the window opens: one line per entry,
`menu\ttitle\tkeyspec\tid` (`id` a number, or the native selector ending in `:`; a separator has
an empty title).
-/

namespace IdeilGui.Menu

open Ideil.UI Ideil.Term

structure MenuEntry where
  /-- `""`: a separator. -/
  title : String
  cmd : Option Command := none
  /-- An explicit key label (native items); `""`: the command's first GUI key (`keyEquiv`). -/
  key : String := ""
  /-- A native AppKit selector (`hide:`); `""`: the entry runs `cmd`. -/
  native : String := ""
deriving Repr, Inhabited

private def c (title : String) (cmd : Command) : MenuEntry := { title, cmd := some cmd }
private def nat (title native : String) (key : String := "") : MenuEntry := { title, native, key }
private def sep : MenuEntry := { title := "" }

/-- The menu bar, left to right (the first menu is the application menu). -/
def menus : Array (String × Array MenuEntry) := #[
  ("IDEIL", #[nat "About IDEIL" "orderFrontStandardAboutPanel:", sep,
    nat "Hide IDEIL" "hide:" "Cmd-H", nat "Hide Others" "hideOtherApplications:" "Cmd-Alt-H",
    nat "Show All" "unhideAllApplications:", sep,
    -- Quit goes through IDEIL's own confirmation (dirty buffers), not `terminate:`
    { title := "Quit IDEIL", cmd := some .quit }]),
  -- WP4-W1: Open File / Folder / Recent, Close Folder (`Open…` = Go to File… stays in Go)
  ("File", #[c "New File" .newFile, c "Open File…" .openFileDialog, c "Open Folder…" .openFolder,
    c "Open Recent…" .openRecent, c "Close Folder" .closeWorkspace, sep,
    c "Save" .save, c "Save All" .saveAll, sep,
    c "Restore from Recovery Copy" .restoreRecovery, sep, c "Close Tab" .closeTab]),
  ("Edit", #[c "Undo" .undo, c "Redo" .redo, sep,
    c "Cut" .cut, c "Copy" .copy, c "Paste" .paste, c "Select All" .selectAll, sep,
    c "Find" .find, c "Replace" .findReplace, c "Find Next" .findNext, c "Find Previous" .findPrev, sep,
    c "Find in Files…" .findInFiles,  -- WP3-U5
    c "Replace in Files…" .replaceInFiles, sep,
    c "Toggle Line Comment" .toggleComment, c "Quick Fix…" .quickFix]),  -- E3
  ("View", #[c "Toggle Sidebar" .toggleSidebar, c "Toggle Infoview" .toggleInfoview,
    c "Problems" .problems, c "Build Project" .build, c "Cancel Build" .buildCancel, sep,  -- round 4 B1: Cancel Build
    c "Command Palette…" .palette, c "Key Reference" .help, sep,
    c "Zoom In" .zoomIn, c "Zoom Out" .zoomOut, c "Reset Zoom" .zoomReset, sep,
    c "Color Theme Editor" .openThemeEditor,  -- WP3-U10b
    c "Change Language Mode…" .changeLanguage,  -- round 4 C1
    c "Markdown: Open Preview" .mdPreview, c "Open Preview to the Side" .mdPreviewSide,  -- round 4 C2
    c "Welcome" .showWelcome,  -- WP4-W1
    c "Split Editor Right" .splitEditor,  -- round 4 C4
    c "Join Editors" .joinEditors,
    c "Focus Other Editor Group" .focusOtherGroup,
    c "Reopen Session Tabs" .restoreSession,  -- round 4 W2
    c "Open URL in Web View…" .openUrlInWebView, c "Close Web View" .closeWebView]),  -- round 4 B3
  ("Go", #[c "Go to Definition" .gotoDefinition,
    c "Open Documentation" .openDocs,  -- round 4 B4
    c "Back" .back, c "Forward" .forward, sep,
    c "Go to File…" .quickOpen, c "Go to Line…" .gotoLine, c "Go to Symbol…" .outline, sep,
    c "Next Problem" .nextDiag, c "Previous Problem" .prevDiag, sep,
    c "Next Tab" .nextTab, c "Previous Tab" .prevTab, sep,
    c "Git: Diff with HEAD" .gitDiffHead]),  -- WP3-U7
  -- round 4 B1 (B-common): the Blueprint menu; B5/B6 append Work Queue, Sorry Tracker, Scratchpad
  ("Blueprint", #[c "Build" .blueprintBuild, c "Build and Serve" .blueprintServe, c "Stop Server" .blueprintStop, sep,
    c "Open" .blueprintOpen, c "Open in Web View" .blueprintOpenWeb, c "Open in Browser" .blueprintOpenBrowser, sep,
    c "Work Queue" .blueprintWorkQueue, c "Sorry Tracker" .sorryTracker,  -- round 4 B5
    c "Scratchpad" .scratchpad]),  -- round 4 B6
  ("Window", #[nat "Minimize" "performMiniaturize:" "Cmd-M", nat "Zoom" "performZoom:", sep,
    nat "Bring All to Front" "arrangeInFront:"])]

/-- Every entry with its menu, in menu-bar order; an entry's id is its index here. -/
def flatWithMenu : Array (String × MenuEntry) :=
  menus.foldl (fun acc (m, es) => acc ++ es.map (m, ·)) #[]

def flat : Array MenuEntry := flatWithMenu.map (·.2)

/-- The GUI key label of `c` shown in the menu: its first GUI key, `""` when it has none. -/
def keyEquiv (c : Command) : String := ((KeyMap.guiKeysFor c)[0]?).getD ""

/-- The key label an entry shows: its explicit `key`, else its command's `keyEquiv`. -/
def MenuEntry.label (e : MenuEntry) : String :=
  if !e.key.isEmpty then e.key else (e.cmd.map keyEquiv).getD ""

/-- AppKit's function-key characters (`NSF1FunctionKey` = U+F704, arrows U+F700..F703). -/
private def keyChar (k : String) : Option String :=
  match k with
  | "Enter" => some "\r" | "Backspace" => some "\x08"
  | "Up" => some "" | "Down" => some "" | "Left" => some "" | "Right" => some ""
  | "PgUp" => some "" | "PgDn" => some "" | "Delete" => some ""
  | _ =>
    if k.length == 1 then (if k == "\t" || k == " " then none else some k.toLower) else
    if k.startsWith "F" then
      match (k.drop 1).toString.toNat? with
      | some n => if 1 ≤ n && n ≤ 12 then some (String.singleton (Char.ofNat (0xF703 + n))) else none
      | none => none
    else none

private partial def specGo (l : String) (m : Nat) : String :=
  if l.startsWith "Cmd-" && l.length > 4 then specGo (l.drop 4).toString (m ||| 1)
  else if l.startsWith "Ctrl-" && l.length > 5 then
    if System.Platform.isOSX then "" else specGo (l.drop 5).toString (m ||| 1)
  else if l.startsWith "Shift-" && l.length > 6 then specGo (l.drop 6).toString (m ||| 2)
  else if l.startsWith "Alt-" && l.length > 4 then specGo (l.drop 4).toString (m ||| 4)
  else if l.contains ' ' then "" else
  match keyChar l with
  | some k => toString m ++ k
  | none => ""

/-- The C side's key spec of a key label: one modifier digit (bit 0 Cmd, bit 1 Shift, bit 2
Option), then the key equivalent's characters; `""`: no key equivalent. `Ctrl-` counts as Cmd
off macOS (where `guiKeysFor` keeps it); on macOS a remaining `Ctrl-` is a key macOS owns
(`KeyMap.macOwned`) and gets none, as do chords and `Esc b`. -/
def keySpec (label : String) : String := specGo label 0

/-- The lines for `ideil_gui_menu_build`: `menu\ttitle\tkeyspec\tid`. -/
def encode : Array String :=
  flatWithMenu.zipIdx.map fun ((m, e), i) =>
    let id := if e.native.isEmpty then toString i else e.native
    s!"{m}\t{e.title}\t{if e.title.isEmpty then "" else keySpec e.label}\t{id}"

/-- The command of menu id `i` (`none`: unknown id, a separator or a native item). -/
def commandOf (i : Nat) : Option Command := flat[i]?.bind (·.cmd)

/-- F-1: bit 16 of a polled menu id: the item fired from its key equivalent (a key-down event). -/
def keyFlag : Nat := 0x10000

/-- F-1 (QA6-101/105): the event of a polled menu id. A choice made with the mouse is
`AppMsg.command` (modes and overlays close first, `State.menuCommand`). A choice the menu bar
took from its key equivalent (`keyFlag`) is that key again, as GLFW would have sent it (Ctrl and,
on macOS, Cmd held for a `Ctrl-` label), so a pending `Cmd-K` chord, the quit and close prompts
("Cmd-Q again discards") and the terminal's pass-through see the key and not a fresh command. -/
def eventOf (i : Nat) : Option Event :=
  match commandOf (i % keyFlag) with
  | none => none
  | some c =>
    let asKey : Option Event := if i < keyFlag then none else
      (KeyMap.guiBindingFor c).map fun b =>
        let viaCtrl := b.label.startsWith "Ctrl-" && !KeyMap.macOwned b.label
        .key b.key (if viaCtrl then { b.mods with ctrl := true, cmd := System.Platform.isOSX } else b.mods)
    asKey.getD (.app (.command c))

end IdeilGui.Menu
