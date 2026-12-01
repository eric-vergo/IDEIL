/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# `Ideil.Rt.Pty`: pseudo-terminals and `poll(2)`

`c/ideil_pty.c` opens a pty pair. It forks a child that becomes a session leader, with the slave as
its controlling terminal. Thus, Ctrl-C in the line discipline is SIGINT to the foreground job. It
also wraps `TIOCSWINSZ` and `poll(2)`.

All the other parts are here:

* the PATH lookup and the environment;
* the write queue (the master accepts about 1 KB of input at a time);
* EOF and EIO as the end of the stream;
* the close sequence (close the master → SIGHUP, grace period, SIGKILL, reap).

Readiness always comes from `poll`. The master is in non-blocking mode for one reason only. A write
larger than the free space in the input queue of the slave then returns short and does not block. (A
blocking write on a ready master still blocks. See `docs/design/terminal.md`.) The module reads only
after `poll` reports that the master is readable.
-/

namespace Ideil.Rt
open Ideil.Rt.IO

/-- The C binding of the spawn. The result is `#[master descriptor, pid]` for `prog` (absolute) with
`argv`, `envp` and `cwd` (`""` inherits), on a new pty of `cols × rows`. -/
@[extern "ideil_pty_spawn"] opaque sysPtySpawn (prog : @& String) (argv envp : @& Array String)
    (cwd : @& String) (cols rows : UInt32) : IO (Array UInt64)
/-- The C binding of `TIOCSWINSZ` on the master descriptor `fd`. -/
@[extern "ideil_pty_resize"] opaque sysPtyResize (fd : UInt64) (cols rows : UInt32) : IO Unit
/-- The C binding of `poll(2)`. `fds` packs each descriptor with its request. The low 32 bits are
the descriptor. The bits above them are 1 for input or 2 for output. Bit `i` of the result is set
when entry `i` is ready, hung up or in error. -/
@[extern "ideil_pty_poll"] opaque sysPoll (fds : @& Array UInt64) (timeoutMs : UInt32) : IO UInt64
/-- The C binding of `tcgetpgrp` on the master descriptor `fd`: the foreground process group, 0 on
error. -/
@[extern "ideil_pty_fg"] opaque sysPtyFg (fd : UInt64) : IO UInt64

/-- What to wait for on one descriptor. -/
inductive PollReq
  /-- Wait until the descriptor is readable. -/
  | input
  /-- Wait until the descriptor is writable. -/
  | output
  deriving BEq, Repr, Inhabited

/-- `poll(2)` over at most 64 descriptors. Entry `i` is `true` when `fds[i]` is ready for its
request, or hung up or in error (so that a reader sees the EOF). An interrupted poll reports nothing
ready. With no descriptors, the function only waits `timeoutMs`. -/
def poll (fds : Array (Fd × PollReq)) (timeoutMs : Nat) : IO (Array Bool) := do
  let packed := fds.map fun (f, r) =>
    (f.fd &&& (0xFFFFFFFF : UInt64)) ||| ((if r == .input then 1 else 2 : UInt64) <<< 32)
  let mask ← sysPoll packed (min timeoutMs 0x7FFFFFFF).toUInt32
  return (List.range fds.size).toArray.map fun i => (mask >>> i.toUInt64) &&& (1 : UInt64) == 1

/-- A child that runs on a pseudo-terminal. `child` has no pipes. Its `status` ref records the
reaped exit status, as for `Ideil.Rt.IO.spawn`. -/
structure Pty where
  /-- The master side of the pseudo-terminal. -/
  master : Fd
  /-- The child process on the slave side. -/
  child : Child
  /-- The window width in cells. -/
  cols : Nat
  /-- The window height in rows. -/
  rows : Nat
  /-- The bytes that the master did not accept yet (its input queue is small). `flush` empties it.
  -/
  outQ : IO.Ref ByteArray

namespace Pty

/-- `name` itself when it contains a `/` and exists, else the first `PATH` entry that has it. -/
def resolveProgram (name : String) : IO (Option System.FilePath) := do
  if name.isEmpty then return none
  if name.contains '/' then
    return if (← stat name |>.toBaseIO) matches .ok { kind := .file, .. } then some name else none
  let path := (← getEnv "PATH").getD "/usr/bin:/bin:/usr/sbin:/sbin"
  for dir in path.splitOn ":" do
    let d := if dir.isEmpty then "." else dir
    let p : System.FilePath := d / name
    if let .ok { kind := .file, .. } ← (stat p).toBaseIO then return some p
  return none

/-- Starts `prog args` on a new pty of `cols × rows`. `prog` must be absolute (`resolveProgram`).
`env` is the whole environment of the child. An empty `cwd` means inherit. An `execve` that fails
shows as exit status 127. There is no gate (no workspace trust is asked), because the shell of the
terminal panel is the own program of the user. -/
def spawnUngated (prog : System.FilePath) (args : Array String) (env : Array (String × String))
    (cwd : System.FilePath) (cols rows : Nat) : IO Pty := do
  let r ← sysPtySpawn prog.toString (#[prog.toString] ++ args) (env.map fun (k, v) => s!"{k}={v}")
    cwd.toString cols.toUInt32 rows.toUInt32
  return { master := ⟨r[0]!⟩, cols, rows, outQ := ← IO.mkRef .empty,
           child := { pid := r[1]!, stdin? := none, stdout? := none, stderr? := none,
                      status := ← IO.mkRef none } }

/-- Set the window size (the child's foreground job gets SIGWINCH). -/
def resize (p : Pty) (cols rows : Nat) : IO Pty := do
  sysPtyResize p.master.fd cols.toUInt32 rows.toUInt32
  return { p with cols, rows }

/-- Writes what the master accepts now, in at most 16 rounds of (poll `output` 0 ms, one write). A
write error ends the round, and the bytes stay in the queue. The error is EAGAIN when the queue is
full, or EIO when the child is gone. `readAvailable` finds an EOF. -/
def flush (p : Pty) : IO Unit := do
  let mut q ← p.outQ.get
  for _ in [0:16] do
    if q.isEmpty then break
    let ready ← poll #[(p.master, .output)] 0
    unless ready[0]! do break
    match ← (sysWrite p.master.fd q 0).toBaseIO with
    | .ok n => q := q.extract n.toNat q.size
    | .error _ => break
  p.outQ.set q

/-- Puts `b` in the queue, then writes as much as the master accepts now. The function never blocks.
Call `flush` on each tick when `pending p > 0`. -/
def write (p : Pty) (b : ByteArray) : IO Unit := do
  p.outQ.modify (· ++ b)
  p.flush

/-- Bytes queued by `write` and not yet accepted by the master. -/
def pending (p : Pty) : IO Nat := return (← p.outQ.get).size

/-- `some bytes` when the master is readable now, `some .empty` when nothing is ready, and `none` at
the end of the stream. The end is an empty read, or EIO, which the master reports after the last
slave descriptor is closed. -/
def readAvailable (p : Pty) (max : Nat := 65536) : IO (Option ByteArray) := do
  let ready ← poll #[(p.master, .input)] 0
  unless ready[0]! do return some .empty
  match ← (sysRead p.master.fd max.toUInt64).toBaseIO with
  | .ok b => return if b.isEmpty then none else some b
  | .error _ => return none

/-- True if a program other than the shell holds the terminal. That is, the foreground process group
is not the own group of the shell. (The shell leads its session and group.) -/
def busy (p : Pty) : IO Bool := do
  let g ← sysPtyFg p.master.fd
  return g != 0 && g.toNat != p.child.pid.toNat

/-- True if the master becomes readable (or hangs up) in `ms` milliseconds. -/
def waitReadable (p : Pty) (ms : Nat) : IO Bool := do
  return (← poll #[(p.master, .input)] ms)[0]!

/-- The exit status of the child if it exited, or `none` when it runs (see `Child.tryWait`). -/
def tryWait (p : Pty) : IO (Option UInt32) := p.child.tryWait

/-- Close the master (SIGHUP to the session), give the child `graceMs`, then SIGKILL and reap.
Returns the exit status (128 + signal when killed). -/
def close (p : Pty) (graceMs : Nat := 100) : IO UInt32 := do
  p.master.close
  let deadline := (← monoMs) + graceMs
  repeat
    if let some s ← p.child.tryWait then return s
    if (← monoMs) ≥ deadline then break
    IO.sleep 5
  p.child.kill
  p.child.wait

end Pty
end Ideil.Rt
