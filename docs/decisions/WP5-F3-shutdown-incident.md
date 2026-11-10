# WP5-F3: the shutdown of 2026-11-10 16:28 (incident)

## What happened

At 16:28:28 EST the Mac shut down (orderly; Eric restarted it at 16:59). `/tmp` was wiped.

## Evidence (unified log, `log show`)

- 16:27:28.689 `IDEIL[21702]` (the F-3 test instance, `/tmp/ideil-f3/dist/IDEIL.app`, launched
  16:26:36): `(AppKit) perform action for menu item`, `(AppKit) sendAction:` on the main thread.
- 16:27:28.715 `IDEIL[21702:8467f3]` (a second thread of the same process):
  `AESendMessage(aevt,rsdn {aevt,rsdn target='psn '[loginwindow] …}` — `kAEShowShutdownDialog`.
- 16:27:28.734 `loginwindow[403]`: `handleAppleEvent … pid: 21702 … Received a kAEShowShutdownDialog`,
  `startLogout … logoutType:3 - Shutdown … showConfirmation:1, countDownTime:60`.
- 16:28:28.782 `loginwindow`: `countDownToLogout time expired, doing default action` → shutdown.
  (The confirmation dialog sat unanswered for its 60 s; nothing pressed it.)
- `shutdown_stall_2026-11-10-162838_M2studio.shutdownStall` (`spindump -i`) only shows the processes
  during the shutdown itself; nothing about the cause.

What the F-3 agent was doing at 16:27:28: `q.sh quit` — `mac-drive.sh key q cmd`, i.e. Cmd-down, Q
down/up, Cmd-up posted through the **global HID event tap** (`CGEventPost(kCGHIDEventTap, …)`) by
`scripts/mac-drive.js`, the same helper all QA passes used for Cmd-Q. The instance quit (gone
1.5 s later). The previous commands (16:26:5x) were three left presses at (246, 255), inside the
pinned window, also through the HID tap. No shutdown / sleep / osascript power command was run by
any agent (both transcripts).

## Analysis

- The shutdown request came from the IDEIL process itself (loginwindow names pid 21702), 26 ms after
  a menu item's action ran in it. IDEIL's code sends no Apple Event anywhere (`grep` of `c/`, `mac/`,
  `Ideil*/`: only the `kAEOpenDocuments` *handler*); `rsdn` is what AppKit sends for the Apple menu's
  "Shut Down…" (and for the power key).
- The log line `perform action for menu item` is AppKit's menu-tracking / item-performing path. In
  the reproduction below, the same Cmd-Q delivered to the app (CGEventPostToPid) logs `sendAction:`
  plus `Donating invocation type KeyboardShortcut for … ke='Command-Q', action: fire:` and **no**
  `perform action for menu item`, and no Apple Event. So at 16:27:28 the item performed was very
  likely not (only) IDEIL's Quit by its key equivalent.
- Reproduction (17:21, `IDEIL_AEGUARD_LOG` + an `AESendMessage` interposer that logs every Apple
  Event with a backtrace and refuses all of them, `DYLD_INSERT_LIBRARIES`, loaded — checked with
  `vmmap`): the raw `ideil-gui` on `/tmp/rok5`, Cmd-Q posted to its pid: it quit, **no Apple Event
  at all**. A second run with three taps (to the pid) then Cmd-Q: none either. The global-tap path
  was not repeated (Eric's constraint below), so the incident's exact input was not replayed.

**Finding (confidence):** high — the shutdown dialog was requested from inside IDEIL by AppKit,
right after a menu item was performed during a synthetic Cmd-Q posted through the global HID tap.
Medium — the synthetic HID input (global tap: it is processed as hardware input by the window server,
modifier state included, and can reach the Apple menu, which lives in the frontmost app) is what
selected the Apple menu's Shut Down… item. Low — the precise mechanism (which event / state turned
Cmd-Q into that item) is **not established**; it could not be replayed safely.

Hence the global HID tap is not used again (Eric's rule: when the cause is not established with good
confidence, no global-tap synthetic input at all).

## The guard (built into the tools; `docs/QA-GUI.md` "Safety")

- `scripts/mac-drive.js` / `mac-drive.sh`: every key and pointer event is posted **to the pinned
  pid** (`CGEventPostToPid`), never to the HID tap (`IDEIL_DRIVE_POST=hid` exists only as an
  explicit, still-guarded override nobody uses); refused (exit 3, nothing posted) when the pid is
  not frontmost, a pointer point is not on one of its windows, a key code is off the allow-list
  (no power / eject / media / brightness / globe codes; no system-defined events exist in the
  helper at all), Ctrl+Option+Cmd together, Cmd-Q with Shift / Option / Ctrl, Cmd-Option-Esc,
  Cmd-Tab, Cmd-Space, Ctrl-Space, Ctrl-arrows; text is typed as Unicode key events to the pid (no
  System Events `keystroke`); `activate` by pid only; `menu` refuses the Apple menu and any power /
  session item. `mac-drive.sh selftest` prints the events the helpers would post (dry run) and checks
  the refusals.
- Pointer input to IDEIL's GL view: CGEventPostToPid does not reach it (AppKit routes posted mouse
  events by window and they are dropped), so real mouse checks use **in-process** events:
  `IDEIL_GUI_INJECT=<file>` + `mac-drive.sh itap` (`c/ideil_gui_inject.m`: NSEvents posted into the
  app's own queue, AppKit's and GLFW's real path; they cannot leave the process). AX presses
  (`AXPress`) only on elements of the pinned pid.
- A further layer for test launches (optional): the `AESendMessage` interposer used in the
  reproduction refuses every Apple Event of a test instance.

## Slip during the investigation

At 17:29 a tap-check run started although `mkdir /tmp/ideil-gui.lock` had failed (V7 held it; the
command chained the run after the failed `mkdir` with `;`), and its `rmdir` then removed V7's lock;
the lock was recreated at 17:30:10 while V7's suites were still running. Since then the run is
always behind `until mkdir /tmp/ideil-gui.lock …; do sleep 20; done`.
