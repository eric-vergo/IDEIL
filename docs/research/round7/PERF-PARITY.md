# Performance parity with VS Code: definition, benchmark, targets and the likely gaps

Research document of round 7, exploration agent C (robustness), 2026-11-12, main `fb090bb9`.
Companion: agent A's [`VSCODE-PARITY.md`](VSCODE-PARITY.md) (what Code-OSS does and what to port;
this file defines and measures *how fast*, and points into IDEiL's own loop for the causes).
**Nothing on the VS Code side was launched, driven or changed in this phase**; its half is design.

## Summary for the owner

- **Parity, defined**: on the same Mac, project, file and window size, IDEiL is within a stated
  tolerance of VS Code + the lean4 extension on ten metrics (§1), measured by one harness that
  drives both apps without physical input and without touching the installed VS Code or its
  profile (a separate, downloaded VS Code in a scratch folder with its own user data and
  extensions folders, driven over the Chrome DevTools protocol; IDEiL through its in-process
  injection).
- **The wheel problem is explained by the code**, not by the device. Each frame, the GUI sums the
  wheel offsets that arrived (`c/ideil_gui_mbtn.c:38`), turns the sum into **one** wheel event
  (`c/ideil_gui_input.c:42`), and the editor scrolls **exactly 3 lines per event whatever its size**
  (`Ideil/UI/Reduce.lean:696`, `wheelLines = 3`; the event's measured `amount` is used only by
  the tab strip). Consequences: two mouse-wheel notches inside one 16.7 ms frame scroll 3 lines,
  not 6 — **clicks are lost**; a trackpad's many small deltas each become 3 lines per frame, so
  speed depends on the frame rate, not the finger, and the momentum phase keeps scrolling 3 lines
  per frame — **jumpy**; and the scroll position is a whole line (`scrollLine : Nat`), so nothing
  in between is ever shown. VS Code scrolls by the event's pixel delta (× sensitivity), sub-line.
- **Outside live resize IDEiL draws at most 60 frames a second**: `SetTargetFPS(60)` in
  `c/ideil_gui.c:17`; F-7 raised only the live-resize path to the display's 120 Hz. On this
  owner's 120 Hz display, scrolling and typing run at half its rate. (Whether VS Code reaches
  120 Hz on this display is to be measured; Chromium's macOS display-link code is in flux.)
- **A keystroke waits an extra frame**: input is read only inside `EndDrawing` (raylib polls
  events there), so a key that arrives while the loop is idle is first polled at the end of the
  frame it woke, and drawn in the frame after; with the 60 Hz cap that is 17–33 ms before the
  swap, plus the compositor. F-7 measured the *work* of a keystroke frame at 3.7–4.1 ms median —
  the latency is the waiting, not the work.
- **Today's numbers** (round 6 R and F-7, this machine): launch to first frame **0.45–0.47 s**
  (bundle); live-resize **115–119 frames/s, 95–99 % one refresh apart**; keystroke frame work
  **3.7 ms** median, p90 16 ms (the 60 fps wait); idle CPU **0.5–1.1 %** of a core; memory **124 →
  277 MB** over a long session; a 40k / 50k-line file elaborating: **5.2–5.4 %** of a core.
  Measured now on a hidden instance: launch (main → first frame) **276 ms**; scripted typing and
  wheel frames **16.8 ms median** (= the 60 fps cap; the work is hidden in the wait).

### Top three recommendations

1. **Fix the wheel**: carry the summed delta in points into the reducer (already in `Mouse.amount`),
   add a pixel scroll offset to the editor and the panes (`scrollPx` beside `scrollLine`), scroll
   by `delta × sensitivity` with VS Code's defaults (`editor.mouseWheelScrollSensitivity` 1,
   `fastScrollSensitivity` 5 with Option; the distance of one notch matched to VS Code's by
   measurement),
   honour the momentum phase, and send one wheel event per OS event instead of one per frame (or
   keep the sum but use its size). Gate: N notches posted in one frame scroll N × the one-notch
   distance; a trackpad trace replayed gives the same total distance at 60 and 120 Hz.
2. **Draw at the display's rate while something moves** (scroll, caret blink excepted): replace
   the fixed `SetTargetFPS(60)` by the display's refresh (`NSScreen.maximumFramesPerSecond`, or a
   `CADisplayLink`/`CVDisplayLink` pacing), keep the idle wait for when nothing changes; and **poll
   input at the start of a frame** (call GLFW's event poll before `readInput`, or dequeue the event
   that woke the idle wait), removing the extra frame of latency. Gate: keystroke-to-swap ≤ 1
   refresh + work (≤ 12 ms at 120 Hz) in the trace.
3. **Build the side-by-side harness** (§2) once, so every later performance claim — ours or
   VS Code's — is a measured row, and add the three cheapest gates (wheel distance, frames per
   second while scrolling, keystroke-to-swap) to `accept.sh`'s locked tail.

## 1. Metrics, methods, today's numbers, targets

"Both apps" means: the same file in the same project (a 1,155-line Mathlib file and the 5,000-line
`tests/fixtures/big5k.lean`), the same window size in points (1440 × 900), the same display,
light and dark theme each once, the machine otherwise idle.

| # | Metric | How on IDEiL | How on VS Code (design) | IDEiL today | VS Code (expected, source) | Target / gate |
|---|---|---|---|---|---|---|
| 1 | **Live-resize frame pacing and layout stability** | in-process drags (`c/ideil_gui_inject3.m`), `IDEIL_GUI_LIVE_LOG=1`, `tests/gui/a4_probe.py` captures | the same window drag posted *into the VS Code process*? Not possible without its cooperation; use ScreenCaptureKit on a **physical** drag by the owner, both apps one after the other, frame-by-frame analysis as F-7 did with the owner's recording | 115–119 frames/s, 95–99 % one refresh (F-7), 0–2 of 20 captures one step behind | Electron relayouts on resize; no figure found | ≥ VS Code's rate and ≤ its stale-frame share; IDEiL's own gate stays (90 / s, 70 %) |
| 2 | **Scroll smoothness** (wheel and trackpad) | inject wheel events with real deltas (`IDEIL_GUI_INJECT` wheel lines with `scrollingDeltaY` and phases; new) and log `frame` + scroll offset | CDP `Input.dispatchMouseEvent {type: mouseWheel, deltaY}` and `Tracing` (frame events), or ScreenCaptureKit at 120 fps and the content's vertical offset per frame | **3 lines per frame-event regardless of delta; ≤ 60 frames/s; line-quantised** (code, §3) | pixel deltas × `editor.mouseWheelScrollSensitivity` (default 1); `editor.smoothScrolling` default off (animation only for wheel notches when on) | distance ∝ delta (± 5 %); no lost notch; frames at display rate while moving; offsets monotone per gesture |
| 3 | **Keystroke-to-paint latency** | `IDEIL_GUI_TRACE` frame lines + a new timestamp of the key's arrival (GLFW callback time) and of the swap; plus a photon measurement (below) | CDP `Input.dispatchKeyEvent` + `Tracing` (`EventDispatch` → `DrawFrame`/`Display`), and the same photon measurement | frame work 3.7–4.1 ms median (F-7); estimated key → swap 17–33 ms at the 60 Hz cap (one extra frame, §3) | one hobby measurement on an M1 Pro / 60 Hz: **62.5 ms** key-to-photon (VS Code 1.68.1, slow-motion video; the author calls it inaccurate) <https://dev.to/lkhrs/measuring-terminal-latency-26m7> | ≤ VS Code's median and p95 in the same photon rig; internal gate key → swap ≤ 1 refresh + work |
| 4 | **Launch time** | `IDEIL_GUI_TRACE` `gui-launch` phases; `open -n` of the bundle to the first frame | `--prof-startup` / "Developer: Startup Performance" (`code --status`), and the ScreenCaptureKit time to the first editor pixels | 0.45–0.47 s bundle (R); 276 ms main → first frame (hidden instance, today) | typically 1–3 s for Electron apps; VS Code reports its own phases | ≤ VS Code (likely already true; measure) |
| 5 | **File-open time** | trace from the open command to the first frame with highlighted text and to the first diagnostics | CDP trace from the open command to the first `DrawFrame` with the tab; diagnostics from the extension's output channel timestamps | not measured separately (the 1,155-line Mathlib file elaborated in 5.35 s through the engine alone, SCALE-TESTING) | — | text ≤ VS Code; diagnostics within 10 % (both are `lean`) |
| 6 | **Large-file handling** | 50k-line and 500k-line files: open, scroll to end, type at the end, find | same | 50k-line elaboration at 5.25–5.40 % of a core (R) | VS Code switches off tokenisation and some features for large files (`editor.largeFileOptimizations`; thresholds 20 MB / 300k lines in Code-OSS's text model, as recalled, not re-checked) | open ≤ 1 s at 500k lines; keystroke work ≤ 8 ms at 500k |
| 7 | **Infoview / web-tab update latency** | from the cursor move to the frame showing the new goal (`expect goals …` with timestamps; new probe) | the lean4 infoview is a webview; CDP on the webview target, `DrawFrame` after the RPC answer | not measured | — | ≤ VS Code (IDEiL's infoview is native) |
| 8 | **Memory** | `ps -o rss` of the GUI, every worker, `lean --server`, web content processes (WKWebView runs out of process: count `com.apple.WebKit.WebContent` children) | the sum over VS Code's helpers (main, renderer, GPU, extension host, the lean4 server) | 124 → 277 MB over 200 opens (R), workers extra | Electron multi-process: hundreds of MB before any extension (to measure) | ≤ VS Code's sum with the same files open |
| 9 | **Idle CPU** | `accept.sh` idle-cpu: CPU ms over 10 s | the same over all helpers | 0.5–1.1 % of a core (R) | — | ≤ VS Code; and ≤ 1 % absolute |
| 10 | **Typing under elaboration load** | SCALE-TESTING §2 design (QoS) | same file, same load | engine only: goal 3.5 s idle, 4.9 s next to 24 default-QoS processes, 3.8 s if they are background | — | keystroke p95 unchanged by a concurrent build |

### The photon rig (both apps, metrics 1–3)

The only fair end-to-end latency is input → pixels on screen. Without physical input or a
global event tap:

- **IDEiL**: the key is posted into its own queue (`IDEIL_GUI_INJECT`, the in-process path
  through AppKit and GLFW, as the round-6 checks do), with the posting time logged.
- **VS Code**: the key is dispatched over CDP (`--remote-debugging-port` of a scratch instance),
  which enters Chromium below the OS; to equalise, IDEiL's injection should likewise be the app
  level, and both are compared as "app input → photons" (the OS's HID path is the same for both
  and not measured).
- **Capture**: a small ScreenCaptureKit tool (a research harness, not product code) streaming the
  window at the display's rate with each frame's presentation timestamp; the frame where the
  typed glyph's pixels first appear (a fixed cell, a known colour) gives the latency. QuickTime's
  recorder is limited to 60 fps (F-7 found this), so it cannot be the tool at 120 Hz.
- **Run**: one locked session (`scripts/gui-lock.sh`), both windows visible, foreground for at
  most a few minutes, by the owner's leave; or on a second Mac user session.

### How to run VS Code without touching the owner's

1. Download the VS Code `darwin-arm64` zip of a pinned version into a scratch folder (≈ 150 MB;
   not on the hotspot) — a second copy of the app, never `/Applications/Visual Studio
   Code.app`.
2. Launch it with `--user-data-dir <scratch>/data --extensions-dir <scratch>/ext
   --disable-workspace-trust --skip-welcome --remote-debugging-port=<p>` and a scratch `HOME`
   (`scripts/home-isolate.sh`), so nothing is read from or written to the owner's profile; check
   `~/Library/Application Support/Code` before and after (a home-guard row, as for IDEiL).
3. Install the lean4 extension from a downloaded `.vsix` of a pinned version into `<scratch>/ext`
   (`code --extensions-dir … --install-extension file.vsix`).
4. Drive it with CDP (a Python or Node script with no global input) or with VS Code's own smoke
   test driver (`test/automation` of the Code-OSS repository, Playwright over Electron).
5. Crash dumps: VS Code's own Crashpad writes into the scratch user-data folder; the scratch
   instance must also run under `scripts/crashpad_off.py` so nothing reaches the owner's
   `~/Library/Application Support/Code/Crashpad`.

## 2. Today's IDEiL numbers, measured now

A hidden background instance of this worktree's `ideil-gui` (`scripts/gui-drive.sh`,
`IDEIL_GUI_TRACE=1 IDEIL_CHROME=on IDEIL_GUI_SCALE=1`) on `tests/fixtures/big5k.lean`: 40 typed
characters 60 ms apart at the end of the file, then 40 wheel steps 30 ms apart.

| Measure | Value |
|---|---|
| main → first frame (`gui-launch` phases) | 276 ms (window 167 ms, open 0, first frame 105 ms after open) |
| frames logged | 495 |
| Lean-side frame time (`frame <µs>`, includes `EndDrawing`'s wait) | median 16.78 ms, p90 16.86 ms, max 32.2 ms |

This confirms the 60 fps cap (every frame waits to 16.7 ms) but hides the work; F-7's real-app
trace (frame work 3.7 ms) is the better work figure. A background instance is off-screen, so it
says nothing about the compositor.

## 3. The likely causes of the largest gaps (from the code)

### 3.1 The wheel ("jumpy, misses clicks")

| Step | Code | Effect |
|---|---|---|
| GLFW's scroll callback is chained and its offsets **summed per frame** | `c/ideil_gui_mbtn.c:38` `on_scroll`: `g_wx += dx; g_wy += dy` | n events → one sum |
| one wheel event per direction per frame, size in hundredths of a step (≤ 655) | `c/ideil_gui_input.c:40-45` | the frame's gesture is one event |
| the editor scrolls **3 lines per event**, the size unused | `Ideil/UI/Reduce.lean:696` (`wheelLines`, :601); likewise the tree, quick pick, panels, outline (`RunMouse.lean:301` uses a literal 3) | lost notches; speed tied to frame rate |
| the size is used only by the pixel tab strip | `Ideil/UI/RunSplit.lean:46` `wheelPts` | proves the data is there |
| the scroll position is a whole line | `State.scrollLine : Nat`, `setScrollLine` | no smooth motion; each step a 3-line jump |
| at most 60 frames a second outside live resize | `c/ideil_gui.c:17` | on 120 Hz, half the steps |
| GLFW gives `scrollingDeltaY × 0.1` for precise (trackpad) deltas and the raw value for a mouse; no phase (began / changed / momentum / ended) reaches Lean | GLFW's Cocoa backend (`scrollWheel:`), unchanged | the momentum tail cannot be treated as such |

VS Code's behaviour to match (agent A has the port): the editor's scrollable element takes the
wheel event's pixel deltas, multiplies by `mouseWheelScrollSensitivity` (and
`fastScrollSensitivity` with Alt), scrolls by pixels, and animates only if `smoothScrolling` is on.

### 3.2 Frame rate and the extra frame of input latency

- `SetTargetFPS(60)` makes `EndDrawing` sleep to 16.7 ms per frame. F-7's live frames end in
  `ideil_gui_present_only` without the wait, which is why live resize reaches 120 Hz and nothing
  else does.
- raylib polls window events inside `EndDrawing` (`PollInputEvents`), and the idle wait only
  *peeks* the event that woke it (`c/ideil_gui_idle.m`, `dequeue:NO`). So the frame after a wake
  still reads the previous poll's input, draws, and polls at its end; the key is handled in the
  next frame. Typing continuously, an event arriving mid-frame likewise waits for the next
  `EndDrawing`. Expected key → swap: 1–2 frames (17–33 ms at 60 Hz). With input polled at the
  start of the frame and a 120 Hz pace: 1 refresh + 4 ms work ≈ 12 ms.
- The display link: a fixed sleep is not phase-locked to the display; a frame can just miss a
  refresh. `CVDisplayLink` (or `CADisplayLink` on macOS 14+) gives vsync-aligned callbacks.

### 3.3 Layout

F-7 fixed the large costs (row copies in `Screen.set`: 14.9 → 1.4 ms; batch buffers: compose 9.4 →
1.6 ms; hand-offs 440 → 10). What remains in a keystroke frame (3.7 ms) is the full re-layout and
cell composition of every pane on every frame (`screenOf`): there is no damage tracking, so a
one-character change re-composes the whole window. At 120 Hz the budget is 8.3 ms, so this still
fits at today's sizes; at 4K / two groups / a web tab it may not (F-7: 7.5 ms whole frame at 2240
× 1115). A dirty-rectangle or per-pane cache is the next step if the gates in §1 fail there.

## Not verified

- Every VS Code figure: none was measured; the 62.5 ms latency is one hobby measurement on other
  hardware; whether VS Code on this display runs at 120 Hz is open.
- The extra-frame latency is from reading the code (raylib's poll inside `EndDrawing`, the peek
  in `ideil_gui_idle.m`), not timed; F-7's trace measures frame work, not arrival-to-swap.
- GLFW's 0.1 scale for precise deltas is from GLFW's Cocoa source as generally documented, not
  re-read for the version raylib bundles here.
- The ScreenCaptureKit rig and the CDP driver were not built; whether ScreenCaptureKit captures an
  off-screen (background-instance) window was not tested.
- `--disable-workspace-trust` and the other VS Code flags are from VS Code's CLI documentation as
  known, not run here.
