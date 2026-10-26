# WP3-QA0: GUI QA tooling

## Decision

- **Full-window shot in `ideil_gui_end`.** `ideil_gui_shot(path, canvas)` with `canvas = 0` only
  records the path (`g_shot`); `ideil_gui_end` saves it after the canvas blit, the decorations
  and the cursor, before `EndDrawing` swaps: `rlDrawRenderBatchActive()` (raylib batches draws;
  without the flush the last decorations/cursor would be missing), `LoadImageFromScreen()` (reads
  the back buffer at render resolution: 2240 × 1600 for a 1120 × 800 point window), `ExportImage`.
  `canvas = 1` is the old canvas-texture export, reachable as `IDEIL_GUI_SHOT_CANVAS=1`.
  Verified empirically (see Evidence): pane lines, the lifted tab box with its accent line, the
  tab-bar line and the yellow cursor are all in the PNG. C: `c/ideil_gui.c` 84 → 88 lines,
  `c/ideil_gui_win.c` 72 → 76 (`ideil_gui_size` now returns the render size in pixels and Lean
  divides by the cell size, which the geometry file also needs), `c/ideil_gui.h` 24 → 26; ledger
  rows updated. No new C file, no lakefile change.
- **`IdeilGui/Script.lean` replaces `IdeilGui/Demo.lean`.** Pure `parse` (errors name the
  line) and `keyEvent` (harness key names → the exact `Event` the raylib decoder produces, e.g.
  `C-b` → `.ctrl 'b'` with `ctrl`, `C-=` → `.char '='` with `ctrl`, `C-Home` → `ctrlHome`),
  and `wrap : Backend → Array Step → Driver → … → IO Backend`, which injects events in
  `pollInput`, takes shots around the inner `endFrame`, turns `quit` (and `IDEIL_GUI_QUIT_MS`)
  into the close button plus a Ctrl-Q confirm, overrides `pointer` after `move`, writes the
  geometry file after each frame when it changed and removes it at shutdown. The `Driver`
  (shot, resize, clock, geometry) is the only raylib-specific part (`IdeilGui.Raylib.driver`);
  tests pass a fake clock. `IDEIL_GUI_DEMO=1` is the built-in script `Script.demo`.
  `IdeilGui/Main.lean` changes only the wrapper call and the usage text.
- **Mouse steps are `Event.mouse`** in `pollInput` (they skip `Mouse.dedupMotion`, which only
  exists to drop sub-cell raylib motion); `press … n` is n presses with releases between, so the
  shell's `stampClicks` counts a double/triple click.
- **`resize`** calls `ideil_gui_set_cell` with the current cell size and the new grid (the existing
  window-resize path of zoom), so no new C.
- **`mac-drive.sh` is bash + osascript; Quartz via JXA** (`scripts/mac-drive.js`,
  `osascript -l JavaScript`, `ObjC.import('CoreGraphics')`): the system Python has no `Quartz`
  module, AppleScript cannot right-click or drag, and `CGWindowListCopyWindowInfo` gives the
  window id that `screencapture -l` needs.
- **Chords through Quartz, held 60 ms.** First attempt used System Events
  `keystroke "b" using {control down}`: the app received B without Ctrl, because
  `ideil_gui_poll` reads modifiers as key state (`IsKeyDown`) at frame time and the whole
  chord happens between two frames. `key` with modifiers (and every named key) posts modifier
  down, key down/up, modifier up as `CGEvent`s with flags, holding the modifiers ~60 ms. Verified:
  Ctrl-B then hides the sidebar.
- **Geometry file** `$TMPDIR/ideil-gui-geometry-<pid>.txt`: `cellW cellH cols rows dpi renderW
  renderH` (pixels, dpi in percent); the extra `dpi renderW renderH` let `mac-drive.sh cell`
  find the content area under the title bar exactly instead of assuming a title-bar height.
- **`gui-smoke.sh` runs `tests/gui/qa_smoke.txt` through `gui-drive.sh`.** The smoke script
  also clicks the file tree twice (opening `gui.log` as a second tab and going back), so the shot
  shows a tab bar with the lifted tab box; with one file there is no tab bar.

## Evidence (agent-run end-to-end check, 2026-10-25)

1. `bash scripts/gui-drive.sh tests/gui/qa_smoke.txt tests/fixtures/ok.lean` → exit 0, shots
   `/tmp/ideil-gui-drive/qa_smoke_palette.png` and `/tmp/ideil-gui-drive/qa_smoke.png` (copies:
   `/tmp/qa0-drive-palette.png`, `/tmp/qa0-drive.png`), 2240 × 1600. Read with the Read tool:
   `qa_smoke.png` shows the sidebar's right line, the infoview's left line, the tab bar with
   `ok.lean*` in a rounded lifted box with the blue accent on top and `gui.log` inactive, the line
   under the tab bar split around it, the yellow bar cursor after `constructor`, line 9
   `-- typed in the GUI: α`, the goals in the infoview. The palette shot shows the F1 box over the
   editor.
2. Real app: `bash scripts/bundle-app.sh --test` (PASS), then
   `open -n --env IDEIL_RECOVERY=off --env IDEIL_RECENT=off -a dist/IDEIL.app /tmp/qa0-proj/ok.lean`
   (`/tmp/qa0-proj` holds `ok.lean` and `other.lean`), `mac-drive.sh activate`,
   `mac-drive.sh window` → `14511 164 98 1120 832`, `mac-drive.sh cell 5 2` → `208 180` (the
   `other.lean` row of the file tree), `mac-drive.sh click 208 180`,
   `mac-drive.sh shot /tmp/qa0-click.png`. Read: the window (title bar `other.lean — IDEIL`)
   with tabs `ok.lean` and `other.lean` (active, lifted), the editor showing `def other := 42`,
   status `other.lean [2/2]`: the clicked file is open. A follow-up `mac-drive.sh drag` across
   `def ot` (cells 31,1 → 40,1) selected that text and the infoview auto-showed its expected type
   (`/tmp/qa0-drag.png`).
3. `mac-menu-check.sh` on `dist/IDEIL.app`: FAIL as expected before U3; the bundled process has
   **no menu bar at all** (System Events: 0 menu bars), while the unbundled
   `.lake/build/bin/ideil-gui` has GLFW's `Apple / ideil-gui / Window`.

## Observed while testing (for QA-A)

- With the dev binary, after Ctrl-B hid the sidebar (no infoview, one tab) a vertical line stayed
  at the sidebar's old right edge (`/tmp/qa0-dev-hold.png`). Not investigated (QA-0 does not
  touch rendering); `Render.plan` does emit `decoClear` when the decorations change, so the
  stale line may come from elsewhere. Worth a repro script.
- Modifier chords faster than a frame lose their modifier (see above); a user typing very fast
  Cmd-chords might see the same.
