# IDEIL.app: the GUI as a macOS application

`bash scripts/bundle-app.sh [--test] [--dmg] [--install]` builds `dist/IDEIL.app` from the
WP-14 raylib editor (`lake exe ideil-gui`). `--test` opens it twice on a copy of
`tests/fixtures/ok.lean` (as a document and with arguments) and checks that each run drew a
canvas; `--dmg` adds `dist/IDEIL-<version>-arm64.dmg`; `--install` copies the app to
`/Applications`. `scripts/mac-smoke.sh` runs the `--test` variant as one of its steps.

## What is inside

| Path | Origin |
|---|---|
| `Contents/MacOS/IDEIL` | `mac/launcher.m` (99 lines, Objective-C; listed in `docs/PURITY.md`) |
| `Contents/MacOS/ideil-gui` | `lake build ideil-gui`, with its raylib reference rewritten to the bundled copy |
| `Contents/Frameworks/libraylib.620.dylib` | Homebrew's raylib 6.2 (its other dependencies are system frameworks) |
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
apply (`open --env NAME=value ...` passes them through). Its stderr goes to
`$TMPDIR/ideil-stderr-<pid>.log` as in the terminal.

## Limits

- One file per window, and one window per process: a second document starts a second copy
  (`open -n`). There is no File menu; keys are the terminal's (Cmd acts as Ctrl,
  `docs/decisions/WP-14-loop-and-canvas.md`).
- The dialog path (no document) was exercised by hand only; `--test` covers the document and
  argument paths.
- `ideil-gui` is 173 MB because the Lean toolchain's runtime, elaborator and kernel are linked
  in statically. Stripping was not attempted.
- Apple Silicon only (`LSArchitecturePriority`), as is the rest of the Mac build.
