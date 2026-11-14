# WP7-FX-SC status: fixes from the Scale review (RV-SC)

Branch `wt-fx-sc` in `/Users/eric/Github/IDEIL-wt-fx-sc`, from `9dc814c1`. Model: Opus. Preconditions
EN6, EN5b, FE16, FX-TR2c, FX-ENa: merged (`/tmp/ideil-merged/`). Records:
`/tmp/ideil-review/RV-SC-result.json`, `RV-SC-A.md`, `RV-SC-B.md`, `RV-SC-verdicts.md`; the
verifier's stand-in programs `/tmp/rev-rv-sc-v-{a1,a2,b1,b2,b3}/`. Scratch: `/tmp/fx-sc-*`.
Neighbour: FX-ENb changes `Poll.lean` (`restoreDoc`, labels) and `Ops.lean` (`onDocSwitched`) too.

## Plan (brief order)

1. A1: the text handed to a kept engine recorded at every hand-over; a hidden tab's reload sent to
   its kept engine; the return compares with what the engine holds.
2. B1 (with A3): a pool key stable for the life of the tab; detach by the active member's key;
   `Supervised.respawn` refuses once stopped, and a stopped engine reports an error.
3. A2: Stop Trusting stops every kept worker, server, build and served site of the folder.
4. B2 (with A5): a kind change closes the document's member of the other kind.
5. B3 (with B5): the late-Lake-answer restart resets the check bookkeeping; the outline request
   no longer consumes the one-shot note.
6. JSON nesting cap before every parse of project JSON.
7. Minor findings A4, A6, A7, A8/B8, B4, B6, B7.

## Steps

- [x] 0. Worktree, links, build directories cloned.
- [x] 1-5. Bridge: `Shared.activeKey` and `Shared.keys` (a key per tab path, kept while a tab holds
      it, `ConfigDir.canonicalPath` for a missing file); `noteActive` at every hand-over;
      `sendHidden` in the upkeep; `closeOtherKinds`; `stopRefused` from `onRestart`; the orphan
      restart; step 1b resets the check bookkeeping; `startNav` takes `lines` and `busy`.
      `Supervised.respawn` refuses once stopped; `status` reports `stoppedError` (`dc65ee2b`).
- [x] Tests: `LeanTests/KeptEngines.lean` (`ideil-engine-test --kept-engines`, 18/0);
      `LakeReuse.restartCheck` (`--lake-reuse`, 39/0).
- [x] 6. `Ideil/Core/JsonDepth.lean`, `Ideil/Project/JsonCap.lean`; every project JSON parse routed
      through it; `LeanTests/JsonNesting.lean` (`IDEIL_TEST_UNITS=JsonNesting.run ideil-gui-test`,
      15/0). Probe: Lean's raw parser overflows its stack at 8,000,000 levels (16 MB) and ends the
      process; 1,000,000 levels parse in 84 ms.
- [x] 7. Minor findings: A4 (the scenario: 180 columns; 4/6 before, 8/8 after), A6 (with B5), A7
      (canonical comparison, stale marks), A8/B8 (query prepared once, cut at 1,024 characters;
      Go to File gives up early: 18 s / 4 s per keystroke before, under 10 ms after, load 7.9),
      B4 (the hover says what the total counts; measured 1,260 MB resident against 210 MB
      footprint for two `lean` importing `Lean`), B6 (docstring, `Lean server: <folder>`), B7
      (bounded `for` loops, checked indexing). A3 was the verifier's duplicate of B1; A5 is B2.
- [x] Decision file `docs/decisions/WP7-FX-SC-kept-engines.md`, BUGS rows `RV-SC-*`.
- [x] Main `31a5740b` merged (`7dd022e5`; BUGS.md rows of both sides kept); API pages regenerated
      once (`c66134a4`).
- [x] Light gate on the merged head: `lake build --wfail` with `ideil-test ideil-gui-test
      ideil-engine-test ideil-fuzz ideil-product ideil-gui-product ideil-engine ideil`: built.
      `--kept-engines` 18/0, `--lake-reuse` 39/0, `--document-pool` 30/0, `--lake-setup` 38/0;
      stub units (JsonNesting, WorkspaceSymbols, FindReferences, TreeWalks, WorkspaceTrust,
      TrustFixes, GoalTiming, EngineStartMessages, CodeSiteUi, CodeSiteStatements) 325/0, (B9Fresh,
      B8Web, R6S5Resident, WebJumpTrust) 220/0; unit suite 1074/0; fuzz PASS (48 targets, seed 7);
      scenario 95 3/3. Static: style, brand, purity, layer, local headers, trust-suites,
      toolchain-suites, api-coverage: PASS.
- Not run: `qa.sh`, `accept.sh` (rule), the whole engine and stub suites, GUI flows (no GUI code
  changed), the engine lane `oldtclsp` beyond the two main failures noted below.

## Notes for the overseer

- The engine suite's lane `oldtclsp` fails two checks on main as on this branch, in code FX-SC
  did not change: `[Probe.lean] recovered: checked again, the goal is back` (QA10-QAEN-01) and
  `pool: Back shows the first file's diagnostics again` (the check's `" L"` matches the route tag
  ` [v4.34.1 · Lean server]`, QA10-QAEN-07). Both are in FX-ENb's plan.
- FX-ENb also had the scenario-95 lead (A4): FX-SC fixed the scenario (a terminal wide enough for
  the route's banner); the product's outline holds every symbol.
- FX-ENb adds `EngineStatus.stopped` and a ` stopped` label; FX-SC makes a shut-down supervised
  engine report `Supervised.stoppedError` as its error. Whoever merges second keeps both.

## Docs to write

- Guide, "Lean: A Worker per Open File" (`manual/Manual/Guide/Lean.lean` around line 86): the
  engine item's hover now reads `N engine workers, M MB resident in total`, lists a project's Lean
  server as `Lean server: <folder>`, and with two or more workers adds "Pages the workers share
  (the imported .olean files) count in each worker's size". *Lean: Show Engine Workers* shows the
  same heading. A file deleted, moved or renamed outside IDEiL keeps its worker while its tab is
  open; a hidden tab reloaded from the disk is sent to its worker at once; changing a project's
  toolchain stops the tabs' old workers on their next showing.
- Guide, workspace trust: **Stop Trusting** stops every kept worker, Lean server, build and served
  site of the folder at once, hidden tabs' included, whatever tab is shown.
- Guide, Go to Symbol in Workspace: rows of a file edited since its build (saved after it, or with
  unsaved changes in its tab) end with `(edited since its build)`; an open file reached through a
  link is listed once.
- Guide or architecture, project files: IDEiL reads JSON from a project and its build products
  nested at most 512 levels deep (`Ideil.Core.JsonDepth.maxDepth`); a deeper file is refused with
  "its arrays and objects are nested more than 512 levels deep (IDEiL reads at most 512): not
  read", as a malformed file is.
- Architecture, Engine (`manual/Manual/Architecture/Engine.lean` around line 476, the pool): keys
  computed once per tab path (`EngineBridge.docKey`, `Shared.keys`, `ConfigDir.canonicalPath` for a
  missing file); the active member by `Shared.activeKey`; `DocMember.text` and `gen` recorded at
  every hand-over (`noteActive`); `sendHidden` in `poolUpkeep`; `closeOtherKinds`; `stopRefused` in
  `onRestart`; a shut-down `Supervised` engine refuses `respawn` and reports
  `Supervised.stoppedError`; the late-answer restart resets the check bookkeeping; `startNav` takes
  the text's lines and `busy` from `poll`. The EN6 decision's default 5 ("the external engine stays
  outside the pool") no longer holds since EN2 (per-project members).
- Architecture, a new section or paragraph on `Ideil/Core/JsonDepth.lean` and
  `Ideil/Project/JsonCap.lean` (every project JSON parse goes through `JsonCap.parse`).
- Architecture (UI views / picker): `FuzzyScore.symbolQuery`, `symbolScoreIn?`, `maxQueryLen`;
  `Fuzzy.score` and `pathScore` give up on a query longer than the candidate.
- FEATURES rows: "a kept tab always shows its own text's results" (`--kept-engines` part 1); "a
  file renamed or deleted outside IDEiL keeps its worker" (part 2); "Stop Trusting stops the
  folder's kept workers" (part 4); "JSON nesting cap" (`JsonNesting.run`); "workspace symbols
  marked when edited since their build" (`WorkspaceSymbols.freshTests`).
- New test entry points for the testing chapter: `ideil-engine-test --kept-engines`,
  `ideil-engine-test --lake-reuse`, unit `JsonNesting.run` of `ideil-gui-test`.
- The scenario-95 change (180 columns) and why: the message line wraps upward over the panes.
