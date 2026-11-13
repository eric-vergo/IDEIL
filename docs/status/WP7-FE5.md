# WP7-FE5 status: one size-aware wheel path; the wheel scrolls the view

Branch `wt-fe5` (worktree `../IDEIL-wt-fe5`), cut from `c58ac5ea`; main `bfbf3a99` merged. Model: Opus.
Spec: `docs/PLAN-7.md` §3.1 FE5, decisions 5 and 23. Decision file: `docs/decisions/WP7-FE5-wheel.md`.

## What changed

- `c/ideil_gui_mbtn.c`: the scroll callback queues every event with its own offsets (128 places; a full
  queue adds to its last entry); `ideil_gui_drain_wheel` emits one word per axis per event, the second of a
  two-axis event marked (bit 25). `c/ideil_gui_input.c` calls it instead of the frame's sum.
- `IdeilGui/Mouse.lean`: one `Mouse` per OS event (a pair on its larger axis, the other in `Mouse.cross`);
  the size masked to its 16 bits.
- `Ideil/UI/Wheel.lean` (new, pure): VS Code's constants (50 pt a notch, precise deltas at their points,
  Option × 5), the classifier port, `advance` with the remainder carried (units of 1/300 pt) and the theorem
  `advance_total`. `State.update` feeds each event to the classifier once; `State.wheelRows` (in
  `Reduce.lean`) is the one entry every consumer uses.
- `c/ideil_gui_wheelinj.c` (new C, test hook): `wheel` lines of `IDEIL_GUI_INJECT` through
  `_glfwInputScroll`, GLFW's own scroll input.
- `IdeilGui/FrameTrace.lean`: `wrem` is the carried remainder in points. `scripts/trace-stats.py`: travel,
  posted / delivered, travel per step. `docs/qa/round8/feel-baseline/run.sh`: scenarios `wheel-notch`,
  `wheel-burst`, `wheel-precise`, `wheel-trackpad`.
- Horizontal editor wheel bounded by FE4's `State.maxScrollCol` (FE4's hand-back), not `hscrollBy`'s own
  widest-line bound.

## Every wheel consumer, converted

| Surface | Where | Rows of | Selection |
|---|---|---|---|
| editor, vertical, both groups (text, diff, Markdown preview, settings files) | `Reduce.lean` `mouseIn` | the cell height | caret stays |
| editor, horizontal wheel and Shift-wheel | `Reduce.lean` `wheelCols` | the cell width; max `maxScrollCol` | caret stays |
| the other editor group | `RunSplit.lean` (focuses it, then the editor arm) | the cell height | caret stays |
| infoview | `Reduce.lean` → `scrollPaneBy .infoview` | the cell height | `sel` untouched (as before) |
| build panel output | `Reduce.lean` → `scrollPaneBy .panel` | the cell height | — |
| panel lists: Problems, References, Search results, Audit, Sorries | `RunPanel.lean`, `PanelState.scrollList` | 22 pt | **selection stays** (was moved) |
| Explorer tree | `RunTree.lean` | 22 pt | — |
| OUTLINE section | `RunMouse.lean` `outlineMouse` | 22 pt | — |
| terminal scrollback; keys in the alternate screen | `RunTerminal.lean` | the cell height; Option not multiplied (question 3) | — |
| scratchpad | `RunScratch.lean` | the cell height | — |
| Welcome page | `RunWorkspace.lean`, `State.welcomeTop?` | 24 pt | **selection stays** (was moved) |
| quick pick and every picker | `RunPick.lean`, `QuickPickState.scrollBy` | 22 pt | **selection stays** (was pulled into view) |
| completion popup | `RunNav.lean` `popupMouse` | the cell height (terminal: 1 a notch) | **selection stays** (was pulled into view) |
| hover box | `RunNav.lean` `popupMouse` | the cell height (terminal: 1 a notch) | — |
| context menus | `RunMenu.lean`, `ContextMenu.scrollBy` | 24 pt (terminal: 1 a notch) | **selection stays** (was pulled into view) |
| key reference | `RunDialog.lean` `helpMouse` | 22 pt | — |
| theme editor slot list | `ThemeEditor.lean` | 22 pt | caret (slot) stays (as before) |
| theme editor colour picker (a spinner) | `ThemeEditor.lean` | one value step per 50 pt | — |
| image tab (zoom) | `RunImage.lean` | one zoom step per 50 pt | — |
| tab strip | `RunMouse.lean` `tabStripMouse` | points (terminal: one tab a notch) | active tab kept (as before) |
| web tab | `Reduce.lean`: the reducer leaves its text area alone (the page scrolls natively) | — | — |

`RunSplit.wheelPts` (the strip's own guess at precise deltas) and `State.wheelLines` / `hwheelCols` are gone.

## Before / after (hidden instances, `docs/qa/round8/wheel/`, big5k, 18-point rows, load 4–16)

Before = main `c58ac5ea` with only the injection hook added (a scratch worktree, not committed); after = this
branch. `posted` = GLFW scroll callbacks (`fwh`); `delivered` = wheel events the reducer got; travel = the
change of `scrollLine` × 18 pt plus the change of the remainder.

| Scenario | | posted | delivered | travel pt | pt per step | frames/s while scrolling |
|---|---|---|---|---|---|---|
| `wheel` (scripted: 40 + 5 − 5 notches) | before | — | 50 | 2,160 | 43.2 (net 40: 54 a notch) | 28.0 |
| | after | — | 50 | 2,000 | 40.0 (net 40: 50 a notch) | 28.1 |
| `wheel-notch` (40 notches 30 ms apart) | before | 40 | 40 | 2,160 | 54.0 | 21.9 |
| | after | 40 | 40 | 2,000 | **50.0** | 25.5 |
| `wheel-burst` (4 × 5 notches in one frame) | before | 20 | **4** | 216 | **10.8** | (4 frames) |
| | after | 20 | 20 | 1,000 | **50.0** | (4 frames) |
| `wheel-precise` (100 × 1 pt, 8 ms apart) | before | 100 | 100 | 5,400 | 540 (a GLFW step = 0.1) | 57.0 |
| | after | 100 | 100 | 100 | **10.0** (= 1 pt a point) | 56.1 (all frames) |
| `wheel-trackpad` (72 deltas, 180.7 pt) | before | 72 | 72 | 3,888 | 215 | 54.5 |
| | after | 72 | 72 | 180.7 | **10.0** | 54.9 (all frames) |

Offsets were monotone in every run. Frames per second stay at the 60 Hz pace (FE6 lifts it); with whole-row
scrolling a precise stream changes `scrollLine` only every 18 points, so "frames whose `sl` changed" is not a
rate any more there (the column then gives all frames drawn while the stream ran).

## Verification

- `LeanTests/Wheel.lean` (39 checks in `ideil-gui-test`): the helper's tables (single notches, five and ten
  in a frame, a hundred 0.1-step events, a trackpad swipe with its momentum tail, Option, a reversal in
  terminal rows, the small-event rule, 40 bookkeeping cases), the classifier (notches, an accelerated wheel,
  trackpad streams, both axes, the known misreading pinned), the C words and their points, and the consumers (14 runs
  where N notches travel N × 50 pt in the surface's rows plus the remainder and the selection is unchanged,
  plus Shift-wheel, the horizontal clamp, Welcome and the web tab).
- Existing checks updated where the behaviour changed on purpose: `P1PickMouse` (the pick's selection
  stays), `F3Round4` (the menu's selection stays), `M1Dialogs` (completion selection; the horizontal bound is
  `maxScrollCol`), `V5Polish` (the distance helper replaces `wheelPts`). `ResizeScroll` (QA10-FE101's test)
  passes unchanged.
- `ideil-gui-test` 3192 passed, 0 failed; `ideil-test` 1073 passed, 0 failed.
- GUI scripts touching the wheel, hidden instances, `bash scripts/gui-smoke.sh <out> --flow F`: quickpick,
  image, theme, dialogs, targets, v5_tabs, v5_pages, t1b_v5, welcome, menus, scratchpad, outline_external,
  d1_help, split, v7_tree, v5_popups — all exit 0.
- Goldens: no golden script uses the wheel (`tests/gui/golden*_mouse.txt`); none regenerated.
- Pty scenarios: the terminal UI keeps three rows a notch exactly (one row for menus, popups; four columns
  sideways), so the scenarios' vertical wheel steps are unchanged; one horizontal expectation changed
  (`92_dialogs_mouse`: nothing overflows, so nothing scrolls sideways — the `maxScrollCol` bound).

## Questions for the owner (product-visible; not decided here)

1. **Shift with the wheel.** Today Shift-wheel scrolls the editor sideways (macOS already turns a mouse's
   Shift-wheel into a horizontal event; this arm only sees a trackpad's vertical event with Shift). VS Code on
   macOS ignores Shift (`!isMacintosh && shiftKey`). Options: (a) keep IDEiL's Shift-wheel sideways
   (current); (b) as VS Code on the Mac: Shift does nothing extra.
2. **Trackpad speed.** Precise deltas scroll their own points (the plan's rule). VS Code's units suggest
   1.25 pixels per trackpad pixel (Chromium's `deltaY / 40` at 50 per unit; inferred, not measured — FE3's
   synthetic events are notches). Options: (a) 1 pt per point (current); (b) 1.25, once FE3 or the owner's
   hand confirms VS Code's figure; (c) a setting.
3. **Option in the terminal.** VS Code's terminal multiplies by `terminal.integrated.fastScrollSensitivity`
   (5) with Option; IDEiL's terminal does not multiply (as before). Options: (a) as VS Code: × 5; (b) leave
   Option alone in the terminal (current); (c) pass Option-wheel to the shell's program in the alternate
   screen.
4. **A wheel over the other editor group** focuses it, then scrolls it (as before). VS Code scrolls it
   without moving the focus. Options: (a) keep; (b) scroll without focusing.
5. **Image tabs.** The wheel zooms (one step per notch's worth); VS Code's image preview scrolls with the
   wheel and zooms with Cmd / pinch. Options: (a) keep zoom; (b) as VS Code.
6. **Setting names** for the scroll constants (none added): VS Code has `editor.mouseWheelScrollSensitivity`,
   `editor.fastScrollSensitivity`, `workbench.list.smoothScrolling`. Add them now or with FE13's smooth
   scrolling.

## The web-tab finding

Wheel events over a web tab go to the WKWebView natively: AppKit routes them to the view under the pointer,
the page scrolls itself, what it leaves is swallowed by its host view (`c/ideil_gui_webview3.m`); IDEiL's
wheel path never sees them (except in the overlay holes and the toolbar, where the reducer now leaves the
page alone). IDEiL does not intercept or re-post them. But it **delays and batches them**: the event is only
peeked by the idle wait, a whole GL frame is drawn and the 60 Hz wait passes before the poll dispatches it
(QA10-FE504, open, for FE6). Nothing in TR3's files needs a change for this. The trace cannot show it from a
hidden instance (no real scroll reaches a WKWebView there); the hand check below measures it.

## The owner's hand checks (only real hands can confirm)

- **Mouse wheel and trackpad in the editor**: `IDEIL_GUI_TRACE=1 open -n IDEiL.app --args <file>` is not
  isolated; instead, from a checkout: `source scripts/home-isolate.sh && IDEIL_GUI_TRACE=1
  .lake/build/bin/ideil-gui tests/fixtures/big5k.lean 2> /tmp/wheel.log`, scroll with the mouse (single
  notches, a fast spin), then the trackpad (a slow drag, a fling), quit, and run
  `python3 -I scripts/trace-stats.py /tmp/wheel.log`: `travel_per_step` near 50 for the mouse part and 12.5 for
  the trackpad part (1.25 points a point since FU1), `posted` = `delivered`; and by feel: no missed notches, no jumps at the end of a fling.
- **Web tabs**: the same run, open Help ▸ Documentation, scroll a page with the trackpad: the log should show
  no `fwh` lines while the pointer is over the page, and `ftc` frames with `ni=0` at about 60 a second — the
  pump of QA10-FE504.

## Not verified

- AppKit's routing and GLFW's `scrollWheel:` reading of a real `NSEvent` (the hook starts after it; the 0.1
  factor was read from the disassembly of Homebrew raylib 6.2).
- What a real Apple trackpad's deltas look like (integers? multiples of 10 points in a fast swipe?) and so
  how often the classifier is wrong in practice; real mice that deliver fractional line deltas.
- VS Code's trackpad distance (question 2); M2's 120 Hz rows (FE6).
- FE2's M2 distance gate is not switched on: FE2 (`scripts/parity.sh`) is not merged yet; the stub checks of
  `LeanTests/Wheel.lean` carry M2's distance rows ("five notches in a frame = 5 × 50 pt", "a hundred 0.1-step
  events = 10 steps").

## Step log

| Step | Commit | What |
|---|---|---|
| 1 | `1f70c619` | Wheel module, per-event C queue, consumers converted (committed after the power loss) |
| 2 | `a8ac892d` | decoder pairs, C injection through `_glfwInputScroll` |
| 3 | `f7c8ec24` | units of 1/300 pt, `wrem`, tests follow |
| 4 | `ebc1ce1c` | `LeanTests/Wheel.lean`; the classifier deviation; decode masks the size |
| 5 | `fee290d9`…`094c205d` | trace scenarios and before/after traces; ledgers; manual; style and API pages; main `bfbf3a99` merged (lakefile, PURITY: both sides kept) |
| 6 | (this and the commits before) | decision, status, BUGS rows; pty scenario `92_dialogs_mouse`: its lines all fit the view, so with the `maxScrollCol` bound Shift-wheel and the horizontal wheel no longer scroll it (the expectation changed, the comment says why); `qa.sh --quick` PASS |

## Acceptance

Gate for this round: build, own tests and trace scenarios, `bash scripts/qa.sh --quick` with main merged:
**QA PASS (quick, 123 s)** on this branch with main `bfbf3a99` merged (build `--wfail`, unit, gui-test,
pty, style, doc-check, api, docs, feature-coverage, purity and the rest all ok).
Not run (the round's batch at the end): `bash scripts/accept.sh` (engine suite, docs bundle, the full GUI
smoke and regression with goldens, bundle test, menu check, idle CPU, crash dumps, home guard), the pty stress
test.
