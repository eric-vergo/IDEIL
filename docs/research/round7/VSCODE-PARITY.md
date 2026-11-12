# Feel parity with VS Code: layout, scrolling, render scheduling (round 7 research, agent A)

Written 2026-11-12 for Eric's goal "performance and feel parity (or near parity) with VS Code". It studies the
Code-OSS source (MIT, <https://github.com/microsoft/vscode>), maps each mechanism to IDEiL's code, and proposes what
to port, how and in what order. The measurement side (a benchmark against VS Code) is agent C's `PERF-PARITY.md`;
this document only lists what needs measuring (§8).

**Source pin.** Code-OSS files were fetched from `main` on 2026-11-12 at about 18:18 UTC; `main` was then at
`ba311972d5dbee907ee7398df5f64922d7979b2c`. Line numbers below are from that fetch; permalinks have the form
`https://github.com/microsoft/vscode/blob/ba311972d5dbee907ee7398df5f64922d7979b2c/<path>#L<n>` (the files may have
moved a few lines if a commit landed between the fetch and the SHA lookup). IDEiL references are to `fb090bb9`.
Nothing was run: no GUI, no VS Code; every IDEiL behaviour below is read from the code, and the two diagnoses in §2
and §4 are code-reading diagnoses that a measurement must confirm (§8).

## Summary

| # | observation | cause in IDEiL (from the code) | VS Code's mechanism | port | effort |
|---|---|---|---|---|---|
| 1 | **Editor text shifts left/right during a window resize** | (a) every resize resets the horizontal scroll to 0 and lets `ensureVisible` pick a new one for the caret (`Ideil/UI/State/Layout.lean:244-245`); (b) pane sizes are cells first, points second, and three code paths fall back to cell widths (`sidebarWidthFor`, `layout`'s `sidePt` rule, `fitGrid`'s fallback) | a resize never touches `scrollLeft` (only clamps it); the workbench grid is **not proportional**: the side bar is `LayoutPriority.Low` and keeps its pixel width, the editor part is `High` and absorbs the whole delta | (a) S: keep `scrollCol` on resize; (b) M: a point-first split-view layout ported from `splitview.ts` | S + M |
| 2 | **Wheel scrolling "jumpy / misses clicks"** | the C layer sums a frame's wheel offsets into **one event per direction per frame**, and the editor scrolls **exactly 3 lines per event whatever its size** (`c/ideil_gui_input.c:40-45`, `Ideil/UI/Reduce.lean:601, 692-705`): five notches in one frame scroll 3 lines (missed clicks); a trackpad's tiny momentum delta also scrolls 3 lines, every frame (jumps). GLFW also hides whether a delta is precise (`scrollWheel:` multiplies precise deltas by 0.1) | wheel deltas are kept with their magnitude: a notch is 50 px, a trackpad delta ~1.25 px per pixel; the target accumulates onto the **future** scroll position, integer pixels, no animation by default in the editor (`editor.smoothScrolling` false) | S: scale by `amount` and carry the remainder; M: pixel scroll with a sub-row offset; S: precise/phase flags from `NSEvent` | S → M |
| 3 | general "does nothing most of the time" feel | IDEiL already diffs the cell grid and draws only when something changed; but a scroll repaints the whole editor region, and a resize re-runs `layout` several times (`fitGrid`) | render coalesced into one animation frame for all editors; per view part `shouldRender`; on scroll only newly visible lines are rendered and existing line DOM nodes are reused; a resize recomputes layout info and re-renders lines only when wrapping changed | logic port (scroll-blit of the canvas; layout once per frame) | M |

Ranked port list (§7): **1a** keep the horizontal scroll on resize (S) → **2a** size-aware wheel with remainder
(S) → **2b** precise/momentum flags from `NSEvent` (S) → **1b** point-first split-view layout (M) → **2c** pixel scroll
with sub-row offset (M) → **3** scroll-blit and single-pass layout (M).

## 1. Code-OSS: the workbench layout

### 1.1 `SplitView` (`src/vs/base/browser/ui/splitview/splitview.ts`)

- **`LayoutPriority`** (L28-32): `Normal`, `Low`, `High`. The doc comment on `IView.priority` (L60-67): "The priority
  of the view when the `SplitView.resize` layout algorithm runs. Views with higher priority will be resized first.
  *Only used when `proportionalLayout` is false.*"
- **`IView`** carries `minimumSize`, `maximumSize`, `priority?`, `proportionalLayout?` (per view, default true, L76),
  `pathIndependentLayout?` (L88: an intermediate layout that is immediately superseded may be skipped), `snap?` (L96:
  "snap whenever the user reaches its minimum size or attempts to grow it beyond the minimum size").
- **`Sizing`** (L360-408) for adding a view: `Distribute` (equalise), `Split(index)` (halve a neighbour),
  `Auto(index)`, `Invisible(cachedVisibleSize)` — a hidden view remembers the size it will come back at.
- **`layout(size)`** (L853-892) is the resize entry point:
  - *not proportional* (`this.proportions` undefined): `resize(last, size − previousSize, …, lowPriorityIndexes,
    highPriorityIndexes)` — the whole delta goes through `resize`, which visits **high-priority views first and
    low-priority views last** (L1278-1290: `pushToStart` / `pushToEnd`), each clamped to `[min, max]` (L1320-1336);
  - *proportional*: every view with a saved proportion gets `round(proportion × size / total)` clamped; views without
    one keep their size (L866-889);
  - then `distributeEmptySpace()` (L1345-1373: hand any rounding/clamping remainder to views in the same priority
    order) and `layoutViews()` (L1375: assign offsets in order, lay out sashes).
- `saveProportions()` (L894-898) records `size / contentSize` per view after a user sash drag (`relayout`, L1245),
  so a proportional split view keeps the user's ratios across window sizes.
- **Snap** (L939-977, L1293-1311): during a sash drag past a snap view's minimum the view is hidden (its size cached),
  and dragging back past the limit shows it again.

### 1.2 `Grid` / `GridView` (`src/vs/base/browser/ui/grid/gridview.ts`, `grid.ts`)

A tree of split views with alternating orientation; `proportionalLayout` is an option of the whole grid (default
true, `gridview.ts` L227) passed to every branch's `SplitView` (L440, L455). Serialised form (L157-179):

```ts
interface ISerializedLeafNode   { type: 'leaf';   data: unknown; size: number; visible?: boolean; maximized?: boolean }
interface ISerializedBranchNode { type: 'branch'; data: ISerializedNode[]; size: number; visible?: boolean }
interface ISerializedGridView   { root: ISerializedNode; orientation: Orientation; width: number; height: number }
```

### 1.3 The workbench (`src/vs/workbench/browser/layout.ts` and the parts)

- The workbench grid is created with **`{ proportionalLayout: false }`** (`layout.ts` L1702-1706). So on a window
  resize, priorities decide who absorbs the delta, not proportions.
- Priorities and limits of the parts:

  | part | file | priority | min width | other |
  |---|---|---|---|---|
  | activity bar | `parts/activitybar/activitybarPart.ts` L100-101 | Normal | = max (fixed) | |
  | **side bar** | `parts/sidebar/sidebarPart.ts` L48-54 | **Low** | **170** | `snap: true` |
  | **editor part** | `parts/editor/editorPart.ts` L1189; `parts/editor/editor.ts` L30 | **High** | **220** (`DEFAULT_EDITOR_MIN_DIMENSIONS` 220 × 70) | |
  | panel | `parts/panel/panelPart.ts` L40-43 | Normal (default) | 300 | min height 77 |
  | auxiliary bar (secondary side bar) | `parts/auxiliarybar/auxiliaryBarPart.ts` L54, L80 | **Low** | 170 | |

- **Consequence — the behaviour Eric sees in VS Code:** on a window resize the editor part (High) takes the whole
  width change; the side bar and the secondary side bar (Low) keep their pixel width until the editor is at its 220 px
  minimum; only then do they shrink, down to 170. Since the editor's text starts at `side bar width + gutter`, a
  right-edge drag never moves it.
- **When a resize is laid out:** the window's `resize` event calls `layoutService.layout()` synchronously
  (`src/vs/workbench/browser/window.ts` L285-286; `electron-browser/window.ts` L154); `layout()` (`layout.ts`
  L1780-1798) measures the container and calls `workbenchGrid.layout(width, height)` once. No timer, no second pass.

### 1.4 Layout persistence (`layout.ts` L1748-1770, L2890-2935; `editorPart.ts` L130, L608)

- On `onWillSaveState`, the side bar, panel and auxiliary bar sizes are written in **pixels**, and for a hidden part
  its **cached visible size** (so reopening restores the width): keys `sideBar.size`, `panel.size`,
  `auxiliaryBar.size` — `StorageScope.PROFILE`, `StorageTarget.MACHINE`, default 300.
- Per **workspace** (`StorageScope.WORKSPACE`): visibility (`sideBar.hidden`, `panel.hidden`, `auxiliaryBar.hidden`,
  `editor.hidden`, `statusBar.hidden`, `activityBar.hidden`), positions (`sideBar.position`, `panel.position`),
  `editor.centered`, zen mode, the panel's last non-maximised height / width and maximised flags.
- The editor groups' grid is serialised per workspace under `editorpart.state` (`EditorPart.createState`:
  the `ISerializedGrid` above plus `mostRecentActiveGroups`); restored with `SerializableGrid.deserialize`
  (`editorPart.ts` L1490). The editor-group grid is proportional (default), so split ratios survive window resizes.
- At start the grid descriptor is built from these sizes (`createGridDescriptor`, L2699; editor width =
  `availableWidth − activityBar − sideBar − panel − auxiliaryBar`, L2636).

## 2. IDEiL: the layout, and why the text can move on a resize

### 2.1 How IDEiL lays out

- **Cells are the primary unit.** `Layout.computeBase` (`Ideil/UI/Layout/Cells.lean` L311-370) places every pane in
  cells from `LayoutPrefs` (L88-123: `sidebarWidth` 28 cells, `infoWidth` 40 cells, `panelRows`, `splitWidth`). Points
  come second: `sidebarPt`, `infoPt`, `panelPt`, `splitPt` are "the truth the cell sizes above follow" (L108-111),
  kept in step by `State.syncPanePts` (`Ideil/UI/State/Layout.lean` L91-123).
- **Rules that change a pane's width with the window**: `sidebarWidthFor` clamps the side bar to `cols / 2`
  (Cells L254-256); the side bar hides below 100 columns or when `sidebarFits` fails given the infoview's width
  (L239-240, L291-292); the infoview yields down to 20 columns before the editor drops under 30 (L316-318).
- **Points are used only while the cells equal the preference**: `layout` passes `sidePt` to the pixel layout only
  if `l.sidebar.w == Layout.sidebarWidthFor p s.cols` (State/Layout L70-72), otherwise the card is drawn
  `sideW × cellW` wide (`Layout.compose`, Cells L453). Same for `infoPt` (L75-76) and `splitPt` (L77-80).
- **`PxFrame.fitGrid`** (`Ideil/UI/PxFrame.lean` L44-90) finds the grid size for the window by laying out up to four
  times for the columns (side bar in points, then the infoview in points, then the split) and then once per candidate
  row count; each pass falls back to the previous column count when the re-laid-out side bar / infoview widths do not
  match (L52-53, L64-66, L82-85).
- **Resize event**: `State.resize` (State/Layout L244-245) is
  `ensureVisible ({ s with cols, rows }.setScroll s.scrollLine 0)` — **the horizontal scroll is reset to column 0**,
  and `ensureVisible` (L188-237) then advances `scrollCol` until the caret fits.

### 2.2 Diagnosis (from the code; to be confirmed by measurement)

1. **Most likely cause of text moving sideways: the horizontal scroll is recomputed on every resize step.** Whenever
   the caret is beyond the editor's width (a long line, a scrolled view), each resize step sets `scrollCol := 0` and
   then the smallest scroll that shows the caret, which depends on the new width — so the text slides by whole cells
   as the window edge moves. VS Code never changes `scrollLeft` on a resize except to clamp it.
2. **The side bar's width can change with the window** through the three cell rules above: the `cols / 2` clamp in
   narrower windows; `sidePt` dropped whenever the cells are clamped (then the card snaps to a whole number of cells,
   up to one cell, ~7 pt, different); `fitGrid`'s fallback to `cols0` in a pass where the re-laid-out widths differ.
   At ordinary window widths (more than ~60 columns of text) none of these should trigger, so if Eric sees the
   Explorer itself change width at ordinary sizes, the trigger is a path I could not find by reading — the live
   frame's own layout (`IdeilGui/Loop.lean` `liveResize`, which lays out `liveShown` at the new size) is the place to
   instrument first.
3. The editor's vertical position is also recomputed: `ensureVisible` scrolls vertically to keep the caret in view
   when the window gets shorter. VS Code keeps `scrollTop` on resize (it only clamps), so the caret may leave the
   view; IDEiL's rule is arguably friendlier, but it is a difference in feel.

### 2.3 What to port

- **1a (S, logic): keep `scrollCol` (and `scrollLine`) on a resize**, clamped to the new maximum; do not call
  `ensureVisible` from `resize`. A stub check: resize 1000 → 990 → 1000 pt with the caret at column 200 leaves
  `scrollCol` unchanged.
- **1b (M, logic port of `splitview.ts`): a point-first layout for the GUI.** A pure Lean `SplitView` with views
  `{min, max, priority, snap, size}` and the three algorithms `layout(size)`, `resize(index, delta)` and
  `distributeEmptySpace` (about 200 lines of TypeScript → ~150 lines of Lean), used for the root row (activity bar
  fixed | side bar Low, min 170, snap | editor High, min 220 | infoview Low, min 170) and the editor column (editor |
  panel Normal, min 77). **Cells are then derived from points** (`cols = ⌊pane width / cellW⌋`, the remainder as a right
  padding inside the pane), never the other way round, so a pane's left edge is a pure function of the panes to its
  left. This inverts the WP5-V3 decision ("cells first") for the GUI; the terminal can run the same algorithm in cell
  units (a cell is the unit there), so `computeBase` and `fitGrid` collapse into one path. Proportional layout only for
  the editor-group split (VS Code's editor grid is proportional; IDEiL's `splitPt` would become a ratio).
  Properties to test (they are theorems in waiting — agent C's "provable properties"): sizes sum to the window; mins
  respected whenever the window allows; a resize changes only the High view while it is above its minimum; layout of
  `size` then `size'` then `size` returns the first sizes (path independence), which `splitview.ts` does *not*
  guarantee in general but does for the non-proportional case with no clamping.
- Port *logic*, not text: the TypeScript is DOM-bound (sashes, events, `HTMLElement`); the algorithms are small and
  numeric. A line-by-line transliteration would drag in concepts IDEiL does not have.

## 3. Code-OSS: scrolling

### 3.1 From a DOM wheel event to deltas (`src/vs/base/browser/mouseEvent.ts` L150-220, `StandardWheelEvent`)

Normalised to "wheel units": WebKit's `wheelDeltaY / 120` (one notch = 1; divided by the device pixel ratio where
needed, L157-161); a standard `wheel` event in line mode: `−deltaY` lines; in pixel mode: `−deltaY / 40` (L170-178).

### 3.2 Applying them (`src/vs/base/browser/ui/scrollbar/scrollableElement.ts` `_onMouseWheel`, L471-585)

- `deltaY × mouseWheelScrollSensitivity` (default 1, L783); predominant axis only (`scrollPredominantAxis`, default
  true, L785, L490-500); Alt multiplies by `fastScrollSensitivity` (default 5, L784, L516-520).
- **Target = future position − 50 × delta** (`SCROLL_WHEEL_SENSITIVITY = 50`, L23, L524-535), where the future
  position is the target of a smooth scroll in progress (`Scrollable.getFutureScrollPosition`,
  `src/vs/base/common/scrollable.ts` L278-283). Fractions are rounded **away from zero** ("otherwise low speed
  scrolling will never scroll", L527-528), and `ScrollState` forces integers (`forceIntegerValues: true` in the editor,
  `src/vs/editor/common/viewLayout/viewLayout.ts` L87). Nothing is ever dropped: each event moves the target.
- **Smooth vs immediate** (L553-567): animated (`setScrollPositionSmooth`) only when the scrollable has a non-zero
  smooth duration *and* the classifier says "physical mouse wheel"; otherwise `setScrollPositionNow`.
- **`MouseWheelClassifier`** (L74-201): a ring of the last 5 events; each scored 0 (physical wheel) … 1 (trackpad):
  both axes non-zero → 1; non-integer delta → +0.25; the delta a multiple of the previous one → −0.5; the score is an
  exponentially weighted mean (½ the last, ¼ the one before, …) and `≤ 0.5` means physical.
- **Inertia** (L541-552): only with `inertialScroll`, which the editor defaults to **false** ("mostly useful with
  touchpad on linux", `src/vs/editor/common/config/editorOptions.ts` L6553-6556). On macOS the OS delivers momentum
  events itself.

### 3.3 Smooth scrolling (`scrollable.ts` L306-395, L431-521)

`SmoothScrollingOperation`: ease-out-cubic from the current to the target position over the duration (+10 ms head
start, L507-512); a far jump (more than 2.5 viewports) is two composed eases via ±0.75 viewport (L463-471); a new wheel
event during an animation *retargets* it (L312-334); each step runs on the next animation frame. The editor's duration
is `SMOOTH_SCROLLING_TIME = 125` ms **only if `editor.smoothScrolling` is on, and it defaults to false**
(`viewLayout.ts` L17, L204; `editorOptions.ts` L6876-6879). Lists use 125 ms only with `workbench.list.smoothScrolling`
(`src/vs/base/browser/ui/list/listView.ts` L437; its registered default was not checked).

**So VS Code's editor, as shipped, scrolls immediately by integer pixels, with every wheel event counted at its
magnitude.** The smoothness Eric perceives is pixel granularity plus no lost events, not animation.

## 4. IDEiL: the wheel path, and why it feels jumpy and misses clicks

1. **GLFW** (bundled in raylib; read from raylib's copy `src/external/glfw/src/cocoa_window.m` L630-643, master):
   `scrollWheel:` takes `scrollingDeltaX/Y` and, **if `hasPreciseScrollingDeltas`, multiplies by 0.1**; the precise
   flag, the scroll phase and the momentum phase are dropped. (Homebrew raylib 6.2 is what IDEiL links; I read the
   master copy — assumed identical, not verified.)
2. **IDEiL's C hook** sums the offsets (`c/ideil_gui_mbtn.c` L38-39, `ideil_gui_take_wheel` L65) and, once per frame,
   `ideil_gui_mouse` emits **at most one wheel-up or wheel-down event** with the size in hundredths of a step in bits
   8-23 (`c/ideil_gui_input.c` L40-45). `IdeilGui/Mouse.lean` L55-59 decodes it into `Mouse.amount`.
3. **The editor ignores the size**: `.wheelUp | .wheelDown` → `d := ±wheelLines` with `wheelLines = 3`
   (`Ideil/UI/Reduce.lean` L601, L692-705) → `scrollPaneBy` / `stepBy` (L374, L392). The tree, quick pick, theme
   editor and help do the same (`RunTree.lean` L153, `RunPick.lean` L103, `ThemeEditor.lean` L754, `RunDialog.lean`
   L128). The only size-aware consumer is the tab strip (`State.wheelPts`, `Ideil/UI/RunSplit.lean` L46-50, which
   guesses "precise" from a non-integer amount, like VS Code's classifier).

Consequences, all from the code: a fast flick of five notches inside one frame scrolls 3 lines, not 15 (**missed
clicks**); a slow trackpad swipe or the momentum tail, 0.1 step per frame, scrolls 3 lines (54 pt) **every frame**
(**jumpy**, and too fast at the end of a fling); scrolling is in whole lines only. The scroll does not wait for the
frame either way: input ends the idle wait (`IdeilGui/Loop.lean` notes: 16 ms while input is recent).

### What to port

- **2a (S, logic): count the magnitude and keep the remainder.** Per pane, a signed accumulator in points:
  non-precise `amount` (whole steps) → `steps × 50 pt` (VS Code's 50 px per notch at 1×); precise → the delivered
  points (`amount / 10` per hundredth-step, undoing GLFW's 0.1); lines scrolled = `⌊(acc) / lineHeight⌋`, the rest kept
  for the next event (VS Code's round-away-from-zero for a single small event). This alone removes both symptoms. Use
  the same helper in the tree, lists, infoview and panel.
- **2b (S, a few lines of Objective-C): take `hasPreciseScrollingDeltas`, `phase` and `momentumPhase` from the
  `NSEvent`** (a local event monitor of the kind `c/ideil_gui_titlebar.m` already installs) and pass them with the
  delta, instead of guessing. With the flag, **the `MouseWheelClassifier` port is unnecessary**; keep it only as the
  fallback if the ObjC route is refused (it is ~60 lines, pure, easy to port and test with VS Code's own recorded
  sequences — the source even says "useful for creating unit tests").
- **2c (M, logic): pixel scrolling.** `scrollTopPt` per document (integer points, the future-position rule), the
  first row = `scrollTopPt / lineH`, the sub-row offset drawn by shifting the editor's tile up by `scrollTopPt mod
  lineH` with a clip and one extra row rendered. The pixel chrome already blits the canvas tile by tile at point
  positions (`Ideil/UI/PxFrame.lean`), so the offset is a tile property; the cell grid, hit map (`VM.Hit`) and cursor
  need the same offset. Terminal: unchanged (lines).
- **Not to port by default**: smooth-scroll animation (`SmoothScrollingOperation`) — VS Code's editor ships with it
  off; offer it later as a setting (the ease is ~40 lines). Inertia — macOS provides momentum.

## 5. Render scheduling and what is recomputed

| event | VS Code editor | IDEiL GUI |
|---|---|---|
| any model / view change | view events → `View.handleEvents` → `_scheduleRender` (`src/vs/editor/browser/view.ts` L466-469, L525); **all editors' renders coalesced into one animation frame** by `EditorRenderingCoordinator` (L851-931, `dom.runAtThisOrScheduleAtNextAnimationFrame`, `src/vs/base/browser/dom.ts` L355); four phases: prepareRenderText → renderText → prepareRender → render; **nothing rendered when no part `shouldRender()`** (L609-613) | the shared loop updates the state; `present` draws only if something changed (`needFrame`), else waits in `Backend.idle`; the cell grid is diffed against the previous frame and only changed runs are drawn (`IdeilGui.plan`, manual *GuiRender*); stored layers (chrome, decorations, images, tiles) are resent only when they differ |
| scroll | `ViewLines.onScrollChanged` (`viewParts/viewLines/viewLines.ts` L305-320) → `VisibleLinesCollection` keeps the rendered lines and renders only the newly visible ones (`view/viewLayer.ts` `_renderUntouchedLines` L469, `_insertLinesBefore` L479, `_removeLinesAfter` L505); the browser moves the existing line nodes | the whole editor region differs after a line scroll, so the diff repaints every visible row |
| resize | one synchronous `layout()` per `resize` event; the editor recomputes `EditorLayoutInfo`; `ViewLines.onConfigurationChanged` only resets the max line width unless wrapping changed (L188-218) — no line is re-rendered for a width change without wrap | `fitGrid` runs `layout` up to 4 + R times per frame (§2.1); F-7 brought a live frame to ~3.2 ms (`docs/status/WP6-F7.md`), so this is a cleanliness issue more than a speed issue |
| typing | `onLinesChanged` for the touched lines only | the edited rows differ; the diff repaints them (equivalent) |

**What to port (3, M, logic):** (i) a scroll-blit: when the editor's first row moves by `k` rows, copy the canvas
region by `k × lineH` and let the diff repaint only the `k` new rows (the terminal analogue is a scroll region) —
needs a `blit` op in the backend and a plan rule; (ii) after 1b, one layout per frame (no `fitGrid` search). Measure
first whether (i) is needed: at 3 ms a frame IDEiL may already be within one refresh at 120 Hz.

## 6. Persistence: VS Code vs IDEiL

| item | VS Code | IDEiL (`Ideil/UI/Session.lean`, `SessionText.lean`, `State.savedPanes`) | gap |
|---|---|---|---|
| side bar / panel / aux bar size | px, per profile, cached size kept while hidden | points per project session, plus cells at the 12 pt font (`savedPanes`) | scope (profile vs project) is a choice; keep IDEiL's, but store **points only** once 1b lands (cells derived) |
| visibility, positions | per workspace | per project (the layout prefs) | none |
| editor groups | serialised grid (`editorpart.state`): tree of `{type, size, visible}` + `width/height` + MRU groups | each tab's group, `splitWidth`/`splitPt` | IDEiL has at most two groups; store the split as a **ratio** (VS Code's proportional editor grid) |
| window size | window state (not in `layout.ts`) | session's window size | none |

## 7. Port plan: order, method, tests

1. **1a — keep the scroll on resize** (S). Logic. Stub checks in `ideil-gui-test` (resize sequences keep
   `scrollCol`/`scrollLine`; clamp at the new maximum).
2. **2a — magnitude-aware wheel with remainder** (S). Logic. Stub checks: five notches in one frame = 5 × 50 pt;
   a hundred 0.1-step events = 10 steps of travel, not 300 lines; same helper for every scrollable pane.
3. **2b — precise / phase flags from `NSEvent`** (S). Small Objective-C addition (PURITY ledger row; ≤ 40 lines).
4. **1b — point-first `SplitView` layout** (M). Logic port of `splitview.ts` §1.1 + the part table §1.3; delete the
   cell-first rules in the GUI path; derive cells. Unit properties (§2.3); golden images will change (expected: the
   reference states re-baselined once). Decision file needed: it reverses WP5-V3's model.
5. **2c — pixel scroll with sub-row offset** (M). Logic. Depends on 2a; hit map and cursor follow the offset.
6. **3 — scroll-blit, single-pass layout** (M), only if §8 shows a need.

Each step is independently shippable and testable on the stub backend; none needs global input (the real-input
checks are Eric's hand checks, §8).

## 8. Behaviours that need measuring (for agent C's `PERF-PARITY.md`)

- **Text x during a right-edge drag**: per live frame, the editor text's left x (`edX`), the side bar card width, the
  infoview width, `scrollCol` — with the caret at column 5 and at column 200; IDEiL vs VS Code (VS Code: constant). The
  same for a left-edge drag (both move with the edge) and for the zoom button. Instrumentation can be a field in
  `IDEIL_GUI_LIVE_LOG`; no input beyond A4's in-process drags.
- **The side bar width over a sweep of window widths** (1500 → 600 pt): where it starts to shrink (VS Code: when the
  editor hits 220 px) and whether it ever moves at large widths (it must not).
- **Wheel**: lines scrolled per notch at 1, 3, 10 notches in quick succession (VS Code: 50 px per notch × macOS
  acceleration); trackpad travel per gesture, including momentum; frames per second and per-frame scroll deltas during
  a fling (smoothness = no 3-line jumps); input-to-photon latency of one notch.
- **Resize**: live frames per second and frame time at the four F-7 configurations (F-7's table is the baseline).
- **Idle**: CPU during a still window with VS Code beside it (both should be ~0).

## 9. Licence handling

- Code-OSS is MIT (`LICENSE.txt`: "MIT License / Copyright (c) 2015 - present Microsoft Corporation", fetched with the
  sources). A logic port is a derivative work in the copyright sense if it follows the code closely; MIT permits it
  inside the Apache-2.0 product provided the copyright notice and permission text accompany it.
- `docs/THIRD-PARTY.md` already credits VS Code-derived **data** under MIT: the theme colours ("Copyright: Microsoft
  Corporation. Licence: MIT (text in `vendor/vscode-theme/LICENSE`)", section *VS Code theme colours*) and the Codicons
  (CC BY 4.0 font, MIT code). Add a section **"VS Code layout and scrolling logic (ported)"**: which Lean modules,
  which Code-OSS files and commit (`ba311972…`), "Copyright (c) 2015 - present Microsoft Corporation, MIT", the
  licence text by reference to `vendor/vscode-theme/LICENSE` (same text) or a copy in `vendor/licenses/`.
- In each ported Lean module, the module docstring's *References* names the Code-OSS file and commit. The per-file
  header is fixed by the style gate (`Released under Apache 2.0 …` + authors, no copyright line — WP6-H1); whether an
  extra "Portions derived from Code-OSS, MIT" line is allowed by `scripts/style-check.sh` must be checked, else the
  reference lives in the module docstring and THIRD-PARTY.md only. Constants copied verbatim (50 px per notch, 170 /
  220 px minimums, 125 ms) are facts and need no notice beyond the credit.
- The manual's licence chapter (generated from the ledger / THIRD-PARTY) should list the new entry.

## Not verified

- Neither diagnosis (§2.2, §4) was observed: no GUI was run. §2.2 (1) and §4 are direct readings of the code; §2.2 (2)
  lists code paths that *can* change the side bar's width, but I found none that triggers at ordinary window widths.
- Chromium's macOS wheel constants (a notch = `wheelDeltaY` 120, a precise pixel = `deltaY / 40` units) are inferred
  from `mouseEvent.ts`'s normalisation, not read in Chromium's source; so "50 px per notch, ~1.25 px per trackpad
  pixel" in VS Code on macOS is an inference to be measured.
- macOS `scrollingDeltaY` values for a line-based mouse (integers? accelerated fractions?) were not checked.
- Homebrew raylib 6.2's GLFW `scrollWheel:` assumed identical to raylib master's.
- `workbench.list.smoothScrolling`'s registered default was not read (the list view uses `?? false`).
- The line numbers are from a fetch of `main` that may differ by a commit from `ba311972`.
- Whether the style gate allows an MIT attribution line in a Lean file header.
