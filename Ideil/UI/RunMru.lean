/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore

/-!
# Recently used commands in the palette

`State.commandMru` holds the keys (`Command.key`) of the commands the user ran from the command
palette or the macOS menu bar, newest first, at most `mruMax`. The two choke points call
`recordThen`: `quickPickAccept`'s `.command` arm (palette mode only: the Color Theme and language
picks do not count) and `menuCommand`. Keys never count (they do not go through either), and
neither do context-menu entries (mouse shortcuts for keys). `Command.hidden` (`acceptPathPick`,
`setLanguage`) and `Command.noMru` commands (`clearCommandMru`, `palette`, `quit`) are never
recorded.

The palette lists the MRU first (`QuickPick.commandItems gui mru`); each MRU row has a `×`
(`PickAction.forgetMru key` → `forgetMruInPick`, the pick stays open). The palette's right-press
menu (`ContextMenu.forPalette`) offers `Clear recently used` (`Command.clearCommandMru`) and, on an
MRU row, `Forget "<title>"` (`MenuAction.forgetMru`); both reopen the palette.

Persistence: with `mruOn` every change sends `AppJob.saveCommandMru keys` (written synchronously
by the shell to `~/.config/ideil/commands`, `Ideil.Project.Config.saveCommands`); `initialState`
loads it (`Config.loadCommands`).
-/

namespace Ideil.UI

namespace State

/-- Most recently used commands kept. -/
def mruMax : Nat := 10

/-- The save job for the current list (none when the MRU is not persisted). -/
def mruSave (s : State) : Array Cmd :=
  if s.mruOn then #[.io (.saveCommandMru s.commandMru)] else #[]

/-- Put `c` first in the recently used list (unless `Command.noMru`), with the save job. -/
def recordCommand (s : State) (c : Command) : State × Array Cmd :=
  if c.noMru || c.hidden then (s, #[]) else
  let k := c.key
  let mru := (#[k] ++ s.commandMru.filter (· != k)).extract 0 mruMax
  if mru == s.commandMru then (s, #[]) else
  let s := { s with commandMru := mru }
  (s, s.mruSave)

/-- A choke point: record `c` when `on`, then run `k` (the record's save job goes first). -/
def recordThen (s : State) (c : Command) (on : Bool) (k : State → State × Array Cmd) :
    State × Array Cmd :=
  let (s1, c1) := if on then s.recordCommand c else (s, #[])
  let (s2, c2) := k s1
  (s2, c1 ++ c2)

/-- Drop `key` from the recently used list, with the save job. -/
def forgetMruKey (s : State) (key : String) : State × Array Cmd :=
  if !s.commandMru.contains key then (s, #[]) else
  let s := { s with commandMru := s.commandMru.filter (· != key) }
  (s, s.mruSave)

/-- The `×` of an MRU row in the open palette `q`: forget `key` and show the rebuilt list, the
pick kept open (query kept, selection clamped). -/
def forgetMruInPick (s : State) (q : QuickPickState) (key : String) : State × Array Cmd :=
  let (s, cs) := s.forgetMruKey key
  let q' := { q with mru := s.commandMru }.refresh
  let sel := min q.sel (q'.filtered.size - 1)
  ({ s with overlay := some (.quickPick { q' with sel, scroll := min q.scroll sel }) }, cs)

/-- `MenuAction.forgetMru key` (the palette's right-press menu): forget it, reopen the palette. -/
def forgetMruReopen (s : State) (key : String) : State × Array Cmd :=
  let (s, cs) := s.forgetMruKey key
  (s.openQuickPick .commands, cs)

/-- `Palette: Clear Recently Used`: empty the list and reopen the palette to show it. -/
def clearCommandMru (s : State) : State × Array Cmd :=
  let s := { s with commandMru := #[], message := "Recently used commands cleared" }
  (s.openQuickPick .commands, if s.mruOn then #[.io (.saveCommandMru #[])] else #[])

/-- Load the persisted list at launch: `on` when the commands file is in use. -/
def withCommandMru (s : State) (on : Bool) (keys : Array String) : State :=
  { s with mruOn := on, commandMru := keys.extract 0 mruMax }

end State

namespace RunMru

/-- The command handler (`Command.handlers`). -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .clearCommandMru => some s.clearCommandMru
  | _ => none

end RunMru

end Ideil.UI
