/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Quit signals and the process's children

The C side is `c/ideil_signal.c`. After `install`, SIGTERM, SIGHUP and SIGINT only set the flag
`pending` reads: the shells' loop polls it every tick and quits in order (the settings and the
session written, recovery copies of dirty tabs, engines shut down). A second such signal, or no
exit within 3 s, falls back to the handler that was installed before (the terminal's crash
handler: the dirty buffer saved, the tty restored) or the default action.

`track` / `untrack` keep the table of children (`Ideil.Rt.IO.spawn` and the external engine's
`lean --server` register theirs): at any exit through `exit(3)` (the shells' explicit exit
too) and on the fallback, each child still running gets SIGTERM, at a normal exit SIGKILL 200 ms
later.
`kill -9` of the app runs none of this; its children then see their pipes close (the
supervised worker and `lean --server` exit on end of input).
-/

namespace Ideil.Rt.Signal

/-- Install the handlers (once; after any other handler of these signals). -/
@[extern "ideil_sig_install"] opaque install : IO Unit

/-- The quit signal received since `install` (0: none); it stays set. -/
@[extern "ideil_sig_pending"] opaque pending : IO UInt32

/-- A child to end with the process. -/
@[extern "ideil_sig_track"] opaque track (pid : UInt64) : IO Unit

/-- A child that was reaped (its pid may be reused). -/
@[extern "ideil_sig_untrack"] opaque untrack (pid : UInt64) : IO Unit

end Ideil.Rt.Signal
