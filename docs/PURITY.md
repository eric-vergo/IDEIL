# Purity ledger

Everything IDEIL writes is Lean, except the C shims listed here. Each shim file must stay under 100 lines. Add a row when you add a function; remove it when a Lean replacement lands.

| File | Function | Why C | Lean caller | Replaceable by |
|---|---|---|---|---|
| c/ideil_term.c | ideil_term_enable_raw | tcsetattr has no Lean binding | Ideil.Term.Raw.enableRaw | step 3 syscall intrinsics |
| c/ideil_term.c | ideil_term_disable_raw | tcsetattr | Ideil.Term.Raw.disableRaw | same |
| c/ideil_term.c | ideil_term_win_size | ioctl TIOCGWINSZ | Ideil.Term.Raw.winSize | same |
| c/ideil_term.c | ideil_term_set_recovery | the text must be reachable from a signal handler (no Lean code may run there) | Ideil.Term.Raw.setRecovery | none while Lean has no signal API; step 3 intrinsics at best |
| c/ideil_term.c | on_fatal, install_handlers, restore_tty, write_recovery, at_exit (static, WP-08) | sigaction/atexit/dup2 have no Lean binding; a crash handler must be async-signal-safe C | installed by ideil_term_enable_raw | same |

Non-Lean components we depend on but did not write (accepted tradeoffs, see docs/research section 10): the Lean 4.35.0 toolchain's C++ runtime, kernel and IR interpreter; mimalloc; GMP; the bundled clang; the terminal emulator; con-leche/con-ron/nanoda binaries bundled with the toolchain.
