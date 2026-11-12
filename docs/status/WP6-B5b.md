# WP6-B5b status: the find bar and the key reference on view models (the B5 pilot)

Branch `wt-b5b` (worktree `/Users/eric/Github/IDEIL-wt-b5b`), cut from the local head `0ba0aff` (B3 + B5a merged).
Briefs: `docs/decisions/WP6-B5-view-models.md` (governing; its §3, §7 and §8 refined here),
`docs/status/WP6-B5a.md`, `docs/review/ROUND6-REVIEW.md` §5.2 (the twin rows for Find and Key reference).
New checks: `LeanTests/R6B5bVM.lean` (22, run by `ideil-gui-test`).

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

## Estimate for B5c–B5i

The pilot took ≈ 1.2 h to a green, digest-identical tree (reading included) and ≈ 1.5 h of acceptance runs.
Sizes in production code lines (lines with docs ≈ 2.5×):

| Package | Surfaces | Agent time | Net code lines | Notes |
|---|---|---|---|---|
| B5c | Tabs + crumbs | 3–4 h | +40…+80 | `PxTabs` 399; action layer (group actions); the most-tested surface; add the `VM.Frame` record first |
| B5d | Pick + context menu + dialog/toast | 4–6 h | 0…+100 | three surfaces and `ListView`; the dialog is `Layer.modal`; toast severity carried (removes `severityOf`) |
| B5e | Hover / completion / popups + infoview | 4–5 h | +60…+120 | `PxHover` 579, three view models |
| B5f | Panel | 4–5 h | −40…+60 | rows re-parsed from text today (`PxPanelList`); scroll thumbs |
| B5g | Side bar | 3–4 h | +30…+80 | `PxSide` 481; `FileTree.draw` is read back today |
| B5h | Pages | 4–5 h | +40…+120 | many small painters, `PageBar` |
| B5i | Title + status + gutter + frame | 3–4 h | −40…+40 | `StatusVM` ends the status text round trip |

B5c–B5i ≈ 25–33 h of agent time, net +100…+600 code lines. Parallel pairs as in the decision (§9): B5f ∥ B5g
and B5e ∥ B5h, if each keeps its `VM/Hit.lean`, `VM/CellHit.lean`, `PxTargets.targets`, `PxChrome` and
`View.lean` edits to one line per surface; B5c (it adds `VM.Frame`, which every later package uses), B5d
(`ListView`) and B5i (frame, status) run alone.

## Acceptance

On `wt-b5b` (main unchanged at `0ba0aff`, so the merge is a no-op).

| Check | Result |
|---|---|
| `scripts/qa.sh` (full, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | **QA PASS** (757 s): unit 1076/0, gui stub 2920/0, engine-unit 349/0, pty 225 OK, purity, brand, feature coverage, docs, crashdump 0 new |
| `home-leak-check.sh` × 3 test executables | nothing written under HOME |
| `lake build --wfail` (default + test executables + `ideil-gui`, `ideil-features`) | no warnings |
| `gui-smoke.sh`, `gui-regress.sh`, `bundle-app.sh --test`, `mac-menu-check.sh`, `mac-smoke.sh` | **not finished at hand-back**: queued on `/tmp/ideil-gui.lock` (held by another agent), runner `scratchpad/gui-suites.sh`, one suite at a time with a crash-dump snapshot each |

## Open notes

- `frame?` runs once per consumer (overlay rects, overlay ops, cursor, targets, the hit map): five times a
  frame while the find widget is open. Cheap here (the help rows are constants); a frame record `VM.Frame`
  (decision §8) is the next helper.
- `VM.Help.compute` takes the reducer's `s.isGui` where `PxHelp` used `true`; every pixel state is a GUI
  state, so the rows are the same (the digests agree).
- `helpMouse` now computes the layout once per event (`CellMap.of`); it did not before.
- The key reference's rows are not targets (a press on one is swallowed); their hover stays a rectangle
  test in `PxHelp.ops`.
