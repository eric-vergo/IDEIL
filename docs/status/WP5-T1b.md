# WP5-T1b status: feature coverage, part 2

Opus agent, 2026-11-10, worktree `/Users/eric/Github/IDEIL-wt-t2` (branch `wt-t2`, cut from main `c366083`). One
Sonnet helper (the first pass of the citation audit, reviewed). Decisions: `docs/decisions/WP5-T1b-harness.md`.
Resume: read "Open" at the end first.

## Harness extensions

- Script steps (`IdeilGui/Script.lean`): `expect [ms] <key…> <op> <pattern>` (waits; fails the run with exit 3 and
  the value seen), `probe <key…>`, `web <id> <verb> [arg]`; targets `@text:<s>[#n]` (a cell showing `s`) and
  `@chrome:<s>` (a pixel chrome label) besides V3's named targets (`IdeilGui/Loop.lean` `textTargets`).
- Probes (`IdeilGui/Probe.lean`): state, the composed screen's text, the named targets, files, web event lines and
  page answers; `IdeilGui/WebTest.lean`: the page actions / queries as JavaScript.
- Native: `c/ideil_gui_webtest.m` (72 lines, PURITY row): `ideil_gui_webview_query` (a query in a tab's page, the
  answer as an `evalr` event; `@win` window state of a docked / detached view, `@find`, `@button:<title>`,
  `@close`); `c/ideil_gui_webfind.m` exposes `ideil_webview_find_on`.
- Fixture: `tests/fixtures/blueprint/fake-lake.sh` learns `.change2` (the next build's changed page) and `FAIL` in a
  chapter (the build fails).
- Gate (`scripts/feature-coverage.py`): a cited step script must be run by some runner; a backticked `` `@target` ``
  in a row must be addressed by its cited scripts; rows whose four test cells all say `n.a.` count as `n.a.`, not
  `none`; gui refs that assert nothing (no `expect`, no probe / trace check in a runner) are counted (`--weak`).

## Tests added

| Layer | Before | After | What |
|---|---|---|---|
| stub (`ideil-gui-test`) | 2078 | (see acceptance) | `LeanTests/T1bHarness.lean`: parsing, `holds`, the page scripts, `expect` waiting / failing on a fake clock, probes on a stub shell frame, page answers |
| pty scenarios | 111 | 113 | `99_t1b_search_press`, `100_t1b_infoview_buttons` |
| pty Python | — | +3 | `test_t1b.py`: `IDEIL_NO_ALT_SCREEN`, `IDEIL_NO_MOUSE` on the raw stream, `IDEIL_CHECKER=off` |
| gui flows with `expect` | 0 | 8 (see table) | `tests/gui/t1b.sh` |

| Flow | expects | what fails it |
|---|---|---|
| `t1b_web_flow` | 36 | Blueprint ▸ Open, in-page link, `lean:decl` → file + line, Reveal, history, find bar n of m / next / previous / Esc / no results, detach (window `ideil.webtab`), Dock button, close button |
| `t1b_web_noper` | 19 | the real site: light / dark switch and its persistence across a page change and a reload, `lean:decl` → `Vertices/Exact.lean:41`, Reveal, Ready to Prove, the dependency graph |
| `t1b_fresh_flow` | 28 | stale → building → banner, the changed page reloads at its scroll (marker gone), fresh → no build, force builds and an unchanged page keeps its state, rebuild on save after the 2 s debounce, failed rebuild banner |
| `t1b_infoview` | 27 | auto-show, goals, collapse / expand by press, pin (goals stay) / unpin, Ctrl-K Ctrl-P, pause, right-press menu → Toggle Infoview, F9, All messages → jump, `[ Restart File ]` |
| `t1b_chrome` | | tabs (press, middle press, close, dirty close → Cancel), status items, panel pills / close, activity bar, title bar items and back / forward, tree row, side action, crumb, split / second group close, find widget |
| `t1b_search` | | Find in Files, a single press on a result, Replace in Files |
| `t1b_outline` ×2 | | outline rows as targets (embedded, supervised), press jumps, typed / undone declaration, rapid edits |

## Matrix

| | covered | none | n.a. | pending |
|---|---|---|---|---|
| before (part 1 end, main `c366083`) | 564 | 37 (7 of them `n.a.` text) | — | 5 |
| after | 574 | 0 | 31 (each with its reason) | 1 (goldens) |

Citation audit: 73 rows (64 sampled across the sections + the doubtful rows part 1 listed), 211 refs: 144 OK,
52 WEAK (touch the feature, assert nothing about its effect: mostly shot-only gui scripts and hit-table-only
checks), 15 WRONG (7.1 %: dropped). 9 of 73 rows (12 %) had no OK ref (`⊗ N ⚠ N`, web content, tree empty-area menu,
`IDEIL_DEBOUNCE_MS`, `IDEIL_FAULT_HANG_MS`, `IDEIL_CODICONS`, `IDEIL_GUI_NO_DIALOGS`, `IDEIL_GUI_SIZE`,
`IDEIL_WEB_TEST_URL`). The stricter gate found two more cited scripts no runner runs (`goal_hover`, `f4_theme`,
11 refs, dropped). Gate count after: 159 gui refs on 137 rows assert nothing (shot-only).

## Mutation checks

| # | mutant | test | result |
|---|---|---|---|
| M1 | `expect`'s `~` always true (`Script.holds`) | `ideil-gui-test` (T1b holds) | killed |
| M4 | the `[ Restart File ]` row press does nothing (`RunChrome`) | scenario 100 | killed |
| M12 | a press on a panel list row only selects (`RunPanel`, single-press jump) | scenario 99 | killed (a first mutant in `RunMenu.panelJump` survived: that is the context menu's path, not the press) |
| M15 | `IDEIL_NO_MOUSE` ignored (`App.lean`) | `test_t1b.py` | killed |

## Suite times and flakes

(to fill)

## Acceptance

(to fill)

## Open

- Golden images (deliverable 4) wait for V4's merge.
