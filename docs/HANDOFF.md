# Handoff: cloud container -> Mac laptop

The overnight build started in a Linux x86_64 cloud container and is moving to the user's Apple Silicon Mac. This file is the resume point for the new session. Read it, then `docs/NIGHT-LOG.md`, then `docs/status/WP-*.md`, then `docs/PLAN.md` (the approved plan), then `git log --oneline -30`.

## What is done (all merged on `claude/ideil-research-scope-az6yia`, all tests green at the last merge)

| WP | What | Evidence |
|---|---|---|
| Phase 0 | Lake scaffold, C shim pattern (`c/ideil_term.c`), bootstrap, purity ledger | `lake build --wfail` |
| 01 | Terminal editor core: buffer, undo, raw mode, key decoding, screen diff, reducer, view | 32 unit, 7 pty tests |
| 02 | Engines: embedded (`Lean.Language.Lean.process` in-process) and external (`lean --server` LSP client), `ideil-engine` CLI | 56 engine checks, both engines agree |
| 03 | Engine wired into the UI: inline diagnostics, gutter markers, goals pane, auto-restart of external engine, Ctrl-R | 39 unit, 22 pty tests |
| 04 | Harness: node-pty + xterm.js + Playwright daemon/CLI, monkey soak, scenario runner, stress tests, `scripts/qa.sh` | `scripts/qa.sh` PASS |
| 06 | QA round 1: 18 bugs (2 P0, 5 P1) in `docs/qa/BUGS.md`, 11 failing regression scenarios in `tests/scenarios/pending/` | `docs/status/WP-06.md`, `docs/qa/round1/` |
| 07 | Kernel routes: lean4lean ported to 4.35 and used in-process (`--kernel lean4lean`), con-leche verified re-check on save with badge, `ideil-engine --check` | 7 kernel tests, 28 pty tests, `docs/status/WP-07.md` |

Everything above is merged; the last full run on the cloud container: `scripts/qa.sh` PASS, kernel 7/7, engine 56/56.

## What is next (in order; see `docs/PLAN.md` for acceptance criteria)

WP-08 fix round 1 (start here: the two P0s, QA1-01 embedded crash on stack overflow and QA1-02 embedded memory growth on huge files, then the P1s), WP-05 Lake project awareness from `docs/qa/BUGS.md`, WP-09 Bignum + syscall IO, WP-10 systems-Lean allocator slice, WP-11 Lean IR interpreter, WP-12 native backend (now arm64 Mach-O is *executable* on the Mac: drop the ELF-twin requirement to "nice to have"), WP-13 QA round 2 + soak, WP-14 GUI (raylib builds on macOS: `brew install raylib`), WP-15 Mathlib project check (the cache host is reachable from the Mac: run the real thing with `lake exe cache get`), WP-16 report.

## Mac bootstrap

Step 0 after bootstrap: run `scripts/preflight.sh` and follow `docs/PREFLIGHT.md` (it also contains the first prompt for the new session, which tests subagents, worktrees, scheduling and permissions before any work package starts).

```
git clone <repo> IDEIL && cd IDEIL && git checkout claude/ideil-research-scope-az6yia
xcode-select --install   # if not present
brew install node@22 python@3.13
scripts/bootstrap.sh     # elan + Lean 4.35.0, npm deps, pexpect/pyte, playwright, vendor/lean4lean + patch
lake build --wfail && ./.lake/build/bin/ideil-test && bash tests/engine/run.sh && scripts/qa.sh --quick
```

Known macOS differences to check first (none verified yet):
- `c/ideil_term.c` uses POSIX termios/ioctl only; should compile with Apple clang. The lakefile compiles it with `cc` and `-I <lean include dir>`.
- The toolchain's `bin/` on macOS should also bundle `con-leche`, `leanchecker`, `leanexport` (verify: `ls $(lean --print-prefix)/bin`).
- `tests/harness` uses `node-pty` (needs Xcode CLT to build) and Playwright Chromium (`npx playwright install chromium`).
- `pgrep -P` and `/proc`-based RSS sampling in the harness are Linux-isms: `GET /proc` must fall back to `ps -o rss= -p PID` on macOS (small fix in `tests/harness/daemon.mjs` and `tests/pty/harness_py.py`).
- `scripts/qa.sh` uses GNU `timeout`; on macOS install `coreutils` (`gtimeout`) or patch the script.

## Orchestration protocol (unchanged)

Two Opus agent slots, worktree isolation per code package, orchestrator runs each package's acceptance commands before merging, pushes after every merge, 40-minute heartbeat via a scheduled self-message, every deviation gets a `docs/decisions/` file, every package a `docs/status/WP-xx.md`. Drop order if short on time: WP-14, then WP-12.

## Testing on the Mac with computer use

The plan's test surface was "container first, Mac when linked". On the Mac itself, QA agents can drive the real `ideil` in Terminal.app via computer use in addition to the harness. Keep the harness as the deterministic tier; use computer use for the usability passes and the Mathlib run.

## Morning

The night is over: WP-01..WP-16 are merged or ready to merge, and the final regression on the Mac is green (`docs/status/WP-16.md`). Start with `docs/NIGHT-REPORT.md` (verdict per step, every package, measurements, deviations, product decisions to review, open bugs, next steps). To check the build yourself: `source scripts/env.sh && bash scripts/mac-smoke.sh` (exit code = number of FAILs). `/tmp/ideil-preflight-mathlib` is needed for its Mathlib step and is gone after a reboot; `scripts/preflight.sh` recreates it.

The GUI ships as a macOS app: `bash scripts/bundle-app.sh --test --install` builds `dist/IDEIL.app` and copies it to /Applications (docs/MAC-APP.md).

## Round 2 complete (2026-10-25)

Round 2 (`docs/PLAN-2.md`: editor features, infoview, file tree, navigation, GUI polish) is
merged on the same branch: every feature package, QA round 3 and its fix round, then the final
regression. Start with `docs/NIGHT-REPORT-2.md` (verdict, feature table per shell, key map,
packages, measurements, decisions to review, open bugs, next steps); the timeline and merge
hashes are in `docs/NIGHT-LOG-2.md`, deviations in `docs/decisions/WP2-*.md`. The app in
/Applications was rebuilt from the final tree (`bash scripts/bundle-app.sh --test --dmg
--install`; `docs/MAC-APP.md`).

## Round 3 complete (2026-10-26)

Round 3 (`docs/PLAN-3.md`: VS Code look and chrome, macOS menus, context menus, colour themes and
the theme editor, the integrated terminal, the supervised engine worker, declaration marks,
coloured goals and goal hover, code actions, Find/Replace in Files, git, the diff view and the
Comparator audit) is merged on the same branch: 19 feature packages, QA-0 (GUI QA tooling),
six QA passes with real input (QA-A, QA-1..QA-4, Q) and their six fix passes (F-A, F-1..F-4, F),
then R's final regression, all green. Start with `docs/NIGHT-REPORT-3.md` (verdict with every
regression tail, feature tables, the complete key map and menus, packages, measurements,
decisions to review, open bugs, how to run, what was verified by hand, next steps).

- Timeline and merge hashes: `docs/NIGHT-LOG-3.md`. Designs: `docs/plan3/`. Deviations:
  `docs/decisions/WP3-*.md`. Package status: `docs/status/WP3-*.md`. QA: `docs/qa/round4/`
  (`PASS-A.md`, `PASS-1..4.md`, `FINDINGS.md`), bugs in `docs/qa/BUGS.md` (rows `QA6-*`).
- To resume: `source scripts/env.sh && bash scripts/qa.sh` (~6 min), then
  `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash tests/engine/run.sh` and
  `bash scripts/mac-smoke.sh`; the app is rebuilt and installed with
  `bash scripts/bundle-app.sh --dmg --install` (`docs/MAC-APP.md`). GUI QA tooling
  (`IDEIL_GUI_SCRIPT`, `scripts/mac-drive.sh`, `scripts/mac-window-shot.sh`) is in
  `docs/QA-GUI.md`.
- Open: no P0/P1. QA6-102 (macOS Documents privacy prompt; answer it once or keep projects
  outside `~/Documents`), QA6-503's project-wide rename, QA6-514 (per-tab elaboration state),
  QA6-120, QA6-518 and three old P3s. Ranked next steps: NIGHT-REPORT-3 (k).
- Agents must not leave `~/.config/ideil/` behind: the test executables and the harness switch
  config, theme and recent files off; `scripts/home-leak-check.sh <exe>` checks it.

## Round 4 complete (2026-11-09)

Round 4 (`docs/PLAN-4.md`: opening experience, session restore, palette MRU, languages, Markdown
preview, image tabs, split editor, the blueprint (build / serve, reader tab, native web window),
Mathlib docs lookup, work queue and sorry tracker, the scratchpad, dialogs, mouse parity and menus
everywhere) is merged on the same branch: 18 feature packages (P1 W1 W2 W3 W5 C1 C2 C3 C4 B1–B6
M1–M3), four QA passes (QA-1, QA-2, QA-3, Q) with their fix passes (F-1, F-2, F-3, F), the real-input
verification V and its fix pass F-V, then R's final regression, all green. Start with
`docs/NIGHT-REPORT-4.md` (verdict with every regression tail, machine and model notes, feature
tables, the complete key map and menus, the mouse-parity table, packages, measurements, decisions
to review, open bugs, how to run, what was verified with real input, next steps).

- Timeline, merge hashes and acceptance tails: `docs/NIGHT-LOG-4.md`. Designs: `docs/plan4/`
  (incl. `mouse-inventory.md`). Deviations: `docs/decisions/WP4-*.md` (+ `WP4-agent-model.md`,
  `mac-sdk-tapi.md`, `mac-m2-ultra-timing.md`). Package status: `docs/status/WP4-*.md`. QA:
  `docs/qa/round5/` (`PASS-1..3.md`, `FINDINGS.md` for Q, `VERIFY.md` for V and R's capture
  addendum), bugs `QA7-*` in `docs/qa/BUGS.md` (consolidated table: 0 open QA7 rows).
- Machine: Apple M2 Ultra, 64 GB, macOS 26.6.2, Command Line Tools 27 since 2026-11-08 (the GUI
  links against the 26.5 SDK through `macSdkPath`; the `50k first frame` threshold is 150 ms here).
  Automation, Accessibility and Screen Recording are granted to VS Code (the last one on
  2026-11-09 ≈ 13:40, after a VS Code relaunch).
- To resume: `source scripts/env.sh && bash scripts/qa.sh` (~7 min), `bash tests/engine/run.sh`,
  `bash scripts/gui-smoke.sh` (~25 min: every `tests/gui/*_mouse.txt`), `bash scripts/gui-regress.sh`,
  `bash scripts/mac-smoke.sh`, `bash scripts/mac-menu-check.sh`; the app is rebuilt and installed with
  `bash scripts/bundle-app.sh --dmg --install` (`docs/MAC-APP.md`). `/tmp/ideil-preflight-mathlib`
  (supervised-engine Mathlib project, `scripts/preflight.sh`) and `/tmp/rok4` (the Rokicki copy at
  Lean 4.34.1: run Lake there only as `~/.elan/bin/lake`; blueprint site built) are gone after a
  reboot.
- Open: no P0/P1, no open QA7 row. Older rows: QA6-102, QA6-503 (project-wide part), QA6-514,
  QA6-120 and the round-1/2 P3s; ranked next steps in NIGHT-REPORT-4 (k).
- For the user: `~/.config/ideil/scratch` was written by one Q session (a dropped `=off`); remove it
  if you like. Cmd-\ is 1Password 7's global hotkey on this Mac (Split Editor Right: Ctrl-\ or View).

Files under `~/.config/ideil/` (each is off in the test mains and the harness; agents launch with
`IDEIL_CONFIG=/tmp/... IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off IDEIL_SCRATCH_HISTORY=off`):

| File | Override | What |
|---|---|---|
| `config` | `IDEIL_CONFIG=<path>\|off` | layout (widths, panel rows, panes), `chrome`, round 4: `splitWidth`, `webFrame` |
| `recent` | `IDEIL_RECENT=<path>\|off` | recent files for quick open and the Welcome tab |
| `projects` | `IDEIL_RECENT` (sibling `projects`; `off` disables) | W1: recent project folders (Welcome tab, File ▸ Open Recent); `/` and temp dirs are never recorded (F-1) |
| `theme.conf` | `IDEIL_THEME=<preset>\|<path>\|off` | the colour theme (`docs/THEMES.md`) |
| `commands` | `IDEIL_CONFIG` (sibling of the config file; `off` disables both) | W3: the palette's recently used command keys (`Command.key`), newest first, ≤ 10; `≡` menu picks count since F (QA7-401) |
| `sessions/<hex of root hash>` | `IDEIL_SESSION=<dir>\|off` (harness, `gui-drive.sh`, `bundle-app.sh --test`, `mac-menu-check.sh`, daemon: `off`) | W2: one session per workspace root: tabs (path, cursor, scroll), active tab, sidebar/infoview on-off and widths, panel rows/visibility/tab, split width (`Ideil/Project/Session.lean`; text grammar `Ideil/UI/SessionText.lean`). Keyed on the root's **realpath** since F-V (QA7-501: `/tmp/x` and `/private/tmp/x` share one file; other spellings still load, no migration); a corrupt file is moved aside with a message (F-1) |
| `scratch` | `IDEIL_SCRATCH_HISTORY=<path>\|off` | B6: the scratchpad's history, one command per line, last 200 |

## Round 5 in progress (from 2026-11-09)

Plan: `docs/PLAN-5.md` (approved 2026-11-09: Lean outline under the external engine, side-by-side
Verso blueprint in forks of verso / subverso / verso-blueprint, in-app web viewer tab, blueprint
freshness tracking, VS Code "Dark 2026" look with pixel chrome, feature-coverage matrix). Resume point:
`docs/NIGHT-LOG-5.md`; package status `docs/status/WP5-*.md`; deviations `docs/decisions/WP5-*.md` (start
with `WP5-forks.md`: fork clones at `/Users/eric/Github/{verso,subverso,verso-blueprint}`, integration
branch `sbs` on each `eric-vergo` fork, how test projects require the forks). Test projects:
`/tmp/noper5` (Noperthedron, on the forks) and `/tmp/rok5` (Rokicki clone for the 4.35.0 bump, R0);
both are gone after a reboot (recipes in PLAN-5 "Test projects").
- B8 (in-app web viewer): web pages are tabs of the main window (`DocKind.web`, `c/ideil_gui_webview*.m`,
  `IdeilGui/WebSync.lean`); the round-4 web window (`c/ideil_gui_web.m`) is gone; the blueprint is
  served in process (`Ideil/Project/Serve.lean`, `c/ideil_net.c`); the terminal opens `ideil-gui
  --viewer` (`IDEIL_VIEWER=off|force`, `IDEIL_GUI_BIN`). Status `docs/status/WP5-B8.md`, user doc
  `docs/MAC-APP.md` "Web tabs and the blueprint viewer".
- B7 (non-HTML blueprint removed): round 4's reader tab (`DocKind.blueprint`, `Project.Html`,
  `Project.Blueprint`, `UI/Blueprint*.lean`, `RunBlueprintDoc`) and native work queue
  (`UI/WorkQueue.lean`, the Work Queue panel tab) are gone; the site is the only blueprint UI.
  **Blueprint ▸ Ready to Prove** opens the fork's "Ready to Prove" page in the web tab (a message when
  the site has none); Reveal's manifest fallback is `Project/BlueprintManifest.lean`. Status
  `docs/status/WP5-B7.md`, decision `docs/decisions/WP5-B7-removal.md`.
- B9 (blueprint freshness): `Ideil/Project/BlueprintCache.lean` fingerprints the blueprint's inputs (source
  hashes behind an mtime + size prefilter; records per project in `~/Library/Caches/ideil/blueprint/`,
  `IDEIL_BLUEPRINT_CACHE`); Open of an up-to-date site runs no `vbp`; a stale site is shown at once and
  rebuilt in the background with a status item / in-page banner and reloads of changed pages only;
  rebuild on save (`blueprintAutoRebuild`), Blueprint: Rebuild (force), `ideil --blueprint-status`. Decision
  `docs/decisions/WP5-B9-freshness.md`, status `docs/status/WP5-B9.md`.

## Round 5 V3 (the GUI chrome rebuilt on the pixel layer)

The GUI window is composed of VS Code 1.145.2's floating cards; the reducer still runs on a uniform
cell grid, drawn tile by tile (`Ideil.UI.Layout.compose`, `Ideil/UI/PxFrame.lean`); every chrome
element is a `Ideil/UI/Px*.lean` module (ops, the point → cell mapping, named targets). Start at
`docs/decisions/WP5-V3-chrome.md` and `docs/status/WP5-V3.md`. Tests address chrome by name
(`mouse press @tab:ok.lean`, `scripts/mac-drive.sh clicktarget <name>`); the reference state for
shots is `scripts/v3-shots.sh`.
