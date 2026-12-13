/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO

/-!
# Whether a process exists

The one probe the tests use to ask whether a process still exists: `kill(pid, 0)`
(`Ideil.Rt.IO.sysKill` with signal 0, which sends nothing). Only the system's answer "no such
process" (`ESRCH`) reads as gone; any other failure of the probe throws, so a check that a process
ended never passes because the probe failed.
-/

namespace LeanTests.Support

/-- The largest process id the probe takes: `kill` reads its argument as a signed 32-bit `pid_t`,
and a value that is zero or negative there names a process group, not a process. -/
def maxPid : Nat := 2 ^ 31 - 1

/-- Whether process `pid` exists, by `kill(pid, 0)`:

* `true` when the call succeeds, or when the system refuses it for permission (`EPERM`: a process
  of another user has that id);
* `false` when no process has that id (`ESRCH`).

A process that ended and that its parent has not reaped yet (a zombie) still exists. Any other
answer throws, and so does an id of 0 or above `maxPid`. Thus a failed probe is never read as
"gone". -/
def processExists (pid : Nat) : IO Bool := do
  if pid == 0 || pid > maxPid then
    throw <| IO.userError s!"processExists: {pid} is not a process id"
  try
    discard <| Ideil.Rt.IO.sysKill pid.toUInt64 0
    return true
  catch e =>
    match e with
    | .noSuchThing _ 3 _ => return false
    | .permissionDenied _ 1 _ => return true
    | _ => throw <| IO.userError s!"processExists {pid}: {e}"

end LeanTests.Support
