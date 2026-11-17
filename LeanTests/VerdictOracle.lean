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
ends, Lake's answer for the shown file turning out to be none and arriving later, and plain
waiting (late answers).

After every step of the loop the marks are compared with the oracle at the level that must hold
at once: the exact text, and for the shown tab a live engine. After every operation the loop runs
until the product is at rest, which the bridge itself reports (`EngineBridge.quiescent`: nothing
pending, nothing in flight, no answer waiting) and which must hold while every kept engine is
asked about its inputs again (`Shared.inputsRounds`); the marks are then held to the oracle in
full (current inputs, a live engine for hidden tabs too, and for the stronger mark the file on
disk holding exactly the tab's text). No wait of this module counts time or polls (`Run.settle`,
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

`sites` is the static half of the text rule: every place in the UI that assigns a tab's buffer is
counted per file against a recorded table, so a new one must be classified, and the places that
change the text go through `EditorDoc.withText`, which moves the version tag.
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
                                 finished := none, deadReads := 0 }
  update v t := do
    waitWhile sim (·.holdUpdate)
    let wait ← w.rand 3
    -- a dead worker takes nothing, but its supervisor keeps the text for the worker that follows
    sim.modify fun s => { s with held := t, version := v, wait, finished := none }
  restart := do
    let wait ← w.rand 3
    let loaded ← w.inputs.get
    sim.modify fun s => { s with alive := true, loaded, wait, finished := none, deadReads := 0 }
  status := do
    sim.modifyGet fun s =>
      if !s.alive then
        let s := { s with deadReads := s.deadReads + 1 }
        ({ busy := false, progressLine := none, label := "sim",
           lastError := if s.deadReads > 3 then some "worker exited" else none }, s)
      else if s.wait > 0 || s.holdFinish then
        ({ busy := true, progressLine := none, lastError := none, label := "sim" },
          { s with wait := s.wait - 1 })
      else
        ({ busy := false, progressLine := none, lastError := none, label := "sim",
           finished := some s.version }, { s with finished := some (s.held, s.loaded) })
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
          { s with recheck := some (text, loaded, ok) })
      | _, _ => (none, s)
    waitWhile sim (·.holdAnswer)
    return answer
  inputs := do
    let now ← w.inputs.get
    let s ← sim.get
    if !s.alive || s.finished.isNone then return .untracked
    return if s.loaded == now then .unchanged 1 else .changed "Dep"

/-! ## The oracle -/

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

/-- Why tab `j` of `s` shows a mark the oracle does not grant (`none`: it may). -/
def violation (w : World) (sims : Array (IO.Ref Sim)) (s : State) (j : Nat) (lvl : Level) :
    IO (Option String) := do
  let some d := s.docs[j]? | return none
  let some simRef := sims[j]? | return none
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
    tab is {s.active}; generation {d.editGen}, engine item {repr d.verdict.engine}, re-check item \
    {repr d.verdict.check}, {d.diagnostics.size} diagnostics)"
  if sim.finished.map (·.1) != some text then
    return fail s!"its engine's finished check is of {repr (sim.finished.map (·.1))}"
  let t := truth text sim.loaded
  if t.error || t.warning then return fail "that check found a problem"
  if (shown || lvl == .settled) && !sim.alive then return fail "its worker is dead"
  if lvl == .settled && sim.loaded != inputs then
    return fail s!"its check loaded inputs {sim.loaded}, the current ones are {inputs}"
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
  /-- The stand-ins of the Lean documents, by path. -/
  sims : Array (System.FilePath × IO.Ref Sim)
  /-- The violations found. -/
  bad : IO.Ref (Array String)
  /-- Positive marks seen: weak, strong. -/
  seen : IO.Ref (Nat × Nat)

/-- The stand-in of each tab of `s`, by tab index (a fresh one for a tab without one). -/
def Run.byTab (run : Run) (s : State) : IO (Array (IO.Ref Sim)) :=
  s.docs.mapM fun d => do
    match run.sims.find? (·.1 == d.doc.path) with
    | some (_, x) => pure x
    | none => IO.mkRef { alive := false }

/-- Checks every tab of `sh` at `lvl`, recording a violation with `what` (the operation). -/
def Run.assert (run : Run) (sh : Shell) (lvl : Level) (what : String) : IO Bool := do
  let sims ← run.byTab sh.st
  let mut ok := true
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

/-- Puts the stand-in `sim` into the bridge's pool as the kept engine of `path`, holding `text`
(taken from the tab at generation `gen`), as an open leaves it. -/
def keep (br : EngineBridge.Bridge) (w : World) (sim : IO.Ref Sim) (path : System.FilePath)
    (text : String) (gen : Nat) : IO Unit := do
  sim.set { held := text, loaded := ← w.inputs.get }
  let key := (← EngineBridge.docKey br path).toString
  let st : EngineBridge.DocMember :=
    { kind := .supervised, root := none, text, gen := some gen, shown := path.toString,
      docs := #[key] }
  br.sh.pool.modify fun p => (p.insert { key, engine := simEngine w sim, state := st }).1

/-- The tab of `f`, loaded from the disk. -/
def load (f : System.FilePath) : IO EditorDoc := do
  let (doc, buf) ← Document.load f
  return ({ doc, buf } : EditorDoc).withLang

/-- The names of the operations (`op`). -/
def ops : Array String :=
  #["type", "backspace", "undo", "redo", "save", "switch", "reload", "replace", "restore",
    "reopen", "restart", "death", "import", "build", "wait", "disk", "gone", "nosetup"]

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
  | "switch" => run.step sh #[.app (.command .nextTab)]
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
    let mut sh ← run.step sh #[.app (.command .closeTab)]
    if sh.st.docs.any (·.doc.path == p) then return sh
    -- the pool lets the closed tab's engine go (its upkeep)
    let key := (← EngineBridge.docKey run.br p).toString
    (sh, _) ← run.till sh "reopen" fun _ => return !(← run.br.sh.pool.get).contains key
    let (doc, buf) ← Document.load p
    -- a new worker for the file, as its open starts one
    if let some (_, sim) := run.sims.find? (·.1 == p) then
      keep run.br run.w sim p (EngineBridge.textOf buf doc.finalNewline) 0
    runCmds run.hk pf sh #[.openFile p]
  | "restart" => run.step sh #[.app (.command .restartEngine)]
  | "death" =>
    -- a worker dies, the shown tab's or a hidden one's
    -- (what it had finished stays a fact; that it is dead is another)
    if let some (_, sim) := run.sims[← run.w.rand run.sims.size]? then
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
    let some (_, sim) := run.sims.find? (·.1 == s.doc.path) | return sh
    let info := (← run.br.sh.project.get).getD {}
    sim.modify ({ · with noSetup := true })
    run.br.sh.project.set (some { info with warning? := some "Lake gave no answer" })
    let sh ← run.settle sh "nosetup"
    sim.modify ({ · with noSetup := false })
    let info := (← run.br.sh.project.get).getD {}
    run.br.sh.project.set (some { info with warning? := none })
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
      let a := dir / "A.lean"
      let b := dir / "B.lean"
      let n0 := dir / "N.md"
      IO.FS.writeFile a "alpha\n"
      IO.FS.writeFile b "beta\n"
      IO.FS.writeFile n0 "notes\n"
      let s0 : State := { docs := #[← load a, ← load b, ← load n0], active := 2, cols := 100,
                          rows := 30, tree := { root := dir } }
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef seed }
      let run0 : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w, sims := #[],
                          bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      keep br w simA a "alpha\n" 0
      keep br w simB b "beta\n" 0
      let run := { run0 with sims := #[(a, simA), (b, simB)] }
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let sim ← IO.mkRef ({} : Sim)
      keep br w sim a "Falpha\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, sim)], bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let sim ← IO.mkRef ({} : Sim)
      keep br w sim a "alpha\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, sim)], bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let sim ← IO.mkRef ({} : Sim)
      keep br w sim a "Ualpha\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, sim)], bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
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
        if restarted && sh.st.docs[0]!.verdict.engine == some (.ready, sh.st.docs[0]!.editGen) then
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let sim ← IO.mkRef ({} : Sim)
      keep br w sim a "alpha\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, sim)], bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let sim ← IO.mkRef ({} : Sim)
      keep br w sim a "alpha\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, sim)], bad := ← IO.mkRef #[], seen := ← IO.mkRef (0, 0) }
      run.hk.onOpen s0
      let mut sh : Shell := { st := s0, diskPollMs := 0 }
      sh ← run.settle sh "the start"
      sh ← run.step sh #[.app (.command .nextTab)]
      sh ← run.settle sh "switch"
      sh ← run.tillTick sh "switch"
      let before := (Chrome.declMark sh.st 0).map (·.2)
      let beforeBad ← violation w #[sim] sh.st 0 .step
      -- nothing reported of the document, and in truth no engine finished its text
      let hasStatuses := sh.st.docs[0]!.declStatus.isSome
      let st := { sh.st with docs := sh.st.docs.modify 0 fun d => { d with verdict := {} } }
      sim.modify fun x => { x with alive := false, finished := none, recheck := none }
      let after := (Chrome.declMark st 0).map (·.2)
      let afterBad ← violation w #[sim] st 0 .step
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
      let br ← EngineBridge.new
        { kind := .supervised, debounceMs := 0, autoRestartDelayMs := 0, inputsPollMs := 0 }
        s0.doc.path
      let r ← Stub.new 100 30
      let w : World := { inputs := ← IO.mkRef 0, seed := ← IO.mkRef 7 }
      let simA ← IO.mkRef ({} : Sim)
      let simB ← IO.mkRef ({} : Sim)
      keep br w simA a "alpha\n" 0
      keep br w simB b "beta\n" 0
      let run : Run := { r, b := Stub.backend r, br, hk := EngineBridge.hooks br, w,
                         sims := #[(a, simA), (b, simB)], bad := ← IO.mkRef #[],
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

/-! ## The loop's look at the disk -/

/-- A tab of `f` as the engine's reports leave a file that was re-checked and accepted. -/
def passedTab (f : System.FilePath) : IO EditorDoc := do
  let d ← load f
  let g := d.editGen
  return { d with verdict := { engine := some (.ready, g), kernel := some (.inline, g),
                               check := some (.accepted, g) } }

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
      let s0 : State := { docs := #[← passedTab a, ← passedTab b, ← passedTab c], active := 1,
                          cols := 100, rows := 30, tree := { root := dir },
                          prefs := { statusBar := false } }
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
  for seed in [11, 2026, 77003, 5, 424242] do
    let (b, wk, st, u) ← explore seed 220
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
    (weak > 20 && strong > 20 && ticks > 20 && used.all (· > 0))
    s!"weak {weak} strong {strong} gutter ticks {ticks} ops {used}"

end LeanTests.VerdictOracle
