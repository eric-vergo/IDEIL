import Ideil.Engine

/-!
`ideil-engine`: exercises an `Ideil.Engine.Engine` without any UI.

    ideil-engine [--engine embedded|external] [--timeout MS] --diags FILE
    ideil-engine [--engine embedded|external] [--timeout MS] --goals L:C FILE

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

def usage : String :=
  "usage: ideil-engine [--engine embedded|external] [--timeout MS] [--verbose] \
   (--diags FILE | --goals L:C FILE | --scenario FILE)"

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
  | "--diags" :: f :: rest => parseArgs { a with diags := true, file? := some f } rest
  | "--goals" :: p :: f :: rest =>
    match parsePos p with
    | some pos => parseArgs { a with goals? := some pos, file? := some f } rest
    | none => .error s!"bad position '{p}' (expected L:C, 1-based)"
  | x :: _ => .error s!"unexpected argument '{x}'"

def fmtPos (p : Pos) : String := s!"{p.line + 1}:{p.col + 1}"

def fmtDiag (d : Diagnostic) : String :=
  let msg := d.message.replace "\n" "⏎"
  s!"{fmtPos d.range.start}-{fmtPos d.range.stop} {d.severity}: {msg}"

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

def run (a : Args) (file : System.FilePath) : IO UInt32 := do
  let text ← IO.FS.readFile file
  let t0 ← IO.monoMsNow
  let eng ← if a.engine == "external" then
      -- run the server next to the file so `lake setup-file` only kicks in
      -- when the file really lives in a Lake project root
      let dir := (file.parent.getD ".")
      let dir : System.FilePath := if dir.toString.isEmpty then "." else dir
      External.create (cwd := some dir) (goalTimeoutMs := a.timeoutMs)
    else
      Embedded.create (goalTimeoutMs := a.timeoutMs)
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
