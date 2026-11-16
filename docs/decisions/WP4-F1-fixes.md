# WP4-F1: fix pass for QA-1 of round 4 (QA7-101..116)

Fix agent F-1, on `69c4596` (QA-1's `docs/qa/round5/PASS-1.md`, `docs/qa/BUGS.md` section
"Round 4: QA pass 1"). Rule: no behaviour change beyond the filed rows; every fix has a
regression check (`LeanTests/PathPromptRegressions.lean`, run by `ideil-gui-test`; `tests/pty/test_f1r4.py`).

## QA7-101 (P1): `open -a` into a running instance, and the freeze

**Reproduced** on a `/tmp` copy with this branch's `dist/IDEIL.app`: launched on a fixture,
`open -a dist/IDEIL.app /tmp/f1/fx/sorry.lean`, then `sample`.

**Root cause of the freeze** (not a lost wake-up): after launch, GLFW (inside raylib's
`InitWindow`) replaces NSApp's delegate with its own `GLFWApplicationDelegate`, which has no
`application:openFile(s):`/`openURLs:`. The open-documents Apple Event (`odoc`) that LaunchServices
sends to the running process therefore took AppKit's default path: `NSDocumentController
openDocumentWithContentsOfURL:` → fails (IDEIL has no `NSDocument` class) →
`-[NSDocumentController presentError:]` → `-[NSAlert runModal]`. Apple Events are dispatched from
inside `nextEventMatchingMask:`, and the main thread was inside one: the idle peek
(`c/ideil_gui_idle.m`, F-2) that `ideil_gui_on_main` had handed it. So the modal alert's run loop
ran *inside the idle job*; the job never returned, the Lean thread waited in
`ideil_gui_on_main`'s `pthread_cond_wait` forever, no frame was drawn, GLFW never polled, and the
window ignored clicks, keys, Cmd-Q and the menu (the alert is app-modal; it was not visible on
QA's screen). The sample matches QA's exactly, one level deeper:
`__ideil_gui_idle_block_invoke → nextEventMatchingMask → … → _dispatch_main_queue_drain →
NSDocumentController _finishBatchedOpeningAndPresentErrors: → presentError: → NSAlert runModal →
_doModalLoop:peek: → nextEventMatchingMask → mach_msg`.

**Fix** (`c/ideil_gui_open.m`, 36 → 82 lines): `ideil_gui_open_poll`, called by
`IdeilGui.readInput` every frame through the new `Backend.pollOpen`, installs on its first call
(after `InitWindow`, so after NSApplication's own handler) an `IdeilDocs` object as the
`kAEOpenDocuments` handler of `NSAppleEventManager`. That one handler covers what the delegate
methods `application:openFile:`, `openFiles:` and `openURLs:` would see (they are all this
event). It only appends the file URLs' paths to an array under `@synchronized`; the poll drains
it. Lean: `openPathsOf` (`IdeilGui/Loop.lean`) keeps the existing paths with an `isDir` flag
and, with no folder open and no folder among them, puts the first file's project
(`Tree.rootOfDir`) first, as the native Open File panel does (W2); the event is
`Event.app (.openPaths ps)` (new `AppMsg.openPaths`), and `State.openPaths` applies it in order:
a folder is `setWorkspace`, a file `openPath`. The cold-launch path
(`c/ideil_gui_cocoa.m`, `IdeilLaunch`) is unchanged.

**Belt for the "pending job wakes the idle wait" request**: `ideil_gui_on_main` (`c/ideil_gui_main.c`,
70 → 73) now calls `ideil_gui_wake()` (`c/ideil_gui_idle.m`, 30 → 35) when it finds the main
thread busy with another job: it posts an `NSEventTypeApplicationDefined` event (`postEvent:` is
documented thread-safe) so a running peek returns at once instead of after its ≤ 100 ms timeout.
Today the Lean thread is the only caller, so this never fires in practice; it does **not** and
cannot help against a modal loop nested in a job (that was the real freeze), which is why the
fix is owning the Apple Event.

**Verified** (real app, `open -n` with the F-1 env): 20 `open -a` events into one running
instance (8 different files, 2 folders, repeated twice): every file became the active tab
(window title checked after each), each folder became the workspace; `sample` afterwards shows
no `runModal`; the window kept answering. Shot `docs/qa/round5/shots/f1_open_a_folder.png`
(`open -a … /tmp/f1/fx/split` → `Workspace: split`, the earlier files as tabs). Stub:
`F1 QA7-101 stub pollOpen → openPaths …` (a real folder, a file, a missing path through one
`step`), reducer and `openPathsOf` checks.

## QA7-102 (P2): keys after the native open panel

`ideil_gui_pick_path` now remembers the key (else main, else first) window *before* the panel,
and after `runModal` orders the panel out, re-activates the app, `makeKeyAndOrderFront:` that
window and makes its content view (GLFW's view) first responder. Before, it sent
`makeKeyAndOrderFront:` to `NSApp.mainWindow`, which is nil while the panel is still closing.
Verified in the real app: no-argument launch, Welcome `Open Folder…` (Enter), Cmd-Shift-G,
`/tmp/rok4`, Enter, Enter (Open), then two `Down`: the cursor moved Ln 1 → Ln 3 with no click
(`docs/qa/round5/shots/f1_after_panel_keys.png`; System Events `focused` = true). No stub check
is possible (Cocoa only); the Lean side did not change.

## QA7-104 (P2): Cmd-\ and Ctrl-\ with real key events — not an IDEIL bug on this Mac

Traced with temporary logging (raw `ideil_gui_poll` words and every `NSEvent` the idle peek saw;
removed again): **the Cmd-\ key-down never reaches IDEIL**. AppKit delivers the Cmd
`FlagsChanged`, then a `ProcessNotification` and nothing else: **1Password 7 (running on this
Mac) owns Cmd-\ as its global "fill" hotkey**, and its overlay then keeps the keyboard, so every
key after it — including QA's next chord, Ctrl-\ — is lost until a click in IDEIL. With the
window holding the keys, Ctrl-\ arrives as `KEY_BACKSLASH | ctrl` → `.ctrl '\'` and splits
(`docs/qa/round5/shots/f1_ctrlbs_split.png`), and Cmd-B (menu key equivalent) and Down work.
No code change; stub regression `F1 QA7-104 …` feeds the raw words `92 | ctrl` and
`92 | ctrl | cmd` through `Keys.decodeEvents` and `update` and checks the split. Users of
1Password keep Ctrl-\ and `View > Split Editor Right`.

## QA7-103 (P2), QA7-105, QA7-113 (P3): the path prompt and workspace roots

- `typedPath` (pure): a query with `//` restarts at the last one (`/private/tmp//tmp/rok` →
  `/tmp/rok`); used on accept and when listing the typed directory (`pathKick`).
- A folder typed in the prompt is no longer opened directly: `acceptTypedPath` emits
  `AppJob.checkPath .folder p`; the shell (`App.lean`) answers `AppMsg.openPaths #[(p, true)]`
  when it is a directory, else `AppMsg.pathMissing p` → `State.pathMissing`: message
  `No such folder: <p>`, the prompt again on the parent with the typed path kept; nothing is
  recorded. File-kind typed paths keep the old behaviour (a new file may be named).
- `setWorkspace "/"` is refused with a message (QA7-105): no switch, not a recent project
  (covers the native panel too).
- `pathPicked .file` with no folder open emits `checkPath .file p`; the shell answers
  `openPaths #[(rootOfDir parent, true), (p, false)]` (QA7-113: the TUI prompt now does what the
  native panel did). `openPaths` calls `setWorkspace`/`openPath` directly, so a refused root
  cannot loop.
- `Tree.isTempPath` counts the temporary directory itself (`/tmp`, `/private/tmp`, `$TMPDIR`), so
  a launch in `/tmp` is no longer recorded (QA7-113's `tmp  /private/tmp` row).

## P3s

- **106**: `Session.loadFrom` moves an unreadable / other-version file aside to `<file>.bad`
  and keeps the reason (`Session.ignoreReason`: `version 7 (this IDEIL reads version 1)`,
  `unreadable (no version line)`); `takeIgnored` hands it once to the launch message or, for a
  workspace switch, `AppMsg.sessionIgnored` → `session file ignored: <reason> (kept as <f>.bad)`.
  The next save writes a fresh file; the bad one stays for the user.
- **107**: root cause: the GUI calls `initialState … 0 0`, whose final `ensureVisible` ran with a
  one-cell view and scrolled the restored cursor's column (and line) to the edge; the GUI's later
  `ensureVisible` only ever scrolls further. `initialState` skips it when `cols = 0`; the GUI
  makes the cursor visible at its real size (restored `scrollLine` now survives too).
- **108**: `MarkdownLex.isAutolink`: `<scheme:…>` (2+ letter scheme, no spaces) and `<a@b.c>`
  lex as `Inline.link url url` (the preview shows the link, the highlighter colours it as a
  link) instead of HTML.
- **109**: `ThemeEditorState.specAtOpen?` is the theme when the picker opened; when the picker
  closes with every style equal to it but the name differs (`(edited)` added by a live preview),
  the name comes back and the message says `<slot>: unchanged`; the stale `pick a colour (…)`
  message is cleared on every close.
- **110**: `Picker.wheel`: wheel up raises R/G/B and the hue (a spinner); the grid keeps the
  list's convention (wheel up: the row above). W5's two checks follow the new direction.
- **111**: `Chrome.statusRightParts` and `statusLangPart` give nothing for non-text tabs
  (Welcome, image, Color Theme, Markdown preview, diff).
- **112**: `QuickPick.drawItem`: a `keys  tag` detail that does not fit keeps its tag; when
  even `recently used` does not fit, `recent`.
- **114**: `Layout.autoInfoWidth`: the widest infoview from the preference down to the default
  40 that `infoAutoFits`; the auto-show uses it (and stores it as the width), none → no
  auto-show as before.
- **115**: **not reproduced**: the stub check replays QA's case (split from the menu, a press and
  release in the left group of a 140-column GUI state): status name and `guiTitle` follow in the
  same update. QA saw it once; the run also had 1Password's Cmd-\ overlay up (QA7-104), which
  may have swallowed the press.
- **116**: `EngineBridge.anyEngineTab` (any text tab in either group with an engine language,
  writable, loaded); `pollNoEngine` shuts the engine down (an op, so never under a running one)
  when no tab needs it; a Lean tab later creates a new one (`switchOp` with no engine).
- **W1 open issue**: with no folder open the sidebar's first row is an accent `[Open Folder…]`;
  a left press on it asks for the folder dialog (the path prompt in the terminal), starting in
  the directory IDEIL was started in.

## Deviations

- QA7-104 has no code change (see above); QA7-115 not reproduced.
- 112 adds the `recent` fallback (the tag alone did not fit `Search: Find in Files…` at 80
  columns).
- 114 stores the narrower width in the layout preference (it is what the user sees; a drag
  widens it again).

## Open issues

- Apple Events other than open-documents (print) still take AppKit's default path.
- The `[Open Folder…]` row has no pointing-hand cursor in the GUI.
