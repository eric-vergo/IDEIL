/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Raw terminal mode

Thin bindings to the C shim in `c/ideil_term.c` (see `docs/PURITY.md`). Raw mode sets `VMIN=0` and
`VTIME=1`. Thus, a read on stdin returns after at most 100 ms, and the main loop uses that as its
tick.
-/

namespace Ideil.Term.Raw

/-- Puts stdin into raw mode (no echo, no line buffering, no signals). -/
@[extern "ideil_term_enable_raw"] opaque enableRaw : IO Unit

/-- Restore the terminal attributes saved by `enableRaw`. -/
@[extern "ideil_term_disable_raw"] opaque disableRaw : IO Unit

/-- Hand the crash handler the text to write to `path` if the process dies from a
signal (SIGTERM/HUP/INT/QUIT/ABRT/SEGV/BUS). `path = ""` clears it. The handlers
(and an `atexit` tty restore) are installed by the first `enableRaw`. -/
@[extern "ideil_term_set_recovery"]
opaque setRecovery (path : @& String) (text : String) : IO Unit

/-- True if a SIGWINCH came in after the last call (the first `enableRaw` installs the handler). A
shrink and a grow in one tick do not change the size, but the terminal cut the screen. Thus, the
main loop paints the whole screen again. -/
@[extern "ideil_term_winched"] opaque winched : IO Bool

/-- The terminal size as `(cols, rows)`. It is `(0, 0)` when it is not known. -/
@[extern "ideil_term_win_size"] opaque winSize : IO (UInt32 × UInt32)

end Ideil.Term.Raw
