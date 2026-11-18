/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Trust
import Ideil.UI.EngineBridge
import IdeilGui.Loop
import IdeilGui.Stub
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Said
import Ideil.Engine.Pool
import Ideil.UI.Panel

/-!
# A positive mark against ground truth

The property the tabs' check marks and the gutter's declaration marks must have, checked against
an oracle that shares none of the product's bookkeeping: **a positive mark (on a tab, or in the
gutter of the shown tab) implies that a running engine finished exactly the text the tab holds,
against the inputs that are current and with the settings its project gives the file, and found
it clean; the stronger mark implies also that the independent check accepted exactly that text
and those inputs, and that the buffer is saved.**

The real application loop (`IdeilGui.step`) runs over a stub window with the real engine bridge
(`EngineBridge.hooks`), so every operation goes the way a user's does: keys through the reducer,
commands through the shell (a save writes the file, the disk check reloads it), the bridge's polls
and background tasks. Only the engines are stand-ins (`Sim`), put into the bridge's document pool
as kept workers are. A stand-in keeps the ground truth the product is not told: which text it
holds, which version of the inputs it loaded when it started, whether it is alive, which text and
inputs its finished check and its last re-check were of. What a text is worth is decided by the
text alone (`truth`): an `E` is an error, a `W` a warning, an `F` a forgery that elaborates but
that the independent check rejects, a `U` a use of the import that fails while the inputs'
version is odd.

The operations, chosen at random (`ops`): typing, Backspace, Undo, Redo, Save, a tab switch, a
file changed on disk and reloaded, a file changed on disk by another program while its tab is
shown or hidden (nothing tells the editor: the loop's own look at the disk must notice), a file
deleted, Replace in Files on a hidden tab, a recovery copy restored into a tab, a tab closed and
opened again, Restart Engine, a worker that dies (silently at first: its status is "not busy, no
error" until the exit is reported, as a real worker's is), an import that changes, a build that
ends, Lake's answer for the shown file turning out to be none and arriving later, the Explorer's
rename of a Lean file or of the folder that holds them, Stop Trusting followed by Trust, an
engine that replaces its worker by itself (seen at the next read of its status, or with a
re-check's answer of the worker before still waiting), and plain waiting (late answers).

After every step of the loop the marks are compared with the oracle at the level that must hold
at once: the exact text, and for the shown tab a live engine. After every operation the loop runs
until the product is at rest, which the bridge itself reports (`EngineBridge.quiescent`: nothing
pending, nothing in flight, no answer waiting) and which must hold while every kept engine is
asked about its inputs again (`Shared.inputsRounds`); the marks are then held to the oracle in
full (current inputs, a live engine for hidden tabs too, and for the stronger mark the file on
disk holding exactly the tab's text). A positive mark also needs an engine that the bridge keeps
for the tab's file as it is named now and that was handed exactly the tab's text: for the shown
tab at once, for every tab at rest. No wait of this module counts time or polls (`Run.settle`,
`Run.till`), so a loaded machine changes how long a run takes and never what it finds.

`planted` runs the same exploration with the loop's look at the disk switched off, the behaviour
of a loop that looks only at the shown tab or only on a focus event: the oracle must then find a
tab that keeps the stronger mark over a file that no longer holds its text. `diskUnits` checks
the per-tick function both loops share (`afterTick`, the terminal's and the GUI's) directly: a
hidden tab whose file changed is "changed since its last check", a shown one is being checked,
and a tab whose file is gone has unsaved changes.

`forced`, `forcedFast` and `forcedRestart` are three orders of events that the random runs meet
only under load, made on purpose with the stand-in's holds (`Sim.holdFinish`, `holdAnswer`,
`holdUpdate`, `holdStatus`): a re-check's answer about the text before an Undo that arrives while
the text after it is on its way to the engine; an edit that is handed over and finished between
two reads of the engine's status; and an engine that starts again on changed inputs and reports
its finished check while the declaration statuses the tab holds are still those of the run
before. In none may the text the tab holds get a positive mark from what was said of another text
or of other inputs.

`noSettings` is the rule for the inputs that are not build products: when Lake gave no answer for
the file (`ProjectInfo.warning?`), the engine's finished check was made without the project's
settings, and the tab that held the double tick loses it and shows no positive mark again.

`noEngineItem` is the gutter's rule for a document of which nothing was reported: its statuses
alone, a second checker's acceptance in them, give no tick and no ring.

`hiddenOp` is the rule that the tab and the gutter agree: handing the engine of a hidden tab a
changed text is no operation on the shown document, whose double tick and gutter tick both stay.
The oracle holds every settled state to the same agreement (`violation`).

`renamed`, `trust` and `replaced` are the cases of an engine that goes away or begins another
run under a tab that showed its word: the Explorer's rename of a hidden or shown tab's file or of
their folder (the old name's engine is stopped), Stop Trusting and Trust again (every engine of
the folder is stopped), and a worker the engine replaced by itself (its memory limit, a loop that
did not stop), between two reads of its status, with a re-check's answer of the worker before
still waiting to be taken, or under a hidden tab. In none may a mark of the engine that is gone,
or of the run before, stay; the random runs make the same operations (`ops`).

`sites` is the static half of the text rule: every place in the UI that assigns a tab's buffer is
counted per file against a recorded table, so a new one must be classified, and the places that
change the text go through `EditorDoc.withText`, which moves the version tag. The same for a
tab's path (`EditorDoc.withPath` alone gives a tab another one) and for the end of an engine (the
bridge's `release`, `releaseDoc` and `releaseAll` alone shut one down or make it let a document
go).
-/

namespace LeanTests.VerdictOracle

open LeanTests.Support (Check withTempDir)
open Ideil.Core Ideil.Term Ideil.UI Ideil.Engine IdeilGui

/-! ## Ground truth -/

/-- What a text is worth against inputs of version `inputs`. -/
structure Truth where
  /-- It has an error. -/
  error : Bool
  /-- It has a warning. -/
  warning : Bool
  /-- The independent check accepts it. -/
  accepted : Bool
deriving BEq, Repr

/-- The worth of `text` against `inputs`, from the text alone: `E` an error, `W` a warning, `F`
elaborates but is rejected by the independent check, `U` an error while `inputs` is odd. -/
def truth (text : String) (inputs : Nat) : Truth :=
  let has (c : Char) := text.toList.contains c
  { error := has 'E' || (has 'U' && inputs % 2 == 1), warning := has 'W', accepted := !has 'F' }

/-- A stand-in engine's own state: the ground truth of one document's worker. -/
structure Sim where
  /-- The text it was last given. -/
  held : String := ""
  /-- That text's version. -/
  version : Nat := 0
  /-- Whether its worker runs. -/
  alive : Bool := true
  /-- The inputs' version it loaded when it last started. -/
  loaded : Nat := 0
  /-- How many more status reads until it finishes the text it holds. -/
  wait : Nat := 0
  /-- The text and inputs its finished check is of (`none`: not finished). -/
  finished : Option (String × Nat) := none
  /-- The text, inputs and outcome of its last re-check. -/
  recheck : Option (String × Nat × Bool) := none
  /-- Status reads since its worker died (the exit is reported after three). -/
  deadReads : Nat := 0
  /-- A test holds the elaboration: the text it holds is not finished while this is set. -/
  holdFinish : Bool := false
  /-- A test holds the re-check's answer: `verify` decides (and records what of) at once, and
  returns its answer only once this is cleared. -/
  holdAnswer : Bool := false
  /-- A test holds the text on its way to the worker: `update` waits while this is set. -/
  holdUpdate : Bool := false
  /-- Its worker runs without the settings its project gives the file: Lake gave no answer for
  it. What it finishes then is not the project's verdict of the text. -/
  noSetup : Bool := false
  /-- A test holds the declaration statuses: `declStatus` waits while this is set, and answers
  with what the stand-in holds once it is cleared. -/
  holdStatus : Bool := false
  /-- The note its next status carries, once (why the engine replaced its worker by itself). -/
  note : Option String := none
  /-- How many workers it has started for its document. -/
  runs : Nat := 0
  /-- How many re-checks it has decided. -/
  verifies : Nat := 0
  /-- The version of the project's settings its engine was created for (`World.settings`): a new
  worker of the same engine runs with them still. -/
  settings : Nat := 0
deriving Inhabited

/-- Waits while `held` is true of `sim` (a forced order of events, `forced`); the bound is a
guard against a test that never lets go, two minutes of sleeps, far above any forced order. -/
def waitWhile (sim : IO.Ref Sim) (held : Sim → Bool) : IO Unit := do
  for _ in [0:120000] do
    if !held (← sim.get) then return
    IO.sleep 1

/-- The world outside the editor: the inputs' version, and a random stream. -/
structure World where
  /-- The version of the build products the documents import. -/
  inputs : IO.Ref Nat
  /-- The random stream's state. -/
  seed : IO.Ref Nat
  /-- The version of the project's settings (its `lean-toolchain` and its lakefile), which an
  engine reads once, when it is created. -/
  settings : IO.Ref Nat

/-- The next number of the stream, below `n`. -/
def World.rand (w : World) (n : Nat) : IO Nat := do
  let x ← w.seed.modifyGet fun x =>
    let y := (x * 1103515245 + 12345) % 2147483648
    (y, y)
  return (x / 65536) % max n 1

/-- One diagnostic of `sev` on the first line. -/
def diag (sev : Ideil.Engine.Severity) : Diagnostic :=
  { range := ⟨⟨0, 0⟩, ⟨0, 1⟩⟩, severity := sev, message := "stand-in" }

/-- The stand-in engine over `sim`: it finishes a text a few status reads after it was given it,
answers a re-check from `truth`, says whether the inputs it loaded are the current ones, and,
once dead, reports "not busy, no error" three times before it reports the exit. -/
def simEngine (w : World) (sim : IO.Ref Sim) : Engine where
  openDoc _ t := do
    let wait ← w.rand 3
    let loaded ← w.inputs.get
    sim.modify fun s => { s with held := t, version := 0, alive := true, loaded, wait,
                                 finished := none, deadReads := 0, runs := s.runs + 1 }
  update v t := do
    waitWhile sim (·.holdUpdate)
    let wait ← w.rand 3
    -- a dead worker takes nothing, but its supervisor keeps the text for the worker that follows
    sim.modify fun s => { s with held := t, version := v, wait, finished := none }
  restart := do
    let wait ← w.rand 3
    let loaded ← w.inputs.get
    sim.modify fun s => { s with alive := true, loaded, wait, finished := none, deadReads := 0,
                                 runs := s.runs + 1 }
  status := do
    sim.modifyGet fun s =>
      if !s.alive then
        let s := { s with deadReads := s.deadReads + 1 }
        ({ busy := false, progressLine := none, label := "sim", run := s.runs,
           lastError := if s.deadReads > 3 then some "worker exited" else none }, s)
      else if s.wait > 0 || s.holdFinish then
        ({ busy := true, progressLine := none, lastError := none, label := "sim",
           note? := s.note, run := s.runs },
          { s with wait := s.wait - 1, note := none })
      else
        ({ busy := false, progressLine := none, lastError := none, label := "sim",
           note? := s.note, finished := some s.version, run := s.runs },
          { s with finished := some (s.held, s.loaded), note := none })
  runs := return (← sim.get).runs
  diagnostics := do
    let s ← sim.get
    if !s.alive || s.finished.isNone then return #[]
    let t := truth s.held s.loaded
    return (if t.error then #[diag .error] else #[]) ++
      (if t.warning then #[diag .warning] else #[])
  declStatus := do
    waitWhile sim (·.holdStatus)
    -- the text's first line is its one declaration: a theorem whose proof is complete, unless
    -- the text is worth an error or a warning
    let s ← sim.get
    if !s.alive || s.finished.isNone then return none
    let t := truth s.held s.loaded
    let line := ((s.held.splitOn "\n").headD "").length
    let range : Ideil.Engine.Range := ⟨⟨0, 0⟩, ⟨0, line⟩⟩
    return some
      { decls := #[{ name := "standIn", constants := #[`standIn], kind := .theorem, range,
                     selection := range,
                     status := if t.error then .error else if t.warning then .warning
                       else .accomplished }],
        version := s.version, coveredThroughLine := 1, complete := true }
  goalsAt _ := pure none
  waitIdle _ := pure true
  shutdown := sim.modify fun s => { s with alive := false }
  verify _ _ := do
    IO.sleep 2
    let answer ← sim.modifyGet fun s =>
      match s.alive, s.finished with
      | true, some (text, loaded) =>
        let t := truth text loaded
        let ok := t.accepted && !t.error
        (some { outcome := if ok then .accepted else .rejected, accepted := 1,
                reason := if ok then "" else "stand-in" },
          { s with recheck := some (text, loaded, ok), verifies := s.verifies + 1 })
      | _, _ => (none, s)
    waitWhile sim (·.holdAnswer)
    return answer
  inputs := do
    let now ← w.inputs.get
    let s ← sim.get
    if !s.alive || s.finished.isNone then return .untracked
    return if s.loaded == now then .unchanged 1 else .changed "Dep"

/-! ## The oracle -/

/-- The file `p` names now, by the oracle's own reading of the disk: its real path, or for a file
that is gone its folder's real path with its name. Two tabs are one file exactly when this agrees,
whatever the product keeps about them. -/
def realOf (p : System.FilePath) : IO System.FilePath := do
  try IO.FS.realPath p catch _ =>
    match p.parent, p.fileName with
    | some d, some n => try pure ((← IO.FS.realPath d) / n) catch _ => pure p
    | _, _ => pure p

/-- The stand-in of the file `p` names now among `table` (file, stand-in), if it has one. -/
def simFor (table : Array (System.FilePath × IO.Ref Sim)) (p : System.FilePath) :
    IO (Option (IO.Ref Sim)) := do
  let r ← realOf p
  for (q, x) in table do
    if (← realOf q) == r then return some x
  return none

/-- How much of the property must hold: `step` after any step of the loop, `settled` once the
product had its bounded time to ask. -/
inductive Level where
  /-- The exact text; a live engine for the shown tab. -/
  | step
  /-- Also the current inputs, and a live engine for every tab. -/
  | settled
deriving BEq

/-- How many times the oracle looked at a tick in the gutter (so that a run that never showed one
does not pass for that reason). -/
initialize gutterTicks : IO.Ref Nat ← IO.mkRef 0

/-- The stand-ins of the scene that runs, each under the real path of the file its engine was
created for (the oracle's own table: a rename moves the entry with the file). -/
initialize registry : IO.Ref (Array (System.FilePath × IO.Ref Sim)) ← IO.mkRef #[]

/-- The world of the scene that runs. -/
initialize worldNow : IO.Ref (Option World) ← IO.mkRef none

/-- How many engines the bridge created in the scene that runs (`spawn`). -/
initialize spawned : IO.Ref Nat ← IO.mkRef 0

/-- What the bridge gets when it creates an engine (`EngineBridge.Config.spawn?`): a stand-in for
the file `path` leads to now, reading the inputs and the project's settings as they are. The
stand-in registered for that file is used again (a test holds it), with nothing of the engine
before left in it but the test's holds; a file without one gets a new one. So every engine of a
scene is a stand-in, created when the product creates one and for the file the product names. -/
def spawn (_kind : EngineKind) (path : System.FilePath) :
    IO (Engine × Ideil.Project.ProjectInfo) := do
  let some w ← worldNow.get | throw (IO.userError "the oracle has no scene")
  spawned.modify (· + 1)
  let sim ← match ← simFor (← registry.get) path with
    | some x => pure x
    | none => do
      let x ← IO.mkRef ({} : Sim)
      let r ← realOf path
      registry.modify (·.push (r, x))
      pure x
  let (loaded, settings) := (← w.inputs.get, ← w.settings.get)
  sim.modify fun o =>
    { loaded, settings, runs := o.runs, verifies := o.verifies, holdFinish := o.holdFinish,
      holdAnswer := o.holdAnswer, holdUpdate := o.holdUpdate, holdStatus := o.holdStatus,
      noSetup := o.noSetup }
  return (simEngine w sim, {})

/-- A bridge for a scene of stand-ins: `cfg` with `spawn` as what creates its engines, and the
table of stand-ins empty. -/
def newBridge (cfg : EngineBridge.Config) (path : System.FilePath) : IO EngineBridge.Bridge := do
  registry.set #[]
  spawned.set 0
  EngineBridge.new { cfg with spawn? := some spawn } path

/-- Why tab `j` of `s` shows a mark the oracle does not grant (`none`: it may). -/
def violation (w : World) (sims : Array (Option (IO.Ref Sim))) (s : State)
    (j : Nat) (lvl : Level) : IO (Option String) := do
  let some d := s.docs[j]? | return none
  let some sim? := sims[j]? | return none
  -- a tab whose path leads to a file no worker was started for (a link on its path was given
  -- another target, its file went away under another tab's rename): the product is not told, and
  -- finds out at its next look, so its mark is held to the oracle at rest; a dead stand-in that
  -- finished nothing stands for the engine that file does not have
  if sim?.isNone && lvl == .step then return none
  let simRef ← match sim? with
    | some x => pure x
    | none => IO.mkRef ({ alive := false } : Sim)
  let shown := j == s.active
  -- the tab's mark, and for the shown tab the gutter's mark of its first line (the stand-in's
  -- one declaration): a tick or a dash in either place is a positive mark
  let tab := match s.tabCheck? j with
    | some (.passed _) => some true
    | some (.elaborated _) => some false
    | _ => none
  -- (the gutter's dash is the engine's word on one declaration while it still elaborates the
  -- rest; it is held to the setup rule below, the tick to everything)
  let gutterMark := if !shown || s.drawingOther then none else (Chrome.declMark s 0).map (·.2)
  let gutter := match gutterMark with
    | some .proved => some true
    -- the ring is a second checker's word too (lean4lean's replay): held to the same engine
    | some .replayed => some false
    | _ => none
  let (positive, strong) := match tab, gutter with
    | none, none => (false, false)
    | a, b => (true, a == some true || b == some true)
  let sim ← simRef.get
  if gutter.isSome then gutterTicks.modify (· + 1)
  if lvl == .settled && sim.noSetup && gutterMark == some .elaborated then
    return some s!"tab {j}: its gutter shows a dash but its engine ran without the project's \
      settings"
  -- the tab and the gutter agree: once the product had its time, the shown tab's double tick
  -- comes with the tick beside its one declaration (the same acceptance, of the same text)
  if lvl == .settled && shown && !s.drawingOther && tab == some true &&
      gutterMark != some .proved then
    return some s!"tab {j}: its tab shows the double tick but its gutter shows \
      {(Chrome.declMark s 0).map (·.1)} beside its declaration"
  -- a tab that is not shown says "checking" only while its engine states that it is: at rest a
  -- stand-in that is dead, or that has finished what it holds, checks nothing
  if lvl == .settled && !shown && (s.tabCheck? j matches some (.checking _)) then
    if !sim.alive || (sim.wait == 0 && !sim.holdFinish) then
      return some s!"tab {j} is not shown and says it is being checked, but its engine is \
        {if sim.alive then "not busy" else "dead"}"
  if !positive then return none
  let text := EngineBridge.textOf d.buf d.doc.finalNewline
  let inputs ← w.inputs.get
  let where_ := match tab, gutter with
    | some _, some _ => "its tab and its gutter show"
    | none, some _ => "its gutter shows"
    | _, _ => "shows"
  let mark := s!"{where_} {if strong then "passed" else "elaborated"}"
  -- with what the tab holds of its check, for whoever reads a violation
  let fail (why : String) := some s!"tab {j} {mark} but {why} (text {repr text}; the shown \
    tab is {s.active}; generation {d.editGen}, engine item {repr (s.verdictOf d).engine}, re-check \
    item {repr (s.verdictOf d).check}, {d.diagnostics.size} diagnostics)"
  if sim.finished.map (·.1) != some text then
    return fail s!"its engine's finished check is of {repr (sim.finished.map (·.1))}"
  let t := truth text sim.loaded
  if t.error || t.warning then return fail "that check found a problem"
  if (shown || lvl == .settled) && !sim.alive then return fail "its worker is dead"
  -- a live engine holds exactly this text for the file the tab names now (the stand-in is the one
  -- of that file by the oracle's own reading of the disk, `Run.byTab`)
  if shown || lvl == .settled then
    if sim.held != text then return fail s!"its engine holds {repr sim.held}"
  if lvl == .settled && sim.loaded != inputs then
    return fail s!"its check loaded inputs {sim.loaded}, the current ones are {inputs}"
  -- and was created for the project's settings as they are now
  let settings ← w.settings.get
  if lvl == .settled && sim.settings != settings then
    return fail s!"its engine was created for the project's settings {sim.settings}, the current \
      ones are {settings}"
  -- the setup is the file's own: a check made without the project's settings is no verdict
  if lvl == .settled && sim.noSetup then
    return fail "its engine ran without the project's settings (Lake gave no answer for the file)"
  if strong then
    if sim.recheck != some (text, sim.loaded, true) then
      return fail s!"the last re-check was {repr sim.recheck}"
  -- the stronger mark says "this saved version", on the tab and beside a declaration alike (one
  -- rule decides both: `EditorDoc.recheckAccepted`)
  if strong then
    if d.doc.dirty then return fail "the buffer is not saved"
    -- "saved" is about the file: once the product had its time to look, it holds this text
    if lvl == .settled then
      let onDisk ← try some <$> IO.FS.readFile d.doc.path catch _ => pure none
      if onDisk != some text then
        return fail s!"the file on disk holds {repr onDisk}"
  return none

/-! ## The loop -/

/-- The test's shell: the stub window, the bridge and its hooks, the loop's state, the stand-ins
of the two Lean tabs (by tab index) and their files. -/
structure Run where
  /-- The stub window's recorder. -/
  r : Stub.Rec
  /-- The stub window. -/
  b : Backend
  /-- The bridge. -/
  br : EngineBridge.Bridge
  /-- The bridge's hooks. -/
  hk : Hooks
  /-- The world. -/
  w : World
  /-- The violations found. -/
  bad : IO.Ref (Array String)
  /-- Positive marks seen: weak, strong. -/
  seen : IO.Ref (Nat × Nat)

/-- The stand-in of the file each tab of `s` names now, by tab index (`none`: no worker was started
for that file). -/
def Run.byTab (run : Run) (s : State) : IO (Array (Option (IO.Ref Sim))) :=
  s.docs.mapM fun d => do simFor (← registry.get) d.doc.path

/-- Checks every tab of `sh` at `lvl`, recording a violation with `what` (the operation). -/
def Run.assert (run : Run) (sh : Shell) (lvl : Level) (what : String) : IO Bool := do
  let sims ← run.byTab sh.st
  let mut ok := true
  -- the engines are the stand-ins and no others (`spawn` makes every one); a fallback to another
  -- kind of engine would be a real one
  if (← run.br.sh.supervisedFailed.get).isSome then
    ok := false
    if (← run.bad.get).size < 8 then
      run.bad.modify (·.push s!"after {what}: the bridge fell back to an engine of its own")
  for j in [0:sh.st.docs.size] do
    match sh.st.tabCheck? j with
    | some (.passed _) => run.seen.modify fun (a, b) => (a, b + 1)
    | some (.elaborated _) => run.seen.modify fun (a, b) => (a + 1, b)
    | _ => pure ()
    if let some v ← violation run.w sims sh.st j lvl then
      ok := false
      if (← run.bad.get).size < 8 then
        run.bad.modify (·.push s!"after {what}{if lvl == .settled then " (at rest)" else ""}: {v}")
  return ok

/-- The most steps any wait of this module takes: a guard against a run that hangs, far above
what a loaded machine needs, and never what decides a check. -/
def stepCap : Nat := 20000

/-- One step of the real loop with the events `es`, a poll in it; no op of the bridge is left in
flight. -/
def Run.step (run : Run) (sh : Shell) (es : Array Event := #[]) : IO Shell := do
  run.r.events.set es
  let some sh ← IdeilGui.step run.b run.hk sh (pollMs := 0)
    | throw (IO.userError "the shell quit")
  discard <| Stub.take run.r
  for _ in [0:stepCap] do
    if !(← run.br.sh.opBusy.get) then break
    IO.sleep 1
  return sh

/-- Steps the loop, the step-level property after each step (recorded with `what`), until `done`
holds of the shell; whether it came to hold (`stepCap` steps at most). -/
def Run.till (run : Run) (sh : Shell) (what : String) (done : Shell → IO Bool) :
    IO (Shell × Bool) := do
  let mut sh := sh
  for _ in [0:stepCap] do
    if ← done sh then return (sh, true)
    IO.sleep 1
    sh ← run.step sh
    discard <| run.assert sh .step what
  return (sh, ← done sh)

/-- Steps the loop after operation `what` until the product is at rest, the step-level property
after each step, then holds the marks to the property in full. At rest is the bridge's own report
(`EngineBridge.quiescent`: nothing pending, nothing in flight, no answer waiting), seen on every
step while each kept engine was asked about its inputs again (`Shared.inputsRounds`: the periodic
question is how the product learns what the world changed without telling it). Nothing here
counts time or polls, so a loaded machine changes how long a run takes and not what it finds: a
mark that disagrees with the oracle at rest is the product's, whatever the load. -/
def Run.settle (run : Run) (sh : Shell) (what : String) : IO Shell := do
  let mut sh := sh
  -- the rounds counted when the steps began to find the bridge at rest
  let mut since? : Option Nat := none
  for _ in [0:stepCap] do
    IO.sleep 1
    sh ← run.step sh
    discard <| run.assert sh .step what
    if !(← EngineBridge.quiescent run.br sh.st) then
      since? := none
      continue
    let rounds ← run.br.sh.inputsRounds.get
    match since? with
    | none => since? := some rounds
    | some r0 =>
      -- one round asks the shown engine and one kept engine in turn; one more may be in flight
      if rounds ≥ r0 + (← run.br.sh.pool.get).size + 2 then
        discard <| run.assert sh .settled what
        return sh
  run.bad.modify (·.push s!"after {what}: the bridge never came to rest \
    ({← EngineBridge.unrest? run.br sh.st}; {(← run.br.sh.inputsRounds.get) - since?.getD 0} \
    rounds of questions about the inputs since it was)")
  return sh

/-- Steps the loop until the bridge's engine holds the shown tab's text as it is now (the switch
made, no edit waiting, no op in flight), whatever the engine then does with it: the wait of a
forced order whose stand-in is held, where the bridge is not at rest on purpose. -/
def Run.handed (run : Run) (sh : Shell) (what : String) : IO Shell := do
  let (sh, ok) ← run.till sh what fun sh => do
    let loc ← run.br.loc.get
    return !loc.switchWanted && !loc.pending && !(← run.br.sh.opBusy.get) &&
      (← run.br.sh.opEpoch.get) ≥ loc.switchEpoch && loc.sentGen == some sh.st.cur.editGen
  if !ok then run.bad.modify (·.push s!"after {what}: the text was never handed to the engine")
  return sh

/-- Steps the loop until tab `i` shows the double tick. -/
def Run.tillPassed (run : Run) (sh : Shell) (what : String) (i : Nat := 0) : IO Shell := do
  let (sh, ok) ← run.till sh what fun sh => return sh.st.tabCheck? i matches some (.passed _)
  if !ok then run.bad.modify (·.push s!"after {what}: tab {i} never showed the double tick")
  return sh

/-- Steps the loop until the gutter shows the tick beside the shown tab's first line. -/
def Run.tillTick (run : Run) (sh : Shell) (what : String) : IO Shell := do
  let (sh, ok) ← run.till sh what fun sh =>
    return (Chrome.declMark sh.st 0).map (·.2) == some .proved
  if !ok then run.bad.modify (·.push s!"after {what}: the gutter never showed the tick")
  return sh

/-- Registers `sim` as the stand-in of the file `path` names now, for world `w`: the engine the
bridge creates for that file is this one (`spawn`). -/
def keep (w : World) (sim : IO.Ref Sim) (path : System.FilePath) : IO Unit := do
  worldNow.set (some w)
  sim.set {}
  let r ← realOf path
  let rest ← (← registry.get).filterM fun (q, _) => return (← realOf q) != r
  registry.set (rest.push (r, sim))

/-- The tab of `f`, loaded from the disk. -/
def load (f : System.FilePath) : IO EditorDoc := do
  let (doc, buf) ← Document.load f
  return ({ doc, buf } : EditorDoc).withLang

/-- The Explorer's rename of `src` (a file or a folder) to `dst`, as the shell does it: the entry
renamed on disk, then the reducer told (`AppMsg.pathRenamed`), which re-points the tabs. The
stand-ins follow their files' names in the run's table (a stand-in whose worker the bridge stops
stays there, dead, until a worker is started for the new name); the shown tab's file gets the
worker that its open under the new name starts. Nothing when `src` is gone or `dst` exists. -/
def Run.rename (run : Run) (sh : Shell) (src dst : System.FilePath) : IO Shell := do
  if !(← src.pathExists) || (← dst.pathExists) then return sh
  let moved (src dst p : System.FilePath) : System.FilePath :=
    if p == src then dst
    else if p.toString.startsWith (src.toString ++ "/") then
      dst / (p.toString.drop (src.toString.length + 1)).toString
    else p
  -- the stand-ins follow their files (by the files' real paths, read before the rename)
  let (rsrc, rdst) := (← realOf src, ← realOf dst)
  let table ← (← registry.get).mapM fun (p, x) => do return (moved rsrc rdst (← realOf p), x)
  IO.FS.rename src dst
  registry.set table
  run.step sh #[.app (.pathRenamed src dst true)]

/-- Workspace: Manage Trust, Stop Trusting, as its answer reaches the reducer
(`AppMsg.trustRevoked`, whose restart stops every engine of a folder that trust now refuses):
from here on no folder is trusted. -/
def Run.stopTrusting (run : Run) (sh : Shell) : IO Shell := do
  Ideil.Project.Trust.override.set (some (.store none))
  run.step sh #[.app (.trustRevoked #[] true)]

/-- Trust, as its answer reaches the reducer (`AppMsg.trustGranted`): everything may run again,
and the shown tab's file gets the worker its open starts. -/
def Run.trustAgain (run : Run) (sh : Shell) : IO Shell := do
  Ideil.Project.Trust.override.set (some .off)
  run.step sh #[.app (.trustGranted #[] true)]

/-- The engine behind `sim` replaces its worker by itself (its memory limit, a loop that did not
stop): the new worker imports the inputs as they are now, holds the text, and finishes it `wait`
status reads later (`0`: the whole replacement falls between two reads of the status). Its next
status carries the engine's note. Nothing for a dead worker. -/
def Run.replaceWorker (run : Run) (sim : IO.Ref Sim) (wait : Nat) : IO Unit := do
  let loaded ← run.w.inputs.get
  sim.modify fun x => if !x.alive then x else
    { x with loaded, finished := none, wait, runs := x.runs + 1,
             note := some "worker restarted at 900 MB (baseline 100 MB)" }

/-- A letter is typed into the shown Lean tab and saved; the re-check the save asks for is decided
by the worker and its answer left waiting in the bridge, not taken yet; then the inputs change and
the engine replaces that worker by itself, the new one finished when its status is next read. The
answer that waits is the worker's before: it says nothing of the new run. Nothing when the save
leads to no re-check (a dead worker, errors with no check wanted). -/
def Run.replaceWithAnswerWaiting (run : Run) (sh : Shell) : IO Shell := do
  if !sh.st.cur.lang.hasEngine then return sh
  let some sim ← simFor (← registry.get) sh.st.doc.path | return sh
  let n0 := (← sim.get).verifies
  sim.modify ({ · with holdAnswer := true })
  let sh ← run.step sh #[.key (.char 'a') {}]
  let sh ← run.step sh #[.app (.command .save)]
  let (sh, _) ← run.till sh "a save before a replaced worker" fun sh => do
    return (← sim.get).verifies > n0 || (← EngineBridge.quiescent run.br sh.st)
  let decided := (← sim.get).verifies > n0
  sim.modify ({ · with holdAnswer := false })
  if !decided then return sh
  for _ in [0:stepCap] do
    if (← run.br.sh.checkAnswer.get).isSome then break
    IO.sleep 1
  run.w.inputs.modify (· + 1)
  run.replaceWorker sim 0
  run.step sh

/-- The lakefile of the wide scene's project at settings version `n`. -/
def lakefileText (n : Nat) : String := s!"name = \"o\"\n# settings {n}\n"

/-- A symbolic link `at_` to `target`, put in place in one step (over a link that is there). -/
def linkTo (target at_ : System.FilePath) : IO Unit := do
  let tmp : System.FilePath := at_.toString ++ ".new"
  discard <| IO.Process.run { cmd := "/bin/ln", args := #["-s", target.toString, tmp.toString] }
  IO.FS.rename tmp at_

/-- The link `cur` of the wide scene under `root` is given the other of its two checkouts (`v1`,
`v2`) as its target, after that checkout's `C.lean` was given the text of the present one's.
Nothing when the scene has no such link. -/
def retarget (root : System.FilePath) : IO Unit := do
  let cur := root / "cur"
  if !(← (root / "v1").pathExists) then return
  let now ← realOf cur
  let to := if now.fileName == some "v1" then "v2" else "v1"
  try IO.FS.writeFile (root / to / "C.lean") (← IO.FS.readFile (cur / "C.lean")) catch _ => pure ()
  linkTo (root / to) cur

/-- The files of the wide scene, made under `dir`: a project (a lakefile and a `lean-toolchain`
that names IDEiL's own) with `src/A.lean` (text `ta`) and `src/B.lean` (`tb`), a Markdown file, the
link `link` to `src` (so `link/A.lean` is a second spelling of `src/A.lean`), and the link `cur` to
the checkout `v1`, which like `v2` holds `C.lean`. The paths of the five tabs: `src/A.lean`,
`src/B.lean`, the Markdown file, `link/A.lean`, `cur/C.lean`. -/
def wideFiles (dir : System.FilePath) (ta tb : String) : IO (Array System.FilePath) := do
  for d in ["src", "v1", "v2"] do IO.FS.createDirAll (dir / d)
  IO.FS.writeFile (dir / "lean-toolchain") (Ideil.Project.ideilToolchain ++ "\n")
  IO.FS.writeFile (dir / "lakefile.toml") (lakefileText 0)
  IO.FS.writeFile (dir / "src" / "A.lean") ta
  IO.FS.writeFile (dir / "src" / "B.lean") tb
  IO.FS.writeFile (dir / "N.md") "notes\n"
  IO.FS.writeFile (dir / "v1" / "C.lean") "gamma\n"
  IO.FS.writeFile (dir / "v2" / "C.lean") "gamma\n"
  linkTo (dir / "src") (dir / "link")
  linkTo (dir / "v1") (dir / "cur")
  return #[dir / "src" / "A.lean", dir / "src" / "B.lean", dir / "N.md", dir / "link" / "A.lean",
           dir / "cur" / "C.lean"]

/-- The names of the operations (`op`). -/
def ops : Array String :=
  #["type", "backspace", "undo", "redo", "save", "switch", "reload", "replace", "restore",
    "reopen", "restart", "death", "import", "build", "wait", "disk", "gone", "nosetup",
    "rename", "renameFolder", "trust", "replacedBetween", "replacedWaiting", "retarget",
    "toolchain", "lakefile", "rapid"]

/-- The index of a Lean tab of `s` other than the shown one, if any. -/
def hiddenLean (s : State) : Option Nat :=
  (List.range s.docs.size).find? fun i => i != s.active && s.docs[i]!.lang.hasEngine

/-- Operation `k` on `sh`, the way a user or the world does it. -/
def Run.op (run : Run) (sh : Shell) (k : Nat) : IO Shell := do
  let pf := platformOf run.b
  let s := sh.st
  match ops[k]! with
  | "type" =>
    -- mostly harmless letters, so that files are clean often enough to show both marks
    let c := #['a', 'b', 'c', 'a', 'b', 'c', 'a', 'b', 'E', 'W', 'F', 'U'][← run.w.rand 12]!
    run.step sh #[.key (.char c) {}]
  | "backspace" => run.step sh #[.key .backspace {}]
  | "undo" => run.step sh #[.app (.command .undo)]
  | "redo" => run.step sh #[.app (.command .redo)]
  | "save" => run.step sh #[.app (.command .save)]
  | "switch" =>
    run.step sh #[.app (.command .nextTab)]
  | "reload" =>
    -- a Lean file changes on disk (a clean tab reloads it; a modified one is told)
    let i ← run.w.rand 2
    let p := s.docs[i]!.doc.path
    if !s.docs[i]!.lang.hasEngine then return sh
    let c := #["a", "b", "c", "E", "U", "W"][← run.w.rand 6]!
    IO.FS.writeFile p s!"disk{c}{← run.w.rand 1000}\n"
    runCmds run.hk pf sh #[.checkDisk true false]
  | "disk" =>
    -- another program rewrites a Lean file, of the shown tab or of a hidden one, and nothing
    -- tells the editor: the loop's own look at the disk has to notice
    let i ← run.w.rand 2
    if !s.docs[i]!.lang.hasEngine then return sh
    let c := #["a", "b", "c", "E", "W", "F"][← run.w.rand 6]!
    IO.FS.writeFile s.docs[i]!.doc.path s!"other{c}{← run.w.rand 1000}\n"
    return sh
  | "gone" =>
    -- another program deletes a Lean file
    let i ← run.w.rand 2
    if !s.docs[i]!.lang.hasEngine then return sh
    try IO.FS.removeFile s.docs[i]!.doc.path catch _ => pure ()
    return sh
  | "replace" =>
    -- Replace in Files reaches a tab that is not shown
    let some i := hiddenLean s | return sh
    let d := s.docs[i]!
    let line := d.buf.getLine 0
    if line.isEmpty then return sh
    let hit : SearchHit := { path := d.doc.path, pos := ⟨0, 0⟩, len := 1, text := line }
    let (st, cs, _, _) := s.replaceInBufs #[(i, #[hit])] (#["E", "a", "b", "F"][← run.w.rand 4]!)
    runCmds run.hk pf { sh with st } cs
  | "restore" =>
    -- a recovery copy of a Lean file is restored into its tab (Open Folder with copies kept)
    let i ← run.w.rand 2
    let d := s.docs[i]!
    if !d.lang.hasEngine then return sh
    let it : RestoreItem :=
      { backup := { kind := .file, path := (s.absPath d.doc.path).toString,
                    text := s!"kept{#["a", "b", "E", "F"][← run.w.rand 4]!}{← run.w.rand 1000}\n" },
        copy := "/tmp/verdict-oracle-copy" }
    run.step sh #[.app (.backupsLoaded s.tree.root #[it] #[])]
  | "reopen" =>
    -- the shown Lean tab, when saved, is closed and its file opened again
    if !s.cur.lang.hasEngine || s.doc.dirty || s.docs.size < 3 then return sh
    let p := s.doc.path
    -- (not a file another tab names too: its engine stays with that tab)
    let rp ← realOf p
    if (← s.docs.filterM fun d => return (← realOf d.doc.path) == rp).size > 1 then return sh
    let sh ← run.step sh #[.app (.command .closeTab)]
    if sh.st.docs.any (·.doc.path == p) then return sh
    -- (opened again at once, or once the bridge let the closed tab's engine go)
    let mut sh := sh
    for _ in [0:(← run.w.rand 3) * 200] do
      IO.sleep 1
      sh ← run.step sh
    runCmds run.hk pf sh #[.openFile p]
  | "restart" => run.step sh #[.app (.command .restartEngine)]
  | "death" =>
    -- a worker dies, the shown tab's or a hidden one's
    -- (what it had finished stays a fact; that it is dead is another)
    let sims ← registry.get
    if let some (_, sim) := sims[← run.w.rand sims.size]? then
      sim.modify fun x => { x with alive := false, deadReads := 0 }
    -- the bridge reads the shown tab's engine at its next poll: the mark may stand that long
    run.step sh
  | "import" =>
    run.w.inputs.modify (· + 1)
    return sh
  | "build" =>
    -- a build IDEiL started ended (what the poll does when it sees the build's end)
    run.br.loc.modify EngineBridge.afterBuild
    return sh
  | "nosetup" =>
    -- Lake's answer for the shown Lean file turns out to be none (its lookup took too long, was
    -- stopped, named imports that are not built), as a late answer tells the bridge: what its
    -- engine finished was made without the project's settings. Then Lake answers after all.
    if !s.cur.lang.hasEngine then return sh
    let some sim ← simFor (← registry.get) s.doc.path | return sh
    let info := (← run.br.sh.project.get).getD {}
    sim.modify ({ · with noSetup := true })
    run.br.sh.project.set (some { info with warning? := some "Lake gave no answer" })
    let sh ← run.settle sh "nosetup"
    sim.modify ({ · with noSetup := false })
    let info := (← run.br.sh.project.get).getD {}
    run.br.sh.project.set (some { info with warning? := none })
    return sh
  | "rename" =>
    -- the Explorer renames the file of a Lean tab, the shown one's or a hidden one's
    let d := s.docs[← run.w.rand 2]!
    if !d.lang.hasEngine then return sh
    let name := d.doc.path.fileName.getD ""
    let other := if name.endsWith "Moved.lean" then (name.dropEnd 10).toString ++ ".lean"
      else (name.dropEnd 5).toString ++ "Moved.lean"
    run.rename sh d.doc.path ((d.doc.path.parent.getD "/") / other)
  | "renameFolder" =>
    -- the Explorer renames the folder that holds the Lean files
    let some dir := s.docs[0]!.doc.path.parent | return sh
    let other := if dir.fileName == some "src" then "moved" else "src"
    run.rename sh dir ((dir.parent.getD "/") / other)
  | "trust" =>
    -- Stop Trusting: once the product is at rest every Lean tab says restricted and none keeps
    -- a positive mark (the oracle's own check at rest); then Trust again
    let sh ← run.stopTrusting sh
    discard <| run.assert sh .step "trust"
    let sh ← run.settle sh "trust"
    for j in [0:sh.st.docs.size] do
      if sh.st.docs[j]!.lang.hasEngine && sh.st.tabCheck? j != some .restricted then
        run.bad.modify (·.push s!"after Stop Trusting (at rest): tab {j} shows \
          {repr (sh.st.tabCheck? j)}, not the restricted mark")
    run.trustAgain sh
  | "replacedBetween" =>
    -- the inputs change and an engine, the shown tab's or a hidden one's, replaces its worker by
    -- itself; the new worker has finished when its status is next read
    let sims ← registry.get
    let some (_, sim) := sims[← run.w.rand sims.size]? | return sh
    run.w.inputs.modify (· + 1)
    run.replaceWorker sim 0
    -- the bridge reads the shown tab's engine, and holds the hidden tabs against theirs, at its
    -- next poll: a mark may stand that long
    run.step sh
  | "replacedWaiting" => run.replaceWithAnswerWaiting sh
  | "retarget" =>
    -- the link a tab was opened through is given the other checkout as its target, whose copy of
    -- the file holds the same text: nothing on the tab's path changes but the file it leads to
    retarget s.tree.root
    return sh
  | "toolchain" =>
    -- the project's `lean-toolchain` is rewritten: an engine created before it reads the old one
    let f := s.tree.root / "lean-toolchain"
    if !(← f.pathExists) then return sh
    let n ← run.w.settings.modifyGet fun n => (n + 1, n + 1)
    IO.FS.writeFile f (Ideil.Project.ideilToolchain ++ "".pushn '\n' (1 + n % 3))
    return sh
  | "lakefile" =>
    -- the project's lakefile is rewritten: an engine created before it has the old settings
    let f := s.tree.root / "lakefile.toml"
    if !(← f.pathExists) then return sh
    let n ← run.w.settings.modifyGet fun n => (n + 1, n + 1)
    IO.FS.writeFile f (lakefileText n)
    return sh
  | "rapid" =>
    -- several presses of Next Tab with no rest between them: all before the next poll, or with
    -- one poll after each (a switch asked for before the one before it was carried out)
    let k := 2 + (← run.w.rand 5)
    if (← run.w.rand 2) == 0 then
      run.step sh (Array.replicate k (.app (.command .nextTab)))
    else
      let mut sh := sh
      for _ in [0:k] do
        sh ← run.step sh #[.app (.command .nextTab)]
        discard <| run.assert sh .step "rapid"
      return sh
  | _ => return sh

/-- The run: `n` random operations from `seed` over two Lean tabs and a Markdown tab; the loop
looks at the disk on every step (`diskPollMs`: 0), or never when a run plants a loop that does not
look. The violations (at most eight), and the weak and strong positive marks seen. -/
def explore (seed n : Nat) (diskPollMs : Nat := 0) : IO (Array String × Nat × Nat × Array Nat) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let files ← wideFiles dir "alpha\n" "beta\n"
      let (a, b, c) := (files[0]!, files[1]!, files[4]!)
      let s0 : State := { docs := ← files.mapM load, active := 2, cols := 100,
                          rows := 30, tree := { root := dir, cwd := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef seed,
                          settings := ← IO.mkRef 0 }
      let run0 : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                          bad := ← IO.mkRef #[],
                          seen := ← IO.mkRef (0, 0) }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      let simC ← IO.mkRef ({} : Sim)
      keep w simA a
      keep w simB b
      keep w simC c
      let run := run0
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs }
      sh ← run.settle sh "the start"
      let mut used : Array Nat := Array.replicate ops.size 0
      for _ in [0:n] do
        -- typing, saving and switching more often than the rest
        let pick ← w.rand (ops.size + 11)
        let k := if pick < ops.size then pick
          else #[0, 0, 1, 4, 4, 4, 4, 5, 5, 14, 14][pick - ops.size]!
        used := used.modify k (· + 1)
        sh ← run.op sh k
        discard <| run.assert sh .step ops[k]!
        sh ← run.settle sh ops[k]!
        if (← run.bad.get).size ≥ 8 then break
      run.hk.onQuit
      let (weak, strong) ← run.seen.get
      return (← run.bad.get, weak, strong, used)
    finally Ideil.Project.Trust.override.set old

/-! ## A forced order: a re-check's answer against an Undo -/

/-- One order of events that a random run meets only under load, forced with the stand-in's
holds. The file holds `Falpha` (a forgery: it elaborates, and the independent check rejects it).
Its tab is shown and the `F` deleted before the first check finishes, so the check after open is
of `alpha`, which the independent check accepts. Then Undo brings the saved text back, and the
re-check's answer about `alpha` reaches the bridge:

* `0`: before the Undo, so the poll that hands the old text to the engine finds the answer while
  that hand-over is still in flight;
* `1`: while the hand-over is in flight, found by the poll after the one that started it;
* `2`: after the hand-over ended.

In no order is the answer about `alpha` one about `Falpha`. Returns the violations the oracle
found, the tab's final mark, and whether the re-check that answered was of `alpha` (the order
was the forced one). -/
def forcedOrder (order : Nat) : IO (Array String × Option TabCheck × Bool) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "Falpha\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load n0], active := 1, cols := 100, rows := 30,
                          tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let sim ← IO.mkRef ({} : Sim)
      keep w sim a
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      -- the tab is shown and edited before its first check finishes
      sim.modify ({ · with holdFinish := true, holdAnswer := true })
      sh ← run.step sh #[.app (.command .nextTab)]
      sh ← run.handed sh "switch"
      sh ← run.step sh #[.key .delete {}]
      sh ← run.handed sh "delete"
      -- the engine finishes `alpha`; the check after open is made of it, and its answer held
      sim.modify ({ · with holdFinish := false })
      (sh, _) ← run.till sh "finish" fun _ => return (← sim.get).recheck.isSome
      let answered : IO Unit := do
        sim.modify ({ · with holdAnswer := false })
        for _ in [0:stepCap] do
          if (← br.sh.checkAnswer.get).isSome then break
          IO.sleep 1
      let raw (sh : Shell) (es : Array Event) : IO Shell := do
        r.events.set es
        let some sh ← IdeilGui.step run.b run.hk sh (pollMs := 0)
          | throw (IO.userError "the shell quit")
        discard <| Stub.take r
        discard <| run.assert sh .step "undo"
        return sh
      sim.modify ({ · with holdUpdate := true })
      if order == 0 then answered
      -- Undo: the saved text again; the poll starts its hand-over, which the stand-in holds
      sh ← raw sh #[.app (.command .undo)]
      if order == 1 then
        answered
        sh ← raw sh #[]
      sim.modify ({ · with holdUpdate := false })
      if order == 2 then
        sh ← run.step sh
        answered
      -- until the engine has finished the text after the Undo and the bridge is at rest
      sh ← run.settle sh "undo"
      let of ← sim.get
      run.hk.onQuit
      return (← run.bad.get, sh.st.tabCheck? 0, of.recheck == some ("alpha\n", 0, true))
    finally Ideil.Project.Trust.override.set old

/-- The checks of one order of `forcedOrder` (`orderOk`: the re-check that answered was of the
text before the Undo; `markOk`: the names of the two checks). -/
def forcedCheck (check : Check) (order : Nat) (orderOk markOk : String) : IO Unit := do
  let (bad, mark, of) ← forcedOrder order
  check orderOk of ""
  check markOk (bad.isEmpty && !(mark matches some (.passed _))) s!"{repr mark} {bad.toList.take 2}"

/-- The three orders of `forcedOrder`: the answer about the text before the Undo never gives the
text after it the stronger mark. -/
def forced (check : Check) : IO Unit := do
  forcedCheck check 0
    "verdict oracle: forced order, a re-check's answer before the Undo, found while the old text \
      is on its way: the stand-in's re-check was of the text before the Undo"
    "verdict oracle: forced order, a re-check's answer before the Undo, found while the old text \
      is on its way: the text after the Undo has no double tick from the answer about the text \
      before it"
  forcedCheck check 1
    "verdict oracle: forced order, a re-check's answer while the old text is on its way: the \
      stand-in's re-check was of the text before the Undo"
    "verdict oracle: forced order, a re-check's answer while the old text is on its way: the text \
      after the Undo has no double tick from the answer about the text before it"
  forcedCheck check 2
    "verdict oracle: forced order, a re-check's answer after the old text arrived: the stand-in's \
      re-check was of the text before the Undo"
    "verdict oracle: forced order, a re-check's answer after the old text arrived: the text after \
      the Undo has no double tick from the answer about the text before it"

/-! ## A forced order: an edit handed over and finished between two reads of the status -/

/-- Another order that a random run meets only under load: the hand-over of an edit starts and
ends, and the engine finishes the new text, between two reads of the engine's status, so the
bridge never reads "busy" for it. The state of that moment is made here as the poll leaves it
(the edit made by the reducer, then what the poll's hand-over of an edit does: the text marked
sent at its generation and given to the engine in an op, which has ended), since the race itself
cannot be forced from outside. A clean, re-checked `alpha` gets an `E` typed into it: the tab
must not go on to say "no errors or warnings reported" with the diagnostics of `alpha`. Returns
the violations and the tab's final mark. -/
def forcedFastOp : IO (Array String × Option TabCheck) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "alpha\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load n0], active := 1, cols := 100, rows := 30,
                          tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let sim ← IO.mkRef ({} : Sim)
      keep w sim a
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      sh ← run.step sh #[.app (.command .nextTab)]
      sh ← run.settle sh "switch"
      sh ← run.tillPassed sh "switch"
      -- the edit, by the reducer alone
      let (st, _) := sh.st.keyEvent (.char 'E')
      let text := EngineBridge.textOf st.buf st.doc.finalNewline
      let gen := some st.cur.editGen
      -- the poll's hand-over of it, begun and ended before the status is read again
      let v := (← br.loc.get).version + 1
      br.loc.modify ({ · with pending := false, version := v, sentLines := st.buf.lines,
                              sentGen := gen })
      EngineBridge.runOp br fun eng? => do
        if let some e := eng? then
          e.update v text
          EngineBridge.noteActive br text gen
      for _ in [0:stepCap] do
        if !(← br.sh.opBusy.get) then break
        IO.sleep 1
      -- and the engine has finished the new text when its status is next read
      sim.modify ({ · with wait := 0 })
      sh := { sh with st }
      sh ← run.settle sh "an edit handed over and finished between two polls"
      run.hk.onQuit
      return (← run.bad.get, sh.st.tabCheck? 0)
    finally Ideil.Project.Trust.override.set old

/-- `forcedFastOp`: the tab shows the error of the new text, and at no step a positive mark. -/
def forcedFast (check : Check) : IO Unit := do
  let (bad, mark) ← forcedFastOp
  check "verdict oracle: forced order, an edit handed over and finished between two reads of the \
      status: no positive mark with the diagnostics of the text before, and the error is shown"
    (bad.isEmpty && (mark matches some (.errors _ _))) s!"{repr mark} {bad.toList.take 2}"

/-! ## A forced order: an engine started again on changed inputs, finished before its statuses -/

/-- A third order that a random run meets only under load. A clean, saved, re-checked `Ualpha`
holds the double tick on its tab and the tick beside its declaration (a `U` is an error only
while the inputs' version is odd). Then the import changes; the engine is asked, answers that its
inputs changed and starts again on the new ones, where the text is an error. The stand-in holds
its declaration statuses (`Sim.holdStatus`), so the engine's finished check of the new run is
reported while the statuses the tab holds are still those of the run before, a second checker's
acceptance in them. Returns the marks before, whether the engine item was `ready` for the new run
while the statuses were held (the order was the forced one), how many steps showed a tick in the
gutter after the engine had started again, the violations the oracle found, and the tab's and
the gutter's marks at the end. -/
def forcedRestartRun : IO (Option TabCheck × Option Chrome.MarkKind × Bool × Nat ×
    Array String × Option TabCheck × Option Chrome.MarkKind) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "Ualpha\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load n0], active := 1, cols := 100, rows := 30,
                          tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let sim ← IO.mkRef ({} : Sim)
      keep w sim a
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.step sh #[.app (.command .nextTab)]
      let gutter (sh : Shell) := (Chrome.declMark sh.st 0).map (·.2)
      sh ← run.tillPassed sh "the start"
      sh ← run.tillTick sh "the start"
      let before := (sh.st.tabCheck? 0, gutter sh)
      -- the import changes, and the statuses of the run that follows are held
      sim.modify ({ · with holdStatus := true })
      w.inputs.modify (· + 1)
      let mut ticks := 0
      let mut order := false
      for _ in [0:stepCap] do
        IO.sleep 1
        sh ← run.step sh
        let restarted := (← sim.get).loaded == 1
        if restarted && gutter sh == some .proved then ticks := ticks + 1
        if restarted then discard <| run.assert sh .step "an import changed"
        -- the engine's finished check of the new run is on record: the forced moment
        if restarted && (sh.st.verdictOf sh.st.docs[0]!).engine ==
            some (.ready, sh.st.docs[0]!.editGen) then
          order := true
          break
      -- a few more steps of that moment, then the statuses arrive
      for _ in [0:10] do
        IO.sleep 1
        sh ← run.step sh
        if gutter sh == some .proved then ticks := ticks + 1
        discard <| run.assert sh .step "an import changed"
      sim.modify ({ · with holdStatus := false })
      for _ in [0:stepCap] do
        if gutter sh == some .failed then break
        IO.sleep 1
        sh ← run.step sh
        if gutter sh == some .proved then ticks := ticks + 1
        discard <| run.assert sh .step "an import changed"
      sh ← run.settle sh "an import changed"
      run.hk.onQuit
      return (before.1, before.2, order, ticks, ← run.bad.get, sh.st.tabCheck? 0, gutter sh)
    finally Ideil.Project.Trust.override.set old

/-- The checks of `forcedRestartRun`: the acceptance of the run before a restart is never shown
beside a declaration of the run after it. -/
def forcedRestart (check : Check) : IO Unit := do
  let (tab0, gutter0, order, ticks, bad, tab1, gutter1) ← forcedRestartRun
  check "verdict oracle: forced order, an engine that starts again on changed inputs: the \
      re-checked tab has the double tick and its gutter the tick, and the engine's finished check \
      of the new run is reported while its statuses are held (the controls of the next check)"
    ((tab0 matches some (.passed _)) && gutter0 == some .proved && order)
    s!"{repr tab0} {repr gutter0} {order}"
  check "verdict oracle: forced order, an engine that starts again on changed inputs: no step \
      shows the tick of the run before beside the declaration, and the oracle finds no mark to \
      refuse"
    (ticks == 0 && bad.isEmpty) s!"{ticks} steps with a tick; {bad.toList.take 2}"
  check "verdict oracle: forced order, an engine that starts again on changed inputs: with the \
      statuses of the new run the tab and the gutter both show the error"
    ((tab1 matches some (.errors _ _)) && gutter1 == some .failed) s!"{repr tab1} {repr gutter1}"

/-! ## Lake gave no answer for the file -/

/-- A clean, saved, re-checked `alpha` holds the double tick. Then Lake's answer for the file
arrives late and is no answer (its lookup was stopped, took too long, failed), as the bridge
records it (`ProjectInfo.warning?`): the engine's finished check was made without the project's
settings. Returns the tab's mark before, the positive marks seen in any step after, the mark it
settles on, and the mark after an `E` is typed (an error found that way is still an error). -/
def noSettingsRun :
    IO (Option TabCheck × Nat × Option TabCheck × Option TabCheck × Option TabCheck × Bool) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "alpha\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load n0], active := 1, cols := 100, rows := 30,
                          tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let sim ← IO.mkRef ({} : Sim)
      keep w sim a
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      sh ← run.step sh #[.app (.command .nextTab)]
      sh ← run.settle sh "switch"
      sh ← run.tillPassed sh "switch"
      let before := sh.st.tabCheck? 0
      -- the file's own answer from Lake still to come (an engine started from the project
      -- record): no positive mark on the tab or in the gutter until it arrives
      let pending ← IO.Promise.new (α := Except IO.Error Ideil.Project.SetupResult)
      let info0 := (← br.sh.project.get).getD {}
      br.sh.project.set (some { info0 with check? := some pending.result! })
      let mut awaitingBad := false
      let mut awaiting : Option TabCheck := none
      -- the poll of the first step reads the record: from that step on nothing positive
      for _ in [0:40] do
        IO.sleep 1
        sh ← run.step sh
        awaiting := sh.st.tabCheck? 0
        let gutter := (Chrome.declMark sh.st 0).map (·.2)
        if (awaiting matches some (.passed _) | some (.elaborated _)) ||
            gutter == some .proved || gutter == some .elaborated then awaitingBad := true
      br.sh.project.set (some info0)
      pending.resolve (.ok {})
      sh ← run.tillPassed sh "Lake's answer"
      let back := sh.st.tabCheck? 0 matches some (.passed _)
      -- Lake's late answer: none
      let info := (← br.sh.project.get).getD {}
      br.sh.project.set (some { info with warning? := some "Lake's lookup was stopped" })
      let mut positive := 0
      -- the poll of the first step reads the record: from that step on nothing positive
      for _ in [0:40] do
        IO.sleep 1
        sh ← run.step sh
        if sh.st.tabCheck? 0 matches some (.passed _) | some (.elaborated _) then
          positive := positive + 1
      let settled := sh.st.tabCheck? 0
      sh ← run.step sh #[.key (.char 'E') {}]
      sh ← run.settle sh "typing"
      let typed := sh.st.tabCheck? 0
      run.hk.onQuit
      return (before, positive, settled, typed, awaiting, !awaitingBad && back)
    finally Ideil.Project.Trust.override.set old

/-- The checks of `noSettingsRun`: a finished check that was made without the project's settings
is never a positive mark, whatever a second checker said of it. -/
def noSettings (check : Check) : IO Unit := do
  let (before, positive, settled, typed, awaiting, awaitingOk) ← noSettingsRun
  check "verdict oracle: while the file's own answer from Lake is still to come, neither the tab \
      nor the gutter shows a tick or a dash; with the answer the double tick is back"
    (awaitingOk && awaiting matches some (.noProject _)) s!"{repr awaiting} {awaitingOk}"
  check "verdict oracle: without a project warning the clean, saved, re-checked tab holds the \
      double tick (the control of the next check)" (before matches some (.passed _))
    s!"{repr before}"
  check "verdict oracle: once Lake's answer for the file is no answer, the tab says it was \
      checked without the project's settings and shows no positive mark again"
    (positive == 0 && settled matches some (.noProject _)) s!"{positive} {repr settled}"
  check "verdict oracle: an error found without the project's settings is still shown as an \
      error" (typed matches some (.errors _ _)) s!"{repr typed}"

/-! ## Statuses without an engine item -/

/-- A tab brought to the double tick through the loop, then taken as a tab has it of which no
engine item was ever reported: its declaration statuses (a second checker's acceptance in them)
kept, its verdict empty, its stand-in a worker that never finished a text. Returns the gutter's
mark and the oracle's finding before, and both after. -/
def noEngineItemRun :
    IO (Option Chrome.MarkKind × Option String × Option Chrome.MarkKind × Option String ×
      Bool) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "alpha\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load n0], active := 1, cols := 100, rows := 30,
                          tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let sim ← IO.mkRef ({} : Sim)
      keep w sim a
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      sh ← run.step sh #[.app (.command .nextTab)]
      sh ← run.settle sh "switch"
      sh ← run.tillTick sh "switch"
      let before := (Chrome.declMark sh.st 0).map (·.2)
      let beforeBad ← violation w #[some sim] sh.st 0 .step
      -- nothing reported of the document, and in truth no engine finished its text
      let hasStatuses := sh.st.docs[0]!.declStatus.isSome
      let st := LeanTests.Support.saidAt sh.st 0 fun _ _ => {}
      sim.modify fun x => { x with alive := false, finished := none, recheck := none }
      let after := (Chrome.declMark st 0).map (·.2)
      let afterBad ← violation w #[some sim] st 0 .step
      run.hk.onQuit
      return (before, beforeBad, after, afterBad, hasStatuses)
    finally Ideil.Project.Trust.override.set old

/-- The checks of `noEngineItemRun`: statuses alone, with no engine item of the document, give
no tick in the gutter. -/
def noEngineItem (check : Check) : IO Unit := do
  let (before, beforeBad, after, afterBad, hasStatuses) ← noEngineItemRun
  check "verdict oracle: the re-checked shown tab has the gutter's tick, granted by the oracle \
      (the control of the next check)" (before == some .proved && beforeBad.isNone)
    s!"{repr before} {beforeBad}"
  check "verdict oracle: a document that keeps its statuses but of which no engine item was \
      reported shows no tick in the gutter, and the oracle finds no mark to refuse"
    (hasStatuses && after != some .proved && after != some .replayed && afterBad.isNone)
    s!"{repr after} {afterBad}"

/-! ## An operation on a hidden tab -/

/-- Two re-checked Lean tabs; the first is shown with the double tick on its tab and the tick in
its gutter, then Replace in Files changes the text of the hidden one, whose engine is handed the
new text by the pool's upkeep. Returns the shown tab's check state and gutter mark before, both
after the hand-over, the hidden tab's state after, and the oracle's violations. -/
def hiddenOpRun : IO (Option TabCheck × Option Chrome.MarkKind × Option TabCheck ×
    Option Chrome.MarkKind × Option TabCheck × Array String) :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let b := dir / "B.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "alpha\n"
      IO.FS.writeFile b "beta\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load b, ← load n0], active := 2, cols := 100,
                          rows := 30, tree := { root := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      keep w simA a
      keep w simB b
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      -- each Lean tab shown once (the second so that its engine is kept with its view state),
      -- then the first again
      for _ in [0:4] do
        sh ← run.step sh #[.app (.command .nextTab)]
        sh ← run.settle sh "switch"
        if sh.st.cur.lang.hasEngine then sh ← run.tillPassed sh "switch" sh.st.active
      sh ← run.tillTick sh "switch"
      let before := (sh.st.tabCheck? 0, (Chrome.declMark sh.st 0).map (·.2))
      -- Replace in Files reaches the hidden tab; the upkeep (every quarter of a second) hands
      -- its engine the new text in an op of its own
      sh ← run.op sh (ops.findIdx? (· == "replace")).get!
      sh ← run.settle sh "replace"
      let handed := (← simB.get).held != "beta\n"
      let after := (sh.st.tabCheck? 0, (Chrome.declMark sh.st 0).map (·.2))
      let hidden := if handed then sh.st.tabCheck? 1 else none
      run.hk.onQuit
      return (before.1, before.2, after.1, after.2, hidden, ← run.bad.get)
    finally Ideil.Project.Trust.override.set old

/-- The checks of `hiddenOpRun`: an operation on a hidden tab's engine leaves the shown tab's
still-valid verdict where it was, on its tab and in its gutter alike. -/
def hiddenOp (check : Check) : IO Unit := do
  let (tab0, gutter0, tab1, gutter1, hidden, bad) ← hiddenOpRun
  check "verdict oracle: the shown, re-checked tab has the double tick and its gutter the tick \
      (the control of the next check)"
    ((tab0 matches some (.passed _)) && gutter0 == some .proved) s!"{repr tab0} {repr gutter0}"
  check "verdict oracle: after the engine of a hidden tab was handed a changed text, the shown \
      tab keeps its double tick and its gutter keeps the tick: the two agree"
    ((tab1 matches some (.passed _)) && gutter1 == some .proved && bad.isEmpty)
    s!"{repr tab1} {repr gutter1} {bad.toList.take 2}"
  check "verdict oracle: the hidden tab whose text changed shows no positive mark"
    (hidden.isSome && !(hidden matches some (.passed _) | some (.elaborated _)))
    s!"{repr hidden}"

/-! ## An engine that goes away, or starts another run -/

/-- A scene for the cases below: `A.lean` (text `ta`) and `B.lean` (`tb`) in the folder `src` of a
temporary folder, and a Markdown file; each Lean tab is shown once, so that both are re-checked
with their engines kept, and `A.lean` is shown at the end. `k` gets the run, the shell and the
temporary folder. Workspace trust is switched off for the scene and put back after it. -/
def withScene {α : Type} (ta tb : String) (k : Run → Shell → System.FilePath → IO α) : IO α :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      IO.FS.createDirAll (dir / "src")
      let a := dir / "src" / "A.lean"
      let b := dir / "src" / "B.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a ta
      IO.FS.writeFile b tb
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load b, ← load n0], active := 2, cols := 100,
                          rows := 30, tree := { root := dir, cwd := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      keep w simA a
      keep w simB b
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[],
                         seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      for _ in [0:4] do
        sh ← run.step sh #[.app (.command .nextTab)]
        sh ← run.settle sh "switch"
        if sh.st.cur.lang.hasEngine then sh ← run.tillPassed sh "switch" sh.st.active
      sh ← run.tillTick sh "switch"
      try k run sh dir finally run.hk.onQuit
    finally Ideil.Project.Trust.override.set old

/-- Whether check state `c` is a positive mark (the double tick or the dash). -/
def positive (c : Option TabCheck) : Bool := c matches some (.passed _) | some (.elaborated _)

/-- Shows the next tab (a worker started for its file when the bridge keeps none) and steps until
the product is at rest. -/
def Run.showNext (run : Run) (sh : Shell) (what : String) : IO Shell := do
  let sh ← run.step sh #[.app (.command .nextTab)]
  run.settle sh what

/-- An Explorer rename with two re-checked tabs, the first shown: of the hidden tab's file
(`what = 0`), of the folder that holds both files (`1`), of the shown tab's file (`2`). `B.lean`
holds a `U`: an error once the inputs' version is odd. After the rename at rest, then after the
inputs changed, then with the hidden tab shown: the marks of both tabs at each of the three
moments, and the oracle's violations. -/
def renamedRun (what : Nat) :
    IO (Array (Option TabCheck × Option TabCheck) × Array String) :=
  withScene "alpha\n" "Ubeta\n" fun run sh dir => do
    let src := dir / "src"
    let (from_, to) := match what with
      | 0 => (src / "B.lean", src / "Beta.lean")
      | 1 => (src, dir / "moved")
      | _ => (src / "A.lean", src / "Alpha.lean")
    let marks (sh : Shell) := (sh.st.tabCheck? 0, sh.st.tabCheck? 1)
    let mut sh ← run.rename sh from_ to
    discard <| run.assert sh .step "a rename"
    sh ← run.settle sh "a rename"
    let m1 := marks sh
    run.w.inputs.modify (· + 1)
    sh ← run.settle sh "a rename, then an import"
    sh ← run.settle sh "a rename, then an import"
    let m2 := marks sh
    sh ← run.showNext sh "a rename, then the hidden tab shown"
    return (#[m1, m2, marks sh], ← run.bad.get)

/-- The checks of `renamedRun`: a tab whose file was renamed keeps no positive mark of the
engine that served the old name. -/
def renamed (check : Check) : IO Unit := do
  let (m, bad) ← renamedRun 0
  check "verdict oracle: the file of a hidden, re-checked tab renamed in the Explorer: at rest its \
      tab says its check is no longer confirmed, and the shown tab keeps its double tick"
    ((m[0]!.2 matches some (.unconfirmed _)) && (m[0]!.1 matches some (.passed _)))
    s!"{repr m[0]!}"
  check "verdict oracle: a renamed hidden tab shows no positive mark after its import changed, the \
      error once it is shown, and the oracle finds no mark to refuse"
    (!positive m[1]!.2 && (m[2]!.2 matches some (.errors _ _)) && bad.isEmpty)
    s!"{repr m[1]!.2} {repr m[2]!.2} {bad.toList.take 2}"
  let (m, bad) ← renamedRun 1
  check "verdict oracle: the folder of two re-checked tabs renamed in the Explorer: the hidden tab \
      says its check is no longer confirmed, the shown one is checked again under its new path, \
      and the hidden one shows its error once shown"
    ((m[0]!.2 matches some (.unconfirmed _)) && (m[0]!.1 matches some (.passed _)) &&
      !positive m[1]!.2 && (m[2]!.2 matches some (.errors _ _)) && bad.isEmpty)
    s!"{repr m} {bad.toList.take 2}"
  let (m, bad) ← renamedRun 2
  check "verdict oracle: the file of the shown, re-checked tab renamed in the Explorer: it is \
      checked again under its new name by a new worker, the hidden tab's engine and double tick \
      stay until its own import changes, and the oracle finds no mark to refuse"
    ((m[0]!.1 matches some (.passed _)) && (m[0]!.2 matches some (.passed _)) &&
      !positive m[1]!.2 && bad.isEmpty)
    s!"{repr m} {bad.toList.take 2}"

/-- Stop Trusting with two re-checked tabs, the first shown; then Trust again; then the second
tab shown. The marks of both tabs at rest after each, and the oracle's violations. -/
def trustRun : IO (Array (Option TabCheck × Option TabCheck) × Array String) :=
  withScene "alpha\n" "beta\n" fun run sh _ => do
    let marks (sh : Shell) := (sh.st.tabCheck? 0, sh.st.tabCheck? 1)
    let mut sh ← run.stopTrusting sh
    discard <| run.assert sh .step "Stop Trusting"
    sh ← run.settle sh "Stop Trusting"
    let m1 := marks sh
    sh ← run.trustAgain sh
    sh ← run.settle sh "Trust"
    sh ← run.tillPassed sh "Trust" 0
    let m2 := marks sh
    sh ← run.showNext sh "Trust, then the hidden tab shown"
    sh ← run.tillPassed sh "Trust, then the hidden tab shown" 1
    return (#[m1, m2, marks sh], ← run.bad.get)

/-- The checks of `trustRun`: every tab of a folder that is no longer trusted says restricted. -/
def trust (check : Check) : IO Unit := do
  let (m, bad) ← trustRun
  check "verdict oracle: after Stop Trusting both re-checked tabs, the hidden one too, show the \
      restricted mark"
    (m[0]! == (some .restricted, some .restricted)) s!"{repr m[0]!}"
  check "verdict oracle: after Trust the shown tab is checked again and holds the double tick, the \
      hidden one shows no mark until it is shown and checked, and the oracle finds no mark to \
      refuse"
    ((m[1]!.1 matches some (.passed _)) && m[1]!.2 == none && (m[2]!.2 matches some (.passed _)) &&
      bad.isEmpty)
    s!"{repr m[1]!} {repr m[2]!} {bad.toList.take 2}"

/-- A worker the engine replaced by itself, with two re-checked tabs, the first (text `text`)
shown with the double tick and the gutter's tick. `how = 0`: the inputs change and the shown tab's
worker is replaced, the new one finished when its status is next read (the replacement falls
between two reads); `1`: the same while a re-check's answer of the worker before waits to be taken
(a letter typed and saved first); `2`: the hidden tab's worker is replaced after the inputs
changed. Returns the shown tab's check state and gutter mark and the hidden tab's check state at
rest, the last re-check of the shown tab's worker, how many steps showed a tick in the gutter
while the worker's finished check was not of the present inputs, and the oracle's violations. -/
def replacedRun (how : Nat) (text : String) :
    IO (Option TabCheck × Option Chrome.MarkKind × Option TabCheck × Option (String × Nat × Bool) ×
      Array String) :=
  withScene text "Ubeta\n" fun run sh _ => do
    let sims ← registry.get
    let (some (_, simA), some (_, simB)) := (sims[0]?, sims[1]?)
      | throw (IO.userError "the scene has two stand-ins")
    let mut sh := sh
    match how with
    | 0 =>
      run.w.inputs.modify (· + 1)
      run.replaceWorker simA 0
      sh ← run.step sh
    | 1 => sh ← run.replaceWithAnswerWaiting sh
    | _ =>
      run.w.inputs.modify (· + 1)
      run.replaceWorker simB 0
      sh ← run.step sh
    sh ← run.settle sh "a replaced worker"
    sh ← run.settle sh "a replaced worker"
    return (sh.st.tabCheck? 0, (Chrome.declMark sh.st 0).map (·.2), sh.st.tabCheck? 1,
      (← simA.get).recheck, ← run.bad.get)

/-- The checks of `replacedRun`: what a worker said before the engine replaced it is no verdict
of the run after it, and the new run's own check and re-check are asked for and shown. -/
def replaced (check : Check) : IO Unit := do
  -- a clean text: checked and re-checked again by the new worker, on the inputs it loaded
  let clean (how : Nat) : IO (Bool × String) := do
    let (tab, gutter, _, recheck, bad) ← replacedRun how "alpha\n"
    return ((tab matches some (.passed _)) && gutter == some .proved &&
        (recheck matches some (_, 1, true)) && bad.isEmpty,
      s!"{repr tab} {repr gutter} {repr recheck} {bad.toList.take 2}")
  -- a text the new inputs break: its error, and no tick or dash of the worker before
  let broken (how : Nat) : IO (Bool × String) := do
    let (tab, gutter, _, _, bad) ← replacedRun how "Ualpha\n"
    return ((tab matches some (.errors _ _)) && gutter == some .failed && bad.isEmpty,
      s!"{repr tab} {repr gutter} {bad.toList.take 2}")
  let (ok, got) ← clean 0
  check "verdict oracle: a worker the engine replaced by itself between two reads of its status: a \
      clean text is checked and re-checked again by the new worker, and the tab and the gutter \
      show the tick of that re-check" ok got
  let (ok, got) ← broken 0
  check "verdict oracle: a worker the engine replaced by itself between two reads of its status: a \
      text the new inputs break shows its error on the tab and beside its declaration, and no tick \
      or dash of the worker before" ok got
  let (ok, got) ← clean 1
  check "verdict oracle: a worker the engine replaced by itself while a re-check's answer of the \
      worker before waits: a clean text is checked and re-checked again by the new worker, and the \
      tab and the gutter show the tick of that re-check" ok got
  let (ok, got) ← broken 1
  check "verdict oracle: a worker the engine replaced by itself while a re-check's answer of the \
      worker before waits: a text the new inputs break shows its error on the tab and beside its \
      declaration, and no tick or dash of the worker before" ok got
  let (tab, _, hidden, _, bad) ← replacedRun 2 "alpha\n"
  check "verdict oracle: a hidden tab whose engine replaced its worker by itself on changed inputs \
      keeps no positive mark of the worker before, and the shown tab is checked again on them"
    ((tab matches some (.passed _)) && !positive hidden && bad.isEmpty)
    s!"{repr tab} {repr hidden} {bad.toList.take 2}"

/-! ## One file under two names, a link's new target, the project's settings, quick switches -/

/-- The wide scene (`wideFiles`) for the cases below: every Lean tab is shown until it holds the
double tick, the second spelling of `A.lean` and the tab behind the link among them, and
`src/A.lean` (tab 0) is shown at the end. `k` gets the run, the shell and the temporary folder. -/
def withWide {α : Type} (ta tb : String) (k : Run → Shell → System.FilePath → IO α) : IO α :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let files ← wideFiles dir ta tb
      let s0 : State := { docs := ← files.mapM load, active := 2, cols := 100, rows := 30,
                          tree := { root := dir, cwd := dir } }
      let br ← newBridge
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0,
          holdMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7,
                          settings := ← IO.mkRef 0 }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      let simC ← IO.mkRef ({} : Sim)
      keep w simA files[0]!
      keep w simB files[1]!
      keep w simC files[4]!
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      -- the link's tab, the tab behind `cur`, `A.lean`, `B.lean`, the notes; then round to `A.lean`
      for _ in [0:8] do
        sh ← run.step sh #[.app (.command .nextTab)]
        sh ← run.settle sh "switch"
        if sh.st.cur.lang.hasEngine then sh ← run.tillPassed sh "switch" sh.st.active
      sh ← run.tillTick sh "switch"
      try k run sh dir finally run.hk.onQuit
    finally Ideil.Project.Trust.override.set old

/-- `n` presses of Next Tab, each stepped until the product is at rest. -/
def Run.showNextN (run : Run) (sh : Shell) (n : Nat) (what : String) : IO Shell := do
  let mut sh := sh
  for _ in [0:n] do sh ← run.showNext sh what
  return sh

/-- One file under two names: `src/A.lean` (text `Ualpha`, an error once the inputs are odd) is
shown with the double tick, and its second spelling `link/A.lean` is a hidden tab that held the
double tick when it was shown. The inputs change. The marks of the two tabs at rest, and the
oracle's violations. -/
def aliasedRun : IO (Option TabCheck × Option TabCheck × Array String) :=
  withWide "Ualpha\n" "beta\n" fun run sh _ => do
    run.w.inputs.modify (· + 1)
    let sh ← run.settle sh "an import under two names of one file"
    let sh ← run.settle sh "an import under two names of one file"
    return (sh.st.tabCheck? 0, sh.st.tabCheck? 3, ← run.bad.get)

/-- The tab behind the link `cur` is shown with the double tick, and the link is given the other
checkout, whose file has the same text. The tab's mark at rest, whether the file it now names has
a worker of its own that finished the tab's text, and the oracle's violations. -/
def retargetedRun : IO (Option TabCheck × Bool × Array String) :=
  withWide "alpha\n" "beta\n" fun run sh dir => do
    let mut sh ← run.showNextN sh 4 "the tab behind the link shown"
    sh ← run.tillPassed sh "the tab behind the link shown" 4
    retarget dir
    sh ← run.settle sh "a link given another target"
    sh ← run.settle sh "a link given another target"
    let own ← match ← simFor (← registry.get) (dir / "v2" / "C.lean") with
      | some x => pure ((← x.get).finished.map (·.1) == some "gamma\n")
      | none => pure false
    return (sh.st.tabCheck? 4, own, ← run.bad.get)

/-- The project's settings change (`lean-toolchain` rewritten for `what = 0`, the lakefile for
`1`) with `src/A.lean` shown and `src/B.lean` hidden, both with the double tick. The marks of the
two tabs at rest, and the oracle's violations. -/
def settingsRun (what : Nat) : IO (Option TabCheck × Option TabCheck × Array String) :=
  withWide "alpha\n" "beta\n" fun run sh dir => do
    let n ← run.w.settings.modifyGet fun n => (n + 1, n + 1)
    if what == 0 then
      IO.FS.writeFile (dir / "lean-toolchain") (Ideil.Project.ideilToolchain ++ "\n\n")
    else IO.FS.writeFile (dir / "lakefile.toml") (lakefileText n)
    let sh ← run.settle sh "the project's settings changed"
    let sh ← run.settle sh "the project's settings changed"
    return (sh.st.tabCheck? 0, sh.st.tabCheck? 1, ← run.bad.get)

/-- Quick switches: from `src/A.lean`, `n` presses of Next Tab with one poll after each and no
rest (`polls`), or all before the next poll. The check states of the five tabs at rest, the tab
shown, and the oracle's violations. -/
def rapidRun (n : Nat) (polls : Bool) : IO (Array (Option TabCheck) × Nat × Array String) :=
  withWide "alpha\n" "beta\n" fun run sh _ => do
    let mut sh := sh
    if polls then
      for _ in [0:n] do sh ← run.step sh #[.app (.command .nextTab)]
    else sh ← run.step sh (Array.replicate n (.app (.command .nextTab)))
    sh ← run.settle sh "quick switches"
    sh ← run.settle sh "quick switches"
    return ((List.range sh.st.docs.size).toArray.map sh.st.tabCheck?, sh.st.active, ← run.bad.get)

/-- A re-check that is owed to a tab passed over by a second switch: `B.lean` is edited and saved
while its worker is held busy, so its re-check is still to run when its tab is left; then three
presses of Next Tab before the next poll pass over it (the switch to it is asked for and replaced
before it is carried out). Whether the view state the bridge keeps beside its engine still has
the re-check owed then; then its worker is let go and its tab shown: its mark at rest, and the
oracle's violations. -/
def owedRun : IO (Bool × Option TabCheck × Array String) :=
  withScene "alpha\n" "beta\n" fun run sh _ => do
    let sims ← registry.get
    let some (_, simB) := sims[1]? | throw (IO.userError "the scene has two stand-ins")
    let mut sh ← run.showNext sh "B shown"
    simB.modify ({ · with holdFinish := true })
    sh ← run.step sh #[.key (.char 'a') {}]
    sh ← run.step sh #[.app (.command .save)]
    sh ← run.handed sh "an edit and a save with the worker held"
    let b := sh.st.doc.path
    -- the notes shown; then round over `A.lean` and `B.lean` to the notes before any poll
    sh ← run.step sh #[.app (.command .nextTab)]
    sh ← run.step sh (Array.replicate 3 (.app (.command .nextTab)))
    let key := (← EngineBridge.docKey run.br b).toString
    let owed := (((← run.br.sh.pool.get).find? key).bind (·.state.snap)).any (·.checkWanted)
    simB.modify ({ · with holdFinish := false })
    sh ← run.settle sh "a tab passed over"
    sh ← run.showNextN sh 2 "the tab passed over shown"
    let (sh', _) ← run.till sh "the tab passed over shown" fun sh =>
      return sh.st.tabCheck? 1 matches some (.passed _)
    return (owed, sh'.st.tabCheck? 1, ← run.bad.get)

/-- The checks of the runs above. -/
def ground (check : Check) : IO Unit := do
  let (a, a2, bad) ← aliasedRun
  check "verdict oracle: one file open under two names, its import changed: the shown tab shows the \
      error, the hidden tab of the other name keeps no positive mark, and the oracle finds no mark \
      to refuse"
    ((a matches some (.errors _ _)) && !positive a2 && bad.isEmpty)
    s!"{repr a} {repr a2} {bad.toList.take 2}"
  let (c, own, bad) ← retargetedRun
  check "verdict oracle: a link on the shown tab's path given another target: the tab is checked \
      again by a worker started for the file it now names, and the oracle finds no mark to refuse"
    ((c matches some (.passed _)) && own && bad.isEmpty) s!"{repr c} {own} {bad.toList.take 2}"
  for (what, name) in [(0, "lean-toolchain"), (1, "lakefile")] do
    let (a, b, bad) ← settingsRun what
    check s!"verdict oracle: the project's {name} rewritten: the shown tab is checked again by an \
        engine created for the new settings, the hidden one keeps no positive mark, and the oracle \
        finds no mark to refuse"
      ((a matches some (.passed _)) && !positive b && bad.isEmpty)
      s!"{repr a} {repr b} {bad.toList.take 2}"
  for (n, polls) in [(2, true), (3, true), (7, true), (2, false), (5, false)] do
    let (m, shown, bad) ← rapidRun n polls
    let hiddenChecking := (List.range m.size).any fun j =>
      j != shown && (m[j]! matches some (.checking _))
    check s!"verdict oracle: {n} quick presses of Next Tab \
        ({if polls then "a poll after each" else "all before the next poll"}): at rest no hidden \
        tab says it is being checked, the shown Lean tab holds the double tick, and the oracle \
        finds no mark to refuse"
      (!hiddenChecking && (shown == 2 || (m[shown]! matches some (.passed _))) && bad.isEmpty)
      s!"shown {shown}: {repr m} {bad.toList.take 2}"
  let (owed, b, bad) ← owedRun
  check "verdict oracle: a tab left with its re-check owed and then passed over by a second switch \
      before the first was carried out keeps what the bridge kept of it (the re-check stays owed), \
      is re-checked when shown, and holds the double tick"
    (owed && (b matches some (.passed _)) && bad.isEmpty) s!"{owed} {repr b} {bad.toList.take 2}"

/-! ## The loop's look at the disk -/

/-- `s` with every tab as the engines' statements leave a file that was re-checked and accepted
(what the board says of each: finished, and the re-check accepted this text). -/
def passedAll (s : State) : State :=
  (List.range s.docs.size).foldl (init := s) fun s i =>
    LeanTests.Support.saidAt s i fun d _ =>
      { engine := some (.ready, d.editGen), kernel := some (.inline, d.editGen),
        check := some (.accepted, d.editGen) }

/-- The per-tick function the terminal's loop and the GUI's share (`afterTick`), without an
engine: three re-checked tabs, then another program rewrites the file of a hidden one and of the
shown one and deletes that of a third. After one tick the hidden tab is "changed since its last
check", the shown one is being checked, and the tab whose file is gone has unsaved changes; none
keeps the double tick. -/
def diskUnits (check : Check) : IO Unit :=
  withTempDir fun dir => do
    let old ← Ideil.Project.Trust.override.get
    Ideil.Project.Trust.override.set (some .off)
    try
      let a := dir / "A.lean"
      let b := dir / "B.lean"
      let c := dir / "C.lean"
      for f in [a, b, c] do IO.FS.writeFile f "alpha\n"
      let s0 : State := passedAll
        { docs := #[← load a, ← load b, ← load c], active := 1, cols := 100, rows := 30,
          tree := { root := dir }, prefs := { statusBar := false } }
      let r ← Stub.new 100 30
      let pf := platformOf (Stub.backend r)
      check "verdict oracle: three saved, re-checked tabs show the double tick"
        ((List.range 3).all fun i => s0.tabCheck? i matches some (.passed _)) ""
      let now ← IO.monoMsNow
      -- a loop that has just looked: nothing is due
      let quiet : Shell := { st := s0, diskCheckAt := now, diskCheckFor := (1, b.toString) }
      IO.FS.writeFile a "hidden\n"
      IO.FS.writeFile b "shown\n"
      IO.FS.removeFile c
      let sh ← afterTick {} pf quiet
      check "verdict oracle: before the loop looks at the disk again nothing has changed"
        (sh.st.docs[0]!.buf.lines == #["alpha"]) ""
      let sh ← afterTick {} pf { quiet with diskPollMs := 0 }
      let st := sh.st
      check "verdict oracle: a hidden tab whose file changed on disk is reloaded and marked \
          changed since its last check, without being shown"
        (st.docs[0]!.buf.lines == #["hidden"] && st.tabCheck? 0 == some .outdated &&
          (TabCheck.mark .outdated) == "Δ") s!"{repr (st.tabCheck? 0)}"
      check "verdict oracle: the shown tab whose file changed on disk is reloaded and is being \
          checked"
        (st.docs[1]!.buf.lines == #["shown"] && st.tabCheck? 1 == some (.checking none))
        s!"{repr (st.tabCheck? 1)}"
      check "verdict oracle: a tab whose file is gone keeps its text as unsaved changes and has \
          no double tick"
        (st.docs[2]!.buf.lines == #["alpha"] && st.docs[2]!.doc.dirty &&
          (st.tabCheck? 2 matches some (.elaborated _)) &&
          (st.message.splitOn "C.lean: file deleted on disk").length == 2)
        s!"{repr (st.tabCheck? 2)} {st.message}"
      -- unsaved edits over a file that changes: the text stays, and the mark is not the tick
      let edited := (st.docs[0]!.withText (Buffer.ofString "mine"))
      let edited := { edited with doc := { edited.doc with dirty := true } }
      let st := { st with docs := st.docs.set! 0 edited }
      IO.FS.writeFile a "theirs\n"
      let sh ← afterTick {} pf { sh with st, diskPollMs := 0 }
      check "verdict oracle: a tab with unsaved edits keeps them over a change on disk, is told \
          once, and has no double tick"
        (sh.st.docs[0]!.buf.lines == #["mine"] &&
          !(sh.st.tabCheck? 0 matches some (.passed _)) &&
          (sh.st.message.splitOn "A.lean: file changed on disk").length == 2)
        s!"{repr (sh.st.tabCheck? 0)} {sh.st.message}"
    finally Ideil.Project.Trust.override.set old

/-- A planted fault: a loop that never looks at the disk on its own (as one that looks
only at the shown tab, or only when the window comes to the front, would for a hidden tab). The
oracle must find a tab that keeps the stronger mark over a file that no longer holds its text. -/
def planted (check : Check) : IO Unit := do
  -- which operation meets which state depends on the stand-ins' timing, so a run may not put a
  -- change on disk under a double tick: several runs are tried
  let mut found := false
  let mut seen : Array String := #[]
  for seed in [11, 2026, 77003, 5, 424242, 9001] do
    if found then break
    let (bad, _, _, _) ← explore seed 160 (diskPollMs := 1000000000)
    seen := seen ++ bad
    found := bad.any fun v => (v.splitOn "the file on disk holds").length > 1
  check "verdict oracle: with the loop's look at the disk switched off, the oracle finds the \
      double tick over a file that holds other text"
    found s!"{seen.toList.take 3}"

/-! ## The buffer assignments -/

/-- How many times each UI file assigns a tab's buffer directly (`buf := `, `setBuf`), each one
classified: only the cursor moves, or a new tab or a generated view is made. A place that changes
an open tab's text is none of these: it goes through `EditorDoc.withText` (`textSites`). -/
def bufSites : List (String × Nat × String) :=
  [("Ideil/UI/App.lean", 1, "the cursor of a tab being opened"),
   ("Ideil/UI/App/Commands.lean", 1, "cursor"),
   ("Ideil/UI/Library.lean", 2, "the Library tab's own lines when made; cursor"),
   ("Ideil/UI/Reduce.lean", 10, "cursor and selection moves; an edit that changed nothing"),
   ("Ideil/UI/RunDiff.lean", 1, "a new diff tab"),
   ("Ideil/UI/RunImage.lean", 1, "a new image tab"),
   ("Ideil/UI/RunLibrary.lean", 1, "cursor"),
   ("Ideil/UI/RunMarkdown.lean", 5, "the preview tab's generated rows; cursor"),
   ("Ideil/UI/RunPanel.lean", 1, "cursor"),
   ("Ideil/UI/RunWorkspace.lean", 1, "cursor"),
   ("Ideil/UI/Scene/Build.lean", 2, "a scene's sample tabs"),
   ("Ideil/UI/Scene/Completion.lean", 1, "a scene's cursor"),
   ("Ideil/UI/Scene/Dialog.lean", 1, "a scene's cursor"),
   ("Ideil/UI/Scene/Hover.lean", 1, "a scene's cursor"),
   ("Ideil/UI/Scene/Menu.lean", 1, "a scene's cursor"),
   ("Ideil/UI/Scene/Terminal.lean", 1, "a scene's cursor"),
   ("Ideil/UI/Scene/Workbench.lean", 1, "a scene's cursor"),
   ("Ideil/UI/State/Access.lean", 1, "`setBuf` itself (cursor moves)"),
   ("Ideil/UI/State/Doc.lean", 1, "`EditorDoc.withText` itself"),
   ("Ideil/UI/ThemeEditor/Keys.lean", 2, "the theme editor tab's own lines when made; cursor"),
   ("Ideil/UI/Update.lean", 3, "cursor"),
   ("Ideil/UI/Welcome.lean", 2, "the Welcome tab's own lines when made; cursor")]

/-- The files that change an open tab's text, with how often they call `EditorDoc.withText`: an
edit, Undo and Redo (`Reduce`), a reload from the disk (`RunDisk`), and its definition. Replace
in Files, a restored recovery copy and every other edit go through `State.edit`. -/
def textSites : List (String × Nat) :=
  [("Ideil/UI/Reduce.lean", 3), ("Ideil/UI/RunDisk.lean", 1), ("Ideil/UI/State/Doc.lean", 1)]

/-- The files that give an open tab another path, with how often they call
`EditorDoc.withPath`: the Explorer's rename of a file or folder (`RunTreeOps`), the first save of
an untitled tab (`RunDisk`), and its definition. -/
def pathSites : List (String × Nat) :=
  [("Ideil/UI/RunDisk.lean", 1), ("Ideil/UI/RunTreeOps.lean", 1), ("Ideil/UI/State/Doc.lean", 1)]

/-- The files of the engine bridge that end an engine (`Engine.shutdown`, `Engine.shutdownAll`) or
make one let a document go (`Engine.closeDoc`), with how often, each one classified. -/
def endSites : List (String × Nat × String) :=
  [("Ideil/UI/EngineBridge/Config.lean", 1,
    "an embedded engine refused when it was created, before it served a document"),
   ("Ideil/UI/EngineBridge/Ops.lean", 4,
    "`release` (on a task, and at once), `releaseDoc`, `releaseAll`")]

/-- How often `needle` occurs in `hay`. -/
def count (hay needle : String) : Nat := (hay.splitOn needle).length - 1

/-- The `.lean` files under `dir`, relative paths as given. -/
partial def leanFiles (dir : System.FilePath) : IO (Array System.FilePath) := do
  let mut out := #[]
  for e in ← dir.readDir do
    if ← e.path.isDir then out := out ++ (← leanFiles e.path)
    else if e.path.extension == some "lean" then out := out.push e.path
  return out

/-- The static half: the buffer assignments of the UI's sources against `bufSites` and
`textSites`. -/
def sites (check : Check) : IO Unit := do
  let mut found : Array (String × Nat) := #[]
  let mut texts : Array (String × Nat) := #[]
  for top in ["Ideil/UI", "IdeilGui"] do
    for f in ← leanFiles top do
      let src ← IO.FS.readFile f
      let n := count src "buf := " + count src ".setBuf " + count src ".setBuf)"
      if n > 0 then found := found.push (f.toString, n)
      let t := count src "withText "
      if t > 0 then texts := texts.push (f.toString, t)
  let want := bufSites.map fun (f, n, _) => (f, n)
  let extra := found.filter (!want.contains ·)
  let gone := want.filter (!found.contains ·)
  check "verdict oracle: every direct assignment of a tab's buffer is a classified one (a new one \
      is a cursor move, a new tab, or must go through EditorDoc.withText)"
    (extra.isEmpty && gone.isEmpty) s!"not in the table: {extra}; in the table only: {gone}"
  let extraT := texts.filter (!textSites.contains ·)
  check "verdict oracle: the text of an open tab changes only through EditorDoc.withText, at the \
      recorded places"
    (extraT.isEmpty && textSites.all (texts.contains ·)) s!"{texts}"
  -- a tab's path: given another one in `EditorDoc.withPath` alone, called at the recorded places
  let mut paths : Array (String × Nat) := #[]
  let mut direct : Array String := #[]
  for top in ["Ideil/UI", "IdeilGui"] do
    for f in ← leanFiles top do
      let src ← IO.FS.readFile f
      let n := count src "withPath "
      if n > 0 then paths := paths.push (f.toString, n)
      if count src "doc with path" > (if f.toString == "Ideil/UI/State/Doc.lean" then 1 else 0) then
        direct := direct.push f.toString
  check "verdict oracle: an open tab is given another path only through EditorDoc.withPath (which \
      drops what an engine said of the old name), at the recorded places"
    (direct.isEmpty && paths.all (pathSites.contains ·) && pathSites.all (paths.contains ·))
    s!"direct: {direct}; calls: {paths}"
  -- an engine's end: every shutdown, and every document a shared engine lets go, in the bridge's
  -- `release`, `releaseDoc` and `releaseAll` alone
  let mut ends : Array (String × Nat) := #[]
  for f in (← leanFiles "Ideil/UI/EngineBridge").push "Ideil/UI/EngineBridge.lean" do
    let src ← IO.FS.readFile f
    -- (calls: `x.shutdown`, `x.closeDoc d`, `Engine.shutdownAll es`; not the names in a docstring)
    let n := count src ".shutdown" - count src ".shutdownAll" - count src "`Engine.shutdown`" +
      count src ".closeDoc " + count src "shutdownAll "
    if n > 0 then ends := ends.push (f.toString, n)
  let wantEnds := endSites.map fun (f, n, _) => (f, n)
  check "verdict oracle: the bridge ends an engine, or lets one of its documents go, only in \
      release, releaseDoc and releaseAll (which ask for the audit of the tabs), at the recorded \
      places"
    (ends.all (wantEnds.contains ·) && wantEnds.all (ends.contains ·)) s!"{ends}"

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  sites check
  diskUnits check
  forced check
  forcedFast check
  forcedRestart check
  noSettings check
  noEngineItem check
  hiddenOp check
  renamed check
  trust check
  replaced check
  ground check
  planted check
  -- the version tag moves with the text, in the one function
  let d : EditorDoc := {}
  let d' := d.withText (Buffer.ofString "x")
  check "verdict oracle: EditorDoc.withText moves the version tag"
    (d'.editGen == d.editGen + 1 && d'.buf.lines == #["x"]) ""
  let mut bad : Array String := #[]
  let mut weak := 0
  let mut strong := 0
  let mut used : Array Nat := Array.replicate ops.size 0
  -- other seeds and another length from the environment (comma-separated numbers; a number): runs
  -- that vary them need no copy of this file; the counts of the last check are the default's
  let fixed : List Nat := [11, 2026, 77003, 5, 424242]
  let seeds : List Nat := match ← IO.getEnv "IDEIL_ORACLE_SEEDS" with
    | some e => (e.splitOn ",").filterMap (·.trimAscii.toString.toNat?)
    | none => fixed
  let steps := ((← IO.getEnv "IDEIL_ORACLE_STEPS").bind (·.trimAscii.toString.toNat?)).getD 220
  for seed in seeds do
    let (b, wk, st, u) ← explore seed steps
    bad := bad ++ b.map (s!"seed {seed}: " ++ ·)
    weak := weak + wk
    strong := strong + st
    used := (used.zip u).map fun (x, y) => x + y
  check s!"verdict oracle: a positive mark implies the engine's finished check of exactly that \
      text and the current inputs, and the stronger mark an accepted re-check of them and a saved \
      buffer ({weak} weak and {strong} strong marks checked)"
    bad.isEmpty s!"{bad.toList.take 4}"
  let ticks ← gutterTicks.get
  check "verdict oracle: the run showed both marks and the gutter's tick, and used every operation"
    ((seeds != fixed || steps != 220) ||
      (weak > 20 && strong > 20 && ticks > 20 && used.all (· > 0)))
    s!"weak {weak} strong {strong} gutter ticks {ticks} ops {used}"

end LeanTests.VerdictOracle
