# IDEIL.app: the GUI as a macOS application

`bash scripts/bundle-app.sh [--test] [--dmg] [--install]` builds `dist/IDEIL.app` from the
WP-14 raylib editor (`lake exe ideil-gui`). `--test` opens it twice on a copy of
`tests/fixtures/ok.lean` (as a document and with arguments) and checks that each run drew a
canvas; `--dmg` adds `dist/IDEIL-<version>-arm64.dmg`; `--install` copies the app to
`/Applications`. `scripts/mac-smoke.sh` runs the `--test` variant as one of its steps.

The disk image (`--dmg`) is a compressed (UDZO) image of volume `IDEIL` holding only
`IDEIL.app` (no `Applications` link: drag the app to /Applications by hand); it carries the same ad hoc signature and
the same elan requirement as the app (below). Round 2's build: see `docs/NIGHT-REPORT-2.md`
section (e) for the app and dmg sizes.

## What is inside

| Path | Origin |
|---|---|
| `Contents/MacOS/IDEIL` | `mac/launcher.m` (99 lines, Objective-C; listed in `docs/PURITY.md`) |
| `Contents/MacOS/ideil-gui` | `lake build ideil-gui`, with its raylib reference rewritten to the bundled copy |
| `Contents/MacOS/ideil-engine` | `lake build ideil-engine` (WP3-E4b): the worker of the supervised engine, the default (`ideil-engine --serve`; `Engine.Supervised.findWorker` looks next to `ideil-gui` first). Without it the editor falls back to the embedded engine and says so. `bundle-app.sh --test` runs it once (`--engine supervised --goals`), `mac-smoke.sh` checks it is there |
| (no `Contents/Frameworks/`) | raylib 6.2 is linked statically into `ideil-gui` since F-A (Homebrew's `libraylib.a`; its other dependencies are system frameworks) |
| `Contents/Resources/IDEIL.icns` | `mac/IDEIL.icns`, drawn by `scripts/mac-icon.py` |
| `Contents/Info.plist` | `mac/Info.plist` with the version from `Ideil/Core/Version.lean`; declares the `.lean` document type so the app appears under Open With |

The app is signed ad hoc (`CODESIGN_IDENTITY` for a real identity). It runs on the Mac that
built it; on another Mac, Gatekeeper asks for right-click Open the first time, since it is not
notarized.

## What is not inside

The Lean toolchain. The app needs elan at `~/.elan` with Lean 4.35.0 (`elan default
leanprover/lean4:v4.35.0`), exactly as the terminal `ideil` does, and it finds project
toolchains the same way (`docs/decisions/WP-05-lake-subprocess.md`). The embedded engine
imports the toolchain's `.olean` files, the external engine runs its `lean --server`, and the
check badge runs its `con-leche`. If elan is missing the launcher says so in a dialog and
exits. Bundling the toolchain is a few hundred MB more and a later decision.

## How a launch works

Finder starts an application with no arguments and delivers the file to open as an Apple
Event. The Lean `main` and raylib never see such an event, so `Contents/MacOS/IDEIL` is a
tiny Cocoa program:

1. With arguments (`open /Applications/IDEIL.app --args f.lean`, or the executable run from a
   shell, `--engine external f.lean` included) it never starts Cocoa.
2. Otherwise it starts `NSApplication`. An open-document event (`open -a IDEIL f.lean`, Open
   With, a file dropped on the Dock tile) arrives through `application:openFiles:`. If none
   has arrived 0.3 s after launch, a dialog offers Open…, New… (an empty `.lean` file is
   created where you choose) and Quit.
3. It puts the toolchain on `PATH` in the order `scripts/env.sh` uses (the real toolchain
   `bin`, `~/.elan/bin`, Homebrew), changes to the file's directory, and `exec()`s
   `ideil-gui <file>`. Same process id, so the Dock tile, `open -W`, and Force Quit all still
   refer to the editor.

`ideil-gui` then behaves as documented in `IdeilGui/Main.lean`: `IDEIL_ENGINE`,
`IDEIL_KERNEL`, `IDEIL_CHECKER`, `IDEIL_GUI_FONT`, `IDEIL_GUI_SIZE` and the `#eval` guard all
apply (`open --env NAME=value ...` passes them through). When stderr is not a terminal (a
Finder launch) it goes to `$TMPDIR/ideil-gui-stderr-<pid>.log`, removed at exit when nothing
was written (the terminal `ideil` keeps `ideil-stderr-<pid>.log` the same way);
`IDEIL_GUI_STDERR=1` keeps the inherited stderr. Both mains pick the engine with the same
rules (`Ideil/UI/Launch.lean`: the `#eval`/line-count guard message, no engine for a single
unreadable file).

## In the window (round 2: WP2-P6, P8, F1a, F1b)

- **Default layout.** 140x40 cells (`IDEIL_GUI_SIZE=COLSxROWS` overrides), with the file
  tree sidebar on (Cmd-B hides it) rooted at the file's Lake workspace (else its folder). Tabs
  appear once a second file is open (tree click, Cmd-P, go to definition). The infoview opens
  by itself on a document's first goals when the editor keeps 60 columns (F9 toggles it,
  `IDEIL_INFOVIEW_AUTO=off` disables auto-show). The palette (F1 or Cmd-Shift-P) lists every
  command with its GUI keys (`Cmd-…`).

- **HiDPI.** The window is created with `FLAG_WINDOW_HIGHDPI`. The canvas, the cells and the
  mouse coordinates are in physical pixels (`GetRenderWidth/Height`); the font is loaded at
  its point size × the window's DPI scale and the cell size comes from its metrics
  (`MeasureTextEx` of `M`, line height 1.25 em, rounded up). On a Retina display the default
  16 pt font is a 32 px atlas and 140x40 cells are 2240x1600 px in a 1120x800 pt window.
- **Zoom.** Cmd-= (or Cmd-+) / Cmd-- / Cmd-0 change the font by 2 pt between 8 and 40 pt and
  reset it to 16; the grid is recomputed for the same window and everything is repainted.
  The sidebar and infoview keep their pixel widths, so they lose columns with the editor
  (QA5-15).
  The palette entries "View: Zoom In/Out/Reset" still answer "Not available yet" (see
  `docs/decisions/WP2-P8-gui.md`).
- **Title.** `name — IDEIL`, with ` •` after the name while the active tab has unsaved
  changes; it follows tab switches.
- **Closing.** The window's close button is the same as Ctrl-Q: with unsaved changes the
  message line asks first (press Ctrl-Q or close again to quit, Esc to stay).
- **Recovery.** 2 s after the last edit of an unsaved tab, `<file>.ideil-recover` is written
  next to the file (every dirty tab); saving removes it, and so does quitting normally. It
  survives a crash or `kill -9`, and the next open of the file mentions it; the palette
  command "File: Restore from Recovery Copy" loads it into the buffer as one undoable edit (the
  copy itself is left for you to delete). Read-only tabs never get one.
  `IDEIL_RECOVERY=off` turns it off (the terminal shares this, plus its signal handler).
- **Pointer.** An I-beam over text and the find bar, a resize arrow over the sidebar and
  infoview borders, a hand over the tab bar (not yet checked by a human).
- **Mouse.** Click, drag-select, double/triple click, wheel, click on tabs and tree rows,
  Cmd-click (Ctrl-click) for go to definition; resting the pointer 600 ms on an identifier
  shows the hover (F1a, not yet checked by a human).
- **Library sources.** Go to definition into the toolchain, `.lake/packages/…` (Mathlib) or
  anything outside the workspace opens a read-only tab with no engine.
- **Glyphs.** SF Mono first, then Apple Symbols and Arial Unicode for missing glyphs; math
  alphanumerics such as `𝔽` still draw `?`.

## Limits

- One window per process. Files opened from the window become tabs; a second document from
  Finder starts a second copy (`open -n`). There is no File menu; keys are the shared key map
  (Cmd acts as Ctrl, `docs/decisions/WP2-P1-keymap.md`).
- The dialog path (no document) was exercised by hand only; `--test` covers the document and
  argument paths.
- `ideil-gui` is 173 MB because the Lean toolchain's runtime, elaborator and kernel are linked
  in statically. Stripping was not attempted.
- Apple Silicon only (`LSArchitecturePriority`), as is the rest of the Mac build.
