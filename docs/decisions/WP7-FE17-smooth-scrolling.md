# WP7-FE17: the last scrolling surfaces, the panel's height as VS Code, smooth scrolling

Spec: the task brief (no block in `docs/PLAN-7.md`); the owner's decisions 83 ("Build it, off by default": one
smooth-scrolling setting as VS Code's `editor.smoothScrolling`, superseding decision 48 for this one setting) and 85
("Match VS Code in both"). Status: `docs/status/WP7-FE17.md`. Models: `docs/decisions/WP7-FE13b-vscode-scrolling.md`
(the observations before this one), `WP7-FE13-pane-scroll.md`, `WP7-FE12-pixel-scroll.md`, `WP7-FE6-pacing.md`.

## 1. What VS Code does with `editor.smoothScrolling` on (observed)

The pinned copy (VS Code 1.145.3, `tests/parity/vscode/`), session `smoothobs` (`tests/parity/vscode/metrics.mjs`),
three runs on 2026-11-13 under the harness's fence and guard (`vscode-guard: clean`), window 1440 × 900 points,
`editor.smoothScrolling` and `workbench.list.smoothScrolling` on, big5k.lean. The scroll position was read every
animation frame (120 Hz) from the CSS `top` of the editor's `.lines-content` and the Explorer's `.monaco-list-rows`.
Raw record: `docs/qa/round8/fe17-vscode/smoothobs-run1.json` (per case: the frames, each frame's position, its share
of the travel and the cubic ease-out at the same time beside it).

| # | Input | Eased? | Observed | Case |
|---|---|---|---|---|
| 1 | one wheel notch (50 px) down | **yes** | 16 frames from the frame before the first change to the last (133 ms: 125 ms and the frame the notch arrived in); the positions 10, 17, 24, 29, 34, 38, 41, 43, 46, 47, 48, 49, 49, 49, 49, 50: **the cubic ease-out**, `1 - (1 - t/125)³` of the way at time `t`, cut to whole pixels | `notch` |
| 2 | one notch up | yes | the same shares of the travel per frame; the last pixel is reached ~30 ms early because the position is cut toward zero (`\|0`: 0.4 px is 0) | `notchUp` |
| 3 | a second notch 60 ms into the first | yes | the view does not jump: from where it is it eases to the old target plus 50 over a fresh 125 ms (200 ms in all) | `twoNotches60` |
| 4 | three notches 30 ms apart | yes | each restarts the ease toward the sum (150 px), 167-208 ms in all | `threeNotches30` |
| 5 | a notch down, then one up 60 ms later | yes | the second aims back at the start; the view returns there without overshoot | `reverse` |
| 6 | Page Down | **yes** | 125 ms, the same curve | `pageDown` |
| 7 | Cmd-Down (to the end of a 5,000-line file, 89,349 px) | **yes** | 125 ms: the first third of the time covers about 0.75 of a view (582 px of the 777 px view), then the view jumps to 0.75 of a view before the target and eases there: VS Code's composed ease for more than 2.5 views | `cmdDown` |
| 8 | Go to Line (Ctrl-G, a line number, Enter) | **yes** | the preview while typing already eases; the Enter eases the rest | `goToLine` |
| 9 | a press on the scroll bar's track | **no** | one frame | `scrollbarTrack` |
| 10 | a notch over the Explorer (`workbench.list.smoothScrolling`) | yes | the same 125 ms curve | `treeNotch` |
| 11 | a trackpad's precise deltas | not observable | the harness's CDP wheel events are always classified as a mouse wheel, fractional deltas too (`trackpadFling`, `trackpadSmall`: every event moved 50 px and eased), so a trackpad cannot be produced; VS Code's source eases only when `MouseWheelClassifier.isPhysicalMouseWheel()` (`scrollableElement.ts`, `_onMouseWheel`), and the owner's decision 83 says trackpad scrolling is not eased | — |

## 2. What IDEiL does

| Input | With `smoothScrolling` on (pixel chrome only) | Where |
|---|---|---|
| a mouse-wheel notch over the focused editor | the target is the target of an ease in progress (or the position) plus the notch; the view eases there from where it is drawn over 125 ms on VS Code's curve, whole points | `RunSmooth.wheelNotch`, `SmoothScroll.Ease` |
| a notch over another surface that scrolls by points (the other editor group, the infoview, the build output, the panel's lists, the Explorer, Welcome, the quick pick, the completion list, the hover, the Library page) | the notch's points are posted frame by frame through the surface's own wheel arm (`Mouse.easedPt`), so the surface keeps its clamp and rows; a notch during the run adds to what is left of it; a posted frame that moves nothing ends the run (the surface's end) | `RunSmooth.advanceEases` |
| Page Up / Page Down, a caret moved off the view, Go to Line and its preview, a search hit, any key or command that scrolls the focused editor | the key is handled at the target of an ease in progress (VS Code's future position); the view eases from where it is drawn to the new position | `RunSmooth.keyEase` |
| a trackpad's precise deltas, a press on the scroll bar, a thumb drag, a press, a resize, the terminal, the menus | at once (not eased); something other than the ease that moves the editor ends its ease | — |
| the frames | the shell's tick advances the eases; while one runs every refresh is drawn through the frame pacing (`docs/status/WP7-FE6.md`); once it is over nothing more is drawn and the loop idles | `App/Loop.lean`, `IdeilGui/Loop.lean` |
| the setting off | every event goes straight to the reducer: every frame is what it was (goldens, digests, the M2 rows); switching it off during an ease ends the ease at its target | `RunSmooth.smoothStep` |

The setting is `smoothScrolling` in the UI config (`~/.config/ideil/config`, where IDEiL's other switches are),
off unless switched on; the palette command **View: Toggle Smooth Scrolling** (app only) switches it and the change is
saved.

## 3. The bottom panel's height (decision 85)

VS Code sets the panel's default size to a third of the workbench's height when the layout is made, and the grid keeps
that size while the window changes (FE13b's observation 6). FE13b made IDEiL's automatic height follow the window at
every layout. Now the third is taken once, at the first layout with a window geometry (`State.panelAutoPt`, set by
`syncPanePts`), and kept; a window too small for it gives way as the split view does, and that size is kept too. A
height set by dragging (`panelRows`, `panelPt`) and the sizes stored in sessions and the config are unchanged; the
automatic height is not saved.

## 4. Every scrolling surface of the GUI and its mode

| Surface | Mode | VS Code | Since |
|---|---|---|---|
| the editor (text, diff, Markdown preview), both groups | points | pixels | FE12, FE13 |
| the infoview | points | pixels (a web page) | FE13 |
| the Explorer tree | points | pixels | FE13 |
| the panel's lists: Problems, Search, References, Sorries, Audit | points | pixels | FE13 |
| **the build output** | **points** | pixels (the Output view) | FE17 |
| the quick pick and every picker | points | pixels | FE13 |
| the completion list | points | pixels | FE13b |
| the hover | points | pixels | FE13 |
| the Welcome page | points (as one page) | pixels | FE13, FE13b |
| **the Library page** | **points (as one page, Welcome's pattern)** | pixels (the extension list) | FE17 |
| the tab strip | points | pixels | FE5 |
| the terminal | lines | lines | — |
| context menus | rows (they fit; nothing to scroll in VS Code) | rows | — |
| the OUTLINE section | rows of 22 points | pixels | not converted (outside this package) |
| the key reference | rows of 22 points | pixels (the Keyboard Shortcuts editor) | not converted (outside this package) |
| the scratchpad | rows | — (no counterpart) | — |
| an image tab | zoom steps (decision 48) | zoom | — |
| the theme designer's lists and its colour picker | rows, value steps | — | the theme packages' |

So every list and pane of the GUI except the terminal, the menus, the scratchpad, the OUTLINE section and the key
reference scrolls by points. The last two are not in this package's scope; they are named for the overseer.

## 5. Choices between real alternatives

1. **The other surfaces' eases re-post the notch's points through the surface's own wheel arm** (`Mouse.easedPt`)
   instead of a position setter per surface. Each surface has its own position shape (a first row and the points of
   it, over rows of different heights) and its own clamp; posting whole points frame by frame reuses all of it, and
   the sum of the posted points is the notch's distance exactly (no drift). The cost: a run reaching the end of its
   list cannot know its target in advance, so a posted frame that moves nothing ends it.
2. **The focused editor eases by its position** (an `EditorRun` with a start and a target in hundredths of a point),
   because its keys need VS Code's future position: a key during an ease is handled at the target and the new ease
   starts from where the view is drawn.
3. **The build output is drawn by its tile moved up by part of a line** (the panel tile's `dy`, the line after the
   body in the canvas row under the panel, `Screen.extra`), the editor's and the infoview's path, rather than drawn by
   ops: at rest it is drawn as before, so no golden moves.

## 6. Defaults taken, pending the owner's review

1. **Keys in the lists are not eased** (only the wheel): VS Code's list reveals a focused row at once.
2. **A key or a command that scrolls the editor is eased whatever it is** (an arrow at the edge, a search hit, typing at
   the bottom), as VS Code's cursor reveals with `ScrollType.Smooth`.
3. **The build output at rest shows whole lines** (no line cut by the panel's bottom at rest, unlike VS Code's Output
   view, observation 1c of FE13b), so that no golden moves; scrolled by part of a line it shows the line after in part.
4. **Answers from the engine that jump** (Go to Definition's answer) are not eased: they arrive as messages, not keys.
5. **The setting's palette name** is View: Toggle Smooth Scrolling (VS Code has the setting in its Settings editor only).

## References

The duration, the curve, the composition and the combine rule are ported (logic, not text) from Code-OSS
`src/vs/base/common/scrollable.ts` and `src/vs/base/browser/ui/scrollbar/scrollableElement.ts`, MIT licence
(`docs/THIRD-PARTY.md`, "VS Code layout and scrolling logic (ported)").
