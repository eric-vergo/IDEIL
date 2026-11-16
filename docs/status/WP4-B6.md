# WP4-B6 status: the scratchpad (`#eval` / `#check` panel in the active file's context)

Branch `wt-b6` (worktree `/Users/eric/Github/IDEIL-wt-b6`, from `claude/ideil-research-scope-az6yia` at
f06bba2, merged up to its tip before acceptance). Decision file: `docs/decisions/WP4-B6-scratchpad.md`.
Entry points: `Lean: Scratchpad` (palette, Blueprint menu's last group), the panel's `[Scratchpad]` tab with
`[Run] [Clear] [History]`, `ideil-engine --scratch TEXT FILE`.

## What landed

* **Engine** (`Engine.evalScratch`, the LAST field; `Req.evalScratch` / `Resp.scratch`; Worker case;
  Supervised line; External `#[]`): `Ideil.Engine.Embedded.evalScratch` waits one goal timeout for the
  current version, takes the command state after the file's last command (`lastCmdState`; the header
  state when the file has no command), runs `Elab.IO.processCommands` on the scratch text (`Elab.async`
  off, fresh messages) in a dedicated task bounded by two goal timeouts, converts the messages with the
  file's own `convertMessages` (positions in the scratch text, sorted). Not ready → `file still
  elaborating, try again`; over budget → `scratch evaluation did not finish in N ms (a runaway #eval?
  Ctrl-R restarts the engine)`; both as error diagnostics at 0:0 (`Engine.scratchError`).
  `EngineMain --scratch TEXT FILE` prints `L:C severity: message` (external: `unavailable`). Fixtures
  `tests/engine/fixtures/scratch.lean` (`def two := 2`), `scratch.scratch.in`, `scratch.scratch.expected`
  (`1:1 info: 4`, `2:1 info: Nat.add_comm (n m : Nat) : n + m = m + n`, `3:1 info: 0`),
  `scratch.diags.expected` (empty); `run.sh` scratch section (embedded == supervised, external
  `unavailable`, three `expect_line`s).
* **UI**: `PanelTab.scratch` (every exhaustive match in `Panel.lean`, `RunPanel.lean`, `RunMenu.lean`,
  `Session.lean`; B5 adds `workQueue`/`sorries`), `Panel.buttons .scratch = [Run] [Clear] [History]`
  (B1's row, hit by `RunChrome.mouse`, hand pointer), `ScratchState` (`Ideil/UI/Scratch.lean`: input +
  codepoint cursor, history ≤ 200 with Up/Down and the draft restored, rows `›`/`✓`/`✗`, `pending?`,
  `scroll`, `draw`, `cursor?`, `rowAt`, `commandAt`), `RunScratch.lean` (`scratchKey` hooked in
  `dispatchKey` after `termKey`; `scratchMouse` after `termMouse`; `scratchMsg` before `workspaceMsg`;
  Enter → `NavKind.scratch text` tag 10 → bridge `startNav` → `EngineUpdate.scratch (id, diags)` →
  `NavAnswer.scratch` → `State.scratchAnswer`), commands `scratchpad | scratchRun | scratchClear |
  scratchHistory | scratchFill t` (`Lean: Scratchpad`, `Scratchpad: Run / Clear / History…`; `scratchFill`
  hidden, the history pick's accept), Blueprint menu `… | Scratchpad`, `View.drawPanel` + cursor lines,
  `IdeilGui.shapeAt` hand over output rows / the input. Refusals with a message: engine off, external
  engine, a read-only / non-Lean tab, an empty input.
* **History file** `~/.config/ideil/scratch` (`Ideil/Project/ScratchFile.lean`: `IDEIL_SCRATCH_HISTORY=path|off`,
  `disabled` set by `ideil-test` and `ideil-gui-test`, harness and `gui-drive.sh` default `off`;
  `AppJob.loadScratchHistory` on the first open, `AppJob.saveScratchHistory` after every run;
  `AppMsg.scratchHistoryLoaded/Saved`); `docs/MAC-APP.md` config-files row.
* **Tests**: `LeanTests/ScratchpadPanel.lean` (gui stub, 78 checks), `LeanTests/Engine.lean` (JSON round trips
  of `Req.evalScratch` / `Resp.scratch`, a live `evalScratch` on `Embedded.create`), `tests/pty/test_b6.py`
  (3 tests: eval / check / the file's `double` / an unknown identifier, Up, Ctrl-L, Esc, the history file
  and its re-read by a second instance; a runaway `#eval` reported after 10 s and Ctrl-R; `IDEIL_ENGINE=off`
  refused), `tests/gui/scratchpad_mouse.txt` (gui-smoke r14, 5 shots, the seeded history file kept).

## Acceptance (2026-11-09, on `wt-b6` merged with `claude/ideil-research-scope-az6yia`)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully (340 jobs) |
| `lake exe ideil-test` | unit: 1074 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 1061 passed, 0 failed (B6Scratch: 78 checks; B1Blueprint's menu list updated) |
| `lake exe ideil-engine-test` | engine-unit: 283 passed, 0 failed (+14: Req/Resp round trips, a live `evalScratch`) |
| `bash scripts/purity-check.sh` | purity-check: PASS (no C change, no new runtime-IO hits) |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME by ideil-test, ideil-gui-test, ideil-engine-test (exit 0 ×3) |
| `bash tests/engine/run.sh` | engine tests: 289 passed, 0 failed (was 277; scratch [embedded], [supervised], [embedded vs supervised], external `unavailable`, 3 `expect_line`s, `scratch.diags` ×5; run on e5b61ed's tree, whose merge with main only added `docs/NIGHT-LOG-4.md`) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 190 tests in 401.4 s, OK (skipped=3: the mathlib `Check/Basic.lean` tests; incl. `test_b6.py`: 3 tests, `#eval 2+2` answered in 0.29 s) |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (r14 `scratchpad_mouse.txt`: 5 shots `scratchpad_{open,history,filled,result,cleared}.png`, the seeded history file kept `#eval 2 + 2`; every earlier `*_mouse.txt` still green) |
| `bash scripts/gui-regress.sh` | gui-regress: PASS (idle-cpu 20 ms in 10 s, 0 %) |
| `bash scripts/bundle-app.sh --test` | document, argv, worker: PASS; bundle-app: OK |
| `bash scripts/mac-menu-check.sh` | **blocked**: macOS Automation permission pending (`timeout 8 osascript … System Events` timed out, exit 124; deferred to QA-2). The bar is unchanged by B6 (a Blueprint menu item); `U3Menus` and `B1Blueprint` pin it. |

## Real check (TUI, pty harness, Mathlib project `/tmp/ideil-preflight-mathlib`)

`ideil` at 140×40 on `B6Scratch.lean` (`import Mathlib`, `def b6_two : Nat := 2`; created and removed by the
check) with a temp history file, driven by the pty harness (no System Events). Latency = Enter to the `✓` row
on screen.

| Engine | Import to idle | `#eval (Finset.range 5).sum id` | `#check Finset.sum_range_succ` | `#eval b6_two + 2` | `#eval (Nat.factorial 20)` | `#check Real.pi` | runaway `#eval (List.range 100000000000).length` | Ctrl-R | after the restart `#eval 1+1` |
|---|---|---|---|---|---|---|---|---|---|
| supervised (the default) | 25.5 s | `✓ 10`, 0.27 s | `✓ Finset.sum_range_succ …`, 0.27 s | `✓ 4`, 0.27 s | `✓ 2432902008176640000`, 0.29 s | `✓ Real.pi : ℝ`, 0.29 s | `✗ scratch evaluation did not finish in 10000 ms (a runaway #eval? Ctrl-R restarts the engine)` after 10.3 s | idle again after 1.0 s (new worker) | `✓ 2`, 0.06 s |
| embedded | 35.5 s | `✓ 10`, 0.29 s | 0.28 s | 0.29 s | 0.27 s | 0.27 s | the same row after 10.3 s | **did not reach idle in 300 s**: the orphaned `#eval` task keeps allocating in-process and the fresh processor's Mathlib re-import never finished (`embedded ⟳ L1`); the instance was killed | — |

The history file held the seven commands in order (newest last). The embedded row is the documented
limitation (interpreted code cannot be cancelled, WP-08): the supervised engine, the editor's default, frees
the runaway with the worker.
**F-V (QA7-502):** the app's embedded engine now refuses scratch commands that run code (`#eval`,
`run_cmd`/`run_elab`/`run_meta`, `#guard`) up front (`Engine.guardEmbeddedScratch`, wired in
`EngineBridge.createEngine .embedded`); the engine CLI (`ideil-engine --engine embedded --scratch`) keeps
them. The embedded rows of the table above (`#eval …` → `✓ …`, the runaway row) therefore now read
`✗ #eval is not available with the embedded engine …`. `docs/decisions/WP4-FV-fixes.md`.

## Real input (dist/IDEIL.app)

**Blocked: macOS Automation permission pending (deferred to QA-2).** `scripts/mac-drive.sh` goes through
System Events, which times out for every caller on this machine. What stands in for it: gui-smoke r14 is
the real GUI binary with the real embedded engine driven by `IDEIL_GUI_SCRIPT` (no System Events):
Blueprint ▸ Scratchpad, `[History]` → the pick, a row → `#eval 2 + 2` in the input, `[Run]` → `✓ 4`,
`[Clear]` (shots `scratchpad_{open,history,filled,result,cleared}.png`, read). QA-2 steps once Automation is
granted: `open -n --env IDEIL_CONFIG=/tmp/b6/config --env IDEIL_RECENT=off --env IDEIL_THEME=off --env
IDEIL_SESSION=off --env IDEIL_SCRATCH_HISTORY=off -a dist/IDEIL.app /tmp/rok4`, a Rokicki file, Blueprint ▸
Scratchpad, `#eval` of a Mathlib term, `#check` of a project lemma, a runaway `#eval` then Ctrl-R, the
history across a relaunch (without the `off`).

## Notes

* Hot spots touched, one `-- B6` block each: `Types/Protocol/Worker/Supervised/Embedded/EngineMain/run.sh`
  (append-only), `Commands.lean` (constructors, `all`, `hidden`, `noMru`, `title`), `Run.lean`,
  `State.lean` (`AppJob`, `NavKind`, `NavAnswer`, `EngineUpdate`, `State`, `queueNavAnswers`, import),
  `AppMsg.lean`, `CodeActions.lean` (`NavAnswer.id`), `Panel.lean`, `RunPanel.lean`, `RunMenu.lean`
  (`panelJump` arm), `Session.lean` (tab names), `Update.lean` (three hooks), `View.lean` (draw + cursor),
  `App.lean` (import, two job arms, `scratch.on`), `EngineBridge.lean` (tag 10, `unavailableAnswer`,
  `startNav` arms, the external branch line, the error path), `RunNav.lean` (import, answer arm),
  `IdeilGui/Menu.lean`, `IdeilGui/Loop.lean` (`shapeAt`), `lakefile.lean` (`B6Tests`), `LeanTests/Gui.lean`,
  `LeanTests/Unit.lean` (`disabled`), `LeanTests/BlueprintBuild.lean` (Blueprint menu titles),
  `scripts/gui-smoke.sh` (r14 before the PASS line), `scripts/gui-drive.sh` env line,
  `tests/pty/harness_py.py`. `docs/PURITY.md` unchanged (no C, no new runtime-IO hits:
  `ScratchFile` uses `Ideil.Rt.IO`).
* Runaway `#eval`: the engine answers after two goal timeouts (10 s in the editor) while the task keeps
  spinning; Ctrl-R passes through the scratchpad and restarts the engine (embedded: a fresh processor,
  the old task is orphaned in-process until exit; supervised: a new worker). The watchdog's stuck rule
  needs an `update` first, so Ctrl-R is the remedy, as the plan says.
  **F-2 (QA7-202):** the supervised engine no longer waits for Ctrl-R: when the worker's answer is the
  timeout row (or no answer comes), `Supervised.evalScratch` replaces the worker at once and the row
  reads `… (a runaway #eval?); the worker was restarted`; the next command runs in the new worker.
  The embedded engine keeps the behaviour above (`docs/decisions/WP4-F2-fixes.md`).
  **F-3 (QA7-311):** the supervised engine also caps the memory a scratch evaluation may take: the
  worker's RSS is sampled every 500 ms while the answer is pending and the worker is replaced once it
  grew by more than `IDEIL_SCRATCH_RSS_MB` (8192 MB; `off` disables) over its RSS at the start
  (`✗ scratch evaluation stopped: the worker exceeded N MB of growth (RSS M MB) and was restarted`);
  QA-3 had measured 44 GB inside the 10 s window. The scratchpad's refusal on a non-Lean tab now reads
  `… open a writable .lean tab first` instead of "engine off" (QA7-308). `docs/decisions/WP4-F3-fixes.md`.

## Open items for QA-2

* The real-input check above and `mac-menu-check.sh`.
* A runaway `#eval` in the embedded engine keeps a core busy after Ctrl-R (the orphaned task); the
  supervised engine frees it with the worker. Consider `IDEIL_ENGINE=supervised` for heavy scratch use.
* Paste into the scratch input works for Ctrl-V / Cmd-V and bracketed pastes; Edit ▸ Paste from the menu
  bar is routed through `RunScratch.handle .paste` only while the panel has the focus.
* The history is global (`~/.config/ideil/scratch`), not per project (W2's session file was not used).
