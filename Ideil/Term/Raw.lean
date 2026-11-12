/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Raw terminal mode

Thin bindings to the C shim in `c/ideil_term.c` (see `docs/PURITY.md`).
Raw mode sets `VMIN=0`, `VTIME=1`, so a read on stdin returns after at most
100 ms; the main loop uses that as its tick.
-/

namespace Ideil.Term.Raw

/-- Put stdin into raw mode (no echo, no line buffering, no signals). -/
@[extern "ideil_term_enable_raw"] opaque enableRaw : IO Unit

/-- Restore the terminal attributes saved by `enableRaw`. -/
@[extern "ideil_term_disable_raw"] opaque disableRaw : IO Unit

/-- Hand the crash handler the text to write to `path` if the process dies from a
signal (SIGTERM/HUP/INT/QUIT/ABRT/SEGV/BUS). `path = ""` clears it. The handlers
(and an `atexit` tty restore) are installed by the first `enableRaw`. -/
@[extern "ideil_term_set_recovery"] opaque setRecovery (path : @& String) (text : String) : IO Unit

/-- Whether a SIGWINCH arrived since the last call (the handler is installed by the first
`enableRaw`). A shrink and grow within one tick leave the size unchanged, but the terminal
has cut the screen, so the main loop repaints in full (QA1-12). -/
@[extern "ideil_term_winched"] opaque winched : IO Bool

/-- Terminal size as `(cols, rows)`; `(0, 0)` when unknown. -/
@[extern "ideil_term_win_size"] opaque winSize : IO (UInt32 × UInt32)

end Ideil.Term.Raw
