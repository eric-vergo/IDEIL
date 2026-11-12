# WP6-B5: view models — content plus semantic targets, one hit map per front end

Decision for B5 (`docs/PLAN-6.md` "B5", corrected by `docs/review/ROUND6-REVIEW.md` §5, which
governs; the owner accepted the corrected shape, Q1). B5a laid the foundation, B5b converted the
first two surfaces as the pilot. Status: `docs/status/WP6-B5a.md`, `docs/status/WP6-B5b.md`.

## 0. Outcome: the unification stops after the pilot (owner decision, 2026-11-11)

The pilot measured that converting a surface does **not** reduce code (B5b: +297 lines, +106 code
lines for Find and the key reference, §8). The owner accepted that finding: **B5c–B5i are
cancelled.** What stays:

- **The foundation** (B5a): `VM/Types`, the GUI hit map `VM/Hit` (`Map.of`, one pixel hit path, the
  frame's layout passed down), the typed frame and title-bar targets; and from B5b the cell hit map
  `VM/CellHit`, the topmost-hit helpers and `Layer.modal`.
- **Two surfaces on view models**, the documented pattern: the find bar (`VM/Find`, `CellFind`,
  `PxFind`) and the key reference (`VM/Help`, `CellHelp`, `PxHelp`).
- **Everything else stays as it is**: tabs, breadcrumbs, quick pick, context menu, dialog and toast,
  hover and completion, infoview, panel, side bar, pages, status bar, gutter. Their pixel modules keep
  their `geo?`/`cellAt?` and answer the hit map through `Layer.ofCellAt`; their cell painters stay in
  `View.lean` and the `Run*` modules. That is not a defect: both paths go through the one hit map, and
  the twins compute little twice (§8, "Measured cost").
- **A surface may still be converted** when it is reworked anyway (a redesign, a bug in its hit
  rules): follow §3, §7 and the checklist in §8; the cost per surface there is honest.
- The module splits of the four largest files (`State`, `EngineBridge`, `View`, `App`) — B5j in the
  plan — are done as a separate package, independent of view models.

Sections 1–7 describe the shape; §8 is the recipe for converting a surface; §9 the cancelled order.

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
-- cell painter (terminal and GUI canvas): its rectangle of the cell layout; the theme for colours
def cellHits (vm : <Surface>VM) (r : Rect) : VM.CellHits Target                  -- geometry only
def cells (scr : Screen) (vm : <Surface>VM) (r : Rect) (th : Theme) : Screen × VM.CellHits Target
-- pixel painter: the frame's layout (its `px`: `PxLayout`); `s` only for metrics, theme and hover
def hits (vm : <Surface>VM) (l : Layout) : VM.Hits Target                          -- geometry only
def ops (vm : <Surface>VM) (s : State) (hits : VM.Hits Target) : Array ChromeOp
-- what a target stands for while the reducer still works in cells (from the cell painter's hits)
def hitOf (vm : <Surface>VM) (l : Layout) : Target → VM.PointHit
def layer (vm) (l) (hits) : Option VM.Layer := VM.Layer.ofHits .<surface> region hits (hitOf vm l)
def frame? (s : State) (l : Layout := layout s) : Option (<Surface>VM × VM.Hits Target)
def targets (s) (l) : Array (String × PxRect) := ((frame? s l).map (·.2.named)).getD #[]
```

(As built in B5b, `PxFind`/`PxHelp`, `CellFind`/`CellHelp`: `hits` and `cellHits` take only what they
need — `s` when text widths decide a place (`s.uiMetrics`), else not; `ops` gets the hits, not the
layout. A painter whose cell view adds a cursor returns it too: `CellFind.cells : Screen × Option (Nat
× Nat) × CellHits Target`.)

- The pixel painter is two functions over one geometry: `hits` first (pure placement), then `ops`, which
  gets the hits and decides hover by **target**: `hover := hits.hover? s.hoverPt` (the topmost target
  under the pointer), then `hover == some t`, never a second rectangle test. A part `ops` draws that is
  not a target (the find widget's count, the key reference's row viewport) is derived from a target's
  rectangle in `ops` (`count := input.x + input.w + 4 …`, `viewOf box`), not placed a second time.
- **Hit order is paint order: later entries are on top** (`VM.Hits`, `PxTargets.targets`). List the
  containers first (the box, then its fields) and what sits on them after (the buttons, the toggles
  inside a field): then the named order and the hit priority are one list. `Layer.ofHits`, `Hits.at?`,
  `CellHits.at?` take the topmost rectangle (B5b changed `ofHits` from the first to the topmost; the title
  bar's rectangles do not overlap). A container is a target too (`find`, `help`), so the named list is
  `hits.named` with nothing filtered.
- A modal surface's layer answers every point: `Layer.modal surface hits hitOf` (the key reference;
  the dialog in B5d).
- Painters read only the view model, the layout they are given, `s.uiMetrics`, `s.theme` and
  `s.hoverPt`. A painter that needs anything else from `State` means a field is missing from its view
  model.
- `l : Layout` is the frame's layout (§6). Until a surface is converted its functions take
  `(l : Layout := layout s)` as their last argument (B5a gave every pixel painter, hit and target
  function that argument).
- `PxTitle` is the first surface done this way in B5a (`Target`, `cellOf`, `items`, `hits`, `layer`,
  `targets`); its `ops` still reads `items` (it has no view model; B5i, which would have added one, is
  cancelled).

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
path asks it first for converted surfaces (done in B5b: the find bar's press and pointer, the key
reference's press and pointer). End state: a hit yields a semantic target on both sides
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
- `Ideil/UI/VM/<Surface>.lean`: the view model, its `Target`, a `State`-free builder (`ofFind (f :
  FindState)`, so tests and the terminal-only callers need no `State`) and `compute s` on top of it.
- **The cell painter is `Ideil/UI/Cell<Surface>.lean`** (B5b: `CellFind`, `CellHelp`), not
  `<Surface>.lean` or `View.lean`. The import order forces it: `VM/<Surface>` imports `State`, which
  imports `<Surface>.lean` (the surface's state), so `<Surface>.lean` cannot draw a view model; and the
  reducer (`Run*`) asks the cell map, which is below `View.lean`. The chain is `State` → `VM/<S>` →
  `Cell<S>` → `VM/CellHit` → `Run*` → `View` → `Px<S>`. `View.lean` keeps a call per surface
  (`drawFind`: `compute`, then `Cell<S>.cells`). The pixel painter stays `Px<Surface>.lean`.
- `Ideil/UI/VM/CellHit.lean`: the cell hit map (`CellMap.of s l`: the converted surfaces' `cellHits`,
  bottom first; `targetAt? col row`), its `Target` a sum with one constructor per converted surface.
- API rules of the review (§6) apply: subject first, the frame's `l` last with its default; `?` for
  `Option`; no sentinels in new code (`PointHit.offGrid`, not `(cols, rows)`; `cellAt?` keeps the
  sentinel only as the shell's mouse cell).

## 8. Checklist for converting a surface (refined by the pilot, B5b)

1. Before touching code: run `R6B5aHit` (digests unchanged) and save the three suites' sorted check
   names (`IDEIL_TEST_NAMES=1`, digits normalised: `sed -E 's/[0-9]+/N/g'`; take the base names from a
   build of the base itself, a copied `.lake` can hold a stale test binary). Read the surface's twins
   side by side and write down, per target, what the old `cellAt?` returns, including its
   **fallthroughs** (B5b: a find toggle with no cell button on a narrow bar fell through to the find
   field's cell) — `hitOf` has to reproduce each one.
2. Add `VM/<Surface>.lean`: `Target` with `Named` reproducing today's names, the view model, the
   `State`-free builder and `compute`. Content that depends only on static tables (the key map, the
   command list) is a closed `def` computed once (`VM.Help.guiRows`). Where the views differ on purpose
   carry both (label and icon, a flag such as `ButtonVM.option`).
3. Add `Cell<Surface>.lean`: `cellHits` (geometry) and `cells` (paints over its hits); move the cell
   drawing there from `View.lean` / `<Surface>.lean`; give the surface a constructor and a line in
   `VM/CellHit.lean`; point the reducer's mouse rules for the surface (`buttonAt`, `…CloseAt`, rect
   tests, pointer shapes) at `CellMap.targetAt?`, keeping the reducer's own gating (mode, overlay).
4. Pixel painter: `hits` (containers first, `Hits` order = today's `targets` order), `ops vm s hits`,
   `hitOf vm l` from the cell painter's `cellHits` (no copy of cell geometry), `layer`, `frame?`,
   `targets`. Hover by target (`hits.hover? s.hoverPt`).
5. Replace the surface's `Layer.ofCellAt` in `Map.of` by its `layer` (`Layer.modal` for a modal
   surface), its action layer by a lookup in the hits (`hits.at? x y == some .toggle`), its `targets` in
   `PxTargets.targets` by `frame?`'s `named` at the same position, its calls in `PxChrome`
   (`overlayRects`, `overlayOps`, `cursor?`) by `frame?`.
6. Delete the twins (the twin table, review §5.2: the old `Geo`/`geo?`/`cellAt?`/`toggleAt?`, the cell
   side's `buttonCells`/`buttonAt`/`draw`, aliases in `View`); move the test call sites (B5b: six test
   files, ~45 lines; check names never change). Add `LeanTests/R6B5<x>VM.lean` (one `test_libs` row, a
   line in `LeanTests/Gui.lean`): the view model for fixed states, the cell and pixel target lists and
   names, `hitOf`, the cell map.
7. Pass the frame's `l` and the view model computed once per consumer (`frame?`); no new `layout s` on
   the paint path (`grep -c 'layout s'` in the touched modules not higher).
8. Zero diff (revert, never patch): the three suites' check names identical plus the new ones, all
   passing; `R6B5aHit` digests identical (update them only for an intended change, with
   `IDEIL_B5_HIT_UPDATE=1` and a commit that says why — not allowed inside B5); once, a deliberate
   one-line mutation of `hitOf` must fail the surface's scenes (B5b: 4 scenes failed — the oracle covers
   the surface); pty suite identical (results and the final screen of every scenario,
   `tests/pty/shots`); `gui-regress.sh` goldens 0 px; `gui-smoke.sh`; `bundle-app.sh --test`,
   `mac-menu-check.sh`, `mac-smoke.sh`; keystroke frame not worse (the stub frame line
   `R6B5a stub frame` printed by `ideil-gui-test`, A/B alternated with the base binary).
9. Production line count before/after in the status file (B5b: converting a surface does **not** net a
   reduction, see below).

**Template commit sequence** (B5b): (1) `VM/Types` helpers, if any; (2) the view model module(s), with
any small helper the state side needs (`KeyMap.helpMaxScrollOf`); (3) the switch — cell painter,
`VM/CellHit` line, reducer, pixel painter, `Map.of`, `PxChrome`, `PxTargets`, deletions and the moved
test call sites, in one commit because the deletions break the old painters; (4) `R6B5<x>VM`; (5)
status, decision notes, night log.

**Helpers in `VM/Types` (B5b):** `Hits.at? x y` (topmost target), `Hits.get? t` (a target's rectangle),
`Hits.hover? pt`, `CellHits.at?`, `CellHits.get?`, `CellHits.lift` (into `CellHit.Target`),
`Layer.modal`; `Layer.ofHits` topmost-first. Wanted next (not built): a frame record `VM.Frame`
(the layout and each converted surface's `(vm, hits)`, computed once in `Loop.present` / `Map.of` and
passed instead of `l`) — today `frame?` runs once per consumer (overlay rects, overlay ops, cursor,
targets, hit map: five times a frame for the find widget), cheap for Find and Help but not for the
quick pick or the panel lists; whoever converts a list surface should add it first.

**Measured cost (B5b, production Lean, code lines without comments and docstrings):**

| | lines | code lines |
|---|---|---|
| Find (`Find`, `PxFind`, new `VM/Find`, `CellFind`, its part of `View`, `RunPanel`, `PxChrome`) | +125 | +39 |
| Key reference (`PxHelp`, new `VM/Help`, `CellHelp`, `KeyMap`, its part of `View`, `RunDialog`) | +93 | +29 |
| shared (`VM/Types` helpers, new `VM/CellHit`, `VM/Hit`) | +79 | +38 |
| **B5b total** | **+297** | **+106** |

The view model adds its types, docstrings and the semantic targets; what the twins computed twice was
small (a button table, an on-expression, the count text, the help rows); the geometry and painting stay
per painter by design. Expect +30…+60 code lines per surface (more with docs), close to neutral only
where the twin re-derives content at length (status items, panel rows re-parsed from text, the quick
pick's rows). The review's −120 for B5b and the plan's line savings for B5 are not reachable; B5 buys
one hit path, typed targets and an import order where the reducer sees the painters' rectangles.
## 9. Order and parallelism (cancelled)

The planned order was B5b Find + Help (pilot) → B5c Tabs + crumbs → B5d Pick + context menu +
dialog/toast (`ListView`) → B5e Hover/completion/popups + infoview → B5f Panel → B5g Side bar → B5h
Pages (`PageBar`) → B5i Title + status + gutter + frame (`StatusVM`) → B5j splits. After the pilot
B5c–B5i are cancelled (§0); B5j becomes its own package. Should two surfaces ever be converted at the
same time: every conversion edits `VM/Hit.lean` (`Map.of`), `VM/CellHit.lean`, `PxTargets.targets`,
`PxChrome` and usually `View.lean`; two at a time work only on disjoint surfaces with those edits kept
to one line each (append-only hunks, a trivial merge).
