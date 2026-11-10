# QA-3 findings (round 5, QA8-3xx): real input over the rebuilt GUI and the whole app

Build `c72a60b` (`wt-qa3` = main), bundle `/tmp/qa3/dist/IDEIL.app` (`bundle-app.sh --out`, not installed). Real
mouse / keyboard through `scripts/mac-drive.sh` behind `/tmp/qa3/bin/q.sh` (input refused unless the pinned instance is
frontmost) plus `/tmp/qa3/bin/x.js` (press without motion, press duration, trackpad-like pixel wheel with phases and
momentum, slow drags, the window under a point); the terminal `ideil` through the pty harness. All GUI input under
`/tmp/ideil-gui.lock` (≈ 50 min of the pass went to waiting for the other slot's suites). Steps, expectations and
captures: `PASS-3.md`; bug rows `docs/qa/BUGS.md` "Round 5: QA-3"; committed captures `qa3/`.

## Counts

| | run | pass | fail | partial | blocked | not tested |
|---|---|---|---|---|---|---|
| A chrome by mouse (title, activity bar, press without motion, caret, side bar, tabs, editor, panel / sashes / status) | 62 | 47 | 12 | 1 | 0 | 0 |
| B window behaviour | 13 | 9 | 4 | 0 | 0 | 2 |
| C side by side with VS Code | 7 rows | — | — | — | — | — |
| D journeys (7) | 32 | 25 | 3 | 2 | 2 | 0 |
| E robustness (30 min, 1 758 actions) | 7 | 7 | 0 | 0 | 0 | 0 |
| F performance | 11 | 7 | 2 | 1 | 0 | 0 |
| **total** | **125** | **95** | **21** | **4** | **2** | **2** |

20 findings: 1 × P1, 4 × P2, 9 × P3, 6 × P4. No crash, no hang, no data loss, no orphan process; nothing written under
`~/.config/ideil` or `~/Library/Caches/ideil` (see "Clean-up" in `PASS-3.md`).

## Findings, by priority

| ID | P | one line | fix hint |
|---|---|---|---|
| QA8-301 | P1 | Rokicki and Noperthedron no longer elaborate: `unknown module prefix 'Mathlib'` on every import, `dependencies not downloaded … («verso-slides»)`; Build (F7) exits 0 and Ctrl-R does not help. Regression of F-12 `875a953` | `Setup.manifestPackageDirs` must use the unescaped package name (`«verso-slides»` → `verso-slides`, Lake's directory); add a fixture with a guillemet name |
| QA8-309 | P2 | Default (unified) title bar: the traffic lights do nothing — close, minimise, full screen (`IDEIL_TITLEBAR=native` works; the menu items and Cmd-M work). The first thing a hands-on review hits | `c/ideil_gui_titlebar.m`'s mouse-down monitor turns every press in the title row that is not an IDEIL control into a window drag: let presses on the standard window buttons (the 80-point inset) through |
| QA8-302 | P2 | Short presses are lost (down→up < ≈ 30 ms: 8 ms 0 of 8, 30 ms 7 of 8, 120 ms 8 of 8) — trackpad tap-to-click territory; the suites never see it because `mac-drive.sh click` moves the pointer first | latch press / release edges from GLFW's button callback (or the NSEvent stream) instead of sampling the button state per frame |
| QA8-311 | P2 | A tall panel (maximised or its sash dragged up) cuts the Explorer tree to the editor's height (4 rows, blank below) and removes the Outline section | size the side bar's rows from its own card, not from the editor's cell rows |
| QA8-303 | P3 | The first press on an inactive window only activates it (tab, tree row, title button, editor caret, status item); VS Code acts on it | `acceptsFirstMouse:` YES on the GL view (and the web host) |
| QA8-305 | P3 | A press on the right half of a character puts the caret before it (every zoom −5…+8, two sizes; no drift otherwise) | round the editor press to the nearest cell boundary |
| QA8-307 | P3 | Terminal `ideil`: Ctrl-T says `No symbols` on a file whose header fails (the GUI lists the scanner's symbols) | keep the syntactic outline when the engine's answer is empty after a header error |
| QA8-308 | P3 | Live window resize stretches the last frame (squashed text, the traffic lights over the tabs, giant text while growing) until the drag pauses; no black frames | render during the live-resize run loop (draw from the resize notification) |
| QA8-310 | P3 | At the minimum window (423 × 323) the panel's refresh icon covers the `Terminal` pill, the back arrow touches the command centre, a tab label runs under the split icon | lay the actions out first, clip / overflow the pills, a minimum gap for the command centre |
| QA8-313 | P3 | A press on a file in the Explorer moves the keyboard focus to the editor (F2 then renames a Lean symbol, typed text lands in the file) | keep the tree focused on a single press; focus the editor on Enter / double press |
| QA8-315 | P3 | Intermittent: one web tab followed no link presses (focus events only), docked and detached; a new tab in the same instance worked; not reproduced twice | log WebKit's navigation decisions per tab to catch the state |
| QA8-317 | P3 | Session restore drops the editor groups and the window size | save each tab's group and the window frame |
| QA8-318 | P3 | 35–66 % CPU in the GUI while the Lean worker elaborates a 50k-line file, with no input (JSON parsing, `Chrome.enclosingSymbols` per frame) | compute the breadcrumbs' symbols per cursor / outline change; coalesce progress notifications |
| QA8-304 | P4 | The gear opens the ≡ title menu at the top-left, 800 points from the gear | anchor a (short) Manage menu at the gear |
| QA8-306 | P4 | Quick open lists git-ignored build output (8 `_out/…` hits for `PartialSums`) | skip `.gitignore`d paths (at least `_out/`, `.lake/`) |
| QA8-312 | P4 | Cmd-Up / Cmd-Down move one line (macOS: top / bottom of the file) | bind them to the file start / end |
| QA8-314 | P4 | Tooling: the targets file is rewritten in place (readers see it half written); a scrolled tab's rectangle reaches under the side bar | write + rename; clip `tab:` rectangles to the strip |
| QA8-316 | P4 | A failed Git: Commit… (conflicted repo) leaves the file staged | commit without a prior `git add`, or unstage on failure |
| QA8-319 | P4 | Parity gaps: no Cmd-J panel toggle; tab menu without Close to the Right / All / Saved; find without whole-word / regex; Explorer Delete is permanent; split opens `untitled-1.lean`; closing the last tab opens `untitled.lean`; two editor groups at most and the second split button joins them | as listed |
| QA8-320 | P4 | Build: a clang deprecation warning in `c/ideil_gui_webview4.m:33` passes `--wfail` | `NSURLErrorFailingURLErrorKey` |

## Visual (outside V4 / V5's accepted rows and V6's surfaces)

| # | S | what | crop |
|---|---|---|---|
| V-1 | S2 | live resize shows the old frame stretched (QA8-308) | `qa3/qa3_resize_stretched_shrink.png`, `qa3/qa3_resize_stretched_grow.png` |
| V-2 | S2 | minimum window: the panel actions over the pills, the back arrow against the command centre, a tab label under the split icon (QA8-310) | `qa3/qa3_min_window_overlaps.png` |
| V-3 | S2 | panel maximised: the side bar's tree cut and blank below (QA8-311) | `qa3/qa3_panel_max_tree_cut_zoom.png` |
| V-4 | S3 | the forward arrow bright (and hover-pilled) with nothing to go forward to; a stale hover pill on → after the window moved under a still pointer | `qa3/qa3_title_nav_arrows.png`, `qa3/qa3_fullscreen_via_menu.png` |
| V-5 | S3 | quick open rows show `Review/Basic.lean` (path first) where VS Code shows `Basic.lean` + a dim `Review` | `a11_title_centre` (`/tmp/qa3/shots`) |
| V-6 | S3 | the gear's menu at the top-left (QA8-304) | `qa3/qa3_gear_menu_top_left.png` |
| V-7 | S3 | the side bar's minimum is 112 pt (labels cut to four letters); VS Code's is 170 | `P04_side_min` (`/tmp/qa3/shots`) |

## Press without motion and the first click

- **Press without motion** (pointer placed, the layout changed by keyboard, a press with no motion event): handled on
  the widget actually under the pointer — tree row → editor caret, `Build` pill → `Terminal` pill after the side bar
  hid — **when the press lasts long enough**. The presses that looked "lost without motion" were short ones: the real
  issue is press duration (QA8-302), independent of motion: 8 ms presses fail every time, 30 ms ones now and then,
  120 ms ones never; a 1-point motion 30 ms before rescues a 30 ms press.
- **First click on an inactive window**: activates only, on all five controls tried (QA8-303). VS Code's first click
  activates and acts.

## Journeys (timings)

| journey | result | timings |
|---|---|---|
| 1 first launch → Welcome → Rokicki → engine → infoview → fix → build | blocked at "the engine" by QA8-301 | first frame 1.0 s; Open Folder… → workspace 7.7 s (typing incl.); F7 exit 0 in 6.8 s |
| 2 blueprint beside the code | pass, one intermittent dead tab (QA8-315) | Open → `done` 199 ms; `open in editor` < 1 s; save → check 3 ms → rebuild 69.3 s → in-place reload; Reveal, Ready to Prove |
| 3 external engine (4.34.1, apostrophe path) | pass (TUI; GUI by QA-1) | diagnostic ≈ 8 s after typing |
| 4 search → replace → diff → commit | pass (no stage / unstage UI by design; QA8-316) | Replace in Files: 7 matches in 5 files with a confirmation |
| 5 scratchpad | pass | `#eval` / `#check` ≈ 1 s each |
| 6 session restore | partial (QA8-317) | tabs + panel back; groups and window size lost |
| 7 terminal `ideil` (tabs, palette, outline, blueprint, viewer + jump back, 256 / truecolor) | pass except QA8-301 / QA8-307 | viewer `open in editor` → TUI at Ln 98 in 0.84 s; the viewer exits with the TUI |

## Robustness and performance

1 758 random actions in 30 minutes (presses, typing, zoom bursts, resizes, palettes, drags between targets, pixel wheel
bursts, builds, engine restarts, tab closes): no crash, no hang (every slow probe sampled: main thread idle), RSS 281 →
332 MB, idle CPU after the storm 1.3 %, the same two children before and after, no `lake` left. First frame 0.93 s
warm, 1.0 s fresh; 50k-line file: first frame 1.06 s, outline 1.65 s; keystroke → pixels within one 124 ms capture
interval after the osascript overhead (coarse); a 40 000 px momentum scroll keeps up but costs ≈ 80 % of a core;
35–66 % CPU while the worker elaborates the 50k file (QA8-318).

## What could not be tested

Mission Control (it shows and routes keys across the whole desktop, VS Code's windows included); a second display,
sleep / wake, a real 1x display (not available); tap-to-click from a physical trackpad (only synthetic short presses;
QA8-302 is the inference); a three-way split (IDEIL has two groups); journey 1's broken-proof step (QA8-301);
QA8-315's trigger (not reproduced).

## Readiness for Eric's hands-on review

The rebuilt chrome holds up under real input: every named control works by mouse in the states tried, the pixel layout
follows zoom −5…+8 and window sizes without drift, menus / dialogs / quick picks / the find widget / tabs (32 of them,
trackpad scrolling, drag between groups) / sashes / the status bar behave, the blueprint viewer and the terminal viewer
do their jobs, and 30 minutes of hammering found no crash, hang or leak. **Not ready as is**, for three reasons Eric
will hit within minutes: QA8-301 (his Rokicki project shows import errors everywhere), QA8-309 (the red / yellow /
green buttons do nothing) and QA8-302 (short clicks, e.g. tap-to-click, get lost). All three have small, local fixes (a
name unescape, a pass-through rectangle in the title bar monitor, edge-latched presses). With those and QA8-311 fixed it
is ready for the hands-on review; the P3s can ride along.
