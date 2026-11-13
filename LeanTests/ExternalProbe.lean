/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Engines
import Ideil.Rt.IO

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
   ends at its deadline (`--goal-ms`, plus a second for the round trip), and the document is
   re-sent, so the file is checked again and the goal comes back;
5. restart after a kill: the server is killed; its exit is reported, `restart` starts a new
   one (another pid), the diagnostics and the goal come back;
6. shutdown: the server is gone.

`--sanity` (a much older toolchain): the same steps; the run passes when each step either works
or fails cleanly (an answer or a `none` within its deadline, never a hang or an exception), and
says which.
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
  /-- Works-or-fails-cleanly mode for a much older toolchain. -/
  sanity : Bool := false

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
  | "--sanity" :: rest => parse rest { o with sanity := true }
  | f :: rest => parse rest { o with file := f }

/-- The pid in an engine label `… (pid N)`. -/
def pidOf (label : String) : Option Nat :=
  match label.splitOn "(pid " with
  | [_, rest] => ((rest.splitOn ")").headD "").toNat?
  | _ => none

/-- The command line of process `pid` (`""` when it is gone). -/
def commandOf (pid : Nat) : IO String := do
  let some o ← Ideil.Rt.IO.run { cmd := "ps", args := #["-o", "command=", "-p", toString pid] }
      (some 2000) | return ""
  return o.stdout.trimAscii.toString

/-- The `lean --worker` processes under the server `pid`. -/
def workersOf (pid : Nat) : IO (Array Nat) := do
  let mut out := #[]
  for p in ← Ideil.Rt.IO.descendants pid do
    if ((← commandOf p).splitOn "--worker").length > 1 then out := out.push p
  return out

/-- Whether process `pid` still runs. -/
def running (pid : Nat) : IO Bool := do
  let some o ← Ideil.Rt.IO.run { cmd := "kill", args := #["-0", toString pid] } (some 2000)
    | return false
  return o.exitCode == 0

/-- Polls `cond` every 100 ms for at most `ms`. -/
partial def waitFor (ms : Nat) (cond : IO Bool) : IO Bool := do
  let deadline := (← IO.monoMsNow) + ms
  let rec go : IO Bool := do
    if ← cond then return true
    if (← IO.monoMsNow) ≥ deadline then return false
    IO.sleep 100
    go
  go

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
  -- in sanity mode a step passes when it answered (or said none) in time; it says which
  let note (name : String) (works : Bool) (detail : String) : IO Unit := do
    IO.println s!"NOTE {name}: {if works then "works" else "fails cleanly"} ({detail})"
  let tag := s!"[{o.file.fileName.getD ""}]"
  let text ← IO.FS.readFile o.file
  let (eng, info) ← Ideil.Project.createExternal o.file (goalTimeoutMs := o.goalMs)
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
  if o.sanity then note s!"{tag} diagnostics" diagsOk s!"{ds.size} diagnostics"
  else check s!"{tag} diagnostics" diagsOk s!"want {o.diags} in {ds}"
  -- 3. goals at a position
  let goalText : IO (Option String) := do
    return (← eng.goalsAt o.goal).map fun g => "\n".intercalate g.goals.toList
  let g? ← goalText
  let goalOk := g?.any fun g => (g.splitOn o.want).length > 1
  if o.sanity then note s!"{tag} goals" goalOk s!"{g?}"
  else check s!"{tag} goals at {o.goal.line}:{o.goal.col}" goalOk s!"{g?}"
  if route == "beam" then
    let sg? ← eng.goalsStructuredAt o.goal
    check s!"{tag} structured goals (Beam goalsPrev)"
      (sg?.any fun sg => sg.goals.any fun g => (g.type.splitOn o.want).length > 1 ||
        g.hyps.any fun h => (h.type.splitOn o.want).length > 1) s!"{repr sg?}"
  -- 4. a killed file worker: the request ends at its deadline, the document is re-sent
  let some pid := pidOf (← eng.status).label
    | check s!"{tag} server pid" false (← eng.status).label; return 1
  let ws ← workersOf pid
  check s!"{tag} a file worker runs" (!ws.isEmpty) ""
  for w in ws do
    discard <| Ideil.Rt.IO.run { cmd := "kill", args := #["-9", toString w] } (some 2000)
  discard <| waitFor 3000 (return !(← ws.anyM running))
  let t0 ← IO.monoMsNow
  let hung? ← goalText
  let ms := (← IO.monoMsNow) - t0
  IO.println s!"killed workers {ws}: the goal request answered {hung?} after {ms} ms"
  let inTime := ms ≤ 2 * o.goalMs + 1500
  if o.sanity then note s!"{tag} request after a killed worker" inTime s!"{ms} ms, {hung?}"
  else
    check s!"{tag} a request to a killed worker ends at its deadline" inTime s!"{ms} ms {hung?}"
  let idle2 ← eng.waitIdle o.idleMs
  let g2? ← goalText
  let back := idle2 && g2?.any fun g => (g.splitOn o.want).length > 1
  if o.sanity then note s!"{tag} recovery after a killed worker" back s!"{g2?}"
  else check s!"{tag} recovered: checked again, the goal is back" back s!"idle {idle2} {g2?}"
  -- 5. restart after a kill of the server
  discard <| Ideil.Rt.IO.run { cmd := "kill", args := #["-9", toString pid] } (some 2000)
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
  if o.sanity then note s!"{tag} after restart" again s!"{ds3.size} diagnostics, {g3?}"
  else check s!"{tag} after restart: diagnostics and goal again" again s!"{ds3} {g3?}"
  -- 6. shutdown
  eng.shutdown
  let gone ← match pid2? with
    | some p => waitFor 5000 (return !(← running p))
    | none => pure true
  check s!"{tag} shutdown ends the server" gone ""
  let p ← passed.get
  let f ← failed.get
  IO.println s!"external-suite: {p} passed, {f} failed"
  return if f == 0 then 0 else 1

end LeanTests.ExternalProbe
