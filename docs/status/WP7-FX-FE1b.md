# WP7-FX-FE1b: Feel 1 QA fixes, editor behaviour

Package FX-FE1b (round 7, fix package of the Feel track after the QA pass QA-FE1, part "editor
behaviour"). Worktree `/Users/eric/Github/IDEIL-wt-fx-fe1b`, branch `wt-fx-fe1b`, from main
`52c59dee`. Preconditions on main: FE15, FE16, FE4, FE5 (markers in `/tmp/ideil-merged/`).
Record: `/tmp/ideil-qa/QA-FE1-result.json`, `/tmp/ideil-qa/PASS-QA-FE1.md`,
`/tmp/ideil-qa/QA-FE1/` (with `recheck/`). Decisions:
`docs/decisions/WP7-FX-FE1b-editor-behaviour.md`. Bug rows: `docs/qa/BUGS.md`, block FX-FE1b.

## Items and state

| # | Item | State | Tests |
|---|---|---|---|
| 1 | QA10-QAFE1-02 smart case and non-ASCII capitals (Replace in Files rewrote lowercase letters) | done | `LeanTests/SmartCase.lean`, scenario 145 |
| 2 | QA10-QAFE1-01 keys and commands that leave caret, text, tab and group keep the editor's scroll | done | `LeanTests/ResizeScroll.lean` checks 8, 9; scenario 146 |
| 3 | QA10-QAFE1-04 Go to Symbol in Workspace: query in the tick of its key, answer wakes the loop | done | `LeanTests/SymbolTiming.lean`; timing runs below |
| 4 | QA10-QAFE1-07 wheel during a drag selection extends the selection | done | `LeanTests/Wheel.lean` part 5 |

All four reproduced first on the base build (the QA pass's hidden GUI scripts and the timing script,
`/tmp/fx-fe1b-gui/`, `/tmp/fx-fe1b-ws/`) and re-run on the fixed build.

## What changed

1. `Ideil/Core/Regex.lean`: `isCapital` (a character `foldCase` changes); `hasUpperLiteral` uses it.
   `Ideil/UI/Find.lean`: `SearchQuery.caseOn` uses it (the one line this package touches there).
2. `Ideil/UI/Update.lean`: `revealWanted` and `revealAfterKey (s before) (cmds)` (same name, new
   argument and rule) at the end of `keyEvent`, its dialog arm and both arms of `menuCommand`. The
   pane-size changes clamp instead of revealing: `Reduce.lean` (cell divider drags), `RunSplit.lean`,
   `RunTree.lean`, `RunInfoview.lean`, `RunChrome.lean` (`toggleMaxPanel`), `RunBounds.lean`.
   `RunPanel.lean` `findShow` reveals the match it goes to itself.
3. `Ideil/UI/App/Shell.lean`: `Hooks.pollSymbols`; `Ideil/UI/App/Loop.lean` `afterTick` runs it on
   every tick after `pollGoals` (answer frames). `Ideil/UI/EngineBridge/Symbols.lean`: `pollWsTick`;
   `startWsSymbols` wakes the loop (`answerWake`) after its `finally`. `Poll.lean` no longer runs the
   workspace symbol step; `EngineBridge.lean` wires `pollSymbols`.
4. `Ideil/UI/State/Record.lean`: `State.dragMouse?`; `Reduce.lean`: `dragAfterWheel`, set at the
   text or gutter press and every select-drag motion, cleared at the release, applied after the
   editor's wheel arm.
5. Tests: `LeanTests/SmartCase.lean`, `LeanTests/SymbolTiming.lean` (new, `lakefile.lean` rows in
   the FX-FE1b block), additions to `ResizeScroll.lean`, `Wheel.lean`, the helper `pollAnswer` of
   `WorkspaceSymbols.lean` (polls the new hook too); selector `IDEIL_FXFE1B_ONLY=1` in
   `LeanTests/Gui.lean` (these modules plus the 25 modules that check the editor's scroll);
   scenarios `145_smart_case_greek.txt`, `146_scroll_kept_by_commands.txt`.

What each new test catches on the unfixed code (not run there, by the owner's rule):
- `SmartCase` rule checks: `caseOn "Ω"` was false (80 capitals, only 26 recognised); find bar and
  project search counted `Γ` twice in `-- Γ and γ`; the property found `γ` for `Γ`; the shared-loop
  flow wrote `-- G and G` and counted 6 for `Γ`.
- `ResizeScroll` 8: every named command and key moved the first shown line to 0; at the end Toggle
  Panel moved it by 14 lines; cell divider drags revealed. 9: the sweep lists every such command.
- `SymbolTiming`: the query did not start on a tick without an engine poll; no wake; the answer was
  not applied on such a tick.
- `Wheel` part 5: the caret stayed at the press's line after the notches and after the release.
- Scenario 145: `[Search (6)]` instead of 4 and the replaced files with `G` for `γ`; 146: row 0 back
  to line 1 after Ctrl-B.

## Measurements (key to row drawn, Go to Symbol in Workspace, 21 queries, `/tmp/pnt7-fx-fe1b`)

Hidden instance (`docs/qa/round7/tools/qa2_run.sh`, the re-checker's `time-pnt.txt` and `times.py`),
under the machine-wide timing lock, the test build `ideil-gui`.

| Run | Load | Total median | Total max | Over 200 ms | Key to start median | Answer to row median |
|---|---|---|---|---|---|---|
| before (base `52c59dee`) | 13.2 | 200 ms | 226 ms | 5 of 21 | 91 ms | 95 ms |
| after, run 1 | 5.8–7.4 | 26 ms | 100 ms | 0 | 0 ms | 12 ms |
| after, run 2 | 5.8–7.4 | 34 ms | 108 ms | 0 | 0 ms | 13 ms |

The search itself: median 14–17 ms, `a` 89–97 ms. To re-measure on a quiet machine in the end batch. These key-to-row figures predate the 200 ms wait after the last key (decision 108): they exclude it, and a key-to-row time now includes it; not measured again.

## Hidden GUI re-runs on the fixed build (the QA re-checker's scripts)

- QA10-QAFE1-01: Toggle Panel, Toggle Sidebar, Toggle Infoview, Problems, C-j, the palette and Esc,
  Esc, Copy with nothing selected: `sl=111` before and after (was 0); at the end `sl=4958` kept (was
  4972); resize and zoom unchanged.
- QA10-QAFE1-07: A (GLFW wheel), B, C (scripted wheel): the caret `21:11` after the notches and after
  the release (was `8:10`).
- QA10-QAFE1-02: find bar `Γ 1/1` with and without regex, `Ω 1/1`; Replace in Files `Γ` → `G` on a
  closed `-- Γ and γ`: `Replace 1`, the file `-- G and γ`; Find in Files on the pnt7 copy: Ω 11,
  Δ 21, Γ 304, ω 48 (the truth of `search_truth.py`).

## Log

- Worktree set up (symlinks, APFS clones of `.lake`, `manual/.lake`, `proofs/.lake/packages`).
- Items 1, 2, 4, 3 committed one by one with their tests; the find bar's reveal of a match already
  under the caret added after the reveal rule (VS Code reveals the match).
- Light gate before the merge: the selector 1614 passed; `ideil-test` 1082 passed; every terminal
  scenario (138, a run meant for a subset that took them all) passed; `test_f3r4.py` 4 passed.
- Main merged (`c07ee8cb`; conflicts in `LeanTests/Gui.lean` and `docs/qa/BUGS.md`, both sides
  kept). After the merge: `lake build --wfail` and `ideil-test ideil-gui-test ideil-gui ideil
  ideil-engine ideil-product ideil-gui-product` build; `IDEIL_FXFE1B_ONLY=1` 1582 passed;
  `IDEIL_FE17_ONLY=1` 633 passed (the hit digests); `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1` 229
  passed (TH14, TH15); `ideil-test` 1082 passed; scenarios 145, 146, 66, 03, 08, 37, 64, 78, 92,
  111, F1b_QA5-07/08/13 and `test_f3r4.py` pass; the hidden GUI re-runs repeat the results above;
  style, brand, purity, layer, local headers, walk, GUI flows, trust suites, toolchain suites pass.
- From main, not this package: `W5ThemeMouse` fails four checks after the merge (a press on the
  theme designer's preview selects `Selection.seed background` instead of the token, "W5: press on
  the preview's theorem selects token.keyword, on the hint row"), passing before the merge; main
  brought FX-THa's preview decode in a map job, which the pure reducer test does not run. Left out
  of this package's selector.
- Main merged again (`ed7bc6c8`, FX-BN; then DOC5d, a clean merge of manual pages, FEATURES rows
  and `api-coverage.sh`). On the merged head: `lake build --wfail` and the seven executables above
  build; `IDEIL_FXFE1B_ONLY=1` 1582 passed; `IDEIL_FE17_ONLY=1` 638 passed;
  `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1` 229 passed; `ideil-test` 1075 + 7 timing passed;
  scenarios 145 and 146 (five runs each), 66, 08, 37, 64, 78, 92, 111, F1b_QA5-07/08/13 and
  `test_f3r4.py` pass; scenario 03 timed out at its first launch once (the first run after the
  machine came back up) and passed twice alone; style, brand, purity, layer, local headers, walk,
  GUI flows, trust suites, toolchain suites pass.
- Scenario 145 waited `sleep 1` before each replacement, which the harness reads as 1 ms, so the
  replacement could arrive while the project search was still running ("The search is still
  running"); it now waits 2000 ms (the terminal UI shows no mark of a finished search).

## Not done (for the owner's list; what each would take is in the decision file)

- Find in Files searching as you type (QA10-QAFE1-06, a recorded design).
- Go to File on a file open in the other group: VS Code opens it in the active group.
- A build's output line on the next background frame (the documented hold).

## Docs to write

- Guide, Search (`manual/Manual/Guide/Search.lean` line 65): smart case — "a query with a capital
  letter" now means a capital as the matcher folds it: ASCII, Latin-1 (`À`–`Þ`) and basic Greek
  (`Α`–`Ω`) capitals make the query case-sensitive, in the find bar, Find in Files and Replace in
  Files, literal and with `.*`; Cyrillic, accented Greek capitals and the mathematical letters
  (`𝔸`, `ℝ`) have no case and are matched exactly (line 137 says what folding covers; add "and only
  those count as capitals").
- Guide, Editor or Window (where scrolling is described): commands and keys that neither move the
  caret nor change the text (toggling the side bar, panel, infoview, Problems, Esc, Copy without a
  selection, dragging a divider) leave the editor's scroll where it is, as a window resize does; a
  typed character, a caret move, a tab or group switch and a jump still bring the caret into view;
  the find bar always shows the match it goes to.
- Guide, mouse (Window or Editor): turning the wheel while dragging a selection extends the
  selection to the text under the pointer.
- Architecture, UI reducer (`manual/Manual/Architecture/UiReducer.lean` lines 55–58): the sentence
  "the editor scrolls to its caret unless the key was meant for another pane and left the editor as
  it was (`revealAfterKey`)" is wrong now: `State.revealAfterKey` (with `State.revealWanted`) ends
  every key, menu command and dialog answer, and reveals only when the caret, the text
  (`Cmd.docChanged`), the tab, the group changed or a jump asked for it; otherwise it clamps
  (`clampScroll`). Pane-size changes clamp. Mouse events: `dragAfterWheel` and `State.dragMouse?`.
- Architecture, UI shell (`manual/Manual/Architecture/UiShell.lean` lines 169–171): the hooks list
  gains `Hooks.pollSymbols`, run on every tick after `pollGoals`; its answers mark the frame an
  answer's (`Shell.answerFrame`).
- Architecture, Project, Workspace Symbols (`manual/Manual/Architecture/Project.lean` § Workspace
  Symbols) and the engine bridge chapter: the workspace symbol step runs on every tick
  (`EngineBridge.pollWsTick`), no longer in `Hooks.poll`; a finished search wakes the frame loop
  (`answerWake`) after it is marked finished.
- Architecture, Regex (`manual/Manual/Architecture/Regex.lean` line 72): smart case's capital is
  `Ideil.Core.isCapital` (what `foldCase` changes), so smart case and folding agree.
- API pages: new public declarations `Ideil.Core.isCapital`, `Ideil.UI.State.revealWanted`,
  `Ideil.UI.State.dragAfterWheel`, `Ideil.UI.EngineBridge.pollWsTick`, the fields
  `Ideil.UI.Hooks.pollSymbols` and `Ideil.UI.State.dragMouse?`; `State.revealAfterKey` takes a third
  argument (`cmds`). Regenerate with `bash scripts/api-coverage.sh --update`.
- FEATURES rows: "Smart case counts non-ASCII capitals (Greek, Latin-1)" — `LeanTests/SmartCase.lean`,
  scenario 145; "Commands that leave the caret keep the editor's scroll" — `LeanTests/ResizeScroll.lean`
  (checks 8, 9), scenario 146; "The wheel during a drag selection extends it" — `LeanTests/Wheel.lean`
  part 5; "Go to Symbol in Workspace answers in the frame after the search" — `LeanTests/SymbolTiming.lean`.
- No screenshots are stale (nothing drawn differently in a recorded state).
