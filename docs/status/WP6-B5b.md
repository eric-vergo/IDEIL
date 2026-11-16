# WP6-B5b status: the find bar and the key reference on view models (the B5 pilot)

Branch `wt-b5b` (worktree `/Users/eric/Github/IDEIL-wt-b5b`), cut from the local head `0ba0aff` (B3 + B5a merged); main
`03bd063` (F-2, C1, D3a, H1) and `a93dbee` (X3, the `LeanTests/` style pass) merged before the final
acceptance run.
Briefs: `docs/decisions/WP6-B5-view-models.md` (governing; its §3, §7 and §8 refined here),
`docs/status/WP6-B5a.md`, `docs/review/ROUND6-REVIEW.md` §5.2 (the twin rows for Find and Key reference).
New checks: `LeanTests/FindHelpViewModels.lean` (22, run by `ideil-gui-test`).

## Outcome

- **Two view models**, no geometry:
  - `Ideil/UI/VM/Find.lean` — `FindVM`: the two fields (`FieldVM`: text, cursor, active, selected), the
    replace row open, focused, the count text, `empty` (the GUI shows `No results` for an empty query),
    `countIsError`, the buttons (`ButtonVM`: button, replace row, `option` — inside the GUI's find input —,
    on, the terminal label, the codicon), the replace key named in the terminal hint. `Target`: `box`,
    `input`, `toggle` (the GUI chevron), `replaceInput`, `button b`, with today's names (`find`, `find.input`,
    `find.toggle`, `find.replaceInput`, `find.prev` … `find.replaceAll`). `ofFind (f : FindState)` (no
    `State`) and `compute s`.
  - `Ideil/UI/VM/Help.lean` — `HelpVM`: the title line, the rows (`Row`: keys, title, the terminal's text
    line, legend), the scroll and its largest value. `Target`: `box` (`help`), `close` (`help.close`). The
    rows depend only on the key map and the front end: computed once (`guiRows`, `tuiRows`).
- **Cell painters returning their hits**: `Ideil/UI/CellFind.lean` (`cellHits vm rc`, `cells scr vm rc th :
  Screen × cursor × CellHits`, `showsCount`), `Ideil/UI/CellHelp.lean` (`rect vm cols rows`, `cellHits r`,
  `cells … : Screen × CellHits`). `View.drawFind` and `renderCells` call them.
- **The cell hit map** `Ideil/UI/VM/CellHit.lean` (`CellMap.of s l`, `targetAt? col row`): the reducer's
  find-bar press (`RunPanel.p4Mouse`), the find buttons' pointer hand (`findButtonAt`), the key
  reference's press (`helpMouse`) and pointer (`helpPointer?`) ask it for a target instead of
  re-deriving the painters' cells.
- **Pixel painters as `hits` + `ops`**: `PxFind.hits vm l`, `ops vm s hits`, `cursor?`, `hitOf vm l` (from
  `CellFind.cellHits`), `layer`, `toggleAction?`, `frame?`, `targets`; `PxHelp.hits vm l`, `ops`, `hitOf`,
  `layer` (`Layer.modal`), `frame?`, `targets`. Hover by target (`hits.hover? s.hoverPt`).
- **Hit map**: the find layer is `Layer.ofHits`, the key reference's `Layer.modal`, the chevron's action a
  lookup in the hits; one `PxFind.frame?` per map shared by the layer and the action.
- **`VM/Types` helpers**: `Hits.at?`, `Hits.get?`, `Hits.hover?`, `CellHits.at?`, `CellHits.get?`,
  `CellHits.lift`, `Layer.modal`; `Layer.ofHits` now takes the topmost rectangle (later entries on top, as
  `Hits` is documented; the title bar's rectangles do not overlap).
- **Deleted**: `FindState.draw`, `buttonCells`, `buttonAt`, `barShowsCount`, `rowButtons`, `buttonsW`,
  `labelW` (100 lines of `Find.lean`); `PxFind.Geo`, `geo?`, `cellAt?`, `toggleAt?`, the codepoint
  constants; `PxHelp.Geo`, `geo?`, `cellAt?`, `split` (moved to the view model); `KeyMap.helpRect`,
  `helpCloseCells`, `helpCloseAt`; `View.drawHelp`, `View.helpRect`, the `View.helpLines` alias. The reducer
  receives exactly what it received (`hitOf` returns today's cells), so stub and pty logs are unchanged.

## Zero-diff evidence

- Check names (`IDEIL_TEST_NAMES=1`, sorted, digits normalised) against a build of `0ba0aff` itself:
  `ideil-test` 1076 identical, `ideil-engine-test` 349 identical, `ideil-gui-test` = base 2898 + the 22
  `B5b …` checks; all passing.
- `R6B5aHit`: the 33 digests identical, no regeneration (find, find + replace, key reference, minimum
  window with find + replace included). Oracle check: a one-line mutation of `PxFind.hitOf` and
  `PxHelp.hitOf` failed exactly `find`, `find-replace`, `key-reference`, `min-window-find`.
- Named targets: identical (in the digests; `R6B5bVM` pins the find and help lists).
- pty suite, base and B5b run one after the other: 225 tests, OK (4 skipped) on both, identical per-test
  results; the 224 final screens (`tests/pty/shots`) identical apart from nondeterminism a base run
  shows against itself (random temp-directory names, git hashes, the monkey test's random input, the
  engine's check marks and timings); every find, replace and key-reference shot identical.
- `grep -c 'layout s'` over the touched modules: 34 → 28.

## Frame time

`R6B5a stub frame` line of `ideil-gui-test` (split + panel + infoview), base and B5b binaries alternated,
three runs each (another agent's QA run was on the machine): keystroke frame base 3974 / 4054 / 4238 µs,
B5b 4037 / 3921 / 3900 µs (median 4054 → 3921); targets 209–219 → 202–211 µs; pointer cell 73–76 → 70–76
µs. Not worse. The scene has no find bar or key reference open; there the work per frame is less than
before (the help rows are constants instead of being rebuilt from the key map on every call).

## Lines (production Lean: `Ideil/`, `IdeilGui/`, `IdeilNative/`, `IdeilSys/`, the roots)

| | files | lines | code lines |
|---|---|---|---|
| before (`0ba0aff`) | 237 | 57,072 | 39,695 |
| after | 242 | 57,369 | 39,801 |

**+297 lines, +106 code lines** (code lines: without blank lines, comments and docstrings). Per surface:

| | lines | code lines |
|---|---|---|
| Find: `Find` −100, `PxFind` −11, `VM/Find` +124, `CellFind` +113, `View` −4, `RunPanel` +1, `PxChrome` +2 | +125 | +39 |
| Key reference: `PxHelp` −14, `VM/Help` +95, `CellHelp` +62, `KeyMap` −19, `View` −31 | +93 | +29 |
| shared: `VM/Types` +35, `VM/CellHit` +43, `VM/Hit` +1 | +79 | +38 |

Converting a surface does **not** net a reduction. What Find and Help computed twice was small (the button
table and order, the on-expression, the count text, the help rows); the geometry and the painting stay
per painter by design, and the view model adds its types, docstrings and the semantic targets. The
review's −120 for B5b is not reachable. Tests: +133 (`R6B5bVM`), six files' call sites moved (+47 / −28).

## Decision after the pilot: the unification stops here

The owner accepted the finding above: **B5c–B5i are cancelled** (decision §0).

- **On view models:** the find bar (`VM/Find` → `CellFind`, `PxFind`) and the key reference (`VM/Help`
  → `CellHelp`, `PxHelp`), on the B5a foundation (`VM/Types`, `VM/Hit`) and the cell hit map
  (`VM/CellHit`); the title bar has typed targets and a hit layer from its rectangles (B5a), no view
  model.
- **Not on view models:** tabs, breadcrumbs, quick pick, context menu, dialog and toast, hover and
  completion, infoview, panel, side bar, pages, status bar, gutter. They keep their `geo?`/`cellAt?`
  (answering the one hit map through `Layer.ofCellAt`) and their cell painters in `View.lean` and the
  `Run*` modules. Why: a conversion costs +30…+60 code lines per surface and buys typed targets and the
  reducer seeing the painters' rectangles, not less code; the hit path is already one per front end.
- **To convert a surface later** (when it is reworked anyway): the decision's §3 (painter contract),
  §7 (module layout: `VM/<S>` → `Cell<S>` → `VM/CellHit` → `Run*` → `View` → `Px<S>`) and the §8
  checklist with its template commit sequence; add the frame record `VM.Frame` first for a list
  surface. The pilot needed ≈ 1.2 h to a green, digest-identical tree for two small surfaces; a larger
  surface (tabs, pick, panel) is 3–6 h with acceptance.
- The module splits of `State`, `EngineBridge`, `View` and `App` are a separate package.

## Acceptance

Final: `scripts/accept.sh` on `4ffeb1b` (main `a93dbee` merged): **ACCEPT PASS (13 checks)**, wall 348 s, GUI
lock held 118 s, 0 new crash dumps.

| check | result | seconds | summary |
|---|---|---|---|
| build | PASS | 7 | default + every test, GUI and doc-check executable |
| qa | PASS | 114 | QA PASS (full) incl. purity, brand, style, doc-check, feature coverage, docs, crashdump |
| pty | PASS | 207 | 225 tests OK |
| engine | PASS | 187 | engine tests 301 / 0 |
| docs-bundle | PASS | 39 | docs-build 57 pages; bundle-app OK |
| gui-smoke | PASS | 89 | gui-smoke PASS |
| gui-regress | PASS | 105 | goldens 0 px |
| mac-free | PASS | 90 | MAC SMOKE PASS |
| bundle-test | PASS | 37 | document, argv, worker PASS |
| menu-check | PASS | 18 | mac-menu-check PASS |
| mac-locked | PASS | 36 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 10 ms in 10 s idle (0 %) |
| crashdump | PASS | 5 | 0 new crash dumps |

Package checks on the same tree against a build of main `a93dbee`: check names (`IDEIL_TEST_NAMES=1`,
sorted, digits normalised) unit 1076 = 1076, engine 349 = 349, gui-test 2980 = main 2958 + the 22 `B5b …`
checks, none lost; `R6B5aHit` 33 digests identical and `tests/b5/hit-digests.txt` byte-identical to main's
(F-2's regenerated `key-reference` and `theme-editor` digests reproduced without regeneration); stub
keystroke frame alternated three times, main 3933 / 3898 / 3802 µs, B5b 3823 / 3690 / 3989 µs (median
3898 → 3823). Lines against main `a93dbee`: 57,410 → 57,749 (+339), code 39,892 → 40,008 (+116; the H1
headers and 100-column wrapping of the new files add to the +297 / +106 measured at `0ba0aff`).

Earlier runs: `qa.sh` PASS on `0ba0aff` (757 s) and on the `03bd063` merge (661 s, with style and
doc-check); the serial `gui-smoke`, `gui-regress` (0 px), `bundle-app.sh --test` and `mac-menu-check` passed
on the `03bd063` merge; the serial `mac-smoke` run was stopped on the overseer's request for `accept.sh`.

## Open notes

- After the merge of main `03bd063`: F-2's key list reaches the key reference through `KeyMap.helpLines`
  and `shellKeysFor` (the view model's rows), and F-2's macOS field keys (`FindState.macFieldKey`) are
  reducer-side and kept in `Find.lean`; the `key-reference` and `theme-editor` digests regenerated by F-2
  are reproduced without regeneration. The new files carry the H1 header and pass
  `style-check.sh --list <file> --doc`.
- `frame?` runs once per consumer (overlay rects, overlay ops, cursor, targets, the hit map): five times a
  frame while the find widget is open. Cheap here (the help rows are constants); a frame record `VM.Frame`
  (decision §8) is the next helper.
- `VM.Help.compute` takes the reducer's `s.isGui` where `PxHelp` used `true`; every pixel state is a GUI
  state, so the rows are the same (the digests agree).
- `helpMouse` now computes the layout once per event (`CellMap.of`); it did not before.
- The key reference's rows are not targets (a press on one is swallowed); their hover stays a rectangle
  test in `PxHelp.ops`.
