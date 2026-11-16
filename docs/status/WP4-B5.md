# WP4-B5 status: blueprint work queue + project-wide sorry tracker (both shells)

Branch `wt-b5` (worktree `/Users/eric/Github/IDEIL-wt-b5`, from `claude/ideil-research-scope-az6yia` at
fe95eed = B1, B2, B4, B6, M1 merged; main had not moved at acceptance). Decision file:
`docs/decisions/WP4-B5-work-queue-sorries.md`. Entry points: `Blueprint: Work Queue` and `Lean: Sorry
Tracker` (palette, the Blueprint menu's last group), the status item `? N sorries` (both bars, clickable),
the panel's `[Work Queue (N)]` / `[Sorries (N)]` tabs with their `[Refresh]` row.

## Acceptance (2026-11-09, on the branch tip merged with `claude/ideil-research-scope-az6yia`)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully (360 jobs). |
| `lake exe ideil-test` | unit: 1073 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 1330 passed, 0 failed (B5Sorries: 90 checks; B1Blueprint / B6Scratch: the Blueprint-menu expectations updated) |
| `lake exe ideil-engine-test` | engine-unit: 283 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no new C, no new runtime-IO sites; `sorryHits` reads through `Ideil.Rt.IO`) |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME by ideil-test, ideil-gui-test, ideil-engine-test (exit 0 ×3) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 194 tests in 400.6 s, OK (skipped=3: the Mathlib tests, no preflight checkout); incl. `89_sorry_tracker`, `90_work_queue` (also alone) |
| `bash scripts/gui-smoke.sh` | gui-smoke: PASS (r17 `work_queue_mouse.txt`: 3 shots, no fake process left; r18 `sorry_tracker_mouse.txt`: 3 shots, `[Sorries (3)]`, `? 3 sorries`) |
| `bash scripts/gui-regress.sh` | idle-cpu: PASS, gui-regress: PASS |
| `bash scripts/bundle-app.sh --test` | document: PASS, argv: PASS, worker: PASS, bundle-app: OK |
| `bash scripts/mac-menu-check.sh` / real input | blocked: macOS Automation permission pending (deferred to QA-2); `timeout 8 osascript … System Events` timed out (exit 124). The menu change (Work Queue, Sorry Tracker before Scratchpad) is pinned by `B1Blueprint`, `B6Scratch` and `B5Sorries`. |

Mouse-only proofs (gui-smoke r17 / r18, 140×40, chrome on; cells pinned by `LeanTests/SorryTracker.lean`
`ScriptCells`):

* `tests/gui/work_queue_mouse.txt` on the fake toolchain of `tests/fixtures/blueprint/mkproj.sh` with the
  fixture `_out` copied in (embedded engine): Blueprint ▸ Work Queue reads the manifest (no reader tab) →
  `[Work Queue (1)]`, the `[Refresh]` row and `? proof lemma lem_b — Lemma 1.2` (shot `work_queue_open.png`);
  the click on the row → `A.lean` Ln 6 (`…_jumped.png`); the click on `[Refresh]` → the site read again,
  the same row (`…_refreshed.png`). Cells `wqRefresh` (31, 29), `wqRow0` (32, 30).
* `tests/gui/sorry_tracker_mouse.txt` on two files with three `sorry` (plus one in a line comment and one in
  a block comment; engine off): Blueprint ▸ Sorry Tracker → `[Sorries (3)]`, `[Refresh]`, the rows `? A.lean:2:3
  a1`, `? A.lean:4:17  a2`, `? B.lean:2:23  b1`, the status item `? 3 sorries` (`sorry_tracker_open.png`); the
  click on the third row → `B.lean` Ln 2, Col 23 (`…_jumped.png`); `[Refresh]`, then the click on the status
  item → the tracker again (`…_status.png`: the message `3 sorries in the project`). Cells `soRefresh`
  (31, 29), `soRow2` (32, 32), `soStatus` (19, 39).

Terminal proofs: `tests/scenarios/89_sorry_tracker.txt` (three files, four real `sorry` and three decoys →
`[Sorries (4)]`, `| ? 4 sorries`, Down Down Enter → `B.lean` Ln 2 Col 23, `trivial -- ` typed before the
sorry + Ctrl-S → `[Sorries (3)]`, `| ? 3 sorries`) and `90_work_queue.txt` (the fixture `_out`: `[Work Queue
(1)]`, `? proof lemma lem_b — Lemma 1.2`, Enter → `A.lean` Ln 6).

## Real output (the Rokicki copy `/tmp/rok4`, B2's real site in `/tmp/rok4/_out`)

Through the pty harness (`.lake/build/bin/ideil /tmp/rok4/blueprint/README.md`, 160×50, embedded engine,
`IDEIL_CONFIG=/tmp/b5/config`, recent / theme / session / scratch history off; script kept out of the repo):

* `Lean: Sorry Tracker`: the scan of the whole copy (`.lake` skipped) answered in 0.5 s with **one** row,
  `? Comparator/Challenge.lean:26:3  rho_irrational`, the plain bar `| ? 1 sorry`, the message `1 sorry in
  the project`. `grep -rnw sorry --include='*.lean' /tmp/rok4 | grep -v '^\S*:\s*--' | grep -v /.lake/` finds
  the same single line (`Comparator/Challenge.lean:26:  sorry`). Enter opened `Challenge.lean` at `Ln 26, Col 3`
  (the line reads `  sorry`).
* `Blueprint: Work Queue`: the manifest (schema 9, 58 nodes, all `formalized`) was read in 0.9 s;
  `[Work Queue (0)]` with the hint `Nothing to do: every blueprint node is formalized ([Refresh] re-reads the
  site)`, message `Work queue: 0 items (58 nodes)`; no reader tab opened.

## Notes

* New modules: `Ideil/UI/Sorries.lean` (scanner `scanLines`, `declBefore`, `mergeSorries`, `sorryCount`,
  `statusItem`), `Ideil/UI/WorkQueue.lean` (`items`, `rows`, `labels`; `Blueprint.workQueueRows`),
  `Ideil/UI/RunSorries.lean` (the reducer: `openSorryTracker`, `sorriesMsg`, `openWorkQueue`,
  `refreshWorkQueue`, `blueprintReadMsgB5`, `b5Kick`, `RunSorries.handle`), `LeanTests/SorryTracker.lean`.
* Hot spots touched (one `B5` block each): `State.lean` (`AppJob.scanSorries`, `SorryState` /
  `WorkQueueState`, the two `State` fields), `AppMsg.lean` (`sorriesScanned`), `Commands.lean`
  (`blueprintWorkQueue | workQueueRefresh | sorryTracker`, `all`, `title`, `noMru`), `Run.lean` (import +
  handler line), `Update.lean` (the `blueprintRead` arm now `blueprintReadMsgB5`, the `sorriesScanned` arm,
  the `b5Kick` line after `comparatorKick`), `App.lean` (one job arm), `Panel.lean` (the two tabs, their
  fields, `setList` / `setWorkQueue`, `tabLabels`, `listPos`, `select`, `buttons`, the keys hint, the empty
  hints, `glyphStyle`, rows drawn under the button row), `RunPanel.lean` (`panelListSize`, `jumpAbs`,
  `sorryJump`, `wqJump`, `panelListEnter`, `nextPanelTab'`/`nextPanelTab`/`nextTab`, `p4Mouse` row offset +
  one-click jump), `RunMenu.lean` (`panelJump` arms), `Session.lean` (tab names), `Chrome.lean`
  (`sorryItem`, `statusLeft`), `View.lean` (` | ? N sorries` in the plain bar), `RunChrome.lean`
  (`StatusHit.sorries`, `sorryItemCols`, `statusHit`, the mouse arm), `IdeilGui/Menu.lean` (the Blueprint
  menu's last group), `SearchHit.lean` (`SorryHit`), `Project/Search.lean` (`sorryHits`), `lakefile.lean`
  (`B5Tests`), `LeanTests/Gui.lean`, `scripts/gui-smoke.sh` (r17, r18), `tests/scenarios/README.md`.
  `docs/PURITY.md` unchanged. `Panel.lean` / `RunChrome.lean` additions are appended arms and one block each
  (M2 works in the same files).
* Behaviour: the tracker's rows follow the open buffers (unsaved text wins over the disk) and are merged again
  on every save (with a fresh disk scan), on F5 while the Sorries tab has the focus, and on `[Refresh]`; the
  engine's `sorry` declarations without a textual hit show as `(engine)` rows. The work queue is refreshed
  after every successful blueprint build while it is in use, and `[Refresh]` re-reads the site.

## Open items for QA-2

* The real-input GUI check on `/tmp/rok4` (menu items, the status item click, the row clicks) once macOS
  Automation is granted; the terminal check above ran, the GUI flows ran under gui-drive on the fixtures.
* A tracker on a Mathlib-sized tree: `Tree.walk` caps at 20 000 files and skips `.lake`, the scan at 5000
  hits; not measured on such a tree here (Rokicki: 0.5 s).
* `sorry'`-style identifiers are not hits (Lean identifier rule) while `grep -w` counts them; `sorry` inside
  a string that spans lines (`\` continuation) is scanned as code on the following lines.
