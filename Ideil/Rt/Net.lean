/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Pty

/-!
# `Ideil.Rt.Net`: loopback TCP listen and accept

`c/ideil_net.c` wraps `socket`, `bind`, `listen` and `getsockname` (127.0.0.1 only), `accept`,
`shutdown`, and `fcntl(F_GETPATH)`, the path of an open file. A connection is an `Rt.IO.Fd` that
`c/ideil_sys.c` reads and writes, and `Rt.poll` gives its readiness. The HTTP server on top is
`Ideil.Project.Serve`.
-/

namespace Ideil.Rt.Net

open Ideil.Rt.IO

/-- The C binding of `listen`. The result has the listening descriptor in the low 32 bits, and the
bound port above them. -/
@[extern "ideil_net_listen"] opaque netListen (port : UInt32) : IO UInt64
/-- The C binding of `accept`: the connection's descriptor, `UInt64.max` when none is pending. -/
@[extern "ideil_net_accept"] opaque netAccept (fd : UInt64) : IO UInt64

/-- The C binding of `shutdown(2)` of both directions of a connection. -/
@[extern "ideil_net_shutdown"] opaque netShutdown (fd : UInt64) : IO Unit

/-- Ends both directions of the connection `c`: a read or a write that blocks on it in another
thread returns at once. The descriptor stays open, and the task that serves it closes it. -/
def shutdown (c : Fd) : IO Unit := netShutdown c.fd

/-- The C binding of the path of the file open on a descriptor (`fcntl(F_GETPATH)`). -/
@[extern "ideil_fd_path"] opaque sysFdPath (fd : UInt64) : IO String

/-- The path of the file open on `f`, every link resolved, as the system names it now. The site
server checks with it that the file it opened is inside the site. -/
def fdPath (f : Fd) : IO System.FilePath := return ⟨← sysFdPath f.fd⟩

/-- A socket listening on `127.0.0.1:port` (`0`: a free port) and the port it got. -/
def listen (port : Nat := 0) : IO (Fd × Nat) := do
  let v ← netListen port.toUInt32
  return (⟨v &&& 0xFFFFFFFF⟩, (v >>> 32).toNat)

/-- A pending connection, `none` when there is none. -/
def accept (l : Fd) : IO (Option Fd) := do
  let c ← netAccept l.fd
  return if c == UInt64.ofNat (2 ^ 64 - 1) then none else some ⟨c⟩

end Ideil.Rt.Net
