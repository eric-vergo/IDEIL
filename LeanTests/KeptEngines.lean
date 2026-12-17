/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine.Pool
import Ideil.Engine.Supervised
import Ideil.Project.Document
import Ideil.Project.Trust
import Ideil.UI.EngineBridge
import Ideil.UI.RunDisk
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import Ideil.UI.Panel
import LeanTests.Support.Kept

/-!
# Kept engines: what a kept tab shows, its key, its kind and its trust

Run from `LeanTests/Engine.lean`'s `main` (`ideil-engine-test`, alone with `--kept-engines`). The
editor keeps an engine per open tab (`Ideil.Engine.Pool`); these checks drive the bridge's hooks as
the shells do and look at what it reports for the tab:

1. **The text a kept engine holds** (`handover`), with a stand-in engine that reports one error
   exactly when the text it holds has one: an edit sent, undone and the tab left within the
   debounce; a tab reloaded from the disk while hidden (the engine gets the reloaded text while the
   tab is hidden); the same reload at the switch itself; an edit not sent before the tab was left.
   After each return the engine holds the tab's text and the diagnostics shown are that text's.
2. **A key for the life of the tab** (`stableKey`), with real supervised workers on a path through a
   symbolic link (`/tmp`): the open file is deleted, restored and renamed outside IDEiL; past the
   pool's upkeep its worker is still the pooled one, an edit is checked by it, Restart Engine
   replaces the worker inside the pool, and the quit leaves no worker. A shut-down supervised
   engine starts no worker on a restart or an open and reports an error.
3. **A kind change** (`kindChange`): a tab whose project moves to another toolchain gets the
   project's external engine and its supervised worker stops.
4. **Stop Trusting** (`revoke`): with a Markdown tab shown, taking trust back stops every kept
   engine of two Lake workspaces under the folder and of a loose file in it, and a running build.
5. **The outline request** (`outlineNote`): it asks the engine's status nothing, so the one-shot
   note of a replaced worker reaches `poll`.
-/

namespace LeanTests.KeptEngines

open LeanTests.Support (Check withTempDir)
open Ideil.UI Ideil.Engine

/-- One error, as a stand-in engine reports it. -/
def oneError : Diagnostic :=
  { range := ⟨⟨0, 0⟩, ⟨0, 7⟩⟩, severity := .error, message := "type mismatch" }

/-- A stand-in engine that holds the last text it was given (`held`) and reports one error exactly
when that text contains `1 = 2`; its calls go to `log`, each with `tag`. -/
def textEngine (log : IO.Ref (Array String)) (held : IO.Ref String) (tag : String := "") :
    Engine where
  openDoc _ t := do log.modify (·.push s!"{tag}openDoc"); held.set t
  update v _ := do log.modify (·.push s!"{tag}update v{v}")
  status := pure { busy := false, progressLine := none, lastError := none, label := "",
                   finished := some 0 }
  diagnostics := do
    return if ((← held.get).splitOn "1 = 2").length > 1 then #[oneError] else #[]
  goalsAt _ := pure none
  waitIdle _ := pure true
  restart := pure ()
  shutdown := log.modify (·.push s!"{tag}shutdown")
  setParked p := log.modify (·.push s!"{tag}parked {p}")

/-- `textEngine` that records the text of both an edit and a fresh load. The log distinguishes
a refresh from an incremental update. -/
def heldEngine (log : IO.Ref (Array String)) (held : IO.Ref String) (tag : String := "") :
    Engine :=
  let e := textEngine log held tag
  { e with
    update := fun v t => do e.update v t; held.set t
    refresh := fun v t => do
      log.modify (·.push s!"{tag}refresh v{v}")
      held.set t }

/-- Waits (at most 5 s) until no op of `br` is in flight. -/
def waitOps (br : EngineBridge.Bridge) : IO Unit := do
  for _ in [0:500] do
    if !(← br.sh.opBusy.get) then return
    IO.sleep 10

/-- What the polls reported for one document: its last diagnostics count and engine label. -/
structure Shown where
  /-- The last diagnostics count sent. -/
  diags : Option Nat := none
  /-- The last engine label sent. -/
  label : String := ""

/-- Polls `n` times with state `s` (40 ms apart, each op waited for), folding what is sent for
`s`'s document into `seen`. -/
def pollN (hk : Hooks) (br : EngineBridge.Bridge) (s : State) (n : Nat) (seen : IO.Ref Shown) :
    IO Unit := do
  for _ in [0:n] do
    for u in ← hk.poll s do
      if u.path.any (· != s.doc.path) then continue
      if let some d := u.diagnostics then seen.modify ({ · with diags := some d.size })
      if let some l := u.engineLabel then seen.modify ({ · with label := l })
    waitOps br
    IO.sleep 40

/-- Polls with state `s` (`pollN`, one poll at a time) until the engine holds `s`'s text (`held`):
the bridge sends an edit after its debounce, and this waits for that send (at most 10 s; a send
that never comes fails the check that reads `held` afterwards). -/
def pollUntilHeld (hk : Hooks) (br : EngineBridge.Bridge) (s : State) (held : IO.Ref String)
    (seen : IO.Ref Shown) : IO Unit :=
  LeanTests.Support.waitUntil (limitMs := 10000) do
    pollN hk br s 1 seen
    return (← held.get) == EngineBridge.stateText s

/-- `s` with the active tab's text replaced by `t`, as an edit leaves it (`editGen` moves on). -/
def withText (s : State) (t : String) : State :=
  (s.edit fun _ => Ideil.Core.Buffer.ofString t).1

/-- The tab of `f`, loaded from the disk. -/
def load (f : System.FilePath) : IO EditorDoc := do
  let (doc, buf) ← Ideil.Core.Document.load f
  return ({ doc, buf } : EditorDoc).withLang

/-! ## 1. The text a kept engine holds -/

/-- A clean line. -/
def good : String := "example : 1 = 1 := rfl"

/-- A line with an error (for the stand-in). -/
def bad : String := "example : 1 = 2 := rfl"

/-- The tabs `A.lean` (with `good`) and `B.md` in `dir`, A active; A's kept engine as the bridge
leaves it after its open (a stand-in holding A's text), then A shown from B. The bridge, its hooks,
the engine's log, the text it holds and what is shown. -/
def start (dir : System.FilePath) : IO (State × EngineBridge.Bridge × Hooks ×
    IO.Ref (Array String) × IO.Ref String × IO.Ref Shown) := do
  let a := dir / "A.lean"
  let b := dir / "B.md"
  IO.FS.writeFile a (good ++ "\n")
  IO.FS.writeFile b "notes\n"
  let sA : State := { docs := #[← load a, ← load b], active := 0, cols := 120, rows := 30,
                      tree := { root := dir } }
  let sB := { sA with active := 1 }
  let br ← EngineBridge.new { kind := .supervised, checker := .off } sB.doc.path
  let hk := EngineBridge.hooks br
  let log ← IO.mkRef #[]
  let held ← IO.mkRef (EngineBridge.stateText sA)
  let key := (← EngineBridge.docKey br a).toString
  LeanTests.Support.keptEngine br key (heldEngine log held) (some a) fun guard =>
    { kind := .supervised, root := none, text := EngineBridge.stateText sA,
      gen := some sA.cur.editGen, shown := a.toString, docs := #[key], guard }
  let seen ← IO.mkRef {}
  hk.onOpen sB
  pollN hk br sB 3 seen
  hk.onDocSwitched sA
  pollN hk br sA 6 seen
  return (sA, br, hk, log, held, seen)

/-- Whether what is shown for `s`'s tab is its own text's: the engine holds the tab's text and the
diagnostics shown are that text's (one error exactly when it has `1 = 2`), with the idle mark. -/
def shownIsBuffer (s : State) (held : IO.Ref String) (seen : IO.Ref Shown) :
    IO (Bool × String) := do
  let text := EngineBridge.stateText s
  let v ← seen.get
  let want := if (text.splitOn "1 = 2").length > 1 then 1 else 0
  let ok := (← held.get) == text && v.diags == some want && v.label.startsWith "supervised idle"
  return (ok, s!"buffer {repr text}, engine {repr (← held.get)}, diags {v.diags}, {v.label}")

/-- The four returns of the module docstring, part 1. -/
def handover (check : Check) : IO Unit := do
  -- (1) an edit the debounce sent, undone, the tab left within the debounce, then back
  withTempDir fun tmp => do
    let (sA, br, hk, _, held, seen) ← start (← IO.FS.realPath tmp)
    let sA1 := withText sA bad
    hk.onDocChanged sA1
    pollUntilHeld hk br sA1 held seen
    let sent := (← held.get) == EngineBridge.stateText sA1
    let sA2 := withText sA1 good
    hk.onDocChanged sA2
    hk.onDocSwitched { sA2 with active := 1 }
    pollN hk br { sA2 with active := 1 } 8 seen
    seen.set {}
    hk.onDocSwitched sA2
    pollN hk br sA2 12 seen
    let (ok, d) ← shownIsBuffer sA2 held seen
    check "kept tab: an edit sent, undone and left within the debounce: the return shows the \
      tab's own text" (sent && ok) d
    hk.onQuit
  -- (2) the tab reloaded from the disk while hidden (a git checkout in a terminal), then back
  withTempDir fun tmp => do
    let (sA, br, hk, log, held, seen) ← start (← IO.FS.realPath tmp)
    let sA1 := withText sA bad
    hk.onDocChanged sA1
    pollUntilHeld hk br sA1 held seen
    let sB := { sA1 with active := 1 }
    hk.onDocSwitched sB
    pollN hk br sB 4 seen
    -- the file on the disk is the opened text again; the shell reloads the hidden tab
    let a := sA.doc.path
    IO.FS.writeFile a (good ++ "\n")
    let .read doc buf raw ← Ideil.Core.Document.loadExact a |
      check "kept tab: the changed file reads" false ""
    let sB' := { sB with
      docs := sB.docs.set! 0 ((RunDisk.reloadDoc sB.docs[0]! doc buf).readText raw) }
    log.set #[]
    pollN hk br sB' 10 seen
    let calls ← log.get
    check "kept tab: a hidden reload asks for a fresh elaboration"
      (calls.any (·.startsWith "refresh v")) (reprStr calls)
    let whileHidden := (← held.get) == EngineBridge.stateText { sB' with active := 0 }
    seen.set {}
    let sA' := { sB' with active := 0 }
    hk.onDocSwitched sA'
    pollN hk br sA' 12 seen
    let (ok, d) ← shownIsBuffer sA' held seen
    check "kept tab: a hidden tab reloaded from the disk: its engine gets the reloaded text while \
      the tab is hidden" whileHidden s!"engine {repr (← held.get)}"
    check "kept tab: a hidden tab reloaded from the disk: the return shows the tab's own text" ok d
    hk.onQuit
  -- (3) the same reload at the switch itself (the shell's disk check of the new active tab runs
  -- between the switch hook and the poll, and reports the change)
  withTempDir fun tmp => do
    let (sA, br, hk, _, held, seen) ← start (← IO.FS.realPath tmp)
    let sA1 := withText sA bad
    hk.onDocChanged sA1
    pollUntilHeld hk br sA1 held seen
    let sB := { sA1 with active := 1 }
    hk.onDocSwitched sB
    pollN hk br sB 3 seen
    seen.set {}
    hk.onDocSwitched { sB with active := 0 }
    let sA2 := withText sA1 good
    hk.onDocReloaded sA2
    pollN hk br sA2 12 seen
    let (ok, d) ← shownIsBuffer sA2 held seen
    check "kept tab: a reload at the switch: the return shows the tab's own text" ok d
    hk.onQuit
  -- (4) an edit not sent before the tab was left
  withTempDir fun tmp => do
    let (sA, br, hk, _, held, seen) ← start (← IO.FS.realPath tmp)
    let sA1 := withText sA bad
    hk.onDocChanged sA1
    hk.onDocSwitched { sA1 with active := 1 }
    pollN hk br { sA1 with active := 1 } 8 seen
    seen.set {}
    hk.onDocSwitched sA1
    pollN hk br sA1 12 seen
    let (ok, d) ← shownIsBuffer sA1 held seen
    check "kept tab: an edit not sent before the tab was left reaches its engine" ok d
    hk.onQuit

/-! ## 2. A key for the life of the tab -/

/-- The worker pid in an engine label (`(pid N)` or `(pid N, K workers)`). -/
def pidIn (label : String) : Option Nat :=
  match label.splitOn " (pid " with
  | _ :: rest :: _ => (rest.takeWhile Char.isDigit).toString.toNat?
  | _ => none

/-- Whether process `pid` is alive (`ps -p`: exit status 0 with the pid, 1 with nothing). Any
other answer of `ps` throws, so a probe that failed is never read as "gone" by a check that a
process ended. -/
def alive (pid : Nat) : IO Bool := do
  let some o ← Ideil.Rt.IO.runUngated
    { cmd := "/bin/ps", args := #["-o", "pid=", "-p", toString pid] }
    | throw <| IO.userError s!"ps -p {pid} did not answer"
  let shown := o.stdout.trimAscii.toString
  if o.exitCode == 0 && shown == toString pid then return true
  if o.exitCode == 1 && shown.isEmpty then return false
  throw <| IO.userError s!"ps -p {pid}: exit status {o.exitCode}, {shown} {o.stderr}"

/-- Polls every 20 ms until `done` holds of what is shown or `ms` passed; then whether `done`
holds of what is shown (a read of the state the polls left, made after the wait). -/
def pollUntil (hk : Hooks) (s : State) (seen : IO.Ref Shown) (done : Shown → Bool)
    (ms : Nat := 60000) : IO Bool := do
  LeanTests.Support.waitUntil (stepMs := 20) (limitMs := ms) do
    for u in ← hk.poll s do
      if u.path.any (· != s.doc.path) then continue
      if let some d := u.diagnostics then seen.modify ({ · with diags := some d.size })
      if let some l := u.engineLabel then seen.modify ({ · with label := l })
    return done (← seen.get)
  return done (← seen.get)

/-- The open file of a folder named through a symbolic link is deleted, restored and renamed
outside IDEiL; its worker stays the pooled one throughout (module docstring, part 2). -/
def stableKey (check : Check) : IO Unit := do
  let dir : System.FilePath := s!"/tmp/ideil-kept-keys-{← IO.Process.getPID}"
  -- what is left at the path (also a link another process put there) goes without being followed
  try Ideil.Rt.IO.removeAll dir catch _ => pure ()
  IO.FS.createDir dir
  let a := dir / "A.lean"
  let errs (n : Nat) : String :=
    "def a : Nat := 1\n" ++
      String.join ((List.range n).map fun i => s!"example : a = {i + 2} := rfl\n")
  IO.FS.writeFile a (errs 1)
  IO.FS.writeFile (dir / "B.md") "notes\n"
  let sA : State := { docs := #[← load a, ← load (dir / "B.md")], active := 0, cols := 120,
                      rows := 30, tree := { root := dir } }
  let br ← EngineBridge.new { kind := .supervised, checker := .off } a
  let hk := EngineBridge.hooks br
  let seen ← IO.mkRef ({} : Shown)
  let pids ← IO.mkRef (#[] : Array Nat)
  let finished (n : Nat) (v : Shown) : Bool :=
    v.label.startsWith "supervised idle" && v.diags == some n && (pidIn v.label).isSome
  try
    hk.onOpen sA
    let ok ← pollUntil hk sA seen (finished 1)
    let pid := (pidIn (← seen.get).label).getD 0
    pids.modify (·.push pid)
    let key := (← br.sh.pool.get).keys
    check "kept key: the file is checked by its pooled worker"
      (ok && key.size == 1 && (← br.sh.activeKey.get) == key[0]?) s!"{key} {(← seen.get).label}"
    -- deleted, restored, renamed: each held past the pool's upkeep (250 ms)
    let held (what : String) : IO Unit := do
      discard <| pollUntil hk sA seen (fun _ => false) 800
      check s!"kept key: {what}: the worker stays the pooled, active one"
        ((← br.sh.pool.get).keys == key && (← br.sh.activeKey.get) == key[0]? &&
         (← br.sh.engine.get).isSome && (← alive pid)) s!"{(← br.sh.pool.get).keys}"
    IO.FS.removeFile a
    held "the open file deleted outside IDEiL"
    IO.FS.writeFile a (errs 1)
    held "the open file restored"
    IO.FS.rename a (dir / "A2.lean")
    held "the open file renamed outside IDEiL"
    -- an edit: checked by the same pooled worker
    let sEd := withText sA (errs 2)
    hk.onDocChanged sEd
    let edited ← pollUntil hk sEd seen (finished 2)
    check "kept key: an edit afterwards is checked by the live pooled worker"
      (edited && pidIn (← seen.get).label == some pid && (← br.sh.pool.get).size == 1)
      (← seen.get).label
    -- Restart Engine: a new worker, inside the pool
    hk.onRestart sEd
    let again ← pollUntil hk sEd seen fun v => finished 2 v && pidIn v.label != some pid
    let pid2 := (pidIn (← seen.get).label).getD 0
    pids.modify (·.push pid2)
    check "kept key: Restart Engine replaces the worker inside the pool"
      (again && !(← alive pid) && (← br.sh.pool.get).keys == key) (← seen.get).label
    let eng? := ((← br.sh.pool.get).find? (key[0]?.getD "")).map (·.engine)
    hk.onQuit
    let left ← (← pids.get).filterM alive
    check "kept key: after the quit no worker is left" left.isEmpty s!"{left}"
    -- the shut-down engine: no worker on a restart or an open, an error instead of a clean state
    if let some e := eng? then
      e.restart
      e.openDoc a (errs 1)
      let st ← e.status
      check "a shut-down supervised engine starts no worker and reports that it is stopped"
        (st.lastError == some Ideil.Engine.Supervised.stoppedError && pidIn st.label == none &&
         !st.busy) s!"{repr st}"
    else check "a shut-down supervised engine starts no worker" false "no member"
  catch e =>
    hk.onQuit
    check "kept key: no exception" false (toString e)
  finally
    try Ideil.Rt.IO.removeAll dir catch _ => pure ()

/-! ## 3. A kind change -/

/-- A tab whose project moves to another toolchain (its `lean-toolchain` changed while it has a
supervised worker) gets the project's external engine on its next showing, and its supervised
worker stops (stand-in engines; the external one is put where the bridge would create it). -/
def kindChange (check : Check) : IO Unit := withTempDir fun tmp => do
  let dir ← IO.FS.realPath tmp
  IO.FS.writeFile (dir / "lakefile.toml") "name = \"p\"\n"
  IO.FS.writeFile (dir / "lean-toolchain") s!"{Ideil.Project.ideilToolchain}\n"
  let a := dir / "A.lean"
  IO.FS.writeFile a (good ++ "\n")
  IO.FS.writeFile (dir / "B.md") "notes\n"
  let sA : State := { docs := #[← load a, ← load (dir / "B.md")], active := 0, cols := 120,
                      rows := 30, tree := { root := dir } }
  let sB := { sA with active := 1 }
  let br ← EngineBridge.new { kind := .supervised, checker := .off } sB.doc.path
  let hk := EngineBridge.hooks br
  let log ← IO.mkRef #[]
  let held ← IO.mkRef ""
  let dk ← EngineBridge.docKey br a
  let root ← EngineBridge.poolRoot a
  LeanTests.Support.keptEngine br dk.toString (heldEngine log held "sup ") (some a) fun guard =>
    { kind := .supervised, root, text := EngineBridge.stateText sA, shown := a.toString,
      docs := #[dk.toString], guard }
  let seen ← IO.mkRef {}
  try
    hk.onOpen sB
    pollN hk br sB 3 seen
    hk.onDocSwitched sA
    pollN hk br sA 6 seen
    let before := (← br.loc.get).kind
    hk.onDocSwitched sB
    pollN hk br sB 4 seen
    -- the project moves to an older toolchain (installed: the external engine's main fixture)
    IO.FS.writeFile (dir / "lean-toolchain") "leanprover/lean4:v4.34.1\n"
    Ideil.Project.invalidate dir
    let extKey := (EngineBridge.poolKey .external dk root).getD "?"
    LeanTests.Support.keptEngine br extKey (heldEngine log held "ext ") (some a) fun guard =>
      { kind := .external, root, shown := a.toString, guard }
    log.set #[]
    hk.onDocSwitched sA
    pollN hk br sA 10 seen
    let kinds := (← br.sh.pool.get).members.map (·.state.kind.name)
    check "kind change: the tab gets the project's external engine and its supervised worker stops"
      (before == .supervised && (← br.loc.get).kind == .external && kinds == #["external"] &&
       (← log.get).contains "sup shutdown") s!"{kinds} {← log.get}"
  finally hk.onQuit

/-! ## 4. Stop Trusting -/

/-- Taking trust back with a Markdown tab shown stops every kept engine under the folder (two Lake
workspaces and a loose file) and a running build, and leaves the Markdown tab as it was. -/
def revoke (check : Check) : IO Unit := withTempDir fun tmp => do
  let dir ← IO.FS.realPath tmp
  let mut docs : Array EditorDoc := #[]
  for p in ["p", "q"] do
    IO.FS.createDirAll (dir / p)
    IO.FS.writeFile (dir / p / "lakefile.toml") s!"name = \"{p}\"\n"
    IO.FS.writeFile (dir / p / "lean-toolchain") s!"{Ideil.Project.ideilToolchain}\n"
    IO.FS.writeFile (dir / p / "A.lean") (good ++ "\n")
    docs := docs.push (← load (dir / p / "A.lean"))
  IO.FS.writeFile (dir / "Loose.lean") (good ++ "\n")
  IO.FS.writeFile (dir / "README.md") "notes\n"
  docs := docs ++ #[← load (dir / "Loose.lean"), ← load (dir / "README.md")]
  let sR : State := { docs, active := 3, cols := 120, rows := 30, tree := { root := dir } }
  let old ← Ideil.Project.Trust.override.get
  Ideil.Project.Trust.override.set (some .off)
  let br ← EngineBridge.new { kind := .supervised, checker := .off } (dir / "README.md")
  let hk := EngineBridge.hooks br
  let log ← IO.mkRef #[]
  let held ← IO.mkRef ""
  try
    for (f, tag) in [(dir / "p" / "A.lean", "p"), (dir / "q" / "A.lean", "q"),
                     (dir / "Loose.lean", "loose")] do
      let key := (← EngineBridge.docKey br f).toString
      let root ← EngineBridge.poolRoot f
      LeanTests.Support.keptEngine br key (textEngine log held s!"{tag} ") (some f) fun guard =>
        { kind := .supervised, root, text := good ++ "\n", shown := f.toString, docs := #[key],
          guard }
    -- a running build of one of the workspaces
    let child ← Ideil.Rt.IO.spawnUngated { cmd := "/bin/sleep", args := #["30"], stdin := .null }
    let waiter ← IO.asTask (prio := .dedicated) child.wait
    let run : Ideil.Project.Run :=
      { root := dir / "p", lines := ← IO.mkRef #[], exitCode := ← IO.mkRef none, startMs := 0,
        endMs := ← IO.mkRef 0, child? := some child, url := ← IO.mkRef none,
        cancelled := ← IO.mkRef false }
    br.sh.build.set (some run)
    let seen ← IO.mkRef {}
    hk.onOpen sR
    pollN hk br sR 3 seen
    let locBefore ← br.loc.get
    -- Stop Trusting: the records are gone, then the restart the answer issues
    Ideil.Project.Trust.override.set (some (.store none))
    hk.onRestart sR
    let stopAt := (← IO.monoMsNow) + 3000
    while (← IO.monoMsNow) < stopAt &&
        ((← log.get).filter (·.endsWith "shutdown")).size < 3 do
      IO.sleep 20
    let downs := (← log.get).filter (·.endsWith "shutdown")
    let stopDeadline := (← IO.monoMsNow) + 3000
    while !(← IO.hasFinished waiter) && (← IO.monoMsNow) < stopDeadline do IO.sleep 50
    check "Stop Trusting: every kept engine under the folder stops, the shown tab whatever it is"
      (downs.size == 3 && (← br.sh.pool.get).size == 0) s!"{← log.get}"
    check "Stop Trusting: a running build of the folder stops"
      ((← run.cancelled.get) && (← IO.hasFinished waiter))
      s!"cancelled {← run.cancelled.get}, ended {← IO.hasFinished waiter}"
    pollN hk br sR 3 seen
    let l ← br.loc.get
    check "Stop Trusting: the Markdown tab shown is left as it was"
      (l.noEngine && locBefore.noEngine && (← br.sh.engine.get).isNone) ""
  finally
    hk.onQuit
    Ideil.Project.Trust.override.set old

/-! ## 5. The outline request -/

/-- The automatic outline request asks the engine's status nothing: a stand-in counts its status
calls, and only the polls make them. -/
def outlineNote (check : Check) : IO Unit := withTempDir fun tmp => do
  let (sA, br, hk, _, _, seen) ← start (← IO.FS.realPath tmp)
  let calls ← IO.mkRef 0
  let some m := (← br.sh.pool.get).members[0]? | check "outline: a member" false ""
  let e := m.engine
  let counting : Engine := { e with
    status := do calls.modify (· + 1); e.status
    symbols := do IO.sleep 50; pure #[] }
  br.sh.pool.modify fun p => (p.insert { m with engine := counting }).1
  br.sh.engine.set (some counting)
  let req : NavRequest := { id := 1, kind := .symbols, pos := ⟨0, 0⟩, path := sA.doc.path,
                            auto := true }
  let sReq := { sA with navReq? := some req }
  let mut polls := 0
  let mut answered := false
  calls.set 0
  for _ in [0:20] do
    for u in ← hk.poll sReq do
      if u.symbols.isSome then answered := true
    polls := polls + 1
    IO.sleep 30
  check "outline: the request answers without asking the engine's status (its note is poll's)"
    (answered && (← calls.get) == polls) s!"{← calls.get} status calls, {polls} polls"
  discard <| seen.get
  hk.onQuit

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  let old ← Ideil.Project.Trust.override.get
  Ideil.Project.Trust.override.set (some .off)
  try
    handover check
    outlineNote check
    kindChange check
    stableKey check
  finally Ideil.Project.Trust.override.set old
  revoke check

end LeanTests.KeptEngines
