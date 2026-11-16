# WP6-D1 status: the IDEiL manual — `manual/` package, keyed serving, Help menu, bundle, docs gate

Branch `wt-d1` (worktree `/Users/eric/Github/IDEIL-wt-d1`), cut from `d9dcbeb`, main `2862e60` (QA-1) merged
in. Opus agent, no subagent used. Design and decisions: `docs/decisions/WP6-D1-manual.md`. Forks untouched
(verso `sbs` = `bcdd9406` pinned, subverso `sbs` = `7202fb62`).

## What landed

| Part | Where |
|---|---|
| `manual/` Lake package: Verso Manual genre, `require ideil from ".."`, pinned manifest, `lean_exe ideil-manual`, generated link stubs for the GUI / IdeilSys externs | `manual/lakefile.lean`, `manual/lake-manifest.json`, `manual/Main.lean` |
| Site skeleton: landing page (logo banner, intro, four part cards, reading conventions); **User Guide** with two finished chapters (IDEiL at a Glance, Getting Started); **Architecture** (layers, the reducer rule, chapter plan); **API Reference** (mechanism + one real module page, `Ideil.Project.Serve`, every public declaration); **Non-Lean Surface** (intro) | `manual/Manual.lean`, `manual/Manual/{Guide,Architecture,Api,NonLean}.lean`, `manual/Manual/Guide/*.lean`, `manual/Manual/Api/Ideil/Project/Serve.lean` |
| Markup extensions: `{kbd}`, `{menu}`, `{cmd}`, `:::hero`, `:::cards`, `:::callout`, `{moduleDoc}`; brand stylesheet (light + dark, same triggers as Verso's theme) | `manual/Manual/Meta.lean`, `manual/Manual/Style.lean` |
| `Serve` keyed: `start root key`, `stop key`, `stopAll`, `get?`, `listen`; docs key `"docs"`, blueprint key = project root's realpath | `Ideil/Project/Serve.lean`, `Ideil/UI/App.lean` |
| Help menu (Documentation, Key Reference moved from View, About IDEiL); `helpDocs`, `helpAbout`, `helpKeys` (= `help`); `AppJob.serveDocs`, `AppMsg.docsServed`; `Project.Docs.locate` (`IDEIL_DOCS=<dir>\|off`, bundle, source tree); macOS Help menu last with AppKit's search field, About = native panel | `Ideil/UI/{Commands,MenuTree,RunHelp,Run,Update,State,AppMsg}.lean`, `Ideil/Project/Docs.lean`, `IdeilGui/Menu.lean`, `c/ideil_gui_menu.m` (99 lines) |
| Bundle: `Contents/Resources/docs/html-multi`, `--no-docs`, `--test` checks it | `scripts/bundle-app.sh` |
| Docs gate with fingerprint freshness; `qa.sh` stage `docs` (`IDEIL_QA_DOCS=off`) | `scripts/docs-build.sh`, `scripts/qa.sh` |
| `mac-menu-check.sh`: expects `… Window, Help`; no fallback to `/Applications/IDEiL.app` | `scripts/mac-menu-check.sh` |
| Tests: `LeanTests/HelpMenuDocsServer.lean` (lib `R6D1Tests`, run by `ideil-gui-test`); `tests/gui/d1_help_mouse.txt` + gui-smoke block (blueprint and manual on two ports); menu lists updated in `U3Menus`, `M3Menus`, `B1Blueprint`, `M1Dialogs`, four GUI scripts (`menu Help Key Reference`); `B8Web` / `B7Ready` on the new `Serve` API | |
| FEATURES rows (`helpDocs`, `helpAbout`, Help ▸ ×3, `IDEIL_DOCS`; View ▸ Key Reference removed); PURITY note (generated stubs, Verso's JS) | `docs/FEATURES.md`, `docs/PURITY.md` |

## Measurements

- Manual build from a clean `manual/.lake` (verso, subverso and Verso's deps fetched and built; IDEiL's own
  modules already built by the app build): `lake update` 18 s + `lake build` 71 s (spike, first build), then
  the pages a few seconds; generation 2 s. Incremental (one page changed): ~5 s. Fresh (no input changed):
  the gate only checks (< 1 s + fingerprint ≈ 1 s).
- Disk: `manual/.lake` 729 MB (verso's build 361 MB, the `ideil-manual` executable 210 MB). Output
  `manual/_out/html-multi` 3.3 MB, 12 pages: **bundle size added 3.3 MB**.

## Acceptance (worktree `wt-d1` with main `2862e60` merged; 2026-11-11 05:20–06:30)

| Run | Result |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` (build `--wfail`, unit, gui-test, home-leak, purity, brand, engine-unit, abbrev/theme sync, feature-coverage, pty, **docs**) | `QA PASS (full, 588s)`: unit 1076 / 0, gui stub 2627 / 0, engine-unit 303 / 0, pty 225 tests OK, feature-coverage PASS, docs PASS (12 pages) |
| `scripts/home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test | nothing written under HOME (all three) |
| `bash scripts/docs-build.sh --force` / again | PASS (built), then `fresh` (no build) |
| GUI lock: `scripts/gui-smoke.sh` | PASS (incl. `d1_help_mouse`: blueprint and stand-in manual on two ports, manual page white in `d1_help_side.png`) |
| GUI lock: `scripts/gui-regress.sh` | PASS |
| GUI lock: `scripts/bundle-app.sh --test` | OK; `resources: PASS (docs/html-multi: the manual, 3.3M)`; app 371 MB |
| GUI lock: `scripts/mac-menu-check.sh dist/IDEiL.app` | PASS (bar `Apple, IDEiL, File, Edit, View, Go, Lean, Git, Blueprint, Terminal, Window, Help`) |
| GUI lock: `scripts/mac-smoke.sh` | **FAIL 1 step**: its inner gui-smoke failed in `tests/gui/t1b.sh` → `t1b_web_noper` (`count .bp_theme_switch = 1; got: 0`). Cause: `/tmp/noper5`'s site was rebuilt at 05:56:55 (not by D1) on verso `sbs` with S6's theme control, which replaces blueprint's `.bp_theme_switch` by Verso's `[data-verso-theme-toggle]` (WP6-S6 status, "Open"); the standalone gui-smoke above ran before the rebuild and passed. Rerun of `t1b.sh` alone: same failure, deterministic. Not a D1 regression; the flow's expectation needs updating for S6 (overseer / F-1). All other mac-smoke steps PASS (TUI, native-test, rt-test, bundle, lights-check, worker, mathlib-check) |
| `tests/engine/run.sh` | not run (not an engine package) |

## Real input (GUI lock held; `dist/IDEiL.app`, isolation env, pid pinned, `mac-drive.sh` only)

APFS clone `/tmp/d1-rok` of `/tmp/rok5` (built Rokicki site), window 1600 × 1000 by AX; `mac-drive.sh menu`:
Blueprint ▸ Open, Help ▸ Documentation, View ▸ Move Tab to Other Group, View ▸ Light+ Theme, Help ▸ Key Reference.

| Check | Result | Shot |
|---|---|---|
| menu bar ends `Window, Help` | yes | — |
| the manual beside the Rokicki blueprint, two servers (`lsof`: listening on `127.0.0.1:47622` blueprint and `:45945` manual) | yes, dark (Dark 2026 theme → the pages' auto dark) | `docs/qa/round7/d1/d1-docs-beside-blueprint-dark.png` |
| the same in light (Light+ theme → AppKit appearance Aqua → both pages light) | yes | `docs/qa/round7/d1/d1-docs-beside-blueprint-light.png` |
| Help ▸ Key Reference | opens the key reference | `docs/qa/round7/d1/d1-help-key-reference-light.png` |
| offline | the manual is served from loopback; the docs gate shows no network script/stylesheet but Verso's CDN `marked` tag, which has a local copy. The network was **not** disconnected (agents may not change system settings): "offline" is shown by the page's resources, not by a run without network |  |

Site shots (headless Chromium, 1280 px): `docs/qa/round7/d1/site-index-{light,dark}.png`,
`site-guide-overview-light.png`, `site-api-serve-dark.png`; gui-smoke's `gui-smoke-d1-help-side.png`.

## Open

- `t1b_web_noper` expectation vs S6's control (above).
- The docs tab's name becomes the page title ("The IDEiL Manual") once loaded, as every web tab does.
- The terminal viewer's message says "Blueprint viewer open" also for the manual (B8's wording).
- `IdeilGui.Main` and the other executables' roots cannot be imported by the manual (they define `main`); D4
  needs another way for them (decision file §2).
- Upstream candidate: Verso's Manual template should load its vendored `marked` instead of the CDN.
