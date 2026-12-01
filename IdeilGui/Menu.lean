/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.KeyMap
import Ideil.UI.MenuTree

/-!
# The macOS menu bar

The menu bar as data. `menus` lists the top-level menus and their entries; an entry either runs
an editor `Command` (the C side, `c/ideil_gui_menu.m`, queues the entry's id, which is its
index in `flat`, and `IdeilGui.readInput` turns it into an event, `eventOf`) or is a native
AppKit item (`native`: a selector sent to the responder chain, e.g. `hide:`). The command menus
are those of the shared menu tree (`Ideil.UI.MenuTree`), which the terminal's menus use too.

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

/-- One entry of a menu. -/
structure MenuEntry where
  /-- The item's title; `""`: a separator. -/
  title : String
  /-- The editor command the item runs (`none`: a native item or a separator). -/
  cmd : Option Command := none
  /-- An explicit key label (native items); `""`: the command's first GUI key (`keyEquiv`). -/
  key : String := ""
  /-- A native AppKit selector (`hide:`); `""`: the entry runs `cmd`. -/
  native : String := ""
deriving Repr, Inhabited

private def nat (title native : String) (key : String := "") : MenuEntry := { title, native, key }
private def sep : MenuEntry := { title := "" }

/-- The application menu (native items; Quit goes through IDEiL's own confirmation, not
`terminate:`). -/
def appMenu : String × Array MenuEntry :=
  ("IDEiL", #[nat "About IDEiL" "orderFrontStandardAboutPanel:", sep,
    nat "Hide IDEiL" "hide:" "Cmd-H", nat "Hide Others" "hideOtherApplications:" "Cmd-Alt-H",
    nat "Show All" "unhideAllApplications:", sep,
    { title := "Quit IDEiL", cmd := some .quit }])

/-- The Window menu (native items). -/
def windowMenu : String × Array MenuEntry :=
  ("Window", #[nat "Minimize" "performMiniaturize:" "Cmd-M", nat "Zoom" "performZoom:", sep,
    nat "Bring All to Front" "arrangeInFront:"])

/-- A command menu of the shared tree (`Ideil.UI.MenuTree.menus`) as menu-bar
entries: the `tuiOnly` entries (Quit, Redraw Screen) left out, separators kept. -/
def ofTree (name : String) : String × Array MenuEntry :=
  (name, (MenuTree.guiEntries name).map fun e =>
    -- the Help menu's About IDEiL is AppKit's About panel, as in the application menu
    if e.cmd == some .helpAbout then nat e.title "orderFrontStandardAboutPanel:"
    else { title := e.title, cmd := e.cmd })

/-- The menu bar, left to right (the first menu is the application menu): `IDEiL`, then the
command menus of `Ideil.UI.MenuTree` (File, Edit, View, Go, Lean, Git, Blueprint, Terminal), then
`Window`, then `Help` (macOS order; the C side makes it AppKit's Help menu, which
adds the menu search field). -/
def menus : Array (String × Array MenuEntry) :=
  #[appMenu] ++ (MenuTree.names.filter (· != "Help")).map ofTree ++ #[windowMenu, ofTree "Help"]

/-- Every entry with its menu, in menu-bar order; an entry's id is its index here. -/
def flatWithMenu : Array (String × MenuEntry) :=
  menus.foldl (fun acc (m, es) => acc ++ es.map (m, ·)) #[]

/-- Every entry in menu-bar order; an entry's id is its index here. -/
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
      | some n =>
          if 1 ≤ n && n ≤ 12 then some (String.singleton (Char.ofNat (0xF703 + n))) else none
      | none => none
    else none

private partial def specGo (l : String) (m : Nat) : String :=
  if l.startsWith "Cmd-" && l.length > 4 then specGo (l.drop 4).toString (m ||| 1)
  else if l.startsWith "Ctrl-" && l.length > 5 then
    -- on macOS a `Ctrl-` label left is the Control key itself (`Binding.control`)
    specGo (l.drop 5).toString (m ||| (if System.Platform.isOSX then 8 else 1))
  else if l.startsWith "Shift-" && l.length > 6 then specGo (l.drop 6).toString (m ||| 2)
  else if l.startsWith "Alt-" && l.length > 4 then specGo (l.drop 4).toString (m ||| 4)
  else if l.contains ' ' then "" else
  match keyChar l with
  | some k => (Char.ofNat (48 + m)).toString ++ k
  | none => ""

/-- The C side's key spec of a key label: one modifier character (`'0'` plus bit 0 Cmd, bit 1
Shift, bit 2 Option, bit 3 Control), then the key equivalent's characters; `""`: no key
equivalent. `Ctrl-` counts as Cmd off macOS (where `guiKeysFor` keeps it); on macOS a remaining
`Ctrl-` is the Control key (Go Back's `Ctrl--`), except for a key macOS owns
(`KeyMap.macOwned`: none), as chords and `Esc b` get none. -/
def keySpec (label : String) : String :=
  if System.Platform.isOSX && KeyMap.macOwned label then "" else specGo label 0

/-- The lines for `ideil_gui_menu_build`: `menu\ttitle\tkeyspec\tid`. -/
def encode : Array String :=
  flatWithMenu.zipIdx.map fun ((m, e), i) =>
    let id := if e.native.isEmpty then toString i else e.native
    s!"{m}\t{e.title}\t{if e.title.isEmpty then "" else keySpec e.label}\t{id}"

/-- The command of menu id `i` (`none`: unknown id, a separator or a native item). -/
def commandOf (i : Nat) : Option Command := flat[i]?.bind (·.cmd)

/-- Bit 16 of a polled menu id: the item fired from its key equivalent (a key-down event). -/
def keyFlag : Nat := 0x10000

/-- The event of a polled menu id. A choice made with the mouse is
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
        let viaCtrl := b.label.startsWith "Ctrl-" && !KeyMap.macOwned b.label && !b.control
        -- on macOS a key the menu bar took is the app's (Cmd held): the terminal panel passes
        -- it on (`State.termPassThrough`), as it does every Cmd chord
        let cmd := System.Platform.isOSX && !b.control
        .key b.key (if viaCtrl then { b.mods with ctrl := true, cmd } else { b.mods with cmd })
    asKey.getD (.app (.command c))

end IdeilGui.Menu
