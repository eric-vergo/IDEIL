# FX-V3: colour follows the replay, a tab follows its file, the last open items on what the marks claim

Round 8, batch FX-V3. Worktree `IDEIL-wt-r8-fxv3`, branch `wt-r8-fxv3`, from main `3738f9e3` (after FX-V2).
Decision record: `docs/decisions/WP8-FX-V3-colour-and-disk.md`. Packet: `docs/review/round8/proved-packet/`
(`HISTORY.md` J4, J5, J6; `SITES.md` "Colour"; `MARKS.md` "The file behind a tab").

## Pins

| Package | Pin | Where |
|---|---|---|
| VersoBlueprint | `c6d8f2becad78f028d361d11608221a1e5fa2ac2` (trunk `v4.35.0` of `eric-vergo/verso-blueprint` with pull request #11 merged) | `generator/lake-manifest.json` (the generator rebuilt offline, `scripts/generator-build.sh`); `/tmp/rok5`, `/tmp/noper5` (manifest and package checkout moved from the local clone, `lake build`, `lake exe vbp build --output _out/site --reproducible`, nothing fetched; both sites' replay accepted, state `accepted`) |
| verso, subverso, LeAnTeX, PILean | unchanged | |

The Rokicki repository's pin of the fork can move to `c6d8f2be`.

`Ideil.Project.Scaffold.generatorManifest` embeds `generator/lake-manifest.json` with `include_str`, which
Lake does not track: after a pin move the module's build products must be removed (`find .lake/build -path
'*Ideil/Project/Scaffold.*' -delete`) before the build, or the binaries keep the old pins (the stub unit
"create from code: the compiled-in pins are generator/lake-manifest.json's" catches it).

## The fork

Branch `feat/replay-colours` from `v4.35.0` (`b2399ad3`), four commits, pushed to `origin` only; pull request
#11 of `eric-vergo/verso-blueprint`, merged with a merge commit: trunk head `c6d8f2be`.

- `Informal.StatusColors.successColors`, `replayScopeCss`: every success colour has a neutral and an accepted
  value; green only inside `bp_replay_accepted` / `data-bp-replay-scope="accepted"`.
- `Informal.ReplayView` (the standing of each node, the site's state), `Replay.siteState`, `Graph.NodeReplay`
  and `NodeData.replay`; the Project Stats page, the Blueprint Summary, the graph's legend and every node block
  carry their state; the words beside counts and legend entries.
- `Data.LiterateDef.module`, `CodeDeclData.module`, `BlockCodeData.modules` / `unplaced`: a code block's
  declarations record their module.
- `tests/harness/preview_runtime_showcase/check_blueprint_code_panels.py`: the spacing check reads the style
  rules of the code lists.
- Tests: `tests/VersoBlueprintTests/BlueprintKernelReplay.lean` (two new sections),
  `tests/browser/test_kernel_replay_colours.py` with `tests/browser/replay_site_fixture`.

Run at the branch head (GNU coreutils and bash 5 first on `PATH`, an artifact cache of its own,
`LAKE_RESTORE_ARTIFACTS=true`): `lake build` 1,418 jobs exit 0, `lake test` exit 0; the integration checks
`check_lean_run_external_markup`, `check_embedded_asset_cache`, `check_vbp_failure_protocol` exit 0; the panel
regression check on the built showcase site exit 0 (the version before: FAIL); `check_source_schema` not run (no
`jsonschema`). Browser suite (Chromium, the root checkout's venv, packages of the test blueprints seeded from
the worktree, git limited to local transports, nothing fetched): 146 passed, 6 failed, 146 skipped; the six are
the known baseline (slides static shell, two graph layout, docstring Markdown, proof-uses panel, grouped uses
alignment); the six new cases pass.

An independent check (a Sonnet agent that wrote none of it) read four built sites (accepted, rejected, no
replay, no checker) in headless Chromium, light and dark: no greenish computed colour on any page of the three
sites without an accepted replay; every count and legend entry that is green on the accepted site carries the
words on the others; the rejected headline is in the error state; no check mark and no "proved" verdict
outside the accepted site. Its doubts: the module docstring of the fixture's own solution file says "proved"
(the author's text, shown as written); the graph canvas of a rejected site looks like that of an unreplayed
one (grey; the legend and the node view say which).

## IDEiL

- `Ideil/UI/App/Loop.lean` `afterTick`, `Shell.diskPollMs`, `Ideil/UI/RunDisk.lean` (`DiskAction.gone`,
  `goneDoc`, `goneText`), `Ideil/UI/App/Files.lean` `checkDisk`: every open tab is compared with the disk every
  two seconds; a file that is gone leaves unsaved changes.
- Tests: `LeanTests/VerdictOracle.lean` (operations `disk` and `gone`, the file's text for the stronger mark,
  `planted`, `diskUnits`), `LeanTests/EditorFileRegressions.lean`, `LeanTests/Unit.lean` (the gutter checks
  brought to the dash, which FX-V2 left failing in the unit suite), `tests/pty/test_verdict_currency.py` (ten
  cases: four on files changed on disk, one on a worker that stops again), the flow `replay`
  (`tests/gui/t1b_web_replay.txt`: computed colours of the bar, the page and the graph's nodes per state).
- Golden `tests/gui/golden/pane_math.png` re-recorded (38 px: the gutter's double tick and "embedded idle");
  the other thirteen at 0 px.
- Manual: Guide/Files, Architecture/UiEditing, the API page of `RunDisk`.

## What was run

On the final tree unless said, the M2 Ultra (24 cores); load is the 1-minute average at the start and end.

| Check | Result | Load |
|---|---|---|
| `LEAN_NUM_THREADS=8 lake build --wfail` and the nine executables | exit 0 (1,621 jobs) | 2 to 4 |
| `bash scripts/qa.sh --quick` in a gate slot | second run: every stage ok except `style` (one line of 101 columns, fixed after it; `style-check.sh` then PASS, the unit suite again 1,095 passed). First run: `unit` 3 failed (stale since FX-V2, fixed), `gui-4` 1 failed (the embedded pins, see Pins), `purity`, `style`, `api` (fixed), `gui-3` ok on its retry (see Not closed) | 3.2 to 4.1; 3.2 |
| stub suite (`ideil-gui-test`, four shards in `qa.sh`) | 6,507 passed, 0 failed | as above |
| unit suite (`ideil-test`) | 1,095 passed, 0 failed | |
| engine suite (`ideil-engine-test`) | 683 passed, 0 failed | as above |
| pty suite (in `qa.sh`) | 345 tests, OK, 9 skipped | as above |
| `tests/pty/test_verdict_currency.py` | 10 of 10 | 1 to 2 |
| `VerdictOracle.run` alone, 6 times, then 32 times sixteen at a time | 12 of 12 checks each time | up to 16-fold |
| fuzz stage, proofs (`proofs-check.sh`), `docs-build.sh` (539 pages), provenance, the static and documentation checks (in `qa.sh`) | ok | as above |
| `gui-regress.sh --no-idle`, hidden | PASS, 9 flows; goldens 14 of 14 (13 at 0 px, `pane_math` 0 px after its re-recording) | 0.8 |
| `gui-smoke.sh`, hidden | PASS, 102 jobs, 0 failed (`figures` skipped by its runner) | 2.3 to 4.0 |
| `tests/gui/t1b.sh codesite replay stats nodeview policy staticmath` | PASS: `codesite` on clones of Rokicki, Noperthedron, the Prime Number Theorem copy and the statements fixture, `replay` (four states, with the colour checks), `stats` and `nodeview` on the rebuilt Rokicki and Noperthedron sites, `policy`, `staticmath` | 4 to 3.2 |

Not run: `idle_cpu` of `gui-regress.sh` (it needs a visible frontmost window), `accept.sh`, `test_stress.py`,
a third whole `qa.sh` after the last one-line fix.

## Not closed

- **One oracle violation seen once, not reproduced.** In the first `qa.sh` run (four stub shards beside the
  other stages) `VerdictOracle` reported, at seed 424242: "after undo: tab 0 shows passed but the last
  re-check was some ("aabdiskU154\n", 6, true) (text "aadiskU154\n")": a double tick on a text whose
  stand-in engine last re-checked another text. It passed on the stage's retry and in 38 further runs (32 of
  them sixteen at a time). Not explained: either a race in the bridge between an undo and a re-check's answer
  or a kept label, or an artifact of the stand-in under a stalled scheduler. The operation mix changed with
  this batch (two operations added), so earlier runs did not take this path.
- A node whose proof rests on a project axiom or on compiled code is counted, and under an accepted replay
  filled green, as "Lean complete", while its mark is `⚠`.
- A file replaced by one with the same modification time to the nanosecond is not noticed; a reloaded file
  ends at the dash until it is saved from IDEiL.
- The graph canvas of a rejected site and of an unreplayed one look the same (grey); the difference is in the
  legend, the node view and the Project Stats page.

## Not verified

- The fork's browser suite in WebKit or Firefox; `check_source_schema`; `lake comparator`.
- `figures` and `bundle-codesite` flows; `idle_cpu`.
- The GUI was not driven by hand for the disk cases: they are covered by the stub loop (the oracle) and the
  terminal UI with a real engine; packet row X4c has no GUI shot, and M7 is still not retaken.
- The colours on a project on Lean 4.36, and the slides and work-queue pages in a browser.
- One run of the unit suite by hand started without the scratch home (the isolation script was sourced from
  another folder); `qa.sh`'s own runs were isolated.

## Defaults taken, pending the owner's review

The five of `docs/decisions/WP8-FX-V3-colour-and-disk.md`.
