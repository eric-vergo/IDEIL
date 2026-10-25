# WP-14: GUI loop duplicated rather than refactored, and a persistent canvas

## Loop

`Ideil.UI.App.step` is private and bound to stdin/stdout streams, the ANSI writer and the
crash-recovery shim. Reusing it as-is would need a `runWith` refactor of `Ideil/UI/App.lean`.
WP-13 is editing `Ideil/UI/*` in parallel, so this package does not touch it. Instead,
`IdeilGui/Loop.lean` has its own `step` (about 60 lines). Everything it calls is the
terminal's public code: `update`, `render`, `Hooks`, `openMessage`, `Document.load/save`,
`markSaved`, `applyEngineUpdate`, `State.resize/ensureVisible`, and `EngineBridge.new/hooks`.
What is duplicated is only the command dispatch (`save`/`quit`/`redraw`/`docChanged`/
`restartEngine`/`build`). A later merge can expose `App.runCmds` and share that part too.

Differences from the terminal loop, all deliberate:
- One iteration is one GUI frame (60 fps, paced by raylib), not one 100 ms stdin read.
  `Hooks.poll` is throttled to every 100 ms, so the engine bridge sees the terminal's cadence.
- Every frame is presented, because raylib gathers input in `EndDrawing`. Only changed cells
  are redrawn.
- No crash-recovery file. `Raw.setRecovery` relies on signal handlers that `enableRaw`
  installs, and the GUI must not call `enableRaw`.
- Closing the window quits without the dirty-buffer confirmation. raylib's
  `WindowShouldClose` cannot be cancelled. This is an open issue.

## Canvas

raylib's back buffer is not preserved between frames, but `Render` sends only the diff. So
`c/ideil_gui.c` draws into an off-screen `RenderTexture2D` the size of the window (the
persistent canvas) and blits it, plus the cursor, in `endFrame`. When the window's pixel size
changes, the texture is recreated, `beginFrame` returns `true`, and `Render.frame` repaints
every cell. This also covers a pixel resize that does not change the cell grid.

## Shared draw diff

`Render.plan` uses `Ideil.Term.Screen.diff`/`full`, the same diff the terminal's `Ansi.frame`
uses. It then splits each run at style changes, and an `eol` run gets a blank run to the
right edge. Because of the diff's merging (runs closer than 4 cells are joined), a few
unchanged cells between two changes are redrawn. The stub test checks that only changed rows
are touched.
