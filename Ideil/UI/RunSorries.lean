/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.Sorries
import Ideil.UI.FileTree
import Ideil.UI.Panel

/-!
# Sorry tracker: the reducer side

A list tab of the bottom panel (`PanelTab.sorries`; rows are `AuditRow`s, Enter / a click jumps,
`[Refresh]` is the button row), reached from the palette, the Blueprint menu's last group and the
status item `? N sorries`.

* `Lean: Sorry Tracker` (`sorryTracker`): the Sorries tab shows the rows merged from the open
  buffers and the last disk scan at once (`Sorries.mergeSorries`), then a scan job runs
  (`AppJob.scanSorries root` → `AppMsg.sorriesScanned`, `sorriesMsg`). Once opened
  (`sorries.wanted`) the rows follow every save (`sorriesKick`: the buffers are merged again at once
  and the disk is scanned again) and F5 while the tab has the focus; the command itself, which
  the `[Refresh]` button runs, re-scans too. The status item shows the count after the first
  scan (`Chrome.sorryItem`; a click opens the tracker).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunSorries

/-- The status message while the disk scan runs. -/
def scanningMsg : String := "Scanning the project for sorry…"

end RunSorries

namespace State

/-! ### Sorry tracker -/

/-- The rows from the buffers and the last disk scan; the Sorries tab follows when the tracker
is in use. -/
def sorryRecompute (s : State) : State :=
  let rows := Sorries.mergeSorries s.tree.rootOrCwd s.tree.cwd s.sorries.disk s.allDocs
  let s := { s with sorries := { s.sorries with rows } }
  if s.sorries.wanted then
    { s with panel :=
               { s.panel with sorryRows := rows,
                              sorrySel := min s.panel.sorrySel (rows.size - 1) } } else s

/-- Start a disk scan of the project (`say`: with the status message). -/
def startSorryScan (s : State) (say : Bool := true) : State × Array Cmd :=
  let root := s.tree.rootOrCwd
  ({ s with sorries := { s.sorries with pending := true, root := root.toString },
            message := if say then
              RunSorries.scanningMsg else s.message }, #[.io (.scanSorries root)])

/-- `Lean: Sorry Tracker` (and the tab's `[Refresh]`): show the tab with what is known, then scan.
-/
def openSorryTracker (s : State) : State × Array Cmd :=
  let s :=
    { s with sorries := { s.sorries with wanted := true },
             build := { s.build with visible := true } }
  let s := s.sorryRecompute
  let s := { s with panel := s.panel.setList .sorries s.sorries.rows, focus := .panel }
  s.startSorryScan

/-- `AppMsg.sorriesScanned`: the disk hits (for the current root only). -/
def sorriesMsg (s : State) (root : System.FilePath) (hits : Array SorryHit) : State × Array Cmd :=
  if root.toString != s.tree.rootOrCwd.toString then (s, #[]) else
  let s := { s with sorries := { s.sorries with disk := hits, scanned := true, pending := false } }
  let s := s.sorryRecompute
  let n := s.sorries.rows.size
  let msg := if s.message == RunSorries.scanningMsg then
      s!"{n} {if n == 1 then "sorry" else "sorries"} in the project" else s.message
  s.say msg

/-- The update hook (`State.update`, after `comparatorKick`): a save, or F5 on the Sorries tab,
re-scans while the tracker is in use (the buffers are merged again at once). -/
def sorriesKick (s : State) (e : Event) (cmds : Array Cmd) : State × Array Cmd := Id.run do
  let mut s := s
  let mut out : Array Cmd := #[]
  -- the tracker
  if s.sorries.wanted then
    let saved := cmds.any fun c => c matches .save | .saveAs .. | .saveAll
    let f5 := match e with
      | .key (.fn 5) _ => s.focus == .panel && s.panel.tab == .sorries && s.build.visible
      | _ => false
    if saved || f5 then
      s := s.sorryRecompute
      let (s', c) := s.startSorryScan (say := f5)
      s := s'
      out := out ++ c
  return (s, out)

end State

namespace RunSorries

/-- Lean: Sorry Tracker; `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .sorryTracker, s => some s.openSorryTracker
  | _, _ => none

end RunSorries

end Ideil.UI
