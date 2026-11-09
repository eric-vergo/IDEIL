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

## Round 4 in progress (2026-10-27 → ; resume point `docs/NIGHT-LOG-4.md`)

Round 4 (`docs/PLAN-4.md`: opening experience, blueprint, viewers, split editor, mouse parity)
is partly merged on the same branch: P1, C1, C3, W1, W3, C2, W2, C4, W5, QA-1, F-1 and B3 (last
merge `f11c112`, accepted). B1 (blueprint build/serve) and B4 (Mathlib docs lookup) were
dispatched on the old machine and never pushed; everything from B1/B2/B4/B5/B6 on in the
package table is still open. Status files `docs/status/WP4-*.md`, decisions `docs/decisions/WP4-*.md`,
QA pass 1 `docs/qa/round5/PASS-1.md`, bugs `QA7-*` in `docs/qa/BUGS.md`.

**New machine (2026-11-08)**: Apple M2 Ultra, macOS 26.6, Command Line Tools 27. Bootstrap needed
only raylib, pexpect/pyte, the harness `npm install`, Playwright and `vendor/lean4lean`. Two
machine differences: (1) the GUI link against the CLT 27 SDK fails in Lean's bundled lld
(fixed by `macSdkPath` in `lakefile.lean`, `docs/decisions/mac-sdk-tapi.md`); (2) the timing
check `50k first frame < 100 ms` (LeanTests/Unit.lean) measures 118–126 ms here vs 85 ms on the
M4 Pro, so `qa.sh` reports `unit=FAIL(1)` on an otherwise green tree until it is re-baselined.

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

Files under `~/.config/ideil/` (round 4 additions; each is off in the test mains and the harness):

| File | Override | What |
|---|---|---|
| `commands` | `IDEIL_CONFIG` (sibling of the config file; `off` disables both) | W3: the palette's recently used command keys (`Command.key`), newest first, ≤ 10 (`Ideil/Project/Config.lean` `loadCommands/saveCommands`) |
| `sessions/<hex of root hash>` | `IDEIL_SESSION=<dir>\|off` (harness, `gui-drive.sh`, `bundle-app.sh --test`, `mac-menu-check.sh`, daemon: `off`) | W2: one session per workspace root: tabs (path, cursor, scroll), active tab, sidebar/infoview on-off and widths, panel rows/visibility/tab (`Ideil/Project/Session.lean` `load/save/prune`; text grammar `Ideil/UI/SessionText.lean`) |
