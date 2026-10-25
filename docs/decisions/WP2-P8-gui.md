# WP2-P8: GUI layer (shims, HiDPI, zoom, title, close, recovery, launch)

(docs/plan2/editor.md section 8 names this file `WP2-P8-gui-close-and-recovery.md`; the brief
names it `WP2-P8-gui.md`. It covers both.)

## 1. What moved where

| Before | After |
|---|---|
| `c/ideil_gui_main.c`: font loading (`ideil_gui_load_font`, `_font_for`, `_unload_fonts`) | `c/ideil_gui_font.c`, plus `ideil_gui_font_metrics` and `ideil_gui_set_font_size` |
| `c/ideil_gui.c`: `ideil_gui_size`, `ideil_gui_shot`, the `static` globals | `c/ideil_gui_win.c` (owns `g_cw g_ch g_fs g_w g_h g_canvas`), plus `ideil_gui_set_cell` |
| `MAIN(...)` and prototypes repeated per file | `c/ideil_gui.h` (declarations only) |
| `c/ideil_gui_input.c` | `ideil_gui_set_cursor`; mouse in canvas pixels; kind 5 "pointer moved" |
| `c/ideil_gui_main.c` | `ideil_gui_log_stderr` + `drop_empty_log` |
| `IdeilGui/Main.lean`: `demoKeys`, `scripted` | `IdeilGui/Demo.lean` (no raylib, so the stub tests drive the same wrapper) |
| `Main.lean`: `unreadable`, guard call | `Ideil/UI/Launch.lean` `chooseEngine`, called from both mains |

All GUI C files are under 100 lines (84, 68, 61, 66, 33, header 21); `scripts/purity-check.sh`
now also checks `c/*.h`, so `c/ideil_gui.h` and `c/ideil_mem.h` are held to the same rule.
`lakefile.lean`: `ideil_gui_font_o` and `ideil_gui_win_o` in `moreLinkObjs`; a non-default
`lean_lib GuiFeatures` (root `LeanTests.GuiFeatures`) so `ideil-gui-test` can import it.

## 2. HiDPI (measured on this Mac, raylib 6.2)

A probe program with `FLAG_WINDOW_HIGHDPI` on the built-in Retina display reported
`GetScreenWidth/Height` 400x300 (points), `GetRenderWidth/Height` 800x600, `GetWindowScaleDPI`
2.0, and a 800x600 `LoadImageFromScreen`; a render texture of the render size drawn with
`DrawTexturePro` into a destination of `render × (screen/render)` filled the framebuffer
exactly (its bottom-right pixel landed in the framebuffer's bottom-right corner). So screen
drawing coordinates are points, and the design is:

- canvas = render size (physical pixels); cells, font size and cursor are in those pixels;
- `end` scales the canvas by `GetScreenWidth / g_w` onto the window (1:1 physical pixels);
- mouse positions (points) are multiplied by `g_w / GetScreenWidth` in C, so `IdeilGui.Mouse`
  still divides by the cell size;
- `init` opens the window at the requested points, loads the font at `fs × dpi` px, Lean reads
  `ideil_gui_font_metrics` (×100) and calls `ideil_gui_set_cell(cw, ch, cols, rows)`, which
  resizes the window to exactly `cols × rows` cells.

Metrics: cell width = `MeasureTextEx(font, "M", px, 0).x`, cell height = 1.25 × its `.y`,
both rounded up. With SF Mono at 16 pt on Retina this gives 16 x 40 px cells (the canvas of the
140x40 smoke run is 2240x1600; earlier builds drew 10x20 px cells on a 1x canvas that macOS
upscaled). Font atlases are built at the drawn size from 24 px up, at 2x below (sharper small
text on 1x displays).

## 3. Zoom

`KeyMap` binds Ctrl-= / Ctrl-- / Ctrl-0 (GUI only) to `zoomIn/zoomOut/zoomReset`, but no
`Command.run` handler exists and adding one means touching `Ideil/UI/Run.lean`, which P7 is
editing in parallel. So the GUI loop takes these keys *before* the reducer
(`IdeilGui.zoomEvents`, via `KeyMap.lookup`), calls `Platform.setFontSize px` (8..40 pt, step 2,
reset 16; `Shell.fontPx`), and feeds `Event.app (.fontChanged cols rows)` plus `.resize`.
`App.runCmd` also handles `Cmd.io (.setFontSize px)` through the same `Platform` field, so the
missing piece for the palette entries is a three-line handler (`zoomIn => (s, #[.io
(.setFontSize ?)])` needs the current size: either a `State` field or a relative job). Until
then the palette's "View: Zoom In/Out/Reset" says "Not available yet". `.fontChanged` itself
is ignored by the reducer (`RunTree.appMsg`'s `| _`); the resize does the work.

`Keys.decode` now maps Ctrl/Cmd + `/ ] Space` to `.ctrl c` and Ctrl/Cmd + `= - 0` to the
character with `ctrl` (Shift dropped for `=`, so Cmd-+ zooms too). The C side needed no change
for these: `GetKeyPressed` already reported them, the Lean decoder dropped them (the open issue
in WP2-P1-keymap.md).

## 4. Title

The GUI title is `name — IDEIL` / `name • — IDEIL`, computed from the state (`guiTitle`) in
`present` whenever it differs from the last one shown (`Shell.shownTitle`). The reducer's
`Cmd.setTitle` (`IDEIL - name*`, `State.title`) still drives the terminal's OSC 2 title; the
GUI platform drops it, because `State.title` belongs to the shared UI and the pty scenarios.

## 5. Close semantics

`Event.closeRequest` = Ctrl-Q in the reducer (WP2-A): dirty → `confirmQuit` with the prompt,
clean → quit. The scripted backend now presses the close button **once** and confirms with
Ctrl-Q five frames later; `gui-smoke.sh` and `bundle-app.sh --test` exit 0 only if that path
ends the process (a watchdog kills it 20 s later otherwise). Stub checks: dirty close asks,
the next read of the edge-triggered flag does not repeat it, Ctrl-Q confirms.

Not verified by a real click: this session had no Screen Recording / input permission
(`screencapture` failed with "could not create image from display"), so the physical close
button was not pressed. The edge semantics of `WindowShouldClose` are as documented in
WP2-A (GLFW's flag is reset by `PollInputEvents` every frame); a human check is still open.

## 6. Recovery parity

`App.afterTick` sets `Shell.recoverDue := now + recoveryMs` (2000) after a dirty edit;
`syncRecovery` then writes `<file>.ideil-recover` (via `Ideil.Rt.IO.writeFile`) for every
dirty tab with a path and no load error, and removes copies of tabs that are clean again.
`.save` / `.saveAll` remove the copies of the saved tabs; any quit through `Cmd.quit` removes
all copies this shell wrote (the user chose to quit). `IDEIL_RECOVERY=off` disables it. Both
shells run it; the terminal keeps its signal-handler copy (`Raw.setRecovery`) too, and both
write the same bytes. This covers `kill -9` (QA2-07), which no handler sees.

## 7. stderr

`ideil-gui` sends stderr to `$TMPDIR/ideil-gui-stderr-<pid>.log` before Lean starts when
stderr is not a terminal (a Finder launch), and removes the file at exit if it is empty. Run
from a terminal it keeps stderr, so `usage` errors stay visible. `IDEIL_GUI_STDERR=1` keeps
stderr in any case. `bundle-app.sh` points to the new file name.

## 8. Pointer shape

`ideil_gui_mouse` reports a kind-5 event when the pointer moved; `Mouse.pointerOf` gives the
cell; `present` maps it through `Layout.hit` (text/find bar → I-beam, sidebar/infoview border
→ resize-ew, tab bar → pointing hand, else default) and calls `setCursorShape` on change.
