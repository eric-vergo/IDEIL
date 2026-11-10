import Ideil.UI.RunCore
import Ideil.UI.Sorries

/-!
# Sorry tracker: the reducer side (round 4 B5)

A list tab of the bottom panel (`PanelTab.sorries`; rows are `AuditRow`s, Enter / a click jumps,
`[Refresh]` is the button row), reached from the palette, the Blueprint menu's last group and the
status item `? N sorries`. (Round 4 B5's blueprint work queue went with B7: `Blueprint: Ready to
Prove` opens the site's own page, `Ideil/UI/RunWebJump.lean`.)

* `Lean: Sorry Tracker` (`sorryTracker`): the Sorries tab shows the rows merged from the open
  buffers and the last disk scan at once (`Sorries.mergeSorries`), then a scan job runs
  (`AppJob.scanSorries root` → `AppMsg.sorriesScanned`, `sorriesMsg`). Once opened
  (`sorries.wanted`) the rows follow every save (`b5Kick`: the buffers are merged again at once
  and the disk is scanned again) and F5 while the tab has the focus; the command itself, which
  the `[Refresh]` button runs, re-scans too. The status item shows the count after the first
  scan (`Chrome.sorryItem`; a click opens the tracker).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunSorries

def scanningMsg : String := "Scanning the project for sorry…"

end RunSorries

namespace State

/-! ## Sorry tracker -/

/-- The root the tracker scans: the open folder, else the working directory. -/
def sorryRoot (s : State) : System.FilePath :=
  if s.tree.root.toString.isEmpty then s.tree.cwd else s.tree.root

/-- The rows from the buffers and the last disk scan; the Sorries tab follows when the tracker
is in use. -/
def sorryRecompute (s : State) : State :=
  let rows := Sorries.mergeSorries s.sorryRoot s.tree.cwd s.sorries.disk s.allDocs
  let s := { s with sorries := { s.sorries with rows } }
  if s.sorries.wanted then { s with panel := { s.panel with sorryRows := rows, sorrySel := min s.panel.sorrySel (rows.size - 1) } } else s

/-- Start a disk scan. -/
def startSorryScan (s : State) (say : Bool := true) : State × Array Cmd :=
  let root := s.sorryRoot
  ({ s with sorries := { s.sorries with pending := true, root := root.toString },
            message := if say then RunSorries.scanningMsg else s.message }, #[.io (.scanSorries root)])

/-- `Lean: Sorry Tracker` (and the tab's `[Refresh]`): show the tab with what is known, then scan. -/
def openSorryTracker (s : State) : State × Array Cmd :=
  let s := { s with sorries := { s.sorries with wanted := true }, build := { s.build with visible := true } }
  let s := s.sorryRecompute
  let s := { s with panel := s.panel.setList .sorries s.sorries.rows, focus := .panel }
  s.startSorryScan

/-- `AppMsg.sorriesScanned`: the disk hits (for the current root only). -/
def sorriesMsg (s : State) (root : System.FilePath) (hits : Array SorryHit) : State × Array Cmd :=
  if root.toString != s.sorryRoot.toString then (s, #[]) else
  let s := { s with sorries := { s.sorries with disk := hits, scanned := true, pending := false } }
  let s := s.sorryRecompute
  let n := s.sorries.rows.size
  let msg := if s.message == RunSorries.scanningMsg then
      s!"{n} {if n == 1 then "sorry" else "sorries"} in the project" else s.message
  ({ s with message := msg }, #[])

/-- Update hook (`State.update`, after `comparatorKick`): a save or F5 on the Sorries tab re-scans
while the tracker is in use (the buffers are merged again at once). -/
def b5Kick (s : State) (e : Event) (cmds : Array Cmd) : State × Array Cmd := Id.run do
  let mut s := s
  let mut out : Array Cmd := #[]
  -- the tracker
  if s.sorries.wanted then
    let saved := cmds.any fun c => c matches .save | .saveAll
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

def handle : Command → State → Option (State × Array Cmd)
  | .sorryTracker, s => some s.openSorryTracker
  | _, _ => none

end RunSorries

end Ideil.UI
