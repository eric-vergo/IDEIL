# WP2-A: events, shared loop, platform: deviations from docs/plan2/core.md

## 1. `AppMsg` lives in `Ideil/UI/AppMsg.lean`, not in `Ideil/UI/State.lean`

**Problem.** PLAN-2 pins `Event.app (m : AppMsg)` in `Ideil/Term/Input.lean` and `AppMsg` in
`Ideil/UI/State.lean`. `Input` cannot import `State` without making the terminal layer depend on
the editor state, and later packages need `State` to import `Input` (`chord`, key maps), which
would then be a cycle.

**Options.** (a) `Input` imports `State`: works today, cycles as soon as `State` needs `Key`.
(b) `AppMsg` inside `Input.lean` under `namespace Ideil.UI`. (c) a dependency-free module
`Ideil/UI/AppMsg.lean` imported by `Input`.

**Chosen.** (c). The name is still `Ideil.UI.AppMsg`, and `State.lean` imports `Input` (and so
`AppMsg`), so every importer of `State` sees it as the contract says. `AppJob` needs `Pos`, is
only used by `Cmd`, and stays in `State.lean` as specified. P6/P8 add their constructors' payload
types to `AppMsg.lean` (`dirLoaded` already carries `Array (String × Bool)`, the shape of
`Tree.listEntries` in docs/plan2/editor.md).

**Consequences.** One extra small file; no cycle. `Ideil.Term.Input` now imports a `Ideil.UI`
module, which only contains plain data.

## 2. The reducer keeps today's terminal behaviour for modifier keys

`update : State → Event → State × Array Cmd` feeds keys through `updateKey` (the old `update`)
after `Event.toKey?`. Three rules keep the pty tests and the visible behaviour unchanged until
the key map (P1) binds the new combinations:
- `ESC <printable>` now decodes as Alt+char. In the reducer that is replayed as `Esc` then the
  char, exactly what the old decoder produced. Alt from a CSI modifier (e.g. `CSI 1;3A`) is
  dropped, as before (the old decoder ignored parameter 2 apart from Ctrl on Home/End).
- `CSI Z` (Shift-Tab) decodes as `.key .tab {shift}`; the reducer ignores it (it used to be
  `unknown`), instead of inserting two spaces.
- Mouse, focus and app events do nothing in the reducer yet and do not clear the message line
  or `overwriteArmed`; `.tick` only sets `nowMs`.

GUI character events never carry `alt`: macOS Option composes characters (Option-x is `≈`), which
must stay plain text. Alt reaches the GUI reducer only on key events (arrows, Backspace, ...).

## 3. Shared loop shape

`App.Shell` gains `needFrame` and `lastPoll` next to the design's fields, and `lastClick`
carries the click count (`(ms, col, row, clicks)`). `afterTick` takes `pollMs` (0 in the
terminal, 100 in the GUI) so one function serves both cadences. The tick body is
`App.tickOnce` (read, `applyEvents`, `afterTick`, present); `runWith` loops it for the terminal,
and `IdeilGui.step` is `tickOnce` with the backend's `readInput`/`present`, so the stub tests can
drive one frame at a time. The terminal's decoder state is an `IO.Ref` captured by its
`readInput`, and a same-size SIGWINCH still forces a full repaint in `present` without resetting
the horizontal scroll. `App.run` keeps its single `path` (multi-path is WP-C's).

## 4. `IdeilGui/Main.lean` touched (one wrapper)

The loop now reads `Backend.pollInput` (keys with modifiers) instead of `pollEvents`, so the
`IDEIL_GUI_DEMO` wrapper `scripted` injects its keys through `pollInput`. Its `IDEIL_GUI_QUIT_MS`
keeps reporting the close button every frame after the deadline: the first `closeRequest` asks
(the demo leaves the buffer dirty), the next frame's confirms, so `gui-smoke.sh` still exits 0.
The raylib close flag is edge-triggered (`PollInputEvents` resets GLFW's flag each frame), so a
real close click asks once and a second click quits. The stub's `closeRef` mimics this (reading
clears it).
