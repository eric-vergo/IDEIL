# WP3-T1 status: pty + poll shim, Pty binding, key encoder, GUI Cmd bit, TUI poll read

**Done.** Decision: `docs/decisions/WP3-T1-pty.md`.

- `c/ideil_pty.c` (76 lines): `ideil_pty_spawn`, `ideil_pty_resize`, `ideil_pty_poll`; Lake target
  `ideil_pty_o` in `libideil_c`; three ledger rows + a C-files row in `docs/PURITY.md`.
- `Ideil/Rt/Pty.lean`: `sysPtySpawn/sysPtyResize/sysPoll`, `PollReq`, `poll`, `Pty {master child
  cols rows outQ}` with `spawn`, `resolveProgram`, `resize`, `write`, `flush`, `pending`,
  `readAvailable`, `tryWait`, `close`. Deviation: the master is `O_NONBLOCK` (a blocking write
  after POLLOUT can still block; measured), readiness still from `poll`.
- `Ideil/Term/Encode.lean`: `Encode.modParam`, `Encode.ctrlByte`, `Encode.key`, `Encode.paste`
  (reuses `Ideil.Term.TermModes` from `Vt.lean`).
- `Ideil/Term/Input.lean`: `Key.insert`, `CSI 2~`, 0x1c/0x1e, `Mods.cmd`.
- `IdeilGui/Keys.lean` + one line in `c/ideil_gui.c`: bit 27 → `Mods.cmd`; Insert, Ctrl-\\,
  Ctrl/Alt-`.
- `Ideil/UI/App.lean`: `Shell.wakeFds`, `readInput` polls stdin + wake fds (100 ms), empty chunk
  only after 50 ms of stdin silence.
- Harness names `<Ins>`, `<A-Grave>` (`harness_py.py`, `keys.mjs`, scenarios README).
- Tests: `EncodeT` (14 checks) and `PtyT` (8 checks, run last) in `ideil-test`; one Cmd-bit
  check in `GuiFeatures`.

For T3: set `sh.wakeFds := #[pty.master]` after spawning; call `pty.flush` each tick while
`pending > 0`; `readAvailable` gives `none` once at EOF, then `close 100` returns the status
(129 = SIGHUP when the shell was still running). Encode with `{ m with cmd := false }`.
