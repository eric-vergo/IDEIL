/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import Ideil.Project.Document
import Ideil.Project.Trust
import Ideil.Rt.IO
import Ideil.UI.EngineBridge
import LeanTests.Support.Permits
import LeanTests.Support.Timing
import Ideil.Engine.Pool
import Ideil.UI.Panel

/-!
# External engine against a real server

`ideil-engine-test --external-suite FILE [options]`: the external engine's lifecycle on one file of
a project copy, against the server its route starts (lean-beam on 4.36 and newer, plain
`lean --server` on older toolchains). The engine suite runs it on the `beam436` fixture, on the
4.34.1 fixture `oldtc` and on a much older toolchain (`tests/engine/run.sh`, lanes `beam436`,
`oldtc-lsp` and `oldtc48`). Steps, each printed as `PASS <name>` or `FAIL <name>: <detail>`:

1. the engine starts on the expected route (`--route beam|plain`), opens the file and is idle;
2. diagnostics: each `--diag TEXT` is part of one diagnostic (`L:C severity message`);
3. goals at a position: `goalsAt` at `--goal L:C` (zero-based line, column) shows `--want TEXT`,
   and on Beam `goalsStructuredAt` too (Beam's `$/lean/goalsPrev`);
4. a killed file worker: every `lean --worker` of the server is killed; the next goal request
   answers without a goal (the server answers the document's requests with the worker's crash, at
   once on every toolchain measured), at the latest at its deadline (`--goal-ms`, plus a second for
   the round trip), and the document is re-sent, so the file is checked again and the goal comes
   back;
5. restart after a kill: the server is killed; its exit is reported, `restart` starts a new
   one (another pid), the diagnostics and the goal come back;
6. shutdown: the server is gone.

`ideil-engine-test --external-pool DIR` (`runPool`): the editor's engine bridge with the external
engine on two files of the project at `DIR` (a copy of the 4.34.1 fixture): one server for the
project (one pool member), a worker per open file; Back on the first file shows its diagnostics
again without elaborating it; closing the second tab closes its document on the server (its worker
ends) and keeps the server; the quit ends it.

`ideil-engine-test --external-routes DIR_PLAIN DIR_BEAM` (`runRoutes`): the bridge on a file of a
4.34.1 project and one of a 4.36 project in one window: each tab's route tag, check item and
banner are its own project's, after every switch.
-/

namespace LeanTests.ExternalProbe

open Ideil.Engine

/-- The probe's options. -/
structure Opts where
  /-- The file to open (in a project copy). -/
  file : System.FilePath := ""
  /-- The expected route name (`beam`, `plain`); empty: any. -/
  route : String := ""
  /-- Texts each of which must be part of one diagnostic. -/
  diags : Array String := #[]
  /-- The goal position (zero-based line and column). -/
  goal : Pos := ⟨0, 0⟩
  /-- Text the goal at `goal` must contain. -/
  want : String := ""
  /-- The goal request's deadline (ms). -/
  goalMs : Nat := 4000
  /-- How long the file may take to be checked (ms). -/
  idleMs : Nat := 300000

/-- The options from the command line (after `--external-suite`). -/
partial def parse (args : List String) (o : Opts := {}) : Except String Opts :=
  match args with
  | [] => if o.file.toString.isEmpty then .error "no file" else .ok o
  | "--route" :: r :: rest => parse rest { o with route := r }
  | "--diag" :: d :: rest => parse rest { o with diags := o.diags.push d }
  | "--goal" :: p :: rest =>
    match p.splitOn ":" with
    | [l, c] => match l.toNat?, c.toNat? with
      | some l, some c => parse rest { o with goal := ⟨l, c⟩ }
      | _, _ => .error s!"bad position {p}"
    | _ => .error s!"bad position {p}"
  | "--want" :: w :: rest => parse rest { o with want := w }
  | "--goal-ms" :: n :: rest => parse rest { o with goalMs := n.toNat?.getD o.goalMs }
  | "--idle-ms" :: n :: rest => parse rest { o with idleMs := n.toNat?.getD o.idleMs }
  | f :: rest => parse rest { o with file := f }

/-- The pid in an engine label `… (pid N)`. -/
def pidOf (label : String) : Option Nat :=
  match label.splitOn "(pid " with
  | [_, rest] => ((rest.splitOn ")").headD "").toNat?
  | _ => none

/-- The command line of process `pid` (`some ""` when it is gone); `none` when `ps` did not answer
within its 2 s limit, which no check reads as a command line. -/
def commandOf (pid : Nat) : IO (Option String) := do
  let some o ← Ideil.Rt.IO.runUngated
    { cmd := "ps", args := #["-o", "command=", "-p", toString pid] }
      (some 2000) | return none
  return some o.stdout.trimAscii.toString

/-- The `lean --worker` processes under the server `pid`; `none` when its descendants
(`Rt.IO.descendants?`) or the command line of one of them (`commandOf`) could not be read, so a
count of workers is never short. -/
def workersOf (pid : Nat) : IO (Option (Array Nat)) := do
  let mut out := #[]
  let some ds ← Ideil.Rt.IO.descendants? pid | return none
  for p in ds do
    let some c ← commandOf p | return none
    if (c.splitOn "--worker").length > 1 then out := out.push p
  return some out

/-- Whether process `pid` still exists (`Ideil.Rt.IO.processExists`); `none` when the probe
failed (any answer but "no such process" or success). A check compares with `some true` or
`some false`, so a failed probe fails both a check that the process runs and a check that it
ended. -/
def running (pid : Nat) : IO (Option Bool) := do
  try return some (← Ideil.Rt.IO.processExists pid) catch _ => return none

/-- Polls `cond` every 100 ms for at most `ms`; then `cond` once more (a read of the state, made
after the wait). -/
def waitFor (ms : Nat) (cond : IO Bool) : IO Bool := do
  LeanTests.Support.waitUntil cond ms (stepMs := 100)
  cond

/-- A diagnostic as `L:C severity message` (one-based line, as the engine CLI prints). -/
def diagLine (d : Diagnostic) : String :=
  s!"{d.range.start.line + 1}:{d.range.start.col + 1} {d.severity} {d.message}"

/-- Runs the probe; the exit code is 1 when a check failed. -/
def run (args : List String) : IO UInt32 := do
  let o ← match parse args with
    | .ok o => pure o
    | .error e => IO.eprintln s!"external-suite: {e}"; return 2
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let check (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then
      passed.modify (· + 1); IO.println s!"PASS {name}"
    else
      failed.modify (· + 1); IO.println s!"FAIL {name}: {detail}"
  let tag := s!"[{o.file.fileName.getD ""}]"
  let text ← IO.FS.readFile o.file
  let (eng, info) ← Ideil.Project.createExternal (← LeanTests.Support.permit .engine)
    o.file (goalTimeoutMs := o.goalMs)
  let route := (info.route?.map (·.name)).getD "none"
  check s!"{tag} route {route}" (o.route.isEmpty || route == o.route) s!"want {o.route}"
  let st0 ← eng.status
  check s!"{tag} server started" (st0.lastError.isNone && (pidOf st0.label).isSome)
    s!"{st0.label} {st0.lastError}"
  -- 1-2. open, idle, diagnostics
  eng.openDoc o.file text
  let idle ← eng.waitIdle o.idleMs
  check s!"{tag} checked (waitIdle)" idle s!"{(← eng.status).lastError}"
  let ds := (← eng.diagnostics).map diagLine
  IO.println s!"diagnostics {tag}: {ds}"
  let diagsOk := o.diags.all fun w => ds.any fun d => (d.splitOn w).length > 1
  check s!"{tag} diagnostics" diagsOk s!"want {o.diags} in {ds}"
  -- 3. goals at a position
  let goalText : IO (Option String) := do
    return (← eng.goalsAt o.goal).map fun g => "\n".intercalate g.goals.toList
  let g? ← goalText
  let goalOk := g?.any fun g => (g.splitOn o.want).length > 1
  check s!"{tag} goals at {o.goal.line}:{o.goal.col}" goalOk s!"{g?}"
  if route == "beam" then
    let sg? ← eng.goalsStructuredAt o.goal
    check s!"{tag} structured goals (Beam goalsPrev)"
      (sg?.any fun sg => sg.goals.any fun g => (g.type.splitOn o.want).length > 1 ||
        g.hyps.any fun h => (h.type.splitOn o.want).length > 1) s!"{repr sg?}"
  -- 4. a killed file worker: the request answers without a goal, within its deadline; the
  -- document is re-sent
  let some pid := pidOf (← eng.status).label
    | check s!"{tag} server pid" false (← eng.status).label; return 1
  let ws := (← workersOf pid).getD #[]
  check s!"{tag} a file worker runs" (!ws.isEmpty) ""
  for w in ws do
    discard <| Ideil.Rt.IO.runUngated { cmd := "kill", args := #["-9", toString w] } (some 2000)
  discard <| waitFor 3000 (return !(← ws.anyM fun w => return (← running w) != some false))
  let (hung?, waited) ← LeanTests.Support.timeOf goalText
  LeanTests.Support.say
    note!"killed workers {ws}: the goal request answered {hung?} after {waited.msText} ms"
  check s!"{tag} a request to a killed worker answers without a goal" hung?.isNone s!"{hung?}"
  LeanTests.Support.loadBoundTime (fun n ok d => check n ok d)
    s!"{tag} a request to a killed worker answers within its deadline"
    waited (LeanTests.Support.Span.ofMs (2 * o.goalMs + 1500)) s!"{hung?}"
  let idle2 ← eng.waitIdle o.idleMs
  let g2? ← goalText
  let back := idle2 && g2?.any fun g => (g.splitOn o.want).length > 1
  check s!"{tag} recovered: checked again, the goal is back" back s!"idle {idle2} {g2?}"
  -- 5. restart after a kill of the server
  discard <| Ideil.Rt.IO.runUngated { cmd := "kill", args := #["-9", toString pid] } (some 2000)
  let reported ← waitFor 10000 (return (← eng.status).lastError.isSome)
  check s!"{tag} the server's exit is reported" reported s!"{(← eng.status).lastError}"
  eng.restart
  let pid2? := pidOf (← eng.status).label
  check s!"{tag} restart starts another server" (pid2?.isSome && pid2? != some pid)
    (← eng.status).label
  let idle3 ← eng.waitIdle o.idleMs
  let ds3 := (← eng.diagnostics).map diagLine
  let g3? ← goalText
  let again := idle3 && (o.diags.all fun w => ds3.any fun d => (d.splitOn w).length > 1) &&
    g3?.any fun g => (g.splitOn o.want).length > 1
  check s!"{tag} after restart: diagnostics and goal again" again s!"{ds3} {g3?}"
  -- 6. shutdown
  eng.shutdown
  let gone ← match pid2? with
    | some p => waitFor 5000 (return (← running p) == some false)
    | none => pure true
  check s!"{tag} shutdown ends the server" gone ""
  let p ← passed.get
  let f ← failed.get
  IO.println s!"external-suite: {p} passed, {f} failed"
  return if f == 0 then 0 else 1

/-! ## The pool join, through the editor's bridge -/

/-- Whether an engine label carries a progress tag (` L42`: elaboration at line 42), as opposed
to a toolchain tag such as ` [v4.34.1 · Lean server]`. -/
def hasProgressTag (label : String) : Bool :=
  (label.splitOn " L").drop 1 |>.any fun rest => rest.front.isDigit

open Ideil.UI in
/-- Polls `hk` with `s` every 50 ms until the engine label of `s`'s document starts with `mark`
and it shows at least `n` diagnostics, or `ms` passed; the labels and diagnostics updates seen. -/
partial def pollDoc (hk : Hooks) (s : State) (mark : String) (n : Nat) (ms : Nat) :
    IO (Bool × Array String × Array Nat) := do
  let stop := (← IO.monoMsNow) + ms
  let mut labels := #[]
  let mut diags := #[]
  let mut last := ""
  let mut lastN : Option Nat := none
  repeat
    for u in ← hk.poll s do
      if u.path.any (· != s.doc.path) then continue
      if let some l := u.engineLabel then labels := labels.push l; last := l
      if let some d := u.diagnostics then diags := diags.push d.size; lastN := some d.size
    if last.startsWith mark && lastN.any (· ≥ n) then return (true, labels, diags)
    if (← IO.monoMsNow) ≥ stop then return (false, labels, diags)
    IO.sleep 50
  return (false, labels, diags)

open Ideil.UI in
/-- The pool join through the bridge (module docstring); the exit code is 1 when a check failed. -/
def runPool (args : List String) : IO UInt32 := do
  let [dir] := args | IO.eprintln "external-pool: DIR"; return 2
  let dir ← IO.FS.realPath dir
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let check (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then passed.modify (· + 1); IO.println s!"PASS {name}"
    else failed.modify (· + 1); IO.println s!"FAIL {name}: {detail}"
  let a := dir / "Oldtc" / "PoolA.lean"
  let b := dir / "Oldtc" / "PoolB.lean"
  IO.FS.writeFile a "theorem ta : 1 = 2 := rfl\n"
  IO.FS.writeFile b "def tb : Nat := \"b\"\n"
  let load (f : System.FilePath) : IO EditorDoc := do
    let (doc, buf) ← Ideil.Core.Document.load f
    return ({ doc, buf } : EditorDoc).withLang
  let da ← load a
  let db ← load b
  let sA : State := { docs := #[da, db], active := 0, cols := 120, rows := 30,
                      tree := { root := dir } }
  let sB : State := { sA with active := 1 }
  -- trust is not what this checks: the copy is a folder this suite creates
  Ideil.Project.Trust.override.set (some .off)
  let br ← EngineBridge.new { kind := .external, checker := .off } a
  let hk := EngineBridge.hooks br
  let serverPid : IO (Option Nat) := do
    let some e ← br.sh.engine.get | return none
    return pidOf (← e.status).label
  try
    hk.onOpen sA
    let (okA, labA, _) ← pollDoc hk sA "external idle" 1 300000
    let pidA ← serverPid
    check "pool: the first file is checked by the project's server" (okA && pidA.isSome)
      s!"{labA}"
    hk.onDocSwitched sB
    let (okB, labB, _) ← pollDoc hk sB "external idle" 1 300000
    let pidB ← serverPid
    let keys := (← br.sh.pool.get).keys
    check "pool: the second file of the project uses the same server, one member per project"
      (okB && pidB == pidA && keys == #[s!"project:{dir}"]) s!"{labB} {pidA} {pidB} {keys}"
    let w2 ← workersOf (pidA.getD 0)
    check "pool: the server keeps a worker per open file" (w2.map (·.size) == some 2) s!"{w2}"
    let ((back, labBack, dBack), backTime) ← LeanTests.Support.timeOf do
      hk.onDocSwitched sA
      pollDoc hk sA "external idle" 1 10000
    check "pool: Back shows the first file's diagnostics again, without elaborating it"
      (back && !labBack.any hasProgressTag && !dBack.contains 0 && (← serverPid) == pidA)
      s!"{labBack} {dBack}"
    LeanTests.Support.loadBoundTime (fun n ok d => check n ok d)
      "pool: Back shows the first file's diagnostics again within 1.5 s" backTime
      (LeanTests.Support.Span.ofMs 1500)
    -- the second tab closes: its document is closed on the server, the server is kept
    let sOne : State := { sA with docs := #[da], active := 0 }
    let closed ← waitFor 10000 do
      discard <| hk.poll sOne
      return (← workersOf (pidA.getD 0)).map (·.size) == some 1
    check "pool: closing a tab closes its document on the server, which is kept"
      (closed && (← running (pidA.getD 0)) == some true && (← br.sh.pool.get).size == 1)
      s!"{← workersOf (pidA.getD 0)}"
    hk.onQuit
    let gone ← waitFor 5000 (return (← running (pidA.getD 0)) == some false)
    check "pool: the quit ends the server" gone ""
  catch e =>
    hk.onQuit
    check "pool: no exception" false (toString e)
  let p ← passed.get
  let f ← failed.get
  IO.println s!"external-suite: {p} passed, {f} failed"
  return if f == 0 then 0 else 1

/-! ## Projects on different routes in one window -/

open Ideil.UI in
/-- Polls `hk` with `s` every 50 ms until the engine label of `s`'s document starts with `mark` and
ends with the route tag `tag`, or `ms` passed; the last engine and check labels and the messages
seen. -/
partial def pollLabels (hk : Hooks) (s : State) (mark tag : String) (ms : Nat) :
    IO (Bool × String × String × Array String) := do
  let stop := (← IO.monoMsNow) + ms
  let mut label := ""
  let mut kernel := ""
  let mut msgs := #[]
  repeat
    for u in ← hk.poll s do
      if u.path.any (· != s.doc.path) then continue
      if let some l := u.engineLabel then label := l
      if let some k := u.checkLabel then kernel := k
      if let some m := u.message then msgs := msgs.push m
    if label.startsWith mark && (label.splitOn tag).length > 1 then
      return (true, label, kernel, msgs)
    if (← IO.monoMsNow) ≥ stop then return (false, label, kernel, msgs)
    IO.sleep 50
  return (false, label, kernel, msgs)

open Ideil.UI in
/-- `ideil-engine-test --external-routes DIR_PLAIN DIR_BEAM`: the editor's bridge with the
external engine on a file of a 4.34.1 project copy (plain route) and one of a 4.36 project copy
(lean-beam), switched between: each tab's route tag, check item and one-time banner are its own
project's, after the first open and after every switch. Exit code 1 when a check failed. -/
def runRoutes (args : List String) : IO UInt32 := do
  let [dirP, dirB] := args | IO.eprintln "external-routes: DIR_PLAIN DIR_BEAM"; return 2
  let passed ← IO.mkRef 0
  let failed ← IO.mkRef 0
  let check (name : String) (ok : Bool) (detail : String := "") : IO Unit := do
    if ok then passed.modify (· + 1); IO.println s!"PASS {name}"
    else failed.modify (· + 1); IO.println s!"FAIL {name}: {detail}"
  let fP := (← IO.FS.realPath dirP) / "Oldtc" / "Outline.lean"
  let fB := (← IO.FS.realPath dirB) / "Beam436" / "Basic.lean"
  let load (f : System.FilePath) : IO EditorDoc := do
    let (doc, buf) ← Ideil.Core.Document.load f
    return ({ doc, buf } : EditorDoc).withLang
  let dP ← load fP
  let dB ← load fB
  let sP : State := { docs := #[dP, dB], active := 0, cols := 120, rows := 30,
                      tree := { root := (← IO.FS.realPath dirP) } }
  let sB : State := { sP with active := 1 }
  Ideil.Project.Trust.override.set (some .off)
  let br ← EngineBridge.new { kind := .external, checker := .conLeche } fP
  let hk := EngineBridge.hooks br
  let plainTag := " [v4.34.1 · Lean server]"
  let beamTag := " [v4.36.0-rc2 · lean-beam]"
  try
    hk.onOpen sP
    let (ok1, l1, k1, m1) ← pollLabels hk sP "external idle" plainTag 300000
    check "routes: the plain project's tab: its tag and check item"
      (ok1 && k1 == "check: n/a (Lean v4.34.1)") s!"{l1} / {k1}"
    check "routes: the plain project's banner" (m1.any (·.startsWith "Lean v4.34.1 project"))
      s!"{m1}"
    hk.onDocSwitched sB
    let (ok2, l2, k2, m2) ← pollLabels hk sB "external idle" beamTag 300000
    check "routes: switched to the lean-beam project: its own tag and check item, not the \
      previous project's"
      (ok2 && k2 == "check: n/a (Lean v4.36.0-rc2)" && (l2.splitOn plainTag).length == 1)
      s!"{l2} / {k2}"
    check "routes: the lean-beam project's banner"
      (m2.any (·.startsWith "Lean v4.36.0-rc2 project") && !m2.any (·.startsWith "Lean v4.34.1"))
      s!"{m2}"
    hk.onDocSwitched sP
    let (ok3, l3, k3, _) ← pollLabels hk sP "external idle" plainTag 30000
    check "routes: back on the plain project's tab: its own tag and check item again"
      (ok3 && k3 == "check: n/a (Lean v4.34.1)") s!"{l3} / {k3}"
    hk.onDocSwitched sB
    let (ok4, l4, k4, _) ← pollLabels hk sB "external idle" beamTag 30000
    check "routes: back on the lean-beam project's tab: its own tag and check item again"
      (ok4 && k4 == "check: n/a (Lean v4.36.0-rc2)") s!"{l4} / {k4}"
    hk.onQuit
  catch e =>
    hk.onQuit
    check "routes: no exception" false (toString e)
  let p ← passed.get
  let f ← failed.get
  IO.println s!"external-suite: {p} passed, {f} failed"
  return if f == 0 then 0 else 1

end LeanTests.ExternalProbe
