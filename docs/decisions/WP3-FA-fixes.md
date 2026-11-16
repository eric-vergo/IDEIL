# WP3 F-A: fix pass for the QA-A findings (QA6-A01..A14)

Round 3, solo, on top of `d410a77`. Every row of `docs/qa/BUGS.md` "Round 3: QA pass A" is now
**fixed**, each with a regression test; three usability notes from `docs/qa/round4/PASS-A.md`
are done as well. Tests: `LeanTests/MacKeysRegressions.lean` (run by `ideil-gui-test`), unit checks in
`LeanTests/Unit.lean`, `tests/pty/test_fa.py`, scenarios `FA_QA6-A06_*` and `FA_QA6-A13_*`,
`scripts/gui-regress.sh` (scripted app + pixel checks), `tests/gui/mac_qa6_a04_a08.sh` (real
input, run by hand: it needs Accessibility).

## raylib linked statically; GLFW hooks (QA6-A04, QA6-A08)

Both P1s are raylib behaviours with no switch:

- raylib's GLFW char callback appends to a 16-entry queue (`MAX_CHAR_PRESSED_QUEUE`) and drops
  the rest. One `glfwPollEvents` (inside `EndDrawing`) drains every pending Cocoa event, so a
  burst of more than 16 characters within a frame lost the tail before Lean could read any of
  it; calling `PollInputEvents` again (option a) cannot bring them back.
- `SUPPORT_SCREEN_CAPTURE`: `EndDrawing` checks `IsKeyPressed(KEY_F12)` and writes
  `screenshotNNN.png` into the cwd (the opened file's directory for the app). No env var or
  config flag turns it off in the bottled 6.2.

Homebrew's `libraylib.dylib` does not export GLFW's public API (only a few `_glfw*Cocoa`
internals), but `libraylib.a` does. `ideil-gui` now links `libraylib.a` plus the system
frameworks (lakefile; the SDK path from `xcrun --show-sdk-path`, since Lean's bundled clang/lld
has no framework search path). The new `c/ideil_gui_keys.c` (51 lines) installs, right after
`InitWindow`:

- a char callback that keeps every code point in a 64 Ki ring, drained by `ideil_gui_poll`
  instead of `GetCharPressed` (same packing, so `IdeilGui.Keys` is unchanged);
- a key callback chained in front of raylib's: F12 (with any modifiers) never reaches raylib, so
  its capture never fires, and is queued for the editor (go to definition / Shift-F12
  references still work); every other key goes to raylib's callback as before.

Verified with real input (`mac-drive.sh type` of a 64-character string: all of it saved; F12 and
Shift-F12: references panel shown, no PNG). The chdir-to-scratch-dir idea was not needed.
Consequence: `dist/IDEIL.app` has no `Contents/Frameworks/` any more; `scripts/bundle-app.sh`
still handles a dylib-linked build (it then copies the dylib as before).

Not covered: Ctrl/Cmd chords whose modifiers are released within one frame (the GUI reads
modifiers as key state, docs/QA-GUI.md "Gotchas") are unchanged.

## Foreign toolchain → external engine (QA6-A11, QA2-10)

`EngineBridge.guardEngine` (so `kindFor`, the launch message and every tab switch) now checks
`Project.find?` first: a workspace whose `lean-toolchain` differs from IDEIL's uses the external
engine for both `embedded` and `supervised` (the worker is built with IDEIL's toolchain too),
with the message `Project toolchain v4.34.1 differs from IDEIL's v4.35.0: using the external
engine`. The status shows `external ✓ [v4.34.1]` (the external engine runs that toolchain's
`lean` by full path, `Project.createExternal`). The old "use --engine external" warnings in
`createEmbedded`/`createSupervised` stay for direct callers (CLI paths) but are no longer
reached from the editor.

## Keys (QA6-A05, A07, A09)

- Replace: `Ctrl-Alt-F` (GUI only; shown `Cmd-Alt-F` on macOS, which is VS Code's key and is not
  taken by macOS). The find bar's hint and the palette show it first. A real `Ctrl-H` still
  works in the GUI; `Cmd-H` stays macOS's Hide (HIG). U3 keeps this row and builds the menus.
- `KeyMap.macLabel`: the Cmd-for-Ctrl display rule skips keys macOS owns (`Ctrl-H`,
  `Ctrl-Space`, `Ctrl-Tab`), so completion is shown as `Ctrl-Space`.
- F5 (Sidebar: Refresh) binds in every pane, not only the sidebar.

## Badges, paste, decorations, glyphs

- QA6-A06: `onDocSwitched` resets the kernel and check badges (`kernelLabelSent := false`; the
  next poll sends `initialKernelLabel` and `check: -`), and a check answer is tagged with the
  path it checked: one finishing after a switch is dropped. A clean new tab is checked again.
- QA6-A10: two quadratic parts. `Input.Decoder` re-decoded the whole pending `List UInt8` on
  every 4 KB chunk while waiting for `ESC[201~`; it now accumulates an unfinished paste in a
  `ByteArray` and scans only the new bytes. `Buffer.insertText` rebuilt the line array once per
  inserted newline; it now rebuilds it once. 2.1 MB / 40 000 lines: 30 s → 0.36 s end to end
  in the TUI (`test_fa.py`), decode + apply + render 130 ms in the unit check.
- QA6-A12: `Render.plan` with `prev = none` (any full repaint: zoom, Ctrl-B's layout change, a
  lost canvas) always sends `decoClear`; before, only a lost canvas did, so Ctrl-B kept the
  sidebar's line.
- QA6-A03: a changed cell's unchanged left and right neighbours are repainted too (a `●` is
  wider than its cell; its ink stayed in the neighbour).
- QA6-A01: `c/ideil_gui_glyphs.c` (53 lines). A code point no fixed font has is remembered; the
  next frame loads small fonts holding exactly the remembered code points from SFNS (`ₖ`, `ₘ`),
  Arial Unicode (CJK, kana, Hangul), AppleGothic and STIX Two Math, and asks for a full repaint.
  The atlases stay small (only glyphs in use) instead of 20 000+ CJK glyphs reloaded on every
  zoom step. A lone double-width character is drawn across its two cells (run flag bit 3, set
  by `IdeilGui.Raylib` from `charWidth`). Colour emoji stay `?`: `Apple Color Emoji` is an sbix
  `.ttc`, which raylib's stb_truetype loader cannot read (and no monochrome system font has
  U+1F389); `.ttc` fonts in general (Menlo, Hiragino) are skipped for the same reason.

## Messages (QA6-A02, A13, A14)

- `State.shellKey`: prompts name `Cmd-` keys in the macOS GUI (close, quit, changed on disk).
- The quit prompt names the unsaved files: `Unsaved changes in a.lean, b.lean (+2). Ctrl-Q
  again discards, Ctrl-S saves all, Esc cancels`; Ctrl-S there runs Save All and keeps the app
  open (quitting after a failed save would lose data). The two existing tests that matched the
  old text (`07_dirty_quit`, `test_editor.py`) were updated.
- `State.resize` refreshes the "Sidebar needs at least 100 columns (now N)" message: cleared
  once the sidebar fits, else it names the new width. At 40x12 the message wraps onto two rows,
  start first (the reported `    80)` was the stale second row of the old message).

## Usability notes (PASS-A)

- Find reopened on the last query (or the selection) selects it: typing, paste or Backspace
  replaces it, arrows deselect (drawn with the selection colour).
- Completion: Enter on a popup that was not navigated with Up/Down and whose selected item is
  exactly the typed word inserts a newline (VS Code); Tab, or Enter after Up/Down, accepts.
- Comment toggle: already inserts `-- ` at the minimum indent of the lines (PASS-A tested a
  selection that included a column-0 line); no change.

## Deviations

- `Render.plan` now emits `decoClear` on every full repaint, also when the backend has no
  decorations (one cheap C call); the "full frame" stub expectation gained that line.
- `quitPrompt` (a constant) became `State.quitPromptFor`; `closePrompt` and
  `changedOnDiskMessage` take the key name / state.
