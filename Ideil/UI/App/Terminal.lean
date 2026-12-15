/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.TestHooks
import Ideil.Rt.Sysroot
import Ideil.Project.Trust
import Ideil.UI.App.Shell

/-!
# Terminal panel shell

The process behind the terminal panel. This module has these parts:

* the environment and command of the child (`termEnv`, `termCommand`);
* the start of the child on a pty (`spawnTermPty`);
* the close of the child (`closeTerminal`);
* the read of its output in each tick (`drainTerminal`), which the two shells call from `tickOnce`.

## The toolchain `lean` and `lake` find

IDEiL.app starts with the `bin` of its own toolchain at the head of `PATH`, before the shim
directory of elan (`c/ideil_gui_cocoa.m`). Thus nothing that it starts before a folder is trusted
can run a toolchain that the folder names. A shell opened when its folder is restricted keeps that
`PATH`, so `lean` and `lake` typed there are those of IDEiL.

A shell opened in a trusted folder gets the same `PATH` without the toolchain directory of IDEiL
(`trustedPath`). Thus the shims of elan come first, and `lean` and `lake` follow the
`lean-toolchain` of the project. This is as in an ordinary terminal and in the terminal of VS Code.
IDEiL runs and reads nothing in the folder to do this. Elan finds the toolchain when the user runs a
command, and IDEiL never puts a directory that the folder chooses on `PATH`.

The level is read when the shell starts (`termTrusted`). Thus:

* the change applies to shells opened after the folder was trusted;
* a shell opened after Stop Trusting has the restricted `PATH` again. It starts in the home folder
  of the user, with a line that tells why and how to go to the folder (`termStart`);
* a running shell keeps the environment that it started with. This is also true after a `cd` into a
  different folder. There, the shims of elan read the `lean-toolchain` of that folder when the user
  runs `lean` or `lake`, as in any terminal.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-! ## The terminal panel's shell -/

/-- True if the child must not inherit the variable `k`: the identity of the host terminal, and
`hooks`. These
are the hook variables of the test build (`Ideil.Rt.TestHooks.names`), none in the product. -/
def termEnvDropped (k : String) (hooks : Array String := #[]) : Bool :=
  k == "TERM_PROGRAM" || k == "TERM_PROGRAM_VERSION" || k == "TERM_SESSION_ID" ||
    hooks.contains k || k == "TERM" || k == "COLORTERM" || k == "IDEIL"

/-- The spelling of a directory with empty and `.` components dropped (`/x//a/./b/` is `/x/a/b`).
Thus two spellings of one directory compare equal. `..` is kept as written. -/
def dirKey (d : String) : String :=
  let parts := (d.splitOn "/").filter fun p => !p.isEmpty && p != "."
  (if d.startsWith "/" then "/" else "") ++ "/".intercalate parts

/-- `path` (a `PATH` value) without the entries in `own`, else in its order. `own` is the `bin` of
the toolchain of IDEiL, in any spelling there or in `own` (doubled or trailing `/`s, `/./`, compared
by `dirKey`). The result is the `PATH` of a shell opened in a trusted folder. Nothing is added. -/
def trustedPath (path : String) (own : Array String) : String :=
  let own := own.map dirKey
  ":".intercalate ((path.splitOn ":").filter fun e => !own.contains (dirKey e))

/-- The environment of the shell: ours minus `termEnvDropped` (with `hooks`), plus
`TERM=xterm-256color`, `COLORTERM=truecolor` and `IDEIL=1`. When `own` is given (the folder of the
shell is trusted), `PATH` is without those directories (`trustedPath`). -/
def termEnv (env : Array (String × String)) (hooks : Array String := #[])
    (own : Option (Array String) := none) : Array (String × String) :=
  let env := match own with
    | some o => env.map fun (k, v) => if k == "PATH" then (k, trustedPath v o) else (k, v)
    | none => env
  env.filter (!termEnvDropped ·.1 hooks) ++
    #[("TERM", "xterm-256color"), ("COLORTERM", "truecolor"), ("IDEIL", "1")]

/-- The directories that IDEiL.app puts at the head of `PATH` for its own toolchain. These are the
`bin` of the folder of elan for this exact toolchain, and the `bin` of `LEAN_SYSROOT` when it is
set. They are read only from the environment, and nothing is run. -/
def ownToolchainBins : IO (Array String) := do
  let mut out := #[]
  if let some h ← Ideil.Rt.elanHome? then
    out := out.push (h / "toolchains" / Ideil.Rt.elanDirName Ideil.Rt.ownToolchain / "bin").toString
  if let some r ← Ideil.Rt.IO.getEnv "LEAN_SYSROOT" then
    if !r.isEmpty then out := out.push ((r : System.FilePath) / "bin").toString
  return out

/-- A shell started in `cwd` gets the trusted `PATH`. This is true in these cases:

* its folder is trusted, and its Lake workspace is also trusted (`Trust.forWorkspace`). A trusted
  folder in a restricted project stays restricted;
* trust is switched off (a test run).

A shell with no folder (`cwd` empty) keeps the restricted `PATH`. -/
def termTrusted (cwd : System.FilePath) : IO Bool := do
  if cwd.toString.isEmpty then return false
  let t ← try Ideil.Project.Trust.levelOf cwd catch _ => pure .restricted
  let w ← try Ideil.Project.Trust.forWorkspace cwd catch _ => pure .restricted
  return t != .restricted && w != .restricted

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

/-- `p` as one word of a POSIX shell command line (single quotes, a quote inside as `'\''`). -/
def shellWord (p : String) : String := "'" ++ p.replace "'" "'\\''" ++ "'"

/-- The line the terminal panel shows above a shell that was started outside its restricted
folder `cwd`: why, and how to go there. The line goes to the terminal's emulator, and the folder's
name is not IDEiL's text: each character of the name is written as a cell shows it
(`Ideil.Term.Screen.safeChar`: a control as its picture, such as `␛` for `ESC`, a C1 control as
U+FFFD, a bidirectional or invisible character as its marker). So a name cannot send an escape
sequence to the emulator (a query that it answers to the shell, a clear of the screen, a line of
its own) or change the direction of the line. For a name that holds such a character, the `cd`
shown holds the markers too: it is shown to be read, and it is never sent to the shell. -/
def restrictedShellNotice (cwd : System.FilePath) : String :=
  let name := cwd.toString.map Ideil.Term.Screen.safeChar
  s!"IDEiL: {name} is in restricted mode, so this shell starts in your home folder (a prompt \
    there could run the folder's git settings). To go there: cd {shellWord name}\r\n"

/-- Where a shell asked for in `cwd` starts, and the notice to show above it:

* `cwd` itself, when it is trusted (`termTrusted`: the folder and its Lake workspace) and its git
  repository is also trusted (`Trust.forGit`);
* else the home folder of the user (`/` without one), with `restrictedShellNotice`;
* with no folder (`cwd` empty), `cwd` as it is.

A shell prompt runs programs in the folder that it starts in before the user types anything. For
example, a prompt that shows the git branch runs `git` with the settings of the repository. Thus the
shell goes into a restricted folder only by a `cd` of the user. -/
def termStart (cwd : System.FilePath) : IO (System.FilePath × Option String) := do
  if cwd.toString.isEmpty then return (cwd, none)
  let git ← try Ideil.Project.Trust.forGit cwd catch _ => pure .restricted
  if (← termTrusted cwd) && git != .restricted then return (cwd, none)
  let home := ((← Ideil.Rt.IO.getEnv "HOME").filter (·.startsWith "/")).getD "/"
  return (home, some (restrictedShellNotice cwd))

/-- Starts the shell on a `cols × rows` pty, synchronously (a fork and an exec). It starts in `cwd`,
or in the home folder of the user with a notice to show when `cwd` is restricted (`termStart`). It
has the trusted `PATH` when its folder is trusted (`termTrusted`, `trustedPath`). -/
def spawnTermPty (cwd : System.FilePath) (cols rows : Nat) :
    IO (Ideil.Rt.Pty × Option String) := do
  let (prog, args) ← termCommand
  let some exe ← Ideil.Rt.Pty.resolveProgram prog | throw (IO.userError s!"{prog}: not found")
  let cwd : System.FilePath ← if cwd.toString.isEmpty then pure cwd
    else if (← cwd.isDir) then pure cwd else pure ""
  let own ← if ← termTrusted cwd then some <$> ownToolchainBins else pure none
  let env := termEnv (← Ideil.Rt.IO.environ) (← Ideil.Rt.TestHooks.names) own
  let (start, notice?) ← termStart cwd
  return (← Ideil.Rt.Pty.spawnUngated exe args env start cols rows, notice?)

/-- Closes the running shell (SIGHUP, 100 ms grace, SIGKILL). Returns its id and exit status. -/
def closeTerminal (sh : Shell) : IO (Shell × Option (Nat × UInt32)) := do
  let some tc := sh.term? | return (sh, none)
  let code ← try tc.pty.close 100 catch _ => pure 1
  return ({ sh with term? := none, wakeFds := #[] }, some (tc.id, code))

/-- One tick of the pty of the shell (for the two shells, from `tickOnce`). It flushes queued input,
then reads the output as one `ptyOutput`. The end of the stream closes the pty (`ptyExited`).

The macOS pty holds about 1 KB. Thus a fixed number of reads in each tick puts a limit on the output
(four reads: about 50 KB/s). The tick continues to read when output flows, and it waits up to 1 ms
for the writer to fill the buffer again. It reads for at most `termReadMs` (8 ms) or 4 MB. It also
reports if a command runs (`ptyBusy`). -/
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
