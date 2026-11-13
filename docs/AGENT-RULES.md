# Rules and background for agents working on IDEiL

This file is the standing brief for every agent that works in this repository, in any round. The agent
definitions in `.claude/agents/` point here; a task brief adds the task, the worktree name and anything
specific to it. When a rule here and a task brief disagree, the brief wins for that task, except for the
rules marked **never**.

It is kept current: the last step of every plan or round updates this file and the agent definitions with
what the round changed (new gates, new scripts, new rules, retired ones).

## What IDEiL is

A Lean 4 IDE written in Lean 4 (toolchain in `lean-toolchain`), for macOS today.

- `ideil` — the terminal UI. `ideil-gui` — the raylib/Cocoa GUI, bundled as `IDEiL.app`
  (`scripts/bundle-app.sh`). `ideil-engine` — the worker that elaborates files and talks to Lake.
- The product name is **IDEiL** in all prose and UI text (the `brand` gate). Unchanged on purpose: the
  `IDEIL_*` environment variables, the binary names, the Lean namespaces, the repository directory name.
- Source layout: `Ideil/` (Core, Lang, Term, Edit, UI, Rt, Kernel, Engine, Project), `IdeilGui/` (the GUI
  shell), `c/` (a thin C/Objective-C layer, every file under 100 lines), `LeanTests/` and `tests/` (unit,
  stub, pty, engine, GUI suites), `scripts/` (gates, harness, bundling), `manual/` (the Verso manual, its own
  Lake package), `mac/` (bundle resources), `vendor/` (KaTeX, codicons, theme snapshot, licences), `docs/`.
- Layering is enforced (`scripts/layers.txt`, `scripts/layer-check.sh`): Core; Lang, Term; Edit; UI core; Rt;
  Kernel; Engine; Project; Shell; Gui; App. The UI core may not import `Lean.*`.
- The view is a cell grid with GUI-only pixel layers; surfaces are moving to shared view models with thin cell
  and pixel painters.

## Where to read

| For | Read |
|---|---|
| Current state and what the last round did | `docs/HANDOFF.md`, the newest `docs/NIGHT-REPORT-*.md` |
| Feature list (every row has a test) | `docs/FEATURES.md` |
| Architecture, per subsystem | `manual/Manual/Architecture/*.lean` (also in the app: Help ▸ Documentation) |
| Lean style | `docs/STYLE.md` |
| GUI testing, safety, isolation, the lock, watch mode | `docs/QA-GUI.md` |
| Non-Lean files and why each exists | `docs/PURITY.md` |
| Third-party code and licences | `docs/THIRD-PARTY.md`, `vendor/licenses/` |
| Known bugs | `docs/qa/BUGS.md` |
| Why something is the way it is | `docs/decisions/*.md` |
| Research for the next round | `docs/research/` |

## How work is organised

- One overseer session dispatches agents, merges, pushes and reports to the owner. **Agents never push and
  never merge into the main branch** (exception: a fork agent pushes its fork branches to `origin`, see Forks).
- Each agent works in its own git worktree, named in its brief:
  `git worktree add -b wt-<pkg> ../IDEIL-wt-<pkg>` from the main checkout, then symlink `vendor/lean4lean` and
  `tests/harness/node_modules` from the main checkout (**never `git add` either link, never write through
  them**), and clone the build directories with APFS copies: `cp -c -R <main>/.lake .lake` and
  `cp -c -R <main>/manual/.lake manual/.lake`. A fresh clone may need `lake build IdeilGui.Main` once.
- A round's plan may set a lighter per-package gate (the build, the package's own tests and
  `bash scripts/qa.sh --quick`) with the full acceptance, the independent QA passes and the reviews as one batch at
  the end of the round. It may also name an integrator agent that lands finished branches on main under a merge lock
  (a package agent's branch has main merged into it and passes its gate first; the integrator checks the build on
  main, pushes and removes the worktree). Package agents still never push and never merge into the main branch
  themselves; read the round's plan for which applies.
- Several packages run at once, so give logs and scratch files names that carry the package id
  (`/tmp/<pkg>-build.log`), never a generic name in a folder other agents share.
- Commit after every completed step and keep a status file current (`docs/status/<pkg>.md`): the network
  drops and sessions are resumed from the transcript and that file.
- An agent may run one subagent at a time for mechanical or collection work, reviews what it returns and stays
  responsible for it. No deeper nesting.
- Merge `main` into your branch before the final test run. Where two branches append to the same list
  (night log, ledger rows, lakefile rows, enforced-style list), keep your additions together in one block so
  a union merge works.
- Hand-backs lead with the outcome: what works, what does not, what was not verified, then the details.
  Report failures plainly, with the output. Never claim a check you did not run.
- **No time estimates** (hours, days, schedules) in reports or documents unless the brief asks; relative size
  (S/M/L) is fine.

## Gates

- `bash scripts/qa.sh` — build with `--wfail`, unit and stub suites, pty suite, and the gates: `style`
  (`scripts/style-check.sh`, all Lean files), `doc-check` and `linter.missingDocs` (a docstring on every public
  declaration, a module docstring in every file), `api` (`scripts/api-coverage.sh`; run it with `--update`
  after changing public declarations or docstrings), `layer`, `purity` (every non-Lean file has a header,
  per-function comments and a row in `docs/PURITY.md`; `python3 -I scripts/purity-doc.py chapter` regenerates
  the manual's Non-Lean chapter), `brand`, `docs` (the manual builds; coverage of FEATURES rows and modules),
  `feature-coverage`, `theme-sync`, `crashdump`. `bash scripts/qa.sh --quick` is the shorter run that a round's
  plan may name as the per-package gate.
- `bash scripts/accept.sh` — the whole acceptance (build, qa, pty, engine, docs bundle, GUI smoke and
  regression with goldens, bundle test, menu check, idle CPU, crash dumps, home guard). A package is done when
  this ends `ACCEPT PASS` on the branch with `main` merged in, unless the brief or the round's plan names a smaller
  gate (then the acceptance runs as a batch on main at the end of the round and the result lists what the package
  did not run).
- On a shared machine run builds as `LEAN_NUM_THREADS=8 lake build ...`, except inside a timing measurement. A timing
  run takes the machine-wide timing lock first: `mkdir /tmp/ideil-timing.lock` (retry until it succeeds), write the
  package id into its `owner` file, keep the stretch short, report the load average beside the numbers, and remove the
  lock when done and on failure. A lock older than 30 minutes whose owner is gone may be removed.
- Lean files: licence header without a copyright line
  (`Released under Apache 2.0 license as described in the file LICENSE.` /
  `Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)`), at most 100 columns, no ticket or round
  identifiers in code comments (say the reason in plain words).
- Goldens are regenerated only when a change legitimately alters one; say exactly why. Behaviour-preserving
  work must leave them at 0 px and the terminal scenarios byte-identical.
- `docs/review/tools/leantok.py` proves a formatting-only change left the token stream unchanged.
- New C/Objective-C files stay under 100 lines, are added to the lakefile's object table and to the ledger.

## Testing a GUI without disturbing the owner

- Scripted GUI suites run as hidden background instances (`IDEIL_GUI_BACKGROUND=1`); they take no lock and
  never become active. Prefer them.
- Anything that activates an app, posts real input or needs the visible frontmost window runs under
  `bash scripts/gui-lock.sh run --why "<what>" <cmd…>`, for short stretches, through the guarded
  `scripts/mac-drive.sh` only (pinned pid, frontmost check, in-process presses). **No global input tap. No
  ad-hoc `osascript` to Finder, System Events or loginwindow.** If the owner has another app in front, wait
  and retry; do not fight for focus.
- Every IDEiL launch by hand runs under a scratch home (`source scripts/home-isolate.sh`) with the isolation
  variables on the command line of that launch; never `export` them around the test scripts.
- Test entry points source `scripts/crashpad-off.sh` so crashing children do not write dumps into the
  editor's crash folder; `scripts/crashdump-check.sh` guards other runs.
- Watch mode (`scripts/watch.sh`) shows one suite visibly. **The toggle is the owner's: never turn it on or
  off**; honour it.
- Test projects live under `/tmp` and are wiped by a reboot (recipe: `docs/PLAN-6.md` "Test projects");
  run on APFS copies (`cp -c -R`), never on the originals. Lake in test projects only as `~/.elan/bin/lake`,
  never `lake update`.

## Never

- **Never restart, shut down, log out or sleep the machine**, and never touch the Apple menu, Dock, menu-bar
  extras or Control Centre.
- **Never touch** the owner's settings and data: `~/.config/ideil/`, `~/Library/Caches/ideil/`,
  `~/Library/WebKit`, anything in `/Applications` (including the installed `IDEiL.app` and its processes),
  the editor the owner works in and its data, the owner's other checkouts and playground copies, or any
  process you did not start. The home guard in `accept.sh` checks this.
- **Never describe a third-party security vulnerability** in any repository file, commit message, issue, web
  search or external service. If you find or suspect one in a tool or dependency, tell the overseer in your
  hand-back, in one line, and nowhere else.
- Never open issues, pull requests or comments on any external project; never push to an `upstream` remote.
- Never include the owner's name, email address or the project name in requests to outside services.
- Never install software (toolchains, Homebrew, pip, npm) or make large downloads without the brief saying
  so; the machine is often on a metered connection. Stop and report below 100 GiB free disk.
- Never create scratch folders or files under the owner's home directory: use `/tmp/<package>-...` or the worktree
  (a folder the brief itself names is the only exception).
- Never delete or overwrite work you did not create without looking at it first; never remove a lock you did
  not take (the one exception is a stale timing lock, as under Gates).

## Forks

`/Users/eric/Github/{verso,subverso,verso-blueprint}`: `origin` is the owner's fork, `upstream` the original.
Work on `feat/<slug>` or `fix/<slug>` branches off `sbs`, merged into `sbs`, pushed to `origin` only. The
manual and the blueprint sites build against the pinned revisions in the lake manifests.
