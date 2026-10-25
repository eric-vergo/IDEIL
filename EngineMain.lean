import Ideil.Engine
import Ideil.Project.Engines
import Ideil.Kernel.Verify
import Ideil.Kernel.Route

/-!
`ideil-engine`: exercises an `Ideil.Engine.Engine` without any UI.

    ideil-engine [--engine embedded|external] [--timeout MS] --diags FILE
    ideil-engine [--engine embedded|external] [--timeout MS] --goals L:C FILE
    ideil-engine [--engine embedded|external] [--timeout MS] --hover L:C FILE
    ideil-engine [--engine embedded|external] [--timeout MS] --goals-structured L:C FILE [--width W]
    ideil-engine [--checker con-leche|leanchecker] --check FILE
    ideil-engine --kernel-check FILE
    ideil-engine --export FILE

`--check` elaborates FILE in-process, exports the file's own constants and runs
the checker on them (WP-07); it prints the verdict line and exits with the
checker's code (0 accept, 1 reject, 2 decline, 3 error, 4 timeout).
`--export` prints the NDJSON that `--check` would check.
`--kernel-check` elaborates with `debug.skipKernelTC` and replays every command
through lean4lean; it prints the outcome and exits 0 (accepted) or 1.

`--hover` prints the hovered range `L:C-L:C`, the signature lines, a `---`
line and the docstring lines (or `none`). `--goals-structured` prints, per goal,
`case name` (if any), one line per hypothesis bundle `names : type` (or
`names : type := value`) with an ` [inst]` suffix for instances, then the
`⊢ type` line; a `[+] ` / `[-] ` prefix marks hypotheses and goals that are
new in / gone after the tactic; goals are separated by `---`, term goals start
with an `expected type: L:C-L:C` line. Both are embedded-only features: with
`--engine external` they print `unavailable` and exit 0.

Positions are 1-based (line and codepoint column) on the command line and in
the output. Exit codes: 0 success, 1 usage error, 2 engine failure/timeout.
-/

open Ideil.Engine

structure Args where
  engine : String := "embedded"
  timeoutMs : Nat := 60000
  diags : Bool := false
  goals? : Option Pos := none
  file? : Option System.FilePath := none
  verbose : Bool := false
  scenario : Bool := false
  check : Bool := false
  checker : Ideil.Kernel.Verify.Checker := .conLeche
  kernelCheck : Bool := false
  exportOnly : Bool := false
  hover? : Option Pos := none
  goals2? : Option Pos := none
  width : Nat := 120

def usage : String :=
  "usage: ideil-engine [--engine embedded|external] [--timeout MS] [--verbose] \
   (--diags FILE | --goals L:C FILE | --hover L:C FILE | --goals-structured L:C FILE [--width W] | --scenario FILE | --check FILE | --kernel-check FILE) \
   [--checker con-leche|leanchecker]"

def parsePos (s : String) : Option Pos := do
  match s.splitOn ":" with
  | [l, c] =>
    let l ← l.toNat?
    let c ← c.toNat?
    guard (l ≥ 1 && c ≥ 1)
    return ⟨l - 1, c - 1⟩
  | _ => none

partial def parseArgs (a : Args) : List String → Except String Args
  | [] => .ok a
  | "--engine" :: e :: rest =>
    if e == "embedded" || e == "external" then parseArgs { a with engine := e } rest
    else .error s!"unknown engine '{e}'"
  | "--timeout" :: t :: rest =>
    match t.toNat? with
    | some n => parseArgs { a with timeoutMs := n } rest
    | none => .error s!"bad timeout '{t}'"
  | "--verbose" :: rest => parseArgs { a with verbose := true } rest
  | "--scenario" :: f :: rest => parseArgs { a with scenario := true, file? := some f } rest
  | "--check" :: f :: rest => parseArgs { a with check := true, file? := some f } rest
  | "--export" :: f :: rest => parseArgs { a with exportOnly := true, file? := some f } rest
  | "--kernel-check" :: f :: rest => parseArgs { a with kernelCheck := true, file? := some f } rest
  | "--checker" :: c :: rest =>
    match Ideil.Kernel.Verify.Checker.parse? c with
    | some ch => parseArgs { a with checker := ch } rest
    | none => .error s!"unknown checker '{c}'"
  | "--diags" :: f :: rest => parseArgs { a with diags := true, file? := some f } rest
  | "--goals" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with goals? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--hover" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with hover? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--goals-structured" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with goals2? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | "--width" :: w :: rest =>
    match w.toNat? with
    | some n => if n ≥ 10 then parseArgs { a with width := n } rest else .error s!"bad width '{w}'"
    | none => .error s!"bad width '{w}'"
  | x :: _ => .error s!"unexpected argument '{x}'"

def fmtPos (p : Pos) : String := s!"{p.line + 1}:{p.col + 1}"

def fmtDiag (d : Diagnostic) : String :=
  let msg := d.message.replace "\n" "⏎"
  s!"{fmtPos d.range.start}-{fmtPos d.range.stop} {d.severity}: {msg}"

def fmtRange (r : Range) : String := s!"{fmtPos r.start}-{fmtPos r.stop}"

def fmtHover (h : HoverInfo) : String :=
  "\n".intercalate ([fmtRange h.range] ++ (if h.signature.isEmpty then [] else [h.signature]) ++
    ["---"] ++ (if h.doc.isEmpty then [] else [h.doc]))

def marks (ins rem : Bool) : String :=
  if ins then "[+] " else if rem then "[-] " else ""

def fmtGoal (g : Goal) : String := Id.run do
  let mut ls : Array String := #[]
  if let some n := g.userName? then ls := ls.push s!"case {n}"
  for h in g.hyps do
    let names := " ".intercalate (h.names.toList.filter (· != "[anonymous]"))
    let v := match h.value? with | some v => s!" := {v}" | none => ""
    let inst := if h.isInstance then " [inst]" else ""
    ls := ls.push s!"{marks h.isInserted h.isRemoved}{names} : {h.type}{v}{inst}"
  ls := ls.push s!"{marks g.isInserted g.isRemoved}{g.goalPrefix}{g.type}"
  return "\n".intercalate ls.toList

def fmtStructuredGoals (gs : StructuredGoals) : String :=
  let body := if gs.goals.isEmpty then "no goals" else "\n---\n".intercalate (gs.goals.map fmtGoal).toList
  if gs.isTermGoal then
    let r := match gs.termRange? with | some r => s!" {fmtRange r}" | none => ""
    s!"expected type:{r}\n{body}"
  else body

/-- Edit / header change / restart sequence, printing engine-independent lines. -/
def scenario (eng : Engine) (a : Args) (text : String) : IO Bool := do
  let step (name : String) : IO Bool := do
    let t0 ← IO.monoMsNow
    let idle ← eng.waitIdle a.timeoutMs
    let ds ← eng.diagnostics
    let st ← eng.status
    if a.verbose then IO.eprintln s!"[{st.label}] {name}: {(← IO.monoMsNow) - t0}ms"
    IO.println s!"{name}: idle={idle} busy={st.busy} diags={ds.size} error={st.lastError.isSome}"
    for d in ds do IO.println s!"  {fmtDiag d}"
    return idle && st.lastError.isNone
  let mut ok ← step "open"
  eng.update 1 (text ++ "\nexample : 2 + 2 = 5 := by decide\n")
  ok := ok && (← step "edit (v1)")
  eng.update 2 text
  ok := ok && (← step "revert (v2)")
  eng.update 3 ("import Init.Data.List.Basic\n" ++ text)
  ok := ok && (← step "header change (v3)")
  eng.update 4 text
  ok := ok && (← step "header revert (v4)")
  eng.restart
  ok := ok && (← step "restart")
  return ok

/-- `--check` and `--kernel-check`: embedded engine only. -/
def runKernel (a : Args) (file : System.FilePath) : IO UInt32 := do
  let text ← IO.FS.readFile file
  let t0 ← IO.monoMsNow
  let (eng, _) ← Ideil.Project.createEmbedded file (goalTimeoutMs := a.timeoutMs)
    (skipKernelTC := a.kernelCheck)
  eng.openDoc file text
  unless ← eng.waitIdle a.timeoutMs do
    IO.eprintln s!"engine timeout after {a.timeoutMs} ms"
    return 2
  let t1 ← IO.monoMsNow
  let some r ← eng.elabResult
    | IO.eprintln "engine produced no environment"; return 2
  if a.verbose then IO.eprintln s!"elaborated in {t1 - t0} ms, {r.commands.size} commands"
  if a.exportOnly then
    let env := r.finalEnv
    IO.print (← Ideil.Kernel.Verify.exportNdjson env (Ideil.Kernel.Verify.localConstants env))
    return 0
  if a.check then
    let v ← Ideil.Kernel.Verify.check a.checker r.finalEnv
    IO.println v.line
    return v.exitCode
  let o ← Ideil.Kernel.Route.check r
  for e in o.errors do
    IO.println s!"{e.line + 1}: {e.message}"
  IO.println s!"{o.label} ({o.commands} commands, {o.ms} ms)"
  return if o.errors.isEmpty then 0 else 1

def run (a : Args) (file : System.FilePath) : IO UInt32 := do
  if a.check || a.kernelCheck || a.exportOnly then return ← runKernel a file
  -- editor features are embedded-only (PLAN-2): the external engine has none
  if a.engine == "external" && (a.hover?.isSome || a.goals2?.isSome) then
    IO.println "unavailable"
    return 0
  let text ← IO.FS.readFile file
  let t0 ← IO.monoMsNow
  -- WP-05: inside a Lake workspace the external server runs in the root with
  -- the project's toolchain, and the embedded engine gets Lake's search path;
  -- outside one, the server runs next to the file and embedded uses the sysroot
  let (eng, info) ← if a.engine == "external" then
      Ideil.Project.createExternal file (goalTimeoutMs := a.timeoutMs)
    else
      Ideil.Project.createEmbedded file (goalTimeoutMs := a.timeoutMs)
  if a.verbose then
    if let some ws := info.ws? then
      IO.eprintln s!"[project] {ws.name} at {ws.root} toolchain={ws.toolchain?.getD "-"}"
  if let some w := info.warning? then IO.eprintln s!"project: {w}"
  eng.openDoc file text
  let idle ← eng.waitIdle a.timeoutMs
  let t1 ← IO.monoMsNow
  let st ← eng.status
  if a.verbose then
    IO.eprintln s!"[{st.label}] idle={idle} elapsed={t1 - t0}ms lastError={st.lastError}"
  if let some e := st.lastError then
    IO.eprintln s!"engine error: {e}"
    eng.shutdown
    return 2
  unless idle do
    IO.eprintln s!"engine timeout after {a.timeoutMs} ms"
    eng.shutdown
    return 2
  if a.scenario then
    let ok ← scenario eng a text
    eng.shutdown
    return if ok then 0 else 2
  if a.diags then
    for d in ← eng.diagnostics do
      IO.println (fmtDiag d)
  if let some pos := a.goals? then
    match ← eng.goalsAt pos with
    | none => IO.println "none"
    | some g =>
      if g.goals.isEmpty then IO.println "no goals"
      else IO.println ("\n---\n".intercalate g.goals.toList)
    if let some e := (← eng.status).lastError then
      IO.eprintln s!"engine error: {e}"
      eng.shutdown
      return 2
  if let some pos := a.hover? then
    match ← eng.hoverAt pos with
    | none => IO.println "none"
    | some h => IO.println (fmtHover h)
  if let some pos := a.goals2? then
    match ← eng.goalsStructuredAt pos a.width with
    | none => IO.println "none"
    | some gs => IO.println (fmtStructuredGoals gs)
  if a.hover?.isSome || a.goals2?.isSome then
    if let some e := (← eng.status).lastError then
      IO.eprintln s!"engine error: {e}"
      eng.shutdown
      return 2
  eng.shutdown
  return 0

def main (args : List String) : IO UInt32 := do
  match parseArgs {} args with
  | .error e =>
    IO.eprintln e
    IO.eprintln usage
    return 1
  | .ok a =>
    let some file := a.file? | IO.eprintln usage; return 1
    try
      run a file
    catch e =>
      IO.eprintln s!"engine failure: {e}"
      return 2
