/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Quit signals and the children of the process

The C side is `c/ideil_signal.c`. After `install`, SIGTERM, SIGHUP and SIGINT only set the flag that
`pending` reads. The loop of the shells polls it on each tick and quits in order. It writes the
settings and the session, makes recovery copies of dirty tabs, and shuts down the engines. A second
such signal, or no exit in 3 s, gives control to the handler that was installed before, or to the
default action. (That handler is the crash handler of the terminal, which saves the dirty buffer and
restores the tty.)

`track` and `untrack` keep the table of children. `Ideil.Rt.IO.spawn` and the `lean --server` of the
external engine record their children. At each exit through `exit(3)` (also the explicit exit of the
shells) and on the fallback, each child that still runs gets SIGTERM. At a normal exit, it gets
SIGKILL 200 ms later. `kill -9` of the app runs none of this. Its children then see their pipes
close, and the supervised worker and `lean --server` exit at the end of the input.
-/

namespace Ideil.Rt.Signal

/-- Installs the handlers (one time, after all other handlers of these signals). -/
@[extern "ideil_sig_install"] opaque install : IO Unit

/-- The quit signal received after `install` (0 means none). It stays set. -/
@[extern "ideil_sig_pending"] opaque pending : IO UInt32

/-- A child to end with the process. -/
@[extern "ideil_sig_track"] opaque track (pid : UInt64) : IO Unit

/-- A child that was reaped (its pid can be used again). -/
@[extern "ideil_sig_untrack"] opaque untrack (pid : UInt64) : IO Unit

end Ideil.Rt.Signal
