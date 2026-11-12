# WP6-B5j status: the four largest UI modules split into focused modules

Branch `wt-b5j` (worktree `/Users/eric/Github/IDEIL-wt-b5j`), cut from the local head `8e8174f` (B5b
merged); main `569a842` (C2a/C2b style passes) merged before the final acceptance run.
Decision: `docs/decisions/WP6-B5j-splits.md` (what moves where, import direction, what stays whole, the
edits to moved code). Brief: `docs/review/ROUND6-REVIEW.md` §4, `docs/decisions/WP6-B5-view-models.md` §0.

## Outcome

Pure moves; nothing user-visible changes. Every part keeps its file's namespace, so no call site, test
or manual reference changed; the old modules import all their parts.

| Old file (lines) | New modules (lines) |
|---|---|
| `UI/State.lean` (1,969) | re-export (46) + `State/` `Cmd` 215, `Nav` 126, `Blueprint` 85, `Doc` 208, `Record` 425, `Access` 102, `Math` 157, `Groups` 100, `TabStrip` 159, `Layout` 248, `Engine` 181, `Frame` 143, `Problems` 75 |
| `UI/EngineBridge.lean` (1,578) | overview + `hooks` (120) + `EngineBridge/` `Config` 155, `Convert` 128, `Types` 217, `Ops` 218, `Kernel` 153, `Build` 250, `Requests` 176, `Poll` 395 |
| `UI/View.lean` (1,318) | composition (227) + `View/` `StatusBar` 286, `Editor` 477, `Bars` 105, `Panes` 184, `Overlays` 173 |
| `UI/App.lean` (1,083) | terminal front end (219) + `App/` `Shell` 166, `Files` 156, `Terminal` 96, `Jobs` 314, `Commands` 170, `Loop` 119 |

- Each part imports only the modules its declarations use (computed from the built environment), so
  the parts form a DAG (directions in the decision); e.g. `App/Shell` needs only `State/Cmd`,
  `State/Record` and `Rt.Pty`, and `EngineBridge/Convert` only `Engine.Types`, `Highlight`, `State/Nav`.
- Stayed whole: `EngineBridge.poll` (one function threading `loc`/`out` and a dozen locals; cutting it
  is a rewrite, not an extraction). `Reduce` (782) and `ThemeEditor` (773) are under 800 lines and
  cohesive; no other hand-written production module is over 800 lines.
- Edits to moved code (decision §5): `private` dropped on five helpers now shared by two parts
  (`realOr`, `startGoals`, `startSemTokens`, `startNav`, `pushEvent`); one extraction, `runCmd`'s 49
  `.io` arms as `runJob` (arms text-identical, `runCmd` dispatches `.io job`); `open Ideil.Core` dropped
  in `State/Blueprint` (namespace not reachable from its imports); one stale comment dropped.
- Gates kept: `scripts/layers.txt` two `module … Shell` rows (`Ideil.UI.App.*`, `Ideil.UI.EngineBridge.*`),
  no `allow` rows; `docs/PURITY.md` rows follow their call sites (EngineBridge 2 → `Config` 1 + `Ops` 1;
  App 2 → `App.lean` 1 + `App/Files` 1; total unchanged), the Non-Lean chapter regenerated;
  `scripts/brand-allow.txt` row follows `IDEIL=1` to `App/Terminal.lean`. Lakefile untouched (the
  library globs pick the new modules up).

## Zero-diff evidence

- **Declaration dump** (a Lean script over `Ideil` + `IdeilGui.Main`: kind, type hash and value hash of
  every constant, names normalised for private prefixes, macro scopes and universe names, matcher
  auxiliaries compared by content, plus the first three components of the defining module): after the
  State, EngineBridge and View commits identical to `8e8174f` (20,137 constants); after App and on the
  `569a842` merge identical except `Ideil.UI.runCmd`'s value and the new `Ideil.UI.runJob`.
- **Check names** (`IDEIL_TEST_NAMES=1`, stdout, digits normalised, sorted) against a build of `8e8174f`:
  `ideil-test` 1076 = 1076 (the base run, three suites at once on a loaded machine, failed the timing
  check `50k first frame < 150 ms`; with it the lists are identical), `ideil-gui-test` 2980 = 2980, `ideil-engine-test` 349 = 349.
- **`R6B5aHit`**: the 33 digests identical (part of `ideil-gui-test`, passing); `tests/b5/hit-digests.txt`
  untouched.
- `scripts/layer-check.sh` PASS (276 modules, 0 exceptions, UI core 190 modules), `purity-check` PASS,
  `brand-check` PASS.

## Build time

Same machine (M2 Ultra), other agents' builds and suites running; load averages given. Full rebuild =
`.lake/build/{ir,lib,bin}` removed, then `lake build --wfail` and every test, GUI and tool executable.
Incremental = a definition appended to one small UI file, then the same build.

| | base `8e8174f` | split |
|---|---|---|
| full rebuild, round 1 | 108 s (load 10) | 85 s (load 19) |
| full rebuild, round 2 | 119 s (load 31) | 133 s (load 17) |
| `UI/DisplayMap.lean` changed (State/Math's import) | 61 s, 167 modules | 55 s, 182 modules |
| `UI/RunImage.lean` changed (View/Editor's import) | 49 s, 117 modules | 50 s, 121 modules |
| `UI/DocsUrl.lean` changed (EngineBridge/Requests' import) | 61 s, 127 modules | 37 s, 133 modules |

Within the noise of a loaded machine, no change either way. The incremental gain the smaller modules
allow does not show yet because every importer still imports the umbrella, so a change in any part
still rebuilds everything below `State`, `View` or `App`; narrowing importers to the parts they use is
the follow-up that buys it (the style pass may do it file by file).

## Lines (production Lean: `Ideil/`, `IdeilGui/`, the roots)

| | modules | lines | code lines | > 800 lines |
|---|---|---|---|---|
| before (`8e8174f`) | 244 | 57,859 | 40,405 | 6 |
| after | 276 | 58,685 | 40,585 | 2 (generated) |

+826 lines, +180 code lines: per new module the header, imports, module docstring and namespace
lines. Size distribution (modules): ≤ 100: 80 → 85, 101–200: 72 → 90, 201–400: 55 → 66, 401–600:
20 → 22, 601–800: 11 → 11, > 800: 6 → 2 (`Lang/AbbrevTable`, `UI/ThemeVsCode`, both generated). Mean
237 → 213 lines.

## For the UI style packages (C2c/C2d)

New modules (all have the header and a module docstring; header, module-doc and whitespace rules
clean; the moved code keeps its ticket references and long lines — 401 + 60 in `State/`, 213 + 46 in
`EngineBridge/`, 177 + 74 in `View/`, 169 + 40 in `App/` with the old modules' share — which the
style pass removes with the rest of `Ideil/UI`):

- `Ideil/UI/State/{Cmd,Nav,Blueprint,Doc,Record,Access,Math,Groups,TabStrip,Layout,Engine,Frame,Problems}.lean`
- `Ideil/UI/EngineBridge/{Config,Convert,Types,Ops,Kernel,Build,Requests,Poll}.lean`
- `Ideil/UI/View/{StatusBar,Editor,Bars,Panes,Overlays}.lean`
- `Ideil/UI/App/{Shell,Files,Terminal,Jobs,Commands,Loop}.lean`

All are in package C2d by `style-check.py`'s table (`Ideil/UI/` catch-all); the old modules stay where
they were (`State`, `EngineBridge`, `View`, `App`: C2d). `runJob` is the one new public declaration
(documented).

## Acceptance

Final: `scripts/accept.sh` on `039cd61` (main `569a842` merged): **ACCEPT PASS (13 checks)**, wall 407 s, GUI
lock held 111 s, 0 new crash dumps.

| check | result | seconds | summary |
|---|---|---|---|
| build | PASS | 1 | default + every test, GUI and tool executable |
| qa | PASS | 182 | QA PASS (full): unit, gui-test, engine-unit, purity, brand, style, doc-check, layer, feature coverage, crashdump |
| pty | PASS | 281 | 225 tests OK (`test_qa6_a10_big_paste_is_fast`, a timing test, failed in its shard and passed retried alone) |
| engine | PASS | 185 | engine tests 301 / 0 |
| docs-bundle | PASS | 56 | docs-build 57 pages; bundle-app OK |
| gui-smoke | PASS | 214 | gui-smoke PASS |
| gui-regress | PASS | 90 | goldens 0 px |
| mac-free | PASS | 89 | MAC SMOKE PASS |
| bundle-test | PASS | 35 | document, argv, worker PASS |
| menu-check | PASS | 15 | mac-menu-check PASS |
| mac-locked | PASS | 35 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 20 ms in 10 s idle (0 %) |
| crashdump | PASS | 5 | 0 new crash dumps |

`accept: wall 407 s; GUI lock held 111 s, waited 0 s for it; IDEIL_TEST_JOBS=8`
`ACCEPT PASS (13 checks)`

## Open notes

- The importers (66 files) still import the umbrellas; narrowing them is what makes the split pay off in
  incremental builds (see above). Not done here: it ripples through tests and the GUI shell.
- `manual/Manual/Architecture/Overview.lean` names the shell modules `Ideil.UI.App`,
  `Ideil.UI.EngineBridge`; the UI architecture chapter that follows should name the parts.
- The review's per-family `runCmd` split (`Cmd` sub-inductives) is not done: it changes `Cmd`.
