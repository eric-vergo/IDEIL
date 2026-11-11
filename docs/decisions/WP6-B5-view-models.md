# WP6-B5: view models — content plus semantic targets, one hit map per front end

Decision for the whole of B5 (`docs/PLAN-6.md` "B5", corrected by `docs/review/ROUND6-REVIEW.md` §5,
which governs; the owner accepted the corrected shape, Q1). B5a (this package) lays the foundation;
B5b–B5i move one surface each onto it, B5j splits the big modules. Status: `docs/status/WP6-B5a.md`.

## 1. What changed from PLAN-6

PLAN-6's interface contract pinned "content + hit targets in a **unit-independent box model**" with cell
and point projections. That is not viable: the pixel layout is VS Code's point constants (the find
widget is 419 × 34 points 14 in from the right with 22 point button steps; the cell find bar
right-aligns `[↑] [↓] [Aa]` labels and shortens the hint first; tabs are measured in font advances on
one side and in cells on the other). A shared box model would be wrong for one painter or carry both
geometries. What both sides compute twice is the **content and its meaning**: which items exist, their
state, labels and truncation priorities, counts and error flags, selection and scroll window, and the
mapping from a hit back to a meaning. So:

- a **view model** carries content, state flags and **semantic targets** — never geometry;
- each **painter keeps its own geometry** and returns its hit rectangles keyed by those targets;
- each front end has **one hit-testing function** fed by those rectangles.

## 2. The view model

Per surface `Ideil/UI/VM/<Surface>.lean`, namespace `Ideil.UI.VM.<Surface>`:

```lean
inductive Target           -- what an item *is*: `button (b : FindButton) | input (f : FindField) | toggle`
instance : VM.Named Target -- its `@name` (today's names, never renamed: `find.case`, `title.back`)
structure <Surface>VM      -- content: texts, rows, counts; state flags: on, enabled, focused, selected,
                           -- error, the selection and scroll window; the target of each item
def compute (s : State) : Option <Surface>VM   -- `none`: the surface is not shown
```

- No `Rect`, `PxRect`, point or cell in a view model. A unit-agnostic rule (shorten the hint before the
  count; drop the replace row when the find bar has one row) is data in the view model (a priority, a
  flag), applied by each painter in its own unit.
- Colours stay with the painters (each front end has its own palette rules); a *meaning* that picks a
  colour is a field (`severity`, `error`, `dirty`), never re-parsed from text (`PxDialog.severityOf`,
  `PxPanelList` row prefixes are the counter-examples B5d/B5f remove).
- Where the two views differ on purpose (icons in the GUI, `[×]` labels in the terminal) the view model
  carries both and each painter picks; the difference is written in the view model's docstring.
- Surfaces whose two sides already share their content (breadcrumbs `Chrome.breadcrumbParts`, the key
  reference `KeyMap.helpLines`, the gutter, the colour picker, the theme sample, the infoview body) get a
  thin view model or none (review §5.4): their sub-package moves their hit part onto the hit map.

## 3. The painter contract

```lean
-- cell painter (terminal and GUI canvas): its rectangle of the cell layout
def cells (scr : Screen) (vm : <Surface>VM) (r : Rect) : Screen × VM.CellHits Target
-- pixel painter: the frame's layout (its `px`: `PxLayout`), the state for metrics, theme and hover
def hits (vm : <Surface>VM) (s : State) (l : Layout) : VM.Hits Target          -- geometry only
def ops (vm : <Surface>VM) (s : State) (l : Layout) (hits : VM.Hits Target) : Array ChromeOp
-- what a target stands for while the reducer still works in cells
def hitOf (vm : <Surface>VM) (l : Layout) : Target → VM.PointHit
def layer (vm) (s) (l) : Option VM.Layer := VM.Layer.ofHits .<surface> region (hits vm s l) (hitOf vm l)
def targets (vm) (s) (l) : Array (String × PxRect) := (hits vm s l).named
```

- The pixel painter is two functions over one geometry: `hits` first (pure placement), then `ops`, which
  gets the hits and decides hover by **target**: `hover := hits.find? (·.2.contains pt)` from
  `s.hoverPt`, then `t == hover`, never a second rectangle test.
- Painters read only the view model, the layout they are given, `s.uiMetrics`, `s.theme` and
  `s.hoverPt`. A painter that needs anything else from `State` means a field is missing from its view
  model.
- `l : Layout` is the frame's layout (§6). Until a surface is converted its functions take
  `(l : Layout := layout s)` as their last argument (B5a gave every pixel painter, hit and target
  function that argument).
- `PxTitle` is the first surface done this way in B5a (`Target`, `cellOf`, `items`, `hits`, `layer`,
  `targets`); its `ops` still reads `items` (its view model comes with B5i).

## 4. Hit testing: one function per front end

**GUI (`Ideil/UI/VM/Hit.lean`).** `Map.of s` builds one hit map per frame state: the layout once, then
the layers topmost first (`VM.Surface` lists them in this order: status, dialog, help, title, menu,
pick, find, hover, scroll, tabs, side, crumbs, welcome, themeEditor, infoStrip, infoBody, panelList,
image, panel, canvas), the press actions (find chevron, tab strips' group actions, activity bar and side
bar title), and the named targets (a `Thunk`, computed on first use). Queries:

| query | answers | replaced |
|---|---|---|
| `pointAt? x y strict` | `some (.cell c r)`, `some .offGrid` (on a surface, no cell), `none` (a gap) | — |
| `cellAt? x y strict` | the cell of a mouse event (`offGrid` → `(cols, rows)`, outside the grid) | `PxFrame.toCell` (the 19-step ladder) |
| `actionAt? x y` | `VM.Action` of a left press | `PxFrame.actionAt?` |
| `frac x c r` | the point's fraction of its text cell | `IdeilGui.cellFrac` |
| `find? name`, `lines` | the named targets, the targets file | `PxTargets.find?` per event, `PxTargets.lines` |

A layer answers `pass`, `gap` or `hit h`. A converted surface's layer is `Layer.ofHits` over its
painter's rectangles; an unconverted one is `Layer.ofCellAt` over its existing `cellAt?` with the
frame's layout and its geometry precomputed once per map (sliders, strips, side bar rows, crumb bars,
infoview rows, `geo?`s). Modal layers (dialog, key reference) answer every point while open; an open
menu or quick pick answers every point (outside their boxes the canvas cell unless their own cells are
under it). The shell (`IdeilGui/Loop.lean`) builds one map in `present` (pointer cell, targets file,
title bar no-drag rects, web view rects and holes) and one in `readInput` for the frame's pointer
events (only when there are any), and one on the first scripted `@name` (`resolveTargets`).

**Terminal (cell front end).** The reducer's cell rules stay the hit test of both front ends (the GUI
remaps a point to its cell first): `State.hitAt` / `Layout.hit`, `RunMouse`, the per-surface `buttonAt`s.
As surfaces convert, their cell painters return `CellHits`; B5b adds `Ideil/UI/VM/CellHit.lean`
(`CellMap.of s` from the cell painters' hits of the frame, `targetAt? col row`) and the reducer's mouse
path asks it first for converted surfaces. End state: a hit yields a semantic target on both sides
(`Map` from points, `CellMap` from cells) and one handler per surface turns `Target → Event`
(`FindTarget.button b ↦ .findButton b`). Until a surface's reducer accepts targets, `hitOf` returns
today's cell (that keeps the stub and pty logs byte-identical); a sub-package may remove the cell detour
for its surface only when all its scenarios stay identical.

## 5. Named targets and feature coverage

- A target's name is `VM.Named.name` of its semantic target; names are today's strings and never
  change (scripts `@name`, `scripts/mac-drive.sh target`, `IdeilGui.Script`, the T1b flows, the
  FEATURES rows and `feature-coverage.sh` refs that cite them).
- `PxTargets.targets` stays the concatenation of every painter's named hits in today's order: frame
  targets first (`PxTargets.FrameTarget`: cards, named tiles, `split.sash`), then the surfaces, then the
  status items and the formulas (`math:<i>`). A sub-package replaces its module's `targets` by
  `(hits vm s l).named` at the same position, so the list is identical by construction.
- `R6B5aHit` digests the list (names, rects, order) per scene; `PxTargets.lines` is the targets file.

## 6. Computed once per frame

- `layout s` is a pure function of the state (1.5 µs). The frame's layout is computed once and passed
  down: `PxFrame.screen s scr l` → `PxChrome.ops s l` / `overlayOps` / `caretOps` → every painter;
  `PxTargets.targets s l`; `Map.of` once per frame state. Present path per stub keystroke frame: 105
  `layout` calls before, 53 after (the rest are `State` helpers the painters call, e.g. `scrollThumbs`,
  `tabBarItems`, and the cell `render`; they go with their surfaces' view models).
- The repeated work that mattered was not the layout: the named targets recomputed the status text four
  times per status segment (≈ 1 ms of a 4.5 ms frame). `RunChrome.statusRanges` computes the items'
  ranges once; `statusHitIn` looks a column up.
- Rule for B5x: no new `layout s` on the paint or hit path where the frame's `l` is in scope; a view
  model is computed once per frame (`compute s` at the top of the frame, passed to both its painter and
  its hit layer).

## 7. Module layout and names

- `Ideil/UI/Layout/{Rect,Px,Cells}.lean` (`Layout.lean` re-exports): `Rect`/`PxRect` without imports,
  the pixel layout's types, the cell layout.
- `Ideil/UI/VM/Types.lean`: `Surface`, `PointHit`, `Answer`, `Action`, `Hits`, `CellHits`, `Named`,
  `Layer` (`ofHits`, `ofCellAt`), `ActionLayer`. No `State` (imports `Layout/Rect` and `Commands` only).
- `Ideil/UI/VM/Hit.lean`: `Map` (imports `PxTargets`, i.e. every Px module).
- `Ideil/UI/VM/<Surface>.lean`: the view model, its `Target`, `compute`. Painters stay in their front
  end's module (`Px<Surface>.lean`; the cell painter in `<Surface>.lean` or `View.lean`) until B5j moves
  drawing out of `View` and the `Run*` modules.
- API rules of the review (§6) apply: subject first, the frame's `l` last with its default; `?` for
  `Option`; no sentinels in new code (`PointHit.offGrid`, not `(cols, rows)`; `cellAt?` keeps the
  sentinel only as the shell's mouse cell).

## 8. Checklist for each of B5b–B5i

1. Before touching code: run `R6B5aHit` (digests unchanged) and save the three suites' sorted check
   names (`IDEIL_TEST_NAMES=1`).
2. Add `VM/<Surface>.lean` (view model, `Target` with `Named` reproducing today's names, `compute`)
   and `LeanTests/R6B5<x>VM.lean` (one `test_libs` row): the view model for fixed states, content and
   target list.
3. Cell painter → `cells scr vm r : Screen × CellHits Target`; pixel painter → `hits` + `ops`; delete
   what the view model now computes on either side (the twin table, review §5.2, says what).
4. Replace the surface's `Layer.ofCellAt` in `Map.of` by its `layer`, its `targets` in
   `PxTargets.targets` by `(hits …).named` at the same position, its action layer if it has one.
5. Pass the frame's `l` and the view model computed once; no new `layout s` on the paint path
   (`grep -c 'layout s'` in the touched modules not higher).
6. Zero diff (revert, never patch): the three suites' check names identical plus the new ones, all
   passing; `R6B5aHit` digests identical (update them only for an intended change, with
   `IDEIL_B5_HIT_UPDATE=1` and a commit that says why — not allowed inside B5); pty suite identical;
   `gui-regress.sh` goldens 0 px; `gui-smoke.sh`; named targets identical (the digests);
   `bundle-app.sh --test`, `mac-menu-check.sh`, `mac-smoke.sh`; keystroke frame not worse (the stub
   frame line `R6B5a stub frame` printed by `ideil-gui-test`).
7. Production line count before/after in the status file.

## 9. Order and parallelism

Order as the review (§5.3): B5b Find + Help (pilot) → B5c Tabs + crumbs → B5d Pick + context menu +
dialog/toast (`ListView`) → B5e Hover/completion/popups + infoview → B5f Panel → B5g Side bar → B5h Pages
(`PageBar`) → B5i Title + status + gutter + frame (`StatusVM`) → B5j splits. Every B5x edits
`VM/Hit.lean` (`Map.of`), `PxTargets.targets` and usually `View.lean`; two at a time are possible only
on disjoint surfaces **and** with those three files' edits kept to one line each per surface (append-
only hunks, a trivial merge): B5f (panel) ∥ B5g (side bar) and B5e ∥ B5h are the candidate pairs; the
pilot B5b and B5i (frame, status) run alone.
