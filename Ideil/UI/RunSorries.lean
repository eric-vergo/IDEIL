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

A list tab of the bottom panel (`PanelTab.sorries`). Its rows are `AuditRow`s, Enter or a click
jumps, and `[Refresh]` is the button row. The palette, the last group of the Blueprint menu and the
status item `? N sorries` open it.

* `Lean: Sorry Tracker` (`sorryTracker`): the Sorries tab at once shows the rows merged from the
  open buffers and the last disk scan (`Sorries.mergeSorries`). Then a scan job runs
  (`AppJob.scanSorries root` → `AppMsg.sorriesScanned`, `sorriesMsg`).
* After the first open (`sorries.wanted`), the rows follow each save (`sorriesKick`: the buffers are
  merged again at once, and the disk is scanned again). They also follow F5 when the tab has the
  focus. The command itself, which the `[Refresh]` button runs, also scans again.
* The status item shows the count after the first scan (`Chrome.sorryItem`). A click on it opens the
  tracker.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunSorries

/-- The status message when the disk scan runs. -/
def scanningMsg : String := "Scanning the project for sorry…"

end RunSorries

namespace State

/-! ### Sorry tracker -/

/-- The rows from the buffers and the last disk scan. The Sorries tab follows when the tracker is in
use. -/
def sorryRecompute (s : State) : State :=
  let rows := Sorries.mergeSorries s.tree.rootOrCwd s.tree.cwd s.sorries.disk s.allDocs
  let s := { s with sorries := { s.sorries with rows } }
  if s.sorries.wanted then
    { s with panel :=
               { s.panel with sorryRows := rows,
                              sorrySel := min s.panel.sorrySel (rows.size - 1) } } else s

/-- Starts a disk scan of the project (with `say`, also the status message). -/
def startSorryScan (s : State) (say : Bool := true) : State × Array Cmd :=
  let root := s.tree.rootOrCwd
  ({ s with sorries := { s.sorries with pending := true, root := root.toString },
            message := if say then
              RunSorries.scanningMsg else s.message }, #[.io (.scanSorries root)])

/-- `Lean: Sorry Tracker` (and the `[Refresh]` of the tab): shows the tab with what is known, then
scans. -/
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

/-- The update hook (`State.update`, after `comparatorKick`). When the tracker is in use, a save, or
F5 on the Sorries tab, causes a new scan (the buffers are merged again at once). -/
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

/-- Lean: Sorry Tracker, or `none` for the other commands. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .sorryTracker, s => some s.openSorryTracker
  | _, _ => none

end RunSorries

end Ideil.UI
