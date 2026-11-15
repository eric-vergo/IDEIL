/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# `Ideil.Rt.Pty`: pseudo-terminals and `poll(2)`

`c/ideil_pty.c` opens a pty pair, forks a child that becomes a session leader with the slave as
its controlling terminal (so Ctrl-C in the line discipline is SIGINT to the foreground job), and
wraps `TIOCSWINSZ` and `poll(2)`. Everything else is here: PATH lookup, the environment, the
write queue (the master accepts about 1 KB of input at a time), EOF/EIO as end of stream, and the
close sequence (close the master → SIGHUP, grace period, SIGKILL, reap).

Readiness always comes from `poll`. The master is in non-blocking mode only so that a write
larger than the free space in the slave's input queue returns short instead of blocking (a
blocking write on a ready master still blocks; see `docs/decisions/WP3-T1-pty.md`); reads are only
issued after `poll` reports the master readable.
-/

namespace Ideil.Rt
open Ideil.Rt.IO

/-- The C binding of the spawn: `#[master descriptor, pid]` for `prog` (absolute) with `argv`,
`envp` and `cwd` (`""` inherits) on a new pty of `cols × rows`. -/
@[extern "ideil_pty_spawn"] opaque sysPtySpawn (prog : @& String) (argv envp : @& Array String)
    (cwd : @& String) (cols rows : UInt32) : IO (Array UInt64)
/-- The C binding of `TIOCSWINSZ` on the master descriptor `fd`. -/
@[extern "ideil_pty_resize"] opaque sysPtyResize (fd : UInt64) (cols rows : UInt32) : IO Unit
/-- The C binding of `poll(2)`: `fds` packs each descriptor with its request (low 32 bits the
descriptor, above them 1 for input or 2 for output); bit `i` of the result is set when entry `i`
is ready, hung up or in error. -/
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

/-- `poll(2)` over at most 64 descriptors: entry `i` is `true` when `fds[i]` is ready for its
request, or hung up / in error (so a reader sees the EOF). An interrupted poll reports nothing
ready. With no descriptors it just waits `timeoutMs`. -/
def poll (fds : Array (Fd × PollReq)) (timeoutMs : Nat) : IO (Array Bool) := do
  let packed := fds.map fun (f, r) =>
    (f.fd &&& (0xFFFFFFFF : UInt64)) ||| ((if r == .input then 1 else 2 : UInt64) <<< 32)
  let mask ← sysPoll packed (min timeoutMs 0x7FFFFFFF).toUInt32
  return (List.range fds.size).toArray.map fun i => (mask >>> i.toUInt64) &&& (1 : UInt64) == 1

/-- A child running on a pseudo-terminal. `child` has no pipes; its `status` ref records the
reaped exit status as for `Ideil.Rt.IO.spawn`. -/
structure Pty where
  /-- The master side of the pseudo-terminal. -/
  master : Fd
  /-- The child process on the slave side. -/
  child : Child
  /-- The window width in cells. -/
  cols : Nat
  /-- The window height in rows. -/
  rows : Nat
  /-- Bytes not yet accepted by the master (its input queue is small); `flush` drains it. -/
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

/-- Start `prog args` on a new pty of `cols × rows`. `prog` should be absolute
(`resolveProgram`); `env` is the child's whole environment; `cwd` empty = inherit. A failing
`execve` shows up as exit status 127. Ungated (no workspace trust is asked): the terminal panel's
shell is the user's own program. -/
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

/-- Write what the master accepts now: at most 16 rounds of (poll `output` 0 ms, one write). A
write error (the queue is full: EAGAIN; or the child is gone: EIO) ends the round with the bytes
kept; EOF is noticed by `readAvailable`. -/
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

/-- Queue `b`, then write as much as the master accepts now; never blocks. Call `flush` each tick
while `pending p > 0`. -/
def write (p : Pty) (b : ByteArray) : IO Unit := do
  p.outQ.modify (· ++ b)
  p.flush

/-- Bytes queued by `write` and not yet accepted by the master. -/
def pending (p : Pty) : IO Nat := return (← p.outQ.get).size

/-- `some bytes` when readable now, `some .empty` when nothing is ready, `none` at end of stream
(an empty read, or EIO: what the master reports once the last slave descriptor is closed). -/
def readAvailable (p : Pty) (max : Nat := 65536) : IO (Option ByteArray) := do
  let ready ← poll #[(p.master, .input)] 0
  unless ready[0]! do return some .empty
  match ← (sysRead p.master.fd max.toUInt64).toBaseIO with
  | .ok b => return if b.isEmpty then none else some b
  | .error _ => return none

/-- Whether a program other than the shell holds the terminal (the foreground process
group is not the shell's own; the shell leads its session and group). -/
def busy (p : Pty) : IO Bool := do
  let g ← sysPtyFg p.master.fd
  return g != 0 && g.toNat != p.child.pid.toNat

/-- Whether the master becomes readable (or hangs up) within `ms` milliseconds. -/
def waitReadable (p : Pty) (ms : Nat) : IO Bool := do
  return (← poll #[(p.master, .input)] ms)[0]!

/-- The child's exit status if it has exited, `none` while it runs (see `Child.tryWait`). -/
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
