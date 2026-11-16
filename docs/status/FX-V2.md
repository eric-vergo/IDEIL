# FX-V2: a kernel replay behind "proved", a dash for "no errors reported", one story with the kernel off

Round 8, batch FX-V2. Worktree `IDEIL-wt-r8-fxv2`, branch `wt-r8-fxv2`, from main `0d865a4a` (after R8-CL1).
Decision record: `docs/decisions/WP8-FX-V2-replay-and-marks.md`. It closes the review packet's findings
`MATRIX.md` row M10 and `MARKS.md` O-1 and O-2 (`docs/review/round8/proved-packet/HISTORY.md` J, J2, J3).

## Pins

| Package | Pin | Where |
|---|---|---|
| VersoBlueprint | `b2399ad3766b8cf44d92fcc8adea53ab76300c22` (trunk `v4.35.0` of `eric-vergo/verso-blueprint` with pull request #10 merged) | `generator/lake-manifest.json` (the generator rebuilt offline, `scripts/generator-build.sh`); `/tmp/rok5`, `/tmp/noper5` (manifest and package checkout moved from the local clone, `lake build`, `lake exe vbp build --output _out/site --reproducible`, nothing fetched) |
| verso, subverso, LeAnTeX, PILean | unchanged | |

The Rokicki repository's pin of the fork can move to `b2399ad3`: its site then runs the replay
(`lake exe vbp build`).

## The fork

Branch `feat/kernel-replay` from `v4.35.0` (`2904f44c`), four commits, pushed to `origin` only; pull request
#10 of `eric-vergo/verso-blueprint`, merged with a merge commit: trunk head `b2399ad3`.

- `Informal.Stats.replayBuild` (`src/VersoBlueprint/Stats/RunReplay.lean`): the toolchain's `leanchecker` on the
  project's compiled modules, in a process of its own, `nice`, a time limit, a record of accepted modules keyed
  by SHA-256 (`Lib/Sha256.lean`); `Informal.Replay` (the result and its words); `ProjectStats.replay`,
  `Headline.solutionModules`, `HeadlineTheorem.conditionsMet` (was `proved`), schema version 4.
- `vbp build` passes `--kernel-replay` to the generator (`--no-kernel-replay` switches it off); `vbp code-site`
  replays unless `--no-kernel-replay`; a generator run directly replays only when asked.
- Headline verdicts `proved` / `rejected` / `not-replayed`, the line under the verdict, the band "Kernel
  replay", node marks `✓` / `◇` / `⊘`, the header link's symbol.
- Tests: `tests/VersoBlueprintTests/BlueprintKernelReplay.lean` with the fixtures
  `ComparatorFixtures/Forged`; the existing wording tests state their replay.

Run at the branch head (GNU coreutils and bash 5 first on `PATH`, an artifact cache of its own,
`LAKE_RESTORE_ARTIFACTS=true`): `lake build` 1,415 jobs exit 0, `lake test` exit 0; the integration checks
`check_lean_run_external_markup`, `check_embedded_asset_cache`, `check_vbp_failure_protocol` exit 0;
`check_source_schema` not run (it needs the Python package `jsonschema`, which is not installed here). Browser
suite (Chromium, the root checkout's venv, packages of the test blueprints seeded from the worktree, git limited
to local transports): 140 passed, 6 failed, 140 skipped; the six are the known baseline (slides static shell,
two graph layout, docstring Markdown, proof-uses panel, grouped uses alignment).
`scripts/validate-test-blueprints.sh` also reports its panel regression check failing on trunk: it greps the
page for `padding-left: 1.1rem`, which the claims stylesheet has had since pull request #7; not changed here.

## IDEiL

- `Ideil/UI/State/TabCheck.lean`: `elaborated` is a dash and claims no kernel verdict; with Lean's own kernel
  switched off the mark follows what was checked; `outdated` is `Δ`; the doc strings the manual's figure reads.
  `Chrome.declGlyph`, `PxGutter`, `PxTabs`, `RunMouse.declStatusText` follow.
- `Ideil/UI/EngineBridge/Poll.lean`: `stoppedAgainNote` (the error message of a worker that stops again
  after its one automatic restart says so).
- `Ideil/Project/CodeSite.lean`: `replayEnv` (the replay's record beside the generated site, its limit inside
  the generator's).
- Manual: Guide/Marks, Window, Lean, Editing, Blueprint; the API pages.
- Tests: `LeanTests/TabCheckStates.lean`, `CheckedWords`, `VerdictCurrency`, `StatusBarHidden`, `GuiFeatures`,
  `ScrollbarsTabsMouse`; `tests/pty/test_verdict_currency.py` (a fifth case: the kernel switched off);
  scenario `74_decl_marks`; the flow `replay` (`tests/gui/t1b.sh`, `t1b_web_replay.txt`,
  `tests/fixtures/replay-states`), in the default flow list.

## Replay cost, measured

`leanchecker` of Lean 4.35.0, the M2 Ultra (24 cores), one run each.

| Project | Modules | Replay alone, whole project (load 12 to 15) | Site build without / with a first replay / with every module recorded |
|---|---|---|---|
| the example port | 3 (2 in the site) | 7 s | see the generation times below |
| Rokicki's constant, written blueprint | 17 | 35 s | `vbp build` 114 s (it also rebuilt the generator's library) / 45 s / 22 s, load 5 |
| Noperthedron, written blueprint | 63 | 158 s | `vbp build` 38 s / 77 s / 20 s, load 6 to 11 |
| the Prime Number Theorem copy | 104 | 267 s | see the generation times below |

Generation of a site from code in IDEiL (`ideil-engine --code-site`, extraction included), on copies:

| Project | Without a replay | With a first replay | With every module recorded | Load |
|---|---|---|---|---|
| the example port | 5 to 10 s | 13 s | 7 s | 5 to 8 |
| the Prime Number Theorem copy | 93 to 127 s | 387 s | 130 s | 3 to 12 |

So a first replay costs about 5 s (2 modules), 23 s (17), 40 s (63) and 260 s (104) on this machine, and a
recorded one the time to hash the project's compiled files and to list the search path. The largest stays
inside IDEiL's 480 s; a project several times its size would get "did not finish within 480 s".

## What was run

- `bash scripts/batch-gate.sh --id FX-V2 --targets "ideil ideil-gui ideil-engine ideil-test ideil-gui-test
  ideil-engine-test ideil-product ideil-gui-product" --units
  "TabCheckStates.run,CheckedWords.run,VerdictCurrency.run,VerdictOracle.run,StatusBarHidden.run" --test
  "<tests/pty/test_verdict_currency.py>" --frames --manual --proofs`: **BATCH GATE PASS** on the final tree
  (the third run: the first failed on two long lines, a missing coverage line and a unit name that does not
  exist; the second passed before the last change of the engine error's message). Not run (left to the
  sentinel): auto-blueprint crashdump dmg-build engine-unit fuzz fuzz-build gui-<k> gui-timing provenance pty
  unit unit-timing.
- The whole stub suite (`ideil-gui-test`): 6,582 passed, 0 failed. The frame and hit digests' guards pass
  unchanged: no recorded frame draws the mark that changed, so no digest was re-recorded.
- The pty suite (`tests/pty/run_par.py`): 340 tests, OK, 5 skipped. `tests/pty/test_verdict_currency.py`: 5 of 5.
- Flows, hidden instances (`tests/gui/t1b.sh`): `replay` (the four states), `nodeview` and `stats` on the
  rebuilt Rokicki and Noperthedron sites, `staticmath`, `policy`, and `codesite` on clones of Rokicki,
  Noperthedron, the Prime Number Theorem copy and the statements fixture, with the Rokicki copy's own generator
  at the new pin: PASS. A first `codesite` run with the fork worktree's generator failed on the missing theme
  switch: that generator is built against upstream Verso, which has none; it is not what the flow is for.
- An independent check of the fork's five states on built sites in headless Chromium (a Sonnet agent that wrote
  none of it): every expected sentence, token and colour found; "proved" as a verdict and a check mark only on
  the accepted site. A second agent retook the packet's shots and read each row's sentences from the pages and
  the app.

## Not verified

- `figures`: skipped by its own runner (no built PILean example on this machine). `bundle-codesite`: not run
  (it needs a built test bundle).
- `gui-regress.sh` (the GUI goldens) was not run in this batch. Run since (batch FX-V3): one golden,
  `pane_math`, showed a changed mark and was re-recorded.
- The fork's `check_source_schema` (no `jsonschema`), its browser suite beyond the baseline's six known
  failures, and `lake comparator` (Linux).
- The engine error's new words for a worker that stops again after its restart were not seen in a run in
  this batch; seen and tested since (FX-V3).
- Packet row M7 was not retaken. A tab of a file changed on disk while hidden was seen to keep its mark in the
  terminal until shown (the helper's observation; the `Δ` mark was seen in the GUI after Replace in Files):
  fixed since (FX-V3).
- The replay on a project on Lean 4.36: the checker is the same source there; not run.
- The independent check found, outside the rule under test: the graph's fills, the progress bars and the
  Blueprint Summary stayed green and said "Lean complete" / "Fully closed" on a site whose replay rejected the
  build: fixed since (FX-V3, fork pull request #11).

## Defaults taken, pending the owner's review

The seven of `docs/decisions/WP8-FX-V2-replay-and-marks.md`, and its section "Not closed".
