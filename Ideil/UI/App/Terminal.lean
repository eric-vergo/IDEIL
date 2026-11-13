/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.TestHooks
import Ideil.UI.App.Shell

/-!
# Terminal panel shell

The process behind the terminal panel: the child's environment and command (`termEnv`,
`termCommand`), spawning it on a pty (`spawnTermPty`), closing it (`closeTerminal`) and the
per-tick read of its output (`drainTerminal`), which both shells call from `tickOnce`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-! ## The terminal panel's shell -/

/-- Variables the child must not inherit: the host terminal's identity, and `hooks` (the test
build's hook variables, `Ideil.Rt.TestHooks.names`; none in the product). -/
def termEnvDropped (k : String) (hooks : Array String := #[]) : Bool :=
  k == "TERM_PROGRAM" || k == "TERM_PROGRAM_VERSION" || k == "TERM_SESSION_ID" ||
    hooks.contains k || k == "TERM" || k == "COLORTERM" || k == "IDEIL"

/-- The shell's environment: ours minus `termEnvDropped` (with `hooks`), plus
`TERM=xterm-256color`, `COLORTERM=truecolor`, `IDEIL=1`. -/
def termEnv (env : Array (String × String)) (hooks : Array String := #[]) :
    Array (String × String) :=
  env.filter (!termEnvDropped ·.1 hooks) ++
    #[("TERM", "xterm-256color"), ("COLORTERM", "truecolor"), ("IDEIL", "1")]

/-- Program and arguments: `SHELL`, else `/bin/zsh`, as a login shell (`-l`). In the test build
the `shell` hook names another program and the `shellArgs` hook its arguments, split on spaces
(empty: none) (`Ideil.Rt.TestHooks`). -/
def termCommand : IO (String × Array String) := do
  let prog ← match (← Ideil.Rt.TestHooks.get .shell).filter (!·.isEmpty) with
    | some p => pure p
    | none => pure (((← Ideil.Rt.IO.getEnv "SHELL").filter (!·.isEmpty)).getD "/bin/zsh")
  let args := match ← Ideil.Rt.TestHooks.get .shellArgs with
    | some a => ((a.splitOn " ").filter (!·.isEmpty)).toArray
    | none => #["-l"]
  return (prog, args)

/-- Start the shell on a `cols × rows` pty in `cwd` (synchronously: a fork and an exec). -/
def spawnTermPty (cwd : System.FilePath) (cols rows : Nat) : IO Ideil.Rt.Pty := do
  let (prog, args) ← termCommand
  let some exe ← Ideil.Rt.Pty.resolveProgram prog | throw (IO.userError s!"{prog}: not found")
  let cwd : System.FilePath ← if cwd.toString.isEmpty then pure cwd
    else if (← cwd.isDir) then pure cwd else pure ""
  let env := termEnv (← Ideil.Rt.IO.environ) (← Ideil.Rt.TestHooks.names)
  Ideil.Rt.Pty.spawn exe args env cwd cols rows

/-- Close the running shell (SIGHUP, 100 ms grace, SIGKILL); its id and exit status. -/
def closeTerminal (sh : Shell) : IO (Shell × Option (Nat × UInt32)) := do
  let some tc := sh.term? | return (sh, none)
  let code ← try tc.pty.close 100 catch _ => pure 1
  return ({ sh with term? := none, wakeFds := #[] }, some (tc.id, code))

/-- One tick of the shell's pty (both shells, from `tickOnce`): flush queued input, then read
as one `ptyOutput`; end of stream closes it (`ptyExited`). The macOS pty holds about 1 KB, so
a fixed number of reads per tick would cap the output (four reads: about 50 KB/s); the tick
keeps reading while output flows (waiting up to 1 ms for the writer to refill the buffer), for
at most `termReadMs` (8 ms) or 4 MB. Also reports whether a command runs (`ptyBusy`). -/
def drainTerminal (sh : Shell) (termReadMs : Nat := 8) : IO (Shell × Array Event) := do
  let some tc := sh.term? | return (sh, #[])
  let mut out := ByteArray.empty
  let mut ended := false
  try
    if (← tc.pty.pending) > 0 then tc.pty.flush
    let t0 ← IO.monoMsNow
    repeat
      if out.size ≥ 4 * 1024 * 1024 || (← IO.monoMsNow) ≥ t0 + termReadMs then break
      match ← tc.pty.readAvailable 65536 with
      | some b =>
        if !b.isEmpty then out := out ++ b
        else
          if out.isEmpty then break
          unless ← tc.pty.waitReadable 1 do break
      | none => ended := true; break
  catch _ => ended := true
  let mut evs : Array Event := #[]
  if !out.isEmpty then evs := evs.push (.app (.ptyOutput tc.id ⟨out⟩))
  let mut sh := sh
  -- whether a command runs (the quit prompt asks then)
  if !ended then
    let b ← try tc.pty.busy catch _ => pure false
    if b != tc.busy then
      evs := evs.push (.app (.ptyBusy tc.id b))
      sh := { sh with term? := some { tc with busy := b } }
  if ended then
    let (sh', r) ← closeTerminal sh
    sh := sh'
    if let some (id, code) := r then evs := evs.push (.app (.ptyExited id code))
  return (sh, evs)

end Ideil.UI
