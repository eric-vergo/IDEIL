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
git clone <repo> ~/Github/IDEIL && cd ~/Github/IDEIL && git checkout claude/ideil-research-scope-az6yia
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

The GUI ships as a macOS app: `bash scripts/bundle-app.sh --test --install` builds `dist/IDEiL.app` and copies it to /Applications (docs/MAC-APP.md).

## Round 6 complete (2026-11-12) — start here

**Round 7 plan: `docs/PLAN-7.md`**, approved by the owner on 2026-11-12 (31 decisions, packages per track including the
scale-test packages from `docs/research/round7/SCALE-PNT.md`, order for five slots, round rules; three open points
left, all about EN6 and FE15); not yet dispatched. Round 6's state below is still the code's state.

**State.** Round 6 is merged on `claude/ideil-research-scope-az6yia` and closed by R (`docs/status/WP6-R.md`):
final code commit `052a9d00` (later commits: docs and status only); two forced acceptance runs plus one after R's fix end `ACCEPT PASS (14 checks)` with the home
guard clean; fork suites at their baselines; the real-project journey passes on the bundle. `/Applications/IDEiL.app`: see the report's (i). Read
`docs/NIGHT-REPORT-6.md` first (verdict, your eight items, measurements, forks, incidents, open items, decisions).

**Build, test, accept — one command each.**

```sh
cd /Users/eric/Github/IDEIL && source scripts/env.sh
bash scripts/accept.sh              # the whole acceptance (~6–10 min); --force re-runs checks that passed on this tree
bash scripts/bundle-app.sh --test --dmg            # dist/IDEiL.app + dist/IDEiL-0.0.1-arm64.dmg; --install copies to /Applications
```

`accept.sh` needs `/tmp/ideil-preflight-mathlib` for its Mathlib checks and `/tmp/noper5` for the real-site web flow;
read its table as in `docs/QA-GUI.md` "Reading accept.sh". Never start it under `nohup`.

**Where everything is.** Plan `docs/PLAN-6.md`; timeline `docs/NIGHT-LOG-6.md`; status `docs/status/WP6-*.md`;
decisions `docs/decisions/WP6-*.md`; QA `docs/qa/round7/` (`PASS-*`, `FINDINGS-*`, captures, `tools/`); bugs
`docs/qa/BUGS.md` (`QA9-*`, none open); the manual `manual/` (built into `manual/_out/html-multi`, shipped in the
app, opened by Help ▸ Documentation); the code map in the manual's Architecture part; GUI testing `docs/QA-GUI.md`.

**The gates and what each protects** (all run by `scripts/qa.sh` inside `accept.sh`):

| gate | protects |
|---|---|
| `lake build --wfail` (with `linter.missingDocs`) | no warning anywhere, every public declaration documented |
| `scripts/style-check.sh --enforce`, `lake exe ideil-doc-check --enforce` | Mathlib-style headers, module docs, docstrings, 100 columns, no ticket references, in every Lean file |
| `scripts/api-coverage.sh --strict` | the manual's API reference is current and covers every production declaration |
| `scripts/docs-build.sh` (+ `docs-coverage.sh`) | the manual builds without warnings, loads nothing from the network, documents every feature row, variable and module |
| `scripts/layer-check.sh` | the module layering (no upward import; the UI core free of `Lean.*` and direct IO) |
| `scripts/purity-check.sh` | every non-Lean file is in `docs/PURITY.md` with its reason; C files short and `-Werror` |
| `scripts/brand-check.sh` | the product name is IDEiL in every current file |
| `scripts/feature-coverage.sh` | every feature row of `docs/FEATURES.md` has a test |
| `crashdump` stage, `scripts/crashdump-check.sh` | no test run leaves a crash dump (the disk filled once) |
| `home-guard` row (`scripts/home_guard.py`) | no run changes your `~/.config/ideil` or `~/Library/*/*ideil*` |
| golden images (`gui-regress`) | the GUI's look: nine reference states at 0 px (any display, `IDEIL_GUI_SCALE=2`) |

**Test projects** (wiped by every restart): the offline-friendly recipe in `docs/PLAN-6.md` "Test projects"
(sources: the Rokicki checkout's `.lake/packages`, read / APFS-clone only; the fork clones; `~/.cache/mathlib`).
Two notes from R's rebuild after today's restart: after cloning the forks `--no-checkout`, run
`git -C .lake/packages/<pkg> checkout -q -f origin/sbs` for verso, subverso and VersoBlueprint before
`lake update` (Lake refuses an empty work tree as "local changes"); about 42 MiB in all. **Current fork pins:**
verso `sbs` `ea2e2ab3`, verso-blueprint `sbs` `01221494`, subverso `sbs` `7202fb62`; Mathlib `v4.35.0` (`56a00585`).

**Hard rules** (unchanged; every brief repeats them):

- **Never restart, shut down, log out or sleep the machine.** Real input only through the guarded
  `scripts/mac-drive.sh` on a pinned pid under `scripts/gui-lock.sh`; no global event tap; no `osascript` to Finder
  or System Events.
- **Never touch `~/.config/ideil/`** (you keep your `theme.conf` there and edit it yourself), `~/Library/Caches/ideil/`,
  VS Code or its data, your Rokicki checkouts, or processes an agent did not start. Every launch runs with a scratch
  `HOME` (`scripts/home-isolate.sh`).
- **Forks are pushed to `origin` (`eric-vergo`) only**; no pull requests or issues upstream.
- **The embargoed upstream matter is not written down** in this repository, its commits or the forks.
- Test children detached from crash reporters (`scripts/crashpad-off.sh`); agents never delete anything under
  VS Code's folders — they list it for the overseer.

## Round 6 (2026-11-10): the plan and rules as dispatched

**State: round 6 dispatched (2026-11-10 ≈ 20:45 EST) from `b902b6b` (round 5's final head).** Plan:
`docs/PLAN-6.md` (the executable version of `~/.claude/plans/federated-baking-widget.md`): inline LaTeX preview
(KaTeX bitmaps in the GUI, Unicode approximation in the TUI), round-5 open items (live resize QA8-308, first click
QA8-303, CPU QA8-318, web back arrow, external links, whole-word / regex find, incremental blueprint build), new
logo, the **IDEiL** rebrand, review + refactor (incl. cell/pixel view models), Mathlib-style headers / docstrings /
100 columns with a style gate, a Verso manual bundled in the app (Help menu), a full non-Lean purity ledger.
Timeline: `docs/NIGHT-LOG-6.md`; status `docs/status/WP6-*.md`; decisions `docs/decisions/WP6-*.md`; QA
`docs/qa/round7/`, bug rows `QA9-*`. Operating rules (unchanged from round 5, repeated in PLAN-6 "Operating
rules"): overseer makes no edits; agents with explicit models in worktrees; GUI-input lock; guarded
`mac-drive.sh` only; **never restart, shut down, log out or sleep the machine**. Round 5's section below stays the
reference for the `/tmp` test projects and the files / env vars.

**Brand (A2).** The product is **IDEiL** in everything a person reads: UI, docs, the app (`IDEiL.app`, executable
`Contents/MacOS/IDEiL`), the dmg and its volume. Unchanged on purpose: the `IDEIL_*` variables and the terminal's
`IDEIL=1`, the binaries `ideil` / `ideil-gui` / `ideil-engine`, the Lean namespaces, `~/.config/ideil/`,
`~/Library/Caches/ideil/`, the bundle id, the icon file name until the new logo lands, the repository directory.
`bash scripts/brand-check.sh` (a `qa.sh` stage, with `--selftest`) fails on the old all-caps name and on misspellings in tracked
files; historical documents (rounds 1-5) are listed in `scripts/brand-allow.txt` and stay as written.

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

## Round 5 (2026-11-09/10)

**State: round 5 done (2026-11-10 ≈ 20:15).** round 5 (`docs/PLAN-5.md`: the Lean outline under every engine, side-by-side Verso blueprint in
forks of verso / subverso / verso-blueprint, the in-app web viewer, blueprint freshness tracking, VS Code's
"Dark 2026" look with all GUI chrome drawn in points, a feature-coverage matrix) is merged on the same branch up to
V7 (`862ad7c`, all suites green there); F-3 (QA-3's fixes, incl. the P1 QA8-301 and the shutdown guard) is on
`wt-f3`, on main as a fast-forward to `382e964` (main merged into `wt-f3` at `83083f7`), then R's final
regression on `wt-r` (all suites green, QA8-321 fixed, journey on both real projects, `/Applications/IDEiL.app`
reinstalled; `docs/status/WP5-R.md`). Start with `docs/NIGHT-REPORT-5.md` (executive summary,
verdict, Eric's items → delivered, forks, packages, behaviour reference, coverage, QA, measurements, incidents,
decisions, open questions, open bugs, next steps).

- Timeline and merge hashes: `docs/NIGHT-LOG-5.md`. Package status: `docs/status/WP5-*.md`. Deviations:
  `docs/decisions/WP5-*.md` (start with `WP5-forks.md`, `WP5-B9-freshness.md`, `WP5-V3-chrome.md`). QA:
  `docs/qa/round6/` (`PASS-1..3.md`, `FINDINGS-12.md`, `FINDINGS-3.md`, `VISUAL.md`, committed shots in
  `blueprint/ viewer/ v1/…v7/ qa12/ qa3/`); bug rows `USR5-*`, `T5-*`, `QA8-*` in `docs/qa/BUGS.md`. Coverage:
  `docs/FEATURES.md`, gate `bash scripts/feature-coverage.sh` (also a `qa.sh` stage).
- Code map of the round: outline `Ideil/UI/OutlineLean.lean`, `Ideil/Engine/External.lean` (`symbols`); web tabs
  `DocKind.web`, `IdeilGui/WebSync.lean`, `c/ideil_gui_webview*.m`, `c/ideil_gui_webfind.m`, server
  `Ideil/Project/Serve.lean` + `c/ideil_net.c`, terminal viewer `ideil-gui --viewer <url>`; freshness
  `Ideil/Project/BlueprintCache.lean`, `Ideil/UI/RunBlueprintFresh.lean`; theme `Ideil/UI/ThemeVsCode.lean`
  (generated by `scripts/gen-theme-vscode.py`); chrome `Ideil/UI/Px*.lean`, the composed layout
  `Ideil.UI.Layout.compose` / `Ideil/UI/PxFrame.lean`, named targets `Ideil/UI/PxTargets.lean`. Removed: the
  blueprint reader tab and the native work queue (`docs/decisions/WP5-B7-removal.md`).
- Forks: clones `/Users/eric/Github/{verso,subverso,verso-blueprint}` (`origin` = `eric-vergo`, `upstream` =
  `leanprover`), integration branch `sbs` (verso-blueprint `9971dcf8`, subverso `7202fb62`, verso `304b8561` =
  untouched base; final heads, re-tested by R: verso `lake test` 766/0, verso-blueprint browser 6 failed = the
  baseline, subverso harness OK); feature branches `feat/*`, `fix/*` (`docs/NIGHT-REPORT-5.md` (c)). Nothing
  pushed upstream, no upstream PR. On macOS the verso-blueprint scripts need
  `PATH=/opt/homebrew/opt/coreutils/libexec/gnubin:/opt/homebrew/bin:$HOME/.elan/bin:$PATH`. Rokicki PR:
  https://github.com/eric-vergo/Rokicki-s-Constant/pull/1 (`lean-4.35`, head `f160ed7`, open).
- Machine: Apple M2 Ultra, 5K display; the three macOS grants for VS Code are in place.

**Rules for agents (added this round):**

- **Never restart, shut down, log out or sleep the machine** (Eric's rule after the 2026-11-10 16:28 shutdown,
  `docs/decisions/WP5-F3-shutdown-incident.md`, on main with F-3). No synthetic input through the global HID
  event tap: `scripts/mac-drive.sh` posts only to the pinned pid with guards (F-3; `docs/QA-GUI.md` "Safety"),
  pointer input goes in-process (`IDEIL_GUI_INJECT` + `mac-drive.sh itap`, or raw `tap x y ms n` lines
  appended to the inject file for points inside a web page); to quit a test instance, an in-process press on the
  red light (`tap 17 16 30 1`).
- **GUI-input lock**: every GUI suite (`gui-smoke`, `gui-regress`, `mac-smoke`, `mac-menu-check`, `v3-shots`, the
  t1b flows) and every real-input stretch runs while holding `/tmp/ideil-gui.lock` (a directory):
  `until mkdir /tmp/ideil-gui.lock 2>/dev/null; do sleep 20; done; <run>; rmdir /tmp/ideil-gui.lock`. Never chain
  a run after a failed `mkdir` with `;`, never remove a lock you did not take.
- Models: overseer only dispatches / merges; all edits by agents with an explicit `model` (Opus for packages, one
  Sonnet subagent at a time per Opus agent for mechanical parts).
- Isolation as before: `IDEIL_CONFIG=/tmp/<pkg>/config IDEIL_RECENT=off IDEIL_THEME=off IDEIL_SESSION=off
  IDEIL_SCRATCH_HISTORY=off IDEIL_BLUEPRINT_CACHE=/tmp/<pkg>/bpcache`; GUI runs on projects use copies under
  `/tmp`; Lake there only as `~/.elan/bin/lake`; never touch `~/.config/ideil/`, Eric's Rokicki checkouts or
  processes you did not start.

**Recreating the `/tmp` test projects after a reboot** (PLAN-5 "Test projects", `docs/decisions/WP5-forks.md`):

```sh
# Supervised-engine Mathlib project (mathlib-check, engine suite with IDEIL_MATHLIB_DIR)
cd /Users/eric/Github/IDEIL && source scripts/env.sh && bash scripts/preflight.sh

# Noperthedron on the forks (≈ 7 min with the Mathlib cache)
git clone https://github.com/ejgallego/verso-noperthedron /tmp/noper5
cd /tmp/noper5 && git submodule update --init --recursive
# in lakefile.lean replace
#   require VersoBlueprint from git "https://github.com/leanprover/verso-blueprint.git" @ "v4.35.0"
# by the three fork requires (keep mathlib after them):
#   require subverso from git "https://github.com/eric-vergo/subverso" @ "sbs"
#   require verso from git "https://github.com/eric-vergo/verso" @ "sbs"
#   require VersoBlueprint from git "https://github.com/eric-vergo/verso-blueprint.git" @ "sbs"
~/.elan/bin/lake update VersoBlueprint verso subverso
~/.elan/bin/lake exe cache get && ~/.elan/bin/lake build
~/.elan/bin/lake exe vbp build --output _out/site --reproducible

# Rokicki on 4.35.0 + module port (PR branch), on the forks
git clone -b lean-4.35 https://github.com/eric-vergo/Rokicki-s-Constant /tmp/rok5
cd /tmp/rok5
# in lakefile.toml add three [[require]] tables before mathlib (mathlib stays last):
#   name = "subverso", git = "https://github.com/eric-vergo/subverso", rev = "sbs"
#   name = "verso", git = "https://github.com/eric-vergo/verso", rev = "sbs"
#   name = "VersoBlueprint", git = "https://github.com/eric-vergo/verso-blueprint.git", rev = "sbs"
# (replacing the upstream VersoBlueprint table); never push this edit
~/.elan/bin/lake update VersoBlueprint verso subverso
~/.elan/bin/lake exe cache get && ~/.elan/bin/lake build
~/.elan/bin/lake exe vbp build --output _out/site --reproducible
```

The side-by-side layout, the sidebar links and the Ready-to-Prove page are generator options set by local-only
edits (`WP5-S3.md` "Real projects", `WP5-S4.md` "Sidebar links"): `sideBySide := true` and the sidebar links
(Noperthedron: GitHub `https://github.com/ejgallego/verso-noperthedron`, Upstream
`https://github.com/jcreedcmu/Noperthedron`; Rokicki: GitHub `https://github.com/eric-vergo/Rokicki-s-Constant`) in
`Main.lean` / `BlueprintMain.lean`, and `{blueprint_work_queue}` in `Contents.lean` /
`blueprint/RokickiBlueprint.lean`. Exact syntax (as in `/tmp/rok5`, `/tmp/noper5`): in the generator config of
`Main.lean` / `BlueprintMain.lean` add `(sideBySide := true)` and `(sidebar? := some { links := #[{ label :=
"GitHub", href := "…" }, …] })`; in the contents file a line `{blueprint_work_queue}`. The 4.34.1 toolchain must be
installed for the external-engine fixture `tests/fixtures/oldtc` (otherwise its checks skip). QA copies are APFS
clones (`cp -c -R /tmp/rok5 /tmp/<pkg>-rok`). `/tmp/rok5` and `/tmp/noper5` were recreated at 17:06–17:07 on 2026-11-10
after the restart; R confirmed (19:00) they match these commands: manifests at VersoBlueprint `9971dcf8`, verso
`304b8561`, subverso `7202fb62`, the local edits above, built sites in `_out/site` (Rokicki keeps the upstream
`lakefile.toml` with the fork manifest: `lake build` warns "manifest out of date" and builds).

**Files and env vars** (new this round marked; each file is off in the test mains and the harness):

| File / variable | Override | What |
|---|---|---|
| `~/.config/ideil/config` | `IDEIL_CONFIG=<path>\|off` | as round 4, **new keys** `blueprintAutoRebuild` (rebuild on save, default on), `sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`, `splitWidthPt` (pane sizes in points; the old cell keys still read) |
| `~/.config/ideil/sessions/<hash>` | `IDEIL_SESSION=<dir>\|off` | as round 4, + the `*Pt` pane keys; web tabs are not saved; **F-3**: a tab's editor group (a fifth `tab =` field, `1` = right) and the GUI window size `window = W H` (points), both restored |
| `~/.config/ideil/theme.conf` | `IDEIL_THEME=<preset>\|<path>\|off` | 188 keys now (74 before; old files load); a leading BOM is skipped (T5-01) |
| **`~/Library/Caches/ideil/blueprint/<hash>.json`** | `IDEIL_BLUEPRINT_CACHE=<dir>\|off` (with `IDEIL_CONFIG=<file>`: `<dir>/blueprint-cache/`; `IDEIL_CONFIG=off`: memory) | B9 fingerprint record per project |
| WebKit store `~/Library/WebKit/<bundle id>/`, `~/Library/Caches/<bundle id>/` | non-persistent whenever `IDEIL_CONFIG` is set | web tabs' localStorage, cookies, cache (QA8-109) |
| **`IDEIL_BLUEPRINT_REPRODUCIBLE=off`** | — | do not pass `--reproducible` to `vbp build` |
| **`IDEIL_BLUEPRINT_TRACE=<file>`** | — | log every freshness check and build |
| **`IDEIL_VIEWER=off\|force`**, **`IDEIL_GUI_BIN`** | — | terminal viewer off (browser) / forced (tests); viewer binary |
| **`IDEIL_PX_CHROME=off`** | — | the cell GUI (no pixel chrome, no named targets) |
| **`IDEIL_UI_TEXT=stb`** | — | V1's stb text path instead of CoreText |
| **`IDEIL_TITLEBAR=native`** | — | native title bar + IDEiL's row instead of the unified title row |
| **`IDEIL_CODICONS`** | — | without Codicons the glyphs stay text |
| **A1b** **`IDEIL_LOGO=<png>\|off`** | — | the Welcome page's logo mark (default: the bundle's `logo.png`, else `mac/logo.png`); `off`: the title alone |
| **`IDEIL_GUI_SCALE=1`** | — | 1x backing store on a Retina display (tests) |
| **`IDEIL_GUI_UNFOCUSED`**, **`IDEIL_FAKE_LAKE_LOG`** | — | test hooks (inactive-window look; the fake lake logs its runs) |
| **F-3** `IDEIL_GUI_INJECT=<file>` | — | test hook: in-process presses (`scripts/mac-drive.sh itap`, `c/ideil_gui_inject.m`; nothing posted to the system) |
| **F-3** `IDEIL_DRIVE_PID`, `IDEIL_DRIVE_POST=hid`, `IDEIL_DRIVE_DRYRUN` | — | `mac-drive.js`: the pinned pid (set by `mac-drive.sh`); the global-tap override (not to be used: `docs/decisions/WP5-F3-shutdown-incident.md`); `selftest`'s dry run |
| **F-3** `IDEIL_QUICKOPEN_IGNORED=show` | — | quick open lists `.gitignore`d files and `_out` / `.lake` again |
| **F-3** `IDEIL_TRASH=<dir>\|off` | — | Explorer delete: into that directory / deleted for good (the harnesses); unset: macOS's Trash |
| **F-3** `IDEIL_AEGUARD_LOG` | — | `c/ideil_aeguard.c` (test launches only): every Apple Event the instance tries is logged and refused |
| `$TMPDIR/ideil-gui-targets-<pid>.txt` | — | named targets of the last frame (for `mac-drive.sh target`) |

- To resume: `source scripts/env.sh && bash scripts/qa.sh` (~8 min), `bash tests/engine/run.sh`, then under the GUI
  lock `bash scripts/gui-smoke.sh` (~9–13 min), `bash scripts/gui-regress.sh`, `bash scripts/mac-smoke.sh`,
  `bash scripts/mac-menu-check.sh`; app: `bash scripts/bundle-app.sh --dmg --install` (installed from R's final tree at 19:47 on 2026-11-10; the version string
  says only `0.0.1`).
- **F-3 keys / commands / C**: Cmd-J View: Toggle Panel (`togglePanel`), the gear's Manage… menu (`manageMenu`), F2 in
  the Explorer renames the file, the macOS text keys in the GUI editor (Cmd-arrows, Option-arrows, Cmd-Backspace /
  Delete, Ctrl-- / Ctrl-Shift-- back / forward; `docs/decisions/WP5-F3-mac-keys.md`), tab menu Close to the Right /
  Close Saved / Close All, script step `mouse click` (press + release in one frame); new C `c/ideil_gui_mbtn.c`,
  `c/ideil_gui_inject.m`, `c/ideil_aeguard.c` (test tool); all project C / Objective-C builds with `-Werror`.
- **Safety (F-3)**: real input only through `scripts/mac-drive.sh` (pinned pid, frontmost, inside its windows, key
  allow-list, `selftest`) — `docs/QA-GUI.md` "Safety"; the machine must never be shut down, restarted, logged out or put
  to sleep.
- Open: NIGHT-REPORT-5 (l) and (j) (twelve decisions for Eric): QA8-308 live resize, QA8-303 unverified, QA8-318
  partly, QA8-319's group rows; upstream preparation (S4's `*-upstream` branches, `SITES.md`, PR plan) not made;
  incremental blueprint generation (one-chapter rebuild 18–27 s). **R addition**: QA8-321 (stale hover pill)
  fixed in `c/ideil_gui_input.c` + `c/ideil_gui_inject.m` (`Backend.pointerLeft`, probe key `hover`); verso's own
  `lake build` fails on Finder `.DS_Store` files in `~/Github/verso/static-web` (delete them before building there).
