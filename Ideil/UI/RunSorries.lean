import Ideil.UI.RunBlueprintDoc
import Ideil.UI.Sorries
import Ideil.UI.WorkQueue

/-!
# Blueprint work queue and sorry tracker: the reducer side (round 4 B5)

Two list tabs of the bottom panel (`PanelTab.workQueue`, `PanelTab.sorries`; rows are
`AuditRow`s, Enter / a click jumps, `[Refresh]` is the button row), reached from the palette,
the Blueprint menu's last group and (the tracker) the status item `? N sorries`.

* `Lean: Sorry Tracker` (`sorryTracker`): the Sorries tab shows the rows merged from the open
  buffers and the last disk scan at once (`Sorries.mergeSorries`), then a scan job runs
  (`AppJob.scanSorries root` → `AppMsg.sorriesScanned`, `sorriesMsg`). Once opened
  (`sorries.wanted`) the rows follow every save (`b5Kick`: the buffers are merged again at once
  and the disk is scanned again) and F5 while the tab has the focus; the command itself, which
  the `[Refresh]` button runs, re-scans too. The status item shows the count after the first
  scan (`Chrome.sorryItem`; a click opens the tracker).
* `Blueprint: Work Queue` (`blueprintWorkQueue`): the rows of `WorkQueue.rows` from the site the
  reader read (`blueprint.page?`); with no site yet the manifest is read first
  (`RunBlueprint.readSite`, `workQueue.pendingRead`: the answer fills the queue without opening
  the reader tab), and with no `_out` the blueprint is built first (`b5Kick` reads once a build
  ends; every later successful build refreshes the queue while `workQueue.wanted`).
  `[Refresh]` (`workQueueRefresh`) reads the site again. A row's jump is its located declaration
  (`RunPanel.wqJump`); a node with none opens its card in the reader (`workQueue.gotoLabel?`,
  consumed by `b5Kick` with `openBlueprintDoc` + `bpGotoLabel`).
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunSorries

def noBlueprintMsg : String := "No Verso blueprint in this workspace (a BlueprintMain.lean / blueprint/ directory is needed)"
def waitingMsg : String := "Work queue: waiting for the blueprint build to finish"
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

/-! ## Work queue -/

/-- Show `site`'s queue in the Work Queue tab. -/
def showWorkQueue (s : State) (site : UIBlueprintSite) : State :=
  let rows := WorkQueue.rows site s.bpRoot
  let n := rows.size
  { s with panel := s.panel.setWorkQueue rows (WorkQueue.labels site),
           build := { s.build with visible := true }, focus := .panel,
           message := s!"Work queue: {n} item{if n == 1 then "" else "s"} ({site.nodes.size} nodes)" }

/-- The queue's rows follow a site just read (the tab stays where it is). -/
def refreshWorkQueueRows (s : State) (site : UIBlueprintSite) : State :=
  let rows := WorkQueue.rows site s.bpRoot
  { s with panel := { s.panel with wqRows := rows, wqLabels := WorkQueue.labels site,
                                   wqSel := min s.panel.wqSel (rows.size - 1) } }

/-- Read the site for the queue (built → read; building → wait; else build first). -/
def readForQueue (s : State) : State × Array Cmd :=
  let b := s.blueprint
  if !b.detected then ({ s with message := RunSorries.noBlueprintMsg }, #[]) else
  let s := { s with workQueue := { s.workQueue with pendingRead := true } }
  if b.outExists && !b.building then RunBlueprint.readSite s
  else if b.building then ({ s with message := RunSorries.waitingMsg }, #[])
  else RunBlueprint.startBuild s

/-- `Blueprint: Work Queue`: the queue from the site in hand, else read / build first. -/
def openWorkQueue (s : State) : State × Array Cmd :=
  let s := { s with workQueue := { s.workQueue with wanted := true } }
  match s.blueprint.page?.map (·.site) with
  | some site => (s.showWorkQueue site, #[])
  | none => s.readForQueue

/-- `Blueprint: Refresh Work Queue` (the tab's `[Refresh]`): read the site again. -/
def refreshWorkQueue (s : State) : State × Array Cmd :=
  let s := { s with workQueue := { s.workQueue with wanted := true },
                    panel := { s.panel with tab := .workQueue, wqUsed := true }, build := { s.build with visible := true } }
  s.readForQueue

/-- `AppMsg.blueprintRead` (B2's arm, wrapped): a read for the queue fills it without opening the
reader; any read refreshes the queue's rows while it is in use; the rest is B2's. -/
def blueprintReadMsgB5 (s : State) (r : Except String UIBlueprintSite) : State × Array Cmd :=
  match r with
  | .error e =>
    if s.workQueue.pendingRead then
      ({ s with workQueue := { s.workQueue with pendingRead := false }, message := s!"Blueprint: {e}" }, #[])
    else s.blueprintReadMsg r
  | .ok site =>
    if s.workQueue.pendingRead then
      let s := { s with workQueue := { s.workQueue with pendingRead := false },
                        blueprint := { s.blueprint with page? := some { (s.blueprint.page?.getD { site }) with site } } }
      (s.showWorkQueue site, #[])
    else
      let s := if s.workQueue.wanted then s.refreshWorkQueueRows site else s
      s.blueprintReadMsg r

/-- Update hook (`State.update`, after `comparatorKick`): a save or F5 on the Sorries tab re-scans
while the tracker is in use (the buffers are merged again at once); a blueprint build that just
ended re-reads the site for the queue (unless B2's pending open already reads it); a Work Queue
row without a located declaration opens its card in the reader. -/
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
  -- the queue after a build
  let b := s.blueprint
  let reading := cmds.any fun c => c matches .io (.readBlueprint _ _)
  if s.workQueue.wanted && s.workQueue.wasBuilding && !b.building && b.lastExit? == some 0 &&
      !reading && !(b.pendingOpen.any (·.tab)) then
    let (s', c) := RunBlueprint.readSite { s with workQueue := { s.workQueue with pendingRead := true } }
    s := s'
    out := out ++ c
  s := { s with workQueue := { s.workQueue with wasBuilding := b.building } }
  -- a card jump
  if let some label := s.workQueue.gotoLabel? then
    s := { s with workQueue := { s.workQueue with gotoLabel? := none } }
    match s.blueprint.page?.map (·.site) with
    | none => s := { s with message := s!"{label}: the blueprint site was not read yet" }
    | some site =>
      let (s1, c1) := s.openBlueprintDoc site
      let (s2, c2) := s1.bpGotoLabel label
      s := s2
      out := out ++ c1 ++ c2
  return (s, out)

end State

namespace RunSorries

def handle : Command → State → Option (State × Array Cmd)
  | .sorryTracker, s => some s.openSorryTracker
  | .blueprintWorkQueue, s => some s.openWorkQueue
  | .workQueueRefresh, s => some s.refreshWorkQueue
  | _, _ => none

end RunSorries

end Ideil.UI
