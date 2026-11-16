# WP3-F1: fix pass for QA pass 1 (QA6-101..122)

The bugs are in `docs/qa/BUGS.md` ("Round 3: QA pass 1"); the found-by pass is
`docs/qa/round4/PASS-1.md`. Tests: `LeanTests/MenuTerminalRegressions.lean` (run by `ideil-gui-test`),
`LeanTests/Unit.lean` (Vt resize, throughput, pty fds, pty busy, context menu), scenario
`62_terminal_resize_scroll`. Verified by hand in the real GUI with `scripts/mac-drive.sh`
(real Quartz input) on `ideil-gui` and on `dist/IDEIL.app`.

## Menu key equivalents (QA6-101, QA6-105, QA6-106)

The suspected cause (structural `Mods` equality after T1 added `Mods.cmd`) was not it: the
reducer's quit prompt matches `.ctrl 'q'` whatever the modifiers, and `KeyMap` never compares
`cmd`. A trace of the events reaching the reducer showed the real path: AppKit fires a menu item
on its key equivalent before GLFW sees the key, also in the command menus whose delegate answers
NO to `menuHasKeyEquivalent:…` (U3 assumed that delegate keeps the keys for GLFW; it does not).
So Cmd-Q arrived as `AppMsg.command .quit`, and `State.menuCommand` closes every mode first,
which restarted the quit prompt every time; Cmd-P after Cmd-K arrived as `command .quickOpen`
and `menuCommand` dropped the pending chord.

Fix: `-fire:` marks an item fired by a key-down event (bit 16 of the queued id), and
`IdeilGui.Menu.eventOf` turns such an id back into the key the item shows
(`KeyMap.guiBindingFor`: Ctrl and, on macOS, Cmd held for a `Ctrl-` label). The reducer then sees
exactly what GLFW would have delivered: the quit and close prompts, a pending chord, the
terminal's Cmd pass-through and the find bar all behave as with the key. A mouse choice stays
`AppMsg.command`; `menuCommand` additionally treats Quit during the quit prompt as the
confirmation and Close Tab during the close prompt as "close" (QA-1 also chose Quit twice from
the menu).

QA6-106: while a panel is the key window (the About panel; `NSApp.keyWindow != mainWindow`),
`-fire:` ignores key-equivalent firings, and Cmd-W closes that panel (`performClose:`). Checked
with `mac-drive.sh` on `dist/IDEIL.app`: About open, Cmd-W closes it, the tab count stays `[2/2]`
(no automated test: it needs AppKit).

## Alt-` (QA6-103)

On a US layout Option-` is the grave dead key: the second press composes a backtick, which
GLFW's char callback delivers in the same frame as the key event that toggles the terminal.
`Keys.decodeEvents` drops a backtick character when the same frame has the grave key with Alt.
A dead-key state left pending by an odd number of presses can still compose the next typed
vowel (`è`); clearing AppKit's marked text from C was not attempted.

## Terminal (QA6-104, QA6-107, QA6-108, QA6-118, QA6-121)

- QA6-104: `VtScreen.resize` keeps the main screen's rows with the cursor, as xterm: fewer rows
  push the top rows into scrollback (only as many as needed to keep the cursor row; blank rows
  below the cursor are dropped first), more rows pull rows back from scrollback. The alternate
  screen stays anchored top-left (full-screen programs redraw on SIGWINCH). One T2 unit
  expectation changed (`vt resize keeps the cursor row`); every VT fixture is unchanged.
- QA6-108: the macOS pty holds about 1 KB, so `drainTerminal`'s four reads a tick gave ~50 KB/s.
  It now reads while output flows, waiting up to 1 ms (`Pty.waitReadable`) for the writer to
  refill, for at most 8 ms or 4 MB a tick. `time (yes | head -200000)` in the GUI: 0.24 s (was
  9.7 s); scenario 62 asserts `seq 1 100000` ends within 4 s through the pty harness (it took
  ~1 s); unit: 2.3 MB of `seq` output through `Vt.feed` in about 240 ms (limit 1 s). The emulator
  was not the bottleneck, so `Vt.feed` was left alone.
- QA6-107: `TerminalState.selAnchor?/selHead/selecting`: a left press in the body starts a
  selection, a drag extends it (clamped to the body), the release ends it; a drag that did not
  start in the body (the header resize) is not a selection. Stream selection as in a terminal,
  drawn with the editor's selection background; Copy (Cmd-C, Edit > Copy, the terminal context
  menu) copies it with trailing blanks trimmed and `\n` between rows; Paste in the terminal
  context menu (and Cmd-V) goes through `requestPaste` and the bracketed-paste encoder. A key,
  new output or scrolling clears the selection.
- QA6-118: the pty child closes every descriptor above 2 before `execve` (`getdtablesize`).
- QA6-121: `Pty.busy` (new `ideil_pty_fg`: `tcgetpgrp` on the master differs from the shell's
  pid) is sampled each tick and sent as `AppMsg.ptyBusy` when it changes; Quit asks while a
  command runs (`A command is running in the terminal. Cmd-Q again quits and ends it`), and the
  dirty-files prompt mentions it too. An idle shell does not make Quit ask.

## Smaller fixes

- QA6-109: the key reference (`KeyMap.helpLines gui`) uses `shellKeysFor`: Cmd keys in the GUI.
- QA6-110: `Command.infoviewWider` / `infoviewNarrower` on Ctrl-Alt-Left / Right (Cmd-Alt in the
  GUI), from any pane while the infoview is shown; 2 columns a step (`RunInfoview.widthBy`). U9's
  border drags and command bar are untouched.
- QA6-113: read-only tabs (no engine) get no identifier items in the text menu and no Save in the
  tab menu; the infoview title follows the cursor there (`State.infoState`).
- QA6-114: the status bar's check label (`View.checkShown`): `check: - (unsaved)` while the
  buffer is dirty, `partial` instead of `✓` while the file has an error.
- QA6-115: `identAt` rejects lexer keywords and the engine's semantic keyword tokens (tactics
  such as `constructor`), so the menu offers no symbol actions there.
- QA6-116: `Infoview.Line.indent`: a wrapped goal target continues under its text (after `⊢ `).
- QA6-117: the recent list read from disk drops temporary paths (`$TMPDIR`, `/tmp`,
  `/private/tmp`, `/var/folders`) and files that no longer exist; this session's own opens are
  still listed (scenario 39 runs in a temp dir).
- QA6-119: the active tab's box stops before the `›` overflow marker.
- QA6-122: the wrapped message covers at most half the editor rows (`(text.h + 1) / 2`).

## Left open

- QA6-102: not fixable in IDEIL (the kernel blocks the shell until the user answers the macOS
  prompt). Documented in `docs/MAC-APP.md` ("Privacy prompts and the terminal");
  `bundle-app.sh` takes `IDEIL_SIGN_IDENTITY` (or `CODESIGN_IDENTITY`) for a stable signature.
  No code-signing identity exists on this machine, so the default stays ad hoc.
- QA6-111 (overlays drawn as ASCII boxes), QA6-112 (Light+ pane borders, dark title bar),
  QA6-120 (Ctrl-Cmd-F full screen): see the BUGS.md rows.
