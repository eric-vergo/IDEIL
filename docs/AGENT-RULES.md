# Rules and background for agents working on IDEiL

This file is the standing brief for every agent that works in this repository, in any round. The agent
definitions in `.claude/agents/` point here; a task brief adds the task, the worktree name and anything
specific to it, and a round's plan (kept by the overseer, outside the repository) may add round rules. When a rule here and a
task brief disagree, the brief wins for that task, except for the rules marked **never**. The last step of every
round brings this file and the agent definitions up to date.

## What IDEiL is

A Lean 4 IDE written in Lean 4 (toolchain in `lean-toolchain`), for macOS today.

- `ideil` — the terminal UI. `ideil-gui` — the raylib/Cocoa GUI, bundled as `IDEiL.app`
  (`scripts/bundle-app.sh`). `ideil-engine` — the worker that elaborates files and talks to Lake;
  `ideil-engine-rt` runs it on the installed toolchain's shared runtime.
- **Two builds of one tree.** The product (`lake build ideil-product ideil-gui-product`, what
  `scripts/bundle-app.sh` ships) honours no test hook; the test build (`lake build ideil ideil-gui`,
  `bundle-app.sh --flavour test`) is what the suites run. A test hook is a constructor of
  `Ideil.Rt.TestHooks.Hook` with its variable named in `Ideil.Rt.TestBuild` and nowhere else; a C-side hook
  goes into a test object with an inert stand-in in `c/ideil_gui_nohooks.c`. The engine program has both roots
  too: `ideil-engine` (`EngineProductMain.lean`, shipped, and the worker of every build) and
  `ideil-engine-hooks` (`EngineTestMain.lean`, for the tests of the engine's own faults). Every `IDEIL_`
  variable the product reads is in the manual's environment page (`scripts/product-check.sh names`): a new
  one is documented there or made a hook.
- The product name is **IDEiL** in all prose and UI text (the `brand` gate). Unchanged on purpose: the
  `IDEIL_*` environment variables, the binary names, the Lean namespaces, the repository directory name.
- Source layout: `Ideil/` (Core, Lang, Term, Edit, UI, Rt, Kernel, Engine, Project), `IdeilGui/` (the GUI
  shell), `c/` (a thin C/Objective-C layer, every file under 100 lines), `LeanTests/` and `tests/` (unit,
  stub, pty, engine, GUI suites), `scripts/` (gates, harness, bundling), `manual/` (the Verso manual, its own
  Lake package), `proofs/` (the theorems about IDEiL's code, its own Lake package), `generator/` (the
  blueprint site generator the app ships), `mac/` (bundle resources), `vendor/`, `docs/`.
- Layering is enforced (`scripts/layers.txt`, `scripts/layer-check.sh`): Core; Lang, Term; Edit; UI core; Rt;
  Kernel; Engine; Project; Shell; Gui; App. The UI core may not import `Lean.*`.
- The math is laid out by **LeAnTeX**, the owner's private repository (Lake package `leantex`), pinned by git
  in the root, `manual/` and `proofs/` manifests at one revision. Agents commit on branches in its worktrees
  and never push it; the overseer merges and pushes; making it public is the owner's call.

## Where to read

| For | Read |
|---|---|
| Current state | `docs/HANDOFF.md` and the task brief |
| Feature list with the tests of each row | `docs/FEATURES.md` |
| Architecture, per subsystem | `manual/Manual/Architecture/*.lean` (also in the app: Help ▸ Documentation) |
| Why something is the way it is | `docs/design/<topic>.md` |
| What "proved" and each mark mean | `docs/proved/` |
| Lean style, pure code, proofs | `docs/STYLE.md` |
| GUI testing, safety, isolation, the lock, watch mode | `docs/QA-GUI.md` |
| Non-Lean files and why each exists | `docs/PURITY.md` |
| Third-party code and licences | `docs/THIRD-PARTY.md`, `vendor/licenses/` |
| Security of IDEiL's own code | `docs/SECURITY.md` (how to report: `SECURITY.md` at the top), `docs/HARDENING.md` |
| Measurement records | `docs/measurements/` |

**The repository is published.** Everything tracked except `.claude/` and the paths `.claude/unpublished.txt`
lists (this file and `docs/HANDOFF.md`) is in the public tree (`scripts/release-tree.sh`), and
`scripts/release-check.sh` (a quick-gate stage, `--tracked`; its rules in `scripts/release_check.py`) refuses
work ids, short work tags (letters and one or two digits, in capitals or joined to a name: in file names, test
and check names, variables, options, flow and shot names, texts), round and decision numbers, workflow words
(hand-back, batch gate, seat, work package), history wording ("used to", "previously", "now … instead of"),
machine paths (`/Users/<name>`, `/home/<name>`), mail addresses outside the example domains and pointers to
files that do not exist (under `docs/`, `scripts/`, `LeanTests/`, `tests/`, `Ideil/`, `IdeilGui/`, `c/`,
`manual/`, `proofs/`, `mac/`). So: no status, plan, log, review, decision or bug-list files in the repository
(`docs/status`, `docs/qa`, `docs/decisions` do not exist); name a file, test, flow, variable or option for what
it checks; comments and documents say what the code does, as current truth. A legitimate hit (a document's own
numbering, a label the product shows, a byte value, another project's name) gets a row in
`scripts/release-allow.txt` with its reason; a row that accepts nothing fails the check.

## How work is organised

- One overseer session plans, dispatches, checks and reports to the owner; it edits no files itself. The work is
  done in **batches**: one agent (a *seat*) takes several tasks in one worktree and lands the batch itself under the
  merge lock (`/tmp/ideil-merge.lock`, a bounded wait, removed on every exit): main merged into the branch, main
  fast-forwarded to it, the build on main checked, `git push origin`, the marker `/tmp/ideil-merged/<ID>`, the
  worktree and branch removed. An agent never merges into main by any other way and never pushes anything else
  (a fork agent pushes its fork branches to `origin`, see Forks). The number of agents at once is the owner's
  (the round's plan says it); **every agent counts**, subagents included.
- **The model is chosen per task and always passed explicitly** (never inherited): Sonnet where it is reliable
  (collection, mechanical edits, documentation passes, re-running reproductions), Opus for ordinary judgement
  work, the strongest model for what the tools present as proved, security boundaries, theorem statements and
  final reviews, because a wrong mark or a weak theorem is the costliest mistake this project can ship.
- **No token tracking**: agents report what they did and ran, not what it cost.
- **Never message an agent inside a workflow** (`SendMessage` to a workflow agent's id starts a second copy of
  it): a correction goes into the brief, a file or a follow-up package.
- **The worktree**, named in the brief: `git worktree add -b wt-<pkg> ../IDEIL-wt-<pkg>` from the main checkout,
  then symlink `tests/harness/node_modules` from the main checkout (**never `git add` the link, never write
  through it**), and clone the build folders with APFS copies: `cp -c -R <main>/.lake
  .lake`, the same for `manual/.lake` and `proofs/.lake`. The three LeAnTeX folders
  (`.lake/packages/leantex`, `manual/.lake/packages/leantex`, `proofs/.lake/packages/leantex`) must exist at the
  pinned revision: when one is missing or empty, clone it from the main checkout (`cp -c -R`) and check its
  `HEAD`; **never fetch it, never change the pin to make a build pass**. The pinned packages that come only
  from local clones: `leantex` (root, `manual/`, `proofs/`, `generator/`), `pilean` (root, `manual/`, `proofs/`)
  and `pilean-verso-manual` (`manual/`: a PILean clone, which Lake reads at `verso/manual`). When a folder is
  missing or its `origin` differs from the manifest's URL, Lake clones it from GitHub (a download; it happened
  twice in round 8): check the folders before the first build, and stop and report if Lake starts cloning. The three PILean folders
  (`.lake/packages/pilean`, `manual/.lake/packages/pilean`, `proofs/.lake/packages/pilean`; PILean is the owner's
  public image library `eric-vergo/PILean`, which `ideil-art` draws IDEiL's pictures with) must exist at the
  revision the manifests pin the same way: when one is missing, `cp -c -R` it from the main checkout's, or clone it
  locally (`git clone /Users/eric/Github/PILean <folder>`, check out the manifest's `rev`, set `origin` to
  `https://github.com/eric-vergo/PILean.git`); never fetch it under a changed HOME. If the worktree already exists, an
  earlier attempt was interrupted: read its status file, `git log` and `git status`, and continue.
- Commit after every completed step and keep a status file current, outside the tracked tree
  (`.claude/status/<pkg>.md` in your worktree, which git ignores): sessions are resumed from it. When you
  chose between real alternatives, the design note of the topic (`docs/design/<topic>.md`) is brought up to
  date as current truth (the design, the alternatives rejected, the measurements); a product-visible choice
  the spec leaves open is taken as VS Code does it and listed in the result as a default taken.
- An agent may run one subagent at a time (on Sonnet, the model passed explicitly) for mechanical or collection
  work, gives it these rules, reviews what it returns and stays responsible for it. No deeper nesting.
- **Never write a clock time from memory** in a log, status file or report: read it (`date`); stamps written
  from memory ran up to an hour fast.
- Give logs and scratch files names that carry the package id (`/tmp/<pkg>-build.log`), never a generic name
  in a folder other agents share.
- **A batch keeps its own documentation current**: the manual's lines for what it changed (user guide and
  architecture chapters), its FEATURES rows with their tests and coverage lines, the API pages (`bash
  scripts/api-coverage.sh --update` when it adds, removes or renames a public declaration), docstrings,
  the design notes, the ledgers and licence notices. A batch that touched the manual runs the full manual build in its gate
  (`gate.sh --manual`); every sentinel run builds the manual too.
- **Reviews and QA beside the work.** The independent reviews (`ideil-review`) and QA passes (`ideil-qa`) of
  a finished batch or track run on main beside the remaining batches, by an agent that is not the author,
  **against the real artifact** (the product bundle, the published fork site), not only the source; what they
  confirm goes back to the seat whose batch caused it.
- Merge `main` into your branch before your gate. **The shared lists** merge without conflicts
  (`scripts/gen-registry.py`, `.gitattributes`): a new stub-suite module adds one line anywhere in
  `LeanTests/StubUnits.lean` and runs `python3 -I scripts/gen-registry.py` (it writes the imports); a test module
  needs no lakefile entry; a new default GUI flow is one line in `tests/gui/smoke-flows.list` or
  `tests/gui/app-flows.list` (its arm in the runner goes beside a related flow, not at the end); `manual/coverage.tsv`,
  the digest files, the ledger of `docs/PURITY.md`, the allow-lists and the tables of `docs/FEATURES.md`
  are union-merged, and `gen-registry.py --check` (in the batch gate) fails on a line or key kept
  twice, which is what a union merge of two edits of one line leaves: keep the right one. Add no package
  `begin`/`end` marker comments and no new `IDEIL_<X>_ONLY` block in a test main: select units with
  `IDEIL_TEST_UNITS=<name>,…`. In a chapter or a FEATURES row another batch owns, take main's side.
- **Anything a person is pointed to is a tracked file**: before a report names a picture, log or evidence path
  in the repository, `git ls-files <path>` must list it (`git status` shows an ignored file as nothing); evidence that is
  not meant to be published goes outside the repository and is named by its full path.
- **A gate that did not end `GATE PASS` is said first** in the hand-back and the status file, with
  the failed steps, before anything else: landing on a failed gate is the overseer's call, never implied.
- Hand-backs lead with the outcome: what works, what does not, what was not verified, then the details; the
  gate line; the checks not run. Report failures plainly, with the output. Never claim a check you did not
  run. **No time estimates** (hours, days, schedules) anywhere; relative size (S/M/L) is fine.

## Gates

**The gate** (`scripts/gate.sh`) is a batch's one gate, run once at the end of the batch on its branch with main merged in
(none per task, and no second gate after a clean merge; again only after a conflict):
`bash scripts/gate.sh --id <ID> --targets "<executables>" [--units <names>] [--test "<command>"]…
[--frames] [--manual]`. It runs the steps below and ends `GATE PASS` or `GATE FAIL` with a table of
steps and their logs in `/tmp/<ID>-gate/`:

1. The build: `LEAN_NUM_THREADS=8 lake build --wfail`, plus every test executable the package touches or adds
   tests to (`ideil-test`, `ideil-gui-test`, `ideil-engine-test`, `ideil-fuzz`; `ideil-product` and
   `ideil-gui-product` when it changed what they contain) (`--targets`).
2. Its own tests (`--units` for stub-suite units, `--test` for any other command): the test modules, scenarios, flows and fuzz targets it added or changed and the existing
   tests of the code it changed, through their selectors (a suite's `IDEIL_<X>_ONLY=1` or `IDEIL_TEST_UNITS`),
   its own terminal scenarios with the pty runner, its own GUI flows hidden. When the change alters something
   other tests or the manual pin down (a text shown in the UI, a menu entry or its position, a command name, a
   key, an id), `grep -rn` for it in `tests/`, `LeanTests/` and `manual/` and run those tests too. The gate
   itself always adds the engine suite's `lookup` lane (the engine program on the command line applies a
   project's options; a file Lake gives no answer for gets no verdict). A flow of `tests/gui/app-flows.sh` is named
   after its output folder (`bash tests/gui/app-flows.sh /tmp/<ID>-app replay`): a flow's name in the folder's place
   is refused.
3. Every fast static and documentation check of `qa.sh --quick` (always): the style, brand, purity, layer,
   local-header, reach (`lake exe ideil-reach`: its plants, the trust checks the compiler must refuse, the
   check of the built programs), product-names, GUI-flow, shared-list (`gen-registry.py --check`), trust-suite
   and toolchain-suite checks with their self-tests, the other gate self-tests, the theme, abbreviation, icon and disk-image syncs,
   `doc-check` (with the builds it reads), `feature-coverage`, the API pages (`api-coverage.sh`) and
   `docs-coverage`; the stub units that pin recorded values across themes (`ThFixes.run`); and the proofs
   (`proofs-check.sh`, with the generated page) when the branch changed `proofs/` or a module they import
   (`--proofs` forces them). The summary's `not run` line names the `qa.sh --quick` stages the gate left to the
   sentinel (the whole suites, the fuzz stage, provenance, the disk-image build); a status file copies it. When
   only the manual's Non-Lean chapter is out of step with a ledger you changed, `python3 -I scripts/purity-doc.py
   chapter` regenerates it.
4. **Recorded digests are re-recorded by whoever changes what a frame draws** (`--frames` runs their guards) (a colour, an outline, a row, a
   dialog, a toolbar), on the merged head, each file in its own commit with the reason:
   `tests/digests/hit-digests.txt` (`IDEIL_HIT_DIGESTS_UPDATE=1`), `tests/digests/frame-digests.txt`,
   `tests/digests/screen-digests.txt`; the stub units that guard them must pass. Goldens likewise
   (`gui-regress.sh --update-goldens`), one re-baselining package at a time.
5. No proof on the parent commit: a test that a fix needs is written, and the result says in one line what it
   would catch. Timing runs, repeat runs and planted faults stay where a brief asks for them.

A batch does not run `bash scripts/qa.sh` or `bash scripts/accept.sh` unless its brief says so: the sentinel (an
agent the round's plan names) runs `qa.sh --quick`, the whole suites and the full manual build on main after
every three or four landings, and
the full acceptance runs on main at the end of the round. `qa.sh` is the whole gate (the build, the unit and stub
suites in shards, the pty suite, the engine suite, the fuzz stage, the proofs with con-leche's check of their export, the static
checks, the documentation checks, the theme and icon syncs, the crash-dump check); `accept.sh` adds the bundles of
both builds, the GUI suites, the menu check, idle CPU, the trust and elan-default rows and the home guard, reports
a check it cannot make as a `SKIPPED` row, and ends `ACCEPT PASS` only when every check passed (`--selftest`
checks its own rows).

**Running gates on a shared machine.**

- Builds run as `LEAN_NUM_THREADS=8 lake build …`, except inside a timing measurement.
- A heavy run (a full manual build with `scripts/docs-build.sh`, a whole suite, `qa.sh`) takes a gate place
  first: `python3 -I scripts/gate-slot.py take <ID>` (at most two at once across every checkout; exit status 3
  means still waiting: run it again), and `… free <ID>` when it ends, also when it fails. `gate.sh
  --manual` does this itself, and fails rather than build without a place.
- **Start a gate as an ordinary command of your shell** (in the background if it is long), never under `nohup`
  and never from a shell detached with `&`: zsh runs such a job at a raised nice level, and the scheduling
  checks (`ideil-engine-test --spawn-class`, the pool bridge, the parity runner's idle row) then fail or refuse
  to measure.
- A timing run takes the machine-wide timing lock: `mkdir /tmp/ideil-timing.lock` (retry until it succeeds),
  your package id in its `owner` file, the stretch short, the load average reported beside the numbers, the lock
  removed when done and on failure (one older than 30 minutes whose owner is gone may be removed).
- **Waiting**: prefer a background command's completion notice. A waiting loop is bounded (`for i in $(seq 1
  120); do …; sleep 15; done`, never an open `until`), waits on a file or an exit marker and **never on `pgrep
  -f <text>`** (the loop's own command line contains the text), one waiter per command; stop every background
  shell you started before you return.
- **Never kill processes selected by a name pattern** (`pkill`, `killall`, `pgrep -f … | xargs kill`), not even
  by a pattern on your own scratch path: other agents and the owner run their own `lean`, `lake`,
  `ideil-engine` and `ideil-gui`. Kill only process ids you started (record `$!`).
- **Timing checks are load-proof**: a check that bounds a wall time is a timing unit (the Lean suites: under the
  timing lock, one retry, *not comparable* above `IDEIL_TIMING_MAX_LOAD`, default the core count), goes through
  `loadBoundCheck` (a latency between processes), or `harness_py.load_bound` in the terminal suite (skipped as
  not comparable above that load); otherwise it bounds the work done (CPU time, counts), not the wall time. A new
  wall-time bound follows one of these.
- A stage that fails under load, is unrelated to your change and passes when run again alone is reported, not
  chased; one that fails every time in code you did not touch (it came with main) is reported with its failure
  line and does not block you. In `qa.sh`'s summary `ok(retried)` means a check failed once and passed on its
  retry.

## Writing code and tests

- Lean files: the licence header without a copyright line (`Released under Apache 2.0 license as described in
  the file LICENSE.` / `Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)`), at most 100 columns,
  Mathlib style, no ticket or round identifiers in code comments (say the reason in plain words), a docstring on
  every public declaration that states its contract. A docstring must not break a code span holding `<…>` over
  two lines (the generated API page then shows raw HTML and the manual fails).
- New C stays under 100 lines per file, in the lakefile's object table and the ledger; no new Objective-C unless
  the round's plan allows it (existing Objective-C files may only lose lines or change a constant).
- **Large files and long lines**: no per-frame work linear in the line count or in a line's length; never `==`
  on line arrays (use `Ideil.Core.sameLines` or `LineDiff`); never write per-line cache arrays unconditionally
  (GUI state is shared between threads, so a write copies the array); a background job does its work inside its
  task (nothing computed on the main thread to hand to it), and a task captures only what it needs.
- **Proofs** are about what the product calls, never about a copy or a definition the compiler replaces;
  statements first (their own commit), proofs second; each main statement with an example showing its
  hypotheses can be met; only `propext`, `Classical.choice` and `Quot.sound` (`docs/STYLE.md` "Proofs").
- Tests: a user-visible feature gets a test that uses it the way a user would. Tests about invisible characters
  are checked with `grep -P` (an editor may drop the character). Terminal scenarios' `sleep` takes whole
  milliseconds. Scenario numbers in `tests/scenarios/` are unique (the pty stage fails on a duplicate). New
  test files get topical names (no round or package numbers).
- A GUI flow, a served test page or a runner never pins a line number of IDEiL's own source
  (`Ideil/…/X.lean:<line>`, `expect cursor = <line>:…` in such a file): the runner computes the line from
  the file it copies (`@LINE@`, `tests/gui/app-flows.sh ownsrc`); `gui-flow-check.py` refuses a pinned one.
- **Workspace trust is on by default** and every suite gets its trust from the harness (`scripts/home-isolate.sh`,
  `scripts/home_isolate.py`, the Lean test mains): a test through the existing harnesses needs nothing; a
  restricted case names its own `IDEIL_TRUST` file; a test that opens a project's site trusts it first.
- **Toolchains**: suites take their toolchain from the checkout's `lean-toolchain` through `scripts/env.sh`,
  which fails closed when it is missing; nothing asks elan for its default. Never `elan default`, never `elan
  override` outside a scratch folder, never a change to IDEiL's `lean-toolchain`, lakefiles or manifests outside
  a package that owns them.
- Goldens are regenerated only when a change legitimately alters one; say exactly why. Behaviour-preserving work
  leaves them at 0 px and the terminal scenarios byte-identical; `scripts/leantok.py` proves a
  formatting-only change left the token stream unchanged.
- Security findings in IDEiL's own code go into `docs/SECURITY.md` (or `docs/HARDENING.md`) in the
  rows' form: what the product does now, its test, and its theorem where there is one.
- **Starts, loads, opens and listings are checked on the built program** (`lake exe ideil-reach check`,
  `LeanTests/Reach/`): a new declaration that starts a process, loads or elaborates code, opens a file outside
  `Rt.IO.readUser` / `readControl` or lists a folder outside `Tree.walkWith` takes a `Permit`, uses the bounded
  reader or the walker, or gets a line with its kind and reason in `LeanTests/Reach/Allow.lean`; a new import
  of a C object is recorded with `lake exe ideil-reach c-record` after reading it, with a reason in the same
  file when it starts, looks up, opens or lists.

## Downloads, homes and test projects

- **Nothing is downloaded** unless the brief names it: no toolchains, caches, clones or packages; the machine is
  often on a metered connection. Stop and report below 100 GiB free disk.
- Every launch of IDEiL or a test executable by hand runs under a scratch home: `source scripts/home-isolate.sh`
  in that shell, the isolation variables on the command line of that launch. **Never run a bare `lean`, `lake` or
  `elan` under a scratch home**, nor in a script that exports one, (elan's proxies would look for, and may fetch, a toolchain there): run the
  toolchain's own binaries by full path (`$ELAN_HOME/toolchains/leanprover--lean4---v4.36.0/bin/lake`).
- Test projects live under `/tmp` and are wiped by a reboot (`docs/HANDOFF.md` lists them). Work on APFS copies named
  `/tmp/<project>-<pkg>` (`cp -c -R`), never on the originals; a flow that copies a built site uses
  `tests/gui/site-copy.sh`; Lake in a test project only as the toolchain's `lake`, never `lake update`; remove
  your copies at the end.

- `lualatex` and other TeX tools write caches under `~/Library/texlive`: run them with `TEXMFVAR` and
  `TEXMFCACHE` pointing into `/tmp/<pkg>-tex`, never with the defaults.

## Marks, figures and reviews (product rules)

- **A positive mark is never inferred from the absence of bad news.** A tick, "checked", "proved", "verified",
  a success colour or a full count needs a current positive statement from a live checker about that exact text
  and its inputs; "not busy and no error" is not one. **No tab keeps a mark**: it is derived when drawn from
  the record of the engine that holds the file (`Ideil/UI/EngineBridge/Guard.lean`, `publish`,
  `State.verdictOf`; `docs/proved/MARKS.md`, "The construction"). Never add a stored copy of a verdict to a
  tab or to the state, and never a second writer of an engine's record or of the board: `lake exe ideil-reach
  check` (class `verdict`) lists the callers of `Guard.wrap`, `Guard.say`, `Guard.qualify` and `Board.ofRows`.
  **Only the followed tab shows a positive mark** (the active tab of the focused editor group:
  `State.follows`; every other tab reads `ready` as `seen` and shows `·`), and **a record never says more
  than the bridge knows** (whatever the bridge learns of an engine that is not a confirmation takes its
  statement back at once). Never add a positive mark for a tab whose engine is not read on every poll.
  The checks: `LeanTests/VerdictOracle.lean` (the real loop against stand-in engines the bridge itself
  creates, with planted old behaviours), `LeanTests/VerdictCurrency.lean`,
  `tests/pty/test_verdict_currency.py`, `tests/pty/test_verdict_ground.py`, and the vocabulary in
  `docs/proved/VOCABULARY.md`; a new mark, or a new route to an existing one, gets a case in them, and a
  plant in `scripts/verdict-plants.py` (`check` holds the plants to the source; `run <scratch>` builds each
  into a scratch copy and requires a check to fail on it: one of the stub units, or for a plant in the engine,
  which no stand-in engine runs, a `FAIL` line of the suite its entry in `LANES` names, such as
  `tests/kernel/run.sh`, which also runs on the copy without a plant and must pass there). The
  terminal tests with a held checker need `ideil-engine-hooks` built (it is no default target: name it in the
  gate's `--targets`).
- **A figure presented as proved is tied to its theorem**: the theorem mentions the figure's own data
  (`figure_proves`), so a change to the figure breaks the build; an independent re-check tries such a mutation.
- **A review packet is written for a cold reader** (another model, a mathematician): self-contained, each claim
  with what it rests on and how to reproduce it, the open choices and pointed questions, tracked screenshots
  regenerated on the build it describes.

## Testing a GUI without disturbing the owner

- Scripted GUI suites run as hidden background instances (`IDEIL_GUI_BACKGROUND=1`); they take no lock and
  never become active. Use them for everything they can do.
- Anything that activates an app, posts real input or needs the visible frontmost window runs under
  `bash scripts/gui-lock.sh run --why "<what>" <cmd…>`, for short stretches, through the guarded
  `scripts/mac-drive.sh` only (pinned pid, frontmost check, in-process presses). **No global input tap. No
  ad-hoc `osascript` to Finder, System Events or loginwindow.** If the owner has another app in front, wait and
  retry; do not fight for focus. The one guarded exception to the tap rule is `mac-drive.sh edgedrag`, the
  flicker instrument's real window-edge drag (the lock's token, the pointer at rest first, mouse events only,
  bounded, the button released on every exit; `docs/QA-GUI.md` "Safety" item 7).
- Test entry points source `scripts/crashpad-off.sh` so crashing children do not write dumps into the editor's
  crash folder; `scripts/crashdump-check.sh` guards other runs. A test whose own child crashes on purpose starts
  it under `crashpad_off.QuietCrashes` (the terminal harness: `App(quiet_crash=True)`), so the system writes no
  report, and never uses an app bundle (Python is one) as that child: macOS shows a dialog for it.
- Watch mode (`scripts/watch.sh`) shows one suite visibly. **The toggle is the owner's: never turn it on or
  off**; honour it.

## Never

- **Never restart, shut down, log out or sleep the machine**, and never touch the Apple menu, Dock, menu-bar
  extras or Control Centre. GUI work runs in hidden instances, real input only under the lock.
- **Never touch** the owner's settings and data: `~/.config/ideil/`, `~/Library/Caches/ideil/`,
  `~/Library/WebKit`, anything in `/Applications` (including the installed `IDEiL.app` and its processes), the
  editor the owner works in and its data, the owner's other checkouts and playground copies, or any process you
  did not start. The home guard in `accept.sh` checks this. Never install into `/Applications` unless the owner
  asks.
- **A matter the owner holds private** stays out of every repository, commit message, branch name, pull request
  description (GitHub keeps a description's edit history), search and outside service until he says it is
  public; it goes only into the hand-back, in one line.
- **Never describe a third-party security vulnerability** (in Verso, verso-blueprint upstream, elan, Lean, WebKit
  or anyone's code) in any repository file, commit message, issue, web search or external service. Where a change
  of IDEiL's answers one, describe only what IDEiL does (a content policy for served pages, names without
  tag-like sequences, a nesting cap before parsing, toolchains never run before trust). If you find or suspect
  one, tell the overseer in your hand-back, in one line, and nowhere else.
- Never open issues, pull requests or comments on any external project; never push to an `upstream` remote.
- **Public repositories** (LeAnTeX, PILean, the forks, Rokicki's Constant): no line naming a session, no
  IDEiL-internal ids, rounds or package names, no machine paths, no private names, nothing about a weakness;
  messages written for outside readers. PILean's core keeps no dependency.
- Never include the owner's name, email address or the project name in requests to outside services.
- Never install software (toolchains, Homebrew, pip, npm) or download without the brief saying so.
- Never create scratch folders or files under the owner's home directory: use `/tmp/<pkg>-...` or the worktree.
  There is no exception, and no brief can grant one.
- Never delete or overwrite work you did not create without looking at it first; never remove a lock you did
  not take (the exceptions: a stale timing lock, and a merge lock whose owner is gone, for the overseer).

## Forks

`/Users/eric/Github/{verso,subverso,verso-blueprint}`: `origin` is the owner's fork, `upstream` the original.
Work on a `feat/<slug>`, `fix/<slug>` or `chore/<slug>` branch off the fork's trunk, pushed to `origin` only:
subverso: `release/verso-v4.36.0` for what IDEiL's Lean 4.36.0 line needs (`release/verso-v4.35.0` keeps the
4.35 line); verso-blueprint: `v4.36.0` (`v4.35.0` keeps the 4.35 line); verso: `release/v4.36.0`, the line IDEiL
pins (its `sbs` keeps the 4.35 line). A pull request inside the fork into that trunk is opened only when the brief asks. A gated and
reviewed pull request **inside the owner's own repositories** (the forks, Rokicki's Constant) may be merged by
the run, and the owner is told afterwards; never upstream, never with force, never the held one. The `sbs` branches of subverso and verso-blueprint are kept as history (IDEiL's records name
them); new work does not go there. The
forks are public: commit messages, branch names and comments are neutral and written for upstream readers (no
IDEiL-internal identifiers, no rounds or packages, nothing about a weakness). Their own test suites need two GNU
tools first on `PATH` (coreutils and bash 4 or later; two `SorryImport` tests use `chmod --` and `[[ -v`). The fork's
browser suite runs `lake update` in its project template and may clone packages: run it only where they are
present, and say in the hand-back if it fetched. The manual, the generator and the blueprint sites build against the pinned revisions in the lake manifests; a fork
change is finished when the pins are moved, the manual and the test projects' sites build and the suites that
read them pass.

A pull request is opened only inside the owner's forks and only when the brief asks: always with the repository
named (`gh pr create --repo eric-vergo/<fork> --base <trunk> --head <branch>`; `gh` otherwise targets the upstream
parent), after `gh repo view eric-vergo/<fork> --json nameWithOwner,isFork` has shown the target.
