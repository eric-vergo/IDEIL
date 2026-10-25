# IDEIL.app: a Cocoa launcher that execs ideil-gui

## Problem

Asked for "an app" after the night: a double-clickable macOS bundle of the WP-14 GUI.
`ideil-gui` takes its file on the command line and exits with usage otherwise. Finder gives no
arguments and sends the document as an Apple Event (`kAEOpenDocuments`), which GLFW's
application delegate does not implement and which arrives after `main` has already parsed
`argv`. The binary also links Homebrew's raylib by absolute path.

## Options

1. **Handle the Apple Event inside `c/ideil_gui_main.c`.** NSApplication installs its own
   event handlers in `finishLaunching` (inside raylib's `InitWindow`, called late from Lean),
   overriding anything registered earlier, and the file would arrive after `IdeilGui.Main` has
   already decided what to open. Would also push the file past the 100-line shim limit.
2. **A shell-script executable.** Gets no document either (Apple Events, not argv); only a
   file chooser would be possible, and Open With would silently ignore the chosen file.
3. **Chosen: a 99-line Objective-C launcher that `exec()`s `ideil-gui`.** It receives the
   document through `application:openFiles:`, or asks for one, sets `PATH` as
   `scripts/env.sh` does, and replaces itself with `ideil-gui`. Same pid, so LaunchServices
   keeps treating the editor as the app. Arguments bypass Cocoa entirely.

## Other choices

- raylib is copied into `Contents/Frameworks` and the binary relinked with
  `install_name_tool`, then everything is re-signed ad hoc. The app no longer depends on
  Homebrew.
- The Lean toolchain is not bundled (several hundred MB; elan is required for the terminal
  build anyway). The launcher explains how to install it if `~/.elan/bin/lean` is missing.
- `mac/launcher.m` is held to the same under-100-lines rule as the C shims and listed in
  `docs/PURITY.md`; `scripts/purity-check.sh` now checks `mac/*.m` too.
- Verified: `scripts/bundle-app.sh --test` opens the app as a document and with arguments,
  each run drawing its canvas with the engine idle; added to `scripts/mac-smoke.sh`.
