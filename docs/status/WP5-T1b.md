# WP5-T1b status: feature coverage, part 2

Opus agent, 2026-11-10, worktree `/Users/eric/Github/IDEIL-wt-t2` (branch `wt-t2`, cut from main `c366083`; main
`b29b139` (V4) merged in `a620683`, V5 merged in `212b9b0`). One Sonnet helper (the first pass of the citation audit, reviewed: the doubtful
rows re-checked by hand). Decision: `docs/decisions/WP5-T1b-harness.md`. Resume: read "Open" at the end first.

## Harness extensions

- Script steps (`IdeilGui/Script.lean`): `expect [ms] <key…> <op> <pattern>` (waits for the state; on failure the app
  logs the step and the value it saw and exits 3), `probe <key…>`, `web <id> <verb> [arg]`; targets `@text:<s>[#n]`
  and `@text:<s>@<target>` (a cell showing `s`, optionally inside a named target's rectangle) and `@chrome:<s>` (a pixel
  chrome label), besides V3's named targets (`IdeilGui/Loop.lean` `textTargets`).
- Probes (`IdeilGui/Probe.lean`): the state of the last presented frame (tab, cursor, overlay incl. a picker's title,
  panel, focus, infoview pin / pause / goals, web tabs, freshness, …), the composed screen's text (`screen`, `chrome`),
  the named targets and their rectangles, files (`filecount`), web event lines (`log`), page answers (`page <id> …`).
  `IdeilGui/WebTest.lean`: the page actions and queries as JavaScript.
- Native: `c/ideil_gui_webtest.m` (72 lines, PURITY row): `ideil_gui_webview_query` (a query in a tab's page; the answer
  as an `evalr` event; `@win` (a docked / detached view's window), `@find`, `@button:<title>` (a detached window's strip
  buttons), `@close`); `c/ideil_gui_webfind.m` exposes `ideil_webview_find_on`.
- Fixture: `tests/fixtures/blueprint/fake-lake.sh` learns `.change2` (the next build's changed page) and `FAIL` in a
  chapter (the build fails).
- `scripts/gui-drive.sh`: the watchdog no longer holds the caller's pipe (every `$(gui-drive …)` waited for the
  watchdog's `sleep`: each scripted run took its full timeout, 60–150 s, whatever its length; see "Suite times").
- Gate (`scripts/feature-coverage.py`): a cited step script must be run by some runner; a backticked `` `@target` `` in
  a row must be addressed by its cited scripts; rows whose four test cells all say `n.a.` count as `n.a.`; gui refs
  that assert nothing (no `expect`, no probe / trace check in a runner) are counted (`--weak` lists them).
- Golden images: `tests/gui/golden.sh` + `tests/gui/golden_cmp.py` (pure Python), run by `gui-regress.sh`.

## Tests added

| Layer | Before (`c366083`) | After | What |
|---|---|---|---|
| stub (`ideil-gui-test`) | 2078 | 2158 (incl. V4's and V5's; T1b's own: 31) | `LeanTests/GuiScriptHarness.lean` (26): parsing, `holds`, the page scripts, `expect` on a fake clock, probes on a stub shell frame, page answers; the status bar's problems and language items by their targets (1440 × 900 and 1280 × 800, with the panel open); session restore around web tabs |
| pty scenarios | 111 | 113 | `99_t1b_search_press` (a single press on a Search row), `100_t1b_infoview_buttons` (⌖ ‖ and `[ Restart File ]` by mouse) |
| pty Python | 216 tests | 222 | `test_t1b.py`: `IDEIL_NO_ALT_SCREEN`, `IDEIL_NO_MOUSE` on the raw output stream, `IDEIL_CHECKER=off` |
| gui flows asserting with `expect` | 0 | 9 flows, 209 expects, 56 s (`tests/gui/t1b.sh`, in gui-smoke) | below |
| golden images | 0 | 7 (`tests/gui/golden/`, 43–117 KB each) | `v3_0_empty` … `v3_6_find` |

| Flow | expects | what fails it |
|---|---|---|
| `t1b_web_flow` | 36 | Blueprint ▸ Open, an in-page link, `lean:decl` → file + line, Reveal in Blueprint, history, the find bar (n of m, next, previous, Esc, no results), detach (window `ideil.webtab`), its Dock button, its close button |
| `t1b_web_noper` | 20 | the real site (`/tmp/noper5`, guarded): the light / dark switch and its persistence across a page change and a reload, `lean:decl` → `Vertices/Exact.lean:41`, Reveal, Ready to Prove, the dependency graph |
| `t1b_fresh_flow` | 30 | stale → building → banner; the changed page reloads at its scroll; fresh → no build; Rebuild (force) and an unchanged page keeps its state; rebuild on save after the 2 s debounce; the failed rebuild's banner |
| `t1b_infoview` | 28 | auto-show, goals, collapse / expand by press, pin (goals stay) / unpin, Ctrl-K Ctrl-P, pause, the right-press menu → Toggle Infoview, F9, All messages → jump to the message, `[ Restart File ]` |
| `t1b_chrome` | 54 | tabs (press, middle press, close, dirty close → Cancel), status items, panel pills / close, activity bar, title bar items and back / forward, a tree row, a side action, a crumb, split / the second group's close, the find widget, F6 / Shift-F6 |
| `t1b_search` | 11 | Find in Files, a single press on a result, Replace in Files |
| `t1b_v5` | 10 | V5's pixel pages and popups: the key reference page and its close button, the suggest widget (a press on a row inserts it), the hover box's signature |
| `t1b_outline` × 2 | 10 each | embedded and supervised: outline rows as targets, a press jumps, a typed / undone declaration, rapid edits |

## Matrix (`scripts/feature-coverage.sh`)

| | rows | covered | none | n.a. | pending |
|---|---|---|---|---|---|
| before (`c366083`) | 606 | 564 | 37 (7 of them `n.a.` text) | — | 5 |
| after (merged with V4 and V5: 622 rows) | 622 | 591 | 0 | 31 (each with its reason) | 0 |

Citation audit: 73 rows (64 sampled across the six sections + the doubtful rows part 1 listed), 211 refs: 144 OK,
52 WEAK (touch the feature, assert nothing about its effect: mostly shot-only gui scripts, hit-table-only checks,
env rows that only show a harness sets the variable), 15 WRONG = **7.1 %** of refs (dropped: `◀ ▶` / layout toggles /
`‹ ›` / `⊗ N ⚠ N` / bar and status menus citing `chrome_v3_mouse` or `targets_mouse`, which never press them;
`83_markdown_preview` for the Side variant; C4Split for `focusGroup2`; M3Menus for two View items; an
`outline_external_mouse` that sends no input; `targets_mouse` for `IDEIL_GUI_SIZE`). 9 of 73 rows (12 %) had no OK
ref; the stricter gate then found two cited scripts no runner runs (`goal_hover`, `f4_theme`: 11 refs, dropped) and
counts 159 gui refs on 137 rows that assert nothing.

## Mutation checks (each test must fail on the broken feature)

Each mutant was applied to the source, built, run against the named test(s), then reverted (scratch drivers; the
GUI ones in rounds of four, one per flow).

| # | mutant | test | result |
|---|---|---|---|
| M1 | `expect`'s `~` always true (`Script.holds`) | `ideil-gui-test` | killed (2 checks) |
| M4 | the `[ Restart File ]` row press does nothing (`RunChrome`) | scenario 100 | killed |
| M12 | a press on a panel list row only selects (`RunPanel`) | scenario 99 | killed (a first mutant in `RunMenu.panelJump` survived: that is the context menu's path, not the press: mutant moved) |
| M15 | `IDEIL_NO_MOUSE` ignored (`App.lean`) | `test_t1b.py` | killed |
| M5 | Reveal in Blueprint's answer ignored (`RunWebJump.revealFoundMsg`) | `t1b_web_flow` | killed (step 21: `kind = web 1`, got `text`) |
| M6 | `lean:decl` jump to line 0 (`declFoundMsg`) | `t1b_web_flow` | killed (step 17: `cursor ~ 3:`, got `1:1`) |
| M7 | the find bar's Enter does not advance (`webfind.m`) | `t1b_web_flow` | killed (`findcount = 2 of 2`, got `1 of 2`) |
| M2 | the strip's pin button does nothing (`RunChrome`) | `t1b_infoview` | killed (`pinned = true`) |
| M3 | the strip's pause button does nothing | `t1b_infoview` | killed (`paused = true`) |
| M17 | a press on a toggle row does not collapse (`RunInfoview.press`) | `t1b_infoview` | killed (`screen ~ ▸ Tactic state`) |
| M13 | the status problems item does nothing | `t1b_chrome` | killed (`panel ~ problems`, got `hidden`) |
| M14 | Go Back (title bar ←) does nothing | `t1b_chrome` | killed (`tab = a.lean`) |
| M16 | a middle press on a tab does not close it (`RunMouse`) | `t1b_chrome` | killed (step 9, `tabs`) |
| M9 | every blueprint tab reloads after a build, changed or not | `t1b_fresh_flow` | killed (`keep-reload = 1`, got 2) after the test was fixed: the first run survived (the marker check raced the reload; Open had also moved the tab to the home page) |
| M11 | the rebuild-on-save debounce 2 s → 0 | `t1b_fresh_flow` | killed (1.2 s after the save: 3 builds, want 2) |
| G1 | the stb text path (`GOLDEN_ENV=IDEIL_UI_TEXT=stb`) | `golden.sh` | killed (5 of 7 states, up to 31 ‰) |
| G2 | the tab label size 13 → 12 (`PxTabs.font`) | `golden.sh` | first run: survived (1.5 ‰ of the window, under the 5 ‰ bound); comparer made per-tile (64 × 64 pt, 5 ‰ each): killed (worst tile 115 ‰) |

## Suite times and flakes

| Suite | Before | After |
|---|---|---|
| `scripts/qa.sh` (full) | 503–508 s (V3 / T1 part 1) | 517 s, 485 s (pty 222 tests) |
| pty suite alone | 216 tests | 222 tests: 513, 518, 510, 515 s (four runs, all OK, skipped = 4) |
| `tests/engine/run.sh` | 292 passed | 298 passed, 243–255 s |
| `scripts/gui-smoke.sh` | 1458 s (V3's, inside mac-smoke); the 8 new flows alone took 1207 s before the fix below | 334 s **with** the 8 flows (gui-drive's watchdog fix: every scripted run waited out its own timeout, 60–150 s, through the caller's `$(…)` pipe) |
| `scripts/gui-regress.sh` | — | 131 s with the goldens |

Flakes: the pty suite four times (once before the V4 merge, three times after): no failure. The GUI flows: every
intermittent failure found was in the tests, fixed: (1) a page query's cached answer from an earlier step satisfied
a later `expect` before the page had navigated (the freshness flow's marker check; fixed by tagging each query with
its step, `Probe.epoch`); (2) presses without a release left a drag pending, so the next press was lost (every
named press now has its release; a release whose target went with the press is dropped); (3) a marker check that
raced the reload it was meant to see (now the trace's `keep-reload` count after the build). T5-02 is deterministic,
not a flake (four runs). Open: `blueprint_build_mouse` failed once in four gui-smoke runs (V5 tree): no `opened.txt`, an empty app log (no web trace either), as if that run's menu steps never reached the app; passed in the next three (one inside mac-smoke). Not quarantined: one occurrence, no cause found.

## Acceptance (merged tree: V4 + V5 merged, `212b9b0` and after)

| Check | Result |
|---|---|
| `lake build --wfail` (default + test exes, `ideil-gui`, `ideil-features`) | Build completed successfully |
| `bash scripts/qa.sh` | QA PASS (full, 491 s): unit 1074, gui stub 2158, engine-unit 303, feature-coverage PASS (622 rows), pty Ran 222 OK (skipped = 4) |
| `bash tests/engine/run.sh` | 298 passed, 0 failed (255 s) |
| `bash scripts/home-leak-check.sh` (ideil-test, ideil-gui-test, ideil-engine-test) | nothing written under HOME ×3 |
| `bash scripts/gui-smoke.sh` | PASS (546 s, complete: V5's entries and `tests/gui/t1b.sh`, 9 flows / 209 expects); one earlier run on the same tree failed in `blueprint_build_mouse` (Open in Browser never reached `IDEIL_OPEN_URL`, the app's log was empty: not reproduced in the next two runs, see flakes) |
| `bash scripts/gui-regress.sh` | PASS (132 s), 7 goldens 0 px different |
| `bash scripts/bundle-app.sh --test` | bundle-app: OK |
| `bash scripts/mac-menu-check.sh` | PASS |
| `bash scripts/mac-smoke.sh` | MAC SMOKE PASS (650 s; its gui-smoke 557 s, mathlib-check PASS) |

## T5-02: a harness limit, not a product bug

In the scripted GUI (V4 tree on), once the bottom panel was open a press at `@panel.tab:Terminal`, at `@status:lang`
and (after the replace toggle) at `@find.close` did nothing. Real input on the same build and state
(`scripts/mac-drive.sh clicktarget panel.tab:Terminal`, `clicktarget status:lang`) works. A `move @target` one
frame before the press made the scripted one work too: V4's pixel widgets act on the hovered item, and a scripted
press had no pointer motion before it. Fixed in the harness (`Script.parse`: a press at a named target is preceded
by a hover there and a 50 ms wait; a step number in an `expect failed` message counts those inserted steps).
BUGS.md T5-02 records it with the real-input check; possible product note for QA-3: a press without prior motion.

## Open

- What remains untestable automatically: key routing into a focused web page (Cmd-F / Cmd-C / Cmd-W reaching the
  page or IDEIL: native `webview3.m`, real input only); the terminal viewer window (`ideil-gui --viewer`) beyond the
  pty fake viewer; real HiDPI-off displays (the goldens skip); drag gestures of sashes and scrollbars in points (the
  stub pins the point → cell mapping, no scripted drag in points is asserted); sessions restoring web tabs (by
  design they are not saved: stub-checked).
- 155 gui refs on 135 rows remain shot-only (`feature-coverage.sh --weak`): they are counted, not failed.
