# Review brief: IDEiL (an exported source tree)

**For the operator:** review output stays private until the repository is public.

You are reviewing the source tree of IDEiL, an editor for Lean 4 written in Lean 4. You are given an
export of the project as a folder with a single commit and no history. Review the code and documents
in that folder only. Paths below are relative to its root. Work against the code, not against the
documents' description of it, and try to break the claims rather than read them. Be blunt; a "no, and
here is why" is as useful as a counterexample.

**Which tree.** This brief was checked against the tree whose git tree hash is
`0dee5cf1e29a215eb03d3bf01022c041a700e11c` (2,611 files). In the folder, `git rev-parse 'HEAD^{tree}'`
must print exactly that; if it prints anything else, say so at the top of your answer and review what
you have. The commit id itself depends on the author and date given to the one commit and is named
in the message that hands you the folder; the tree hash depends only on the files.

## 1. What the project is and claims

From `README.md`:

- "IDEiL is an editor for [Lean 4](https://lean-lang.org), written in Lean 4. It comes as a terminal
  editor (`ideil`) and as a Mac app (`IDEiL.app`, drawn with raylib), both on one code base"
- "**Status: preview.** ... The app runs on macOS on Apple silicon only, IDEiL is tied to one Lean
  version, and its interfaces and file formats may change. There is no released binary."
- On theorems: "Each theorem is about named functions that the product calls ... It is a statement
  about those functions and no more", and `scripts/proofs-check.sh` "fails unless every declaration
  of the package rests only on Lean's three standard axioms ... no `sorry`, no axiom of the package's
  own, no `native_decide`." Also: "**The program as a whole is not verified.**"
- On the editor's tick `✓✓`: "a second checker accepted it in this version, with everything it uses
  ... It is the only tick, shown only while the engine says it has finished this text", and "Only the
  tab you are working in shows a tick: a tab that is not in front shows a dim dot where it had no
  errors or warnings when it last was, and is checked again when shown."
- "A mark of acceptance (the tick, *proved*) is never inferred from the absence of errors; the dim
  dash (`–`) is the one mark that says exactly that, "Lean's elaborator reported no errors", and it
  is not a tick. No tab keeps a mark: each one is derived, when it is drawn, from what the engine that
  holds the file says then of that tab and of the lines it was given ... That rule is tested ... not
  proved."
- On sites: "A site says *proved*, and draws a check mark or a green fill, only for a declaration
  that replay covers and accepted, and under which it found no axiom outside Lean's standard three."
- On trust: "A folder is in *restricted mode* until you trust it: IDEiL then starts nothing the folder
  chooses and loads none of its code. Restricted mode is IDEiL's own rule, not a guarantee from the
  operating system"
- "Known limits" in `README.md` has a sub-list of thirteen limits of the tab marks; the manual's page
  `manual/Manual/Guide/Marks.lean` has its own "Known Limits" section (fourteen items) and, before it, a
  list of how long a change outside the editor can go unnoticed. Section 5 asks you to test both.

## 2. Building and running the tests

The project builds only on macOS on Apple silicon (the README asks for macOS 26 or later; the
lakefile builds against the macOS SDK). Needed: the Xcode command line tools, elan with Lean 4.35.0
(the version `lean-toolchain` names), Python 3; for the app raylib 6.2 from Homebrew (the build checks
its files against hashes in `lakefile.lean`); for `scripts/qa.sh` GNU `timeout` (coreutils) and the
Python modules `pexpect` and `pyte`. Node 22 is optional (the browser harness only). The README's own
commands:

```sh
bash scripts/bootstrap.sh          # downloads: elan if missing, the pinned toolchain, pexpect and
                                   # pyte, the Node packages when Node is installed, and a pinned
                                   # lean4lean clone into vendor/lean4lean (read it first)
lake build                         # the first build clones LeAnTeX and PILean at the pinned revisions
lake build ideil-gui
.lake/build/bin/ideil --version
lake build ideil-product ideil-gui-product ideil-engine   # the product build: honours no test hook
bash scripts/bundle-app.sh --no-docs --no-generator
bash scripts/qa.sh --quick         # the build with warnings as errors, the unit suites, the GUI's code
                                   # without a window, the terminal suite, the engine's unit program,
                                   # fuzz targets, proofs, static and documentation checks, the manual
bash tests/engine/run.sh           # the engine suite, which the quick gate leaves out
bash scripts/proofs-check.sh       # builds proofs/, replays it with leanchecker, checks its axioms
```

Expected: `qa.sh --quick` prints one line per stage and a summary line with every stage passing;
`proofs-check.sh` exits 0. Run anything by hand under a scratch home (`source
scripts/home-isolate.sh` in that shell first; then call the toolchain's binaries by full path, not
elan's proxies, so nothing is fetched into the scratch home). The focused tests of the marks:

```sh
lake build ideil-engine-hooks ideil-gui-test   # test_verdict_currency.py needs the hooks build
python3 -m unittest discover -s tests/pty -p test_verdict_currency.py   # real engine and checker
python3 -m unittest discover -s tests/pty -p test_verdict_ground.py     # spellings, links, settings
python3 -m unittest discover -s tests/pty -p test_gutter_confirmation.py
python3 -m unittest discover -s tests/pty -p test_project_settings.py   # L?
IDEIL_TEST_UNITS=VerdictOracle.run,VerdictCurrency.run,TabCheckStates.run,CheckedWords.run \
  .lake/build/bin/ideil-gui-test
IDEIL_ORACLE_SEEDS=1,2,3 IDEIL_ORACLE_STEPS=400 IDEIL_TEST_UNITS=VerdictOracle.run \
  .lake/build/bin/ideil-gui-test             # other seeds and longer random runs
python3 -I scripts/verdict-plants.py run /tmp/plants   # 24 planted faults, each must fail a check
lake exe ideil-reach check        # the reach gate (also: selftest, plants)
lake exe ideil-reach try F.lean   # what the gate says of a file compiled against the built tree
bash tests/gui/app-flows.sh <out-dir> trust hostile replay   # hidden GUI instances
```

The first steps download (bootstrap, the first `lake build`, the manual's first build). If your
environment restricts the network, ask the operator before running them. If you cannot build at all
(for example, not on macOS), say so at the top of your answer, review by reading, and mark every
finding **run** or **read**.

## 3. Scope

Five topics, in this order of stakes. Answer all five; if you run short, say which you did not reach.

1. What the editor presents as checked: the tab, gutter and status-bar marks (section 5 sets out the
   design and the questions).
2. What the tools present as proved elsewhere: the theorems of `proofs/`, the second checker, the
   generated sites and their kernel replay, the figures.
3. The trust boundary: workspace trust, the `Permit` type, the reach gate, `SECURITY.md`,
   `docs/SECURITY.md`.
4. The whole tree: correctness, bounded work on untrusted input, the C layer, the scripts, Verify This
   Build, the site server.
5. The documentation, and the manual that ships in the tree (`manual/`).

Two libraries IDEiL depends on, LeAnTeX and PILean, and its verso-blueprint fork are reviewed
separately; read them here only where IDEiL's claims depend on them. `fork:` paths in `docs/proved/`
are in the fork at the revision `generator/lake-manifest.json` pins
(`9fa92b2bf1d3bf2071963157e077b011666c435d`; Lake checks it out under
`generator/.lake/packages/VersoBlueprint/`); `pilean:` paths in PILean at the revision
`lake-manifest.json` pins (`03a97d848bc88622890ec4abfcda108dfda59396`, under `.lake/packages/pilean/`).

## 4. Where to start

**The editor's marks**

| File | Why |
|---|---|
| `docs/proved/README.md`, `VOCABULARY.md` | the property to attack, and what each check claims and trusts |
| `docs/proved/MARKS.md` | every mark with its condition, code and tests; "The construction", "The rule of the tick", the bounds table, "What is not detected" (17 items) |
| `docs/design/proved-and-marks.md` | the design, "The verdict lives with the engine", the alternatives rejected, "Known limits" (13 items) |
| `docs/proved/QUESTIONS.md` | 29 starting points (Q1 to Q27 with Q2b, Q2c) |
| `Ideil/UI/EngineBridge/Guard.lean` | the engine-side record: `Said`, `Guard.wrap`, `Guard.say`, `Guard.qualify`, `docIdentity` |
| `Ideil/UI/EngineBridge/Poll.lean` | `poll` (its status step), `publish`, `liveVerdict`, `askInputs`, `startInputs`, `takeInputs`, `dropSilentCheck`, `quiescent` |
| `Ideil/UI/EngineBridge/Ops.lean`, `Config.lean` | `openOp` (the one place an engine is created), `runOp` and the op epoch; `createEngine`, `settingsToken`, the timing constants |
| `Ideil/UI/EngineReport.lean` | `DocVerdict` (`record`, `notFollowed`, `finishedAt`, `recheckAccepted`, `confirmsStatuses`), `Board`, `Board.ofRows` |
| `Ideil/UI/State/Groups.lean`, `Ideil/UI/State/TabCheck.lean`, `Ideil/UI/State/Doc.lean` | `State.follows`, `State.verdictOf`; `State.tabCheck?`, `State.checkOf`; `EditorDoc.withText`, `EditorDoc.recheckAccepted` |
| `Ideil/UI/Chrome.lean`, `Ideil/UI/View/StatusBar.lean`, `Ideil/UI/RunMouse.lean` | `declMark`, `declShown`; `checkShown`; `declStatusText` |
| `Ideil/Engine/Supervised.lean`, `Embedded.lean`, `External.lean`, `Types.lean` | who produces `EngineStatus.finished`, `run` and `Engine.inputs` |
| `Ideil/Project/Setup.lean` | `Project.settingsScan`: which files are a project's settings |
| `LeanTests/VerdictOracle.lean` | the property against stand-in engines (the module docstring states it) |
| `LeanTests/VerdictCurrency.lean`, `TabCheckStates.lean`, `CheckedWords.lean`, `ProjectSettings.lean` | the rule of the tick over listed states, each tab state and its words, the settings files |
| `tests/pty/test_verdict_currency.py`, `test_verdict_ground.py`, `test_gutter_confirmation.py` | the real terminal UI with the real engine and checker |
| `scripts/verdict-plants.py` | 24 old behaviours planted one at a time; each must fail a stub check |
| `LeanTests/Reach/Allow.lean` (class `verdict`), `LeanTests/Reach/Plants.lean` | who may write a record or make a board, checked on the built programs |
| `manual/Manual/Guide/Marks.lean` | what a user is told |

**The theorems and the other checks**: `proofs/IdeilProofs/` (one folder per layer),
`proofs/ProofsCheck.lean`, `scripts/proofs-check.sh`, `tests/fixtures/proofs/` (planted faults),
`manual/Manual/ProvedProperties.lean` (generated by `proofs-check.sh`), `docs/design/proofs-package.md`,
`docs/STYLE.md` "Proofs"; the second checker: `Ideil/Kernel/Verify.lean` (`pinProblem?`),
`Ideil/Kernel/CheckerPins.lean` (`checkerPins`), `docs/design/second-checker.md`; the generated sites:
`docs/proved/SITES.md`, `MATRIX.md`, `FIGURES.md`, `docs/design/site-kernel-replay.md`,
`tests/fixtures/replay-states/`.

**Trust**

| File | Why |
|---|---|
| `SECURITY.md`, `docs/SECURITY.md`, `docs/HARDENING.md` | what is promised, row by row (S-1 to S-33) |
| `docs/design/workspace-trust.md` | the design, "What the gate does not establish", "Known limits" |
| `Ideil/Rt/Permit.lean` | the type: `installTrustDecision`, `ask`, `ofInvocation`, `stillHeld`, `spawn`, `run`, `loadDynlib`, `loadPlugin`, `notInstalled` |
| `Ideil/Project/Trust.lean` | the decision and the `initialize` that installs it |
| `LeanTests/Reach.lean`, `LeanTests/Reach/Rules.lean`, `Allow.lean`, `Plants.lean`, `CObjects.lean` | the check of the built program |
| `Ideil/Rt/Proc.lean`, `Ideil/Rt/IO.lean`, `Ideil/Project/Tree.lean` | starts, bounded reads (`readUser`, `readControl`), the walker (`walkWith`) |
| `Ideil/Project/Serve.lean`, `docs/design/site-server.md` | the loopback server and the served pages' content policy (S-24) |
| `Ideil/Rt/TestHooks.lean`, `Ideil/Rt/TestBuild.lean`, `ProductMain.lean`, `EngineProductMain.lean`, `scripts/product-check.sh` | the product honours no test hook (S-12) |
| `Ideil/UI/VerifyBuild.lean`, `docs/design/build-manifests.md`, `LeanTests/BuildVerify.lean`, `tests/pty/test_verify_build.py` | Help ▸ Verify This Build (S-20) |
| `manual/Manual/Guide/HostileProjects.lean`, `tests/gui/hostile-project.sh`, `tests/pty/test_trust_restart.py` | what a user is told, and the hostile fixture |

**Whole tree**: `README.md` "Layout", `lakefile.lean`, `scripts/layers.txt` with
`scripts/layer-check.sh`, `c/` (every file under 100 lines), `docs/PURITY.md` (every non-Lean file and
why), `docs/FEATURES.md`, `scripts/qa.sh`, `docs/design/gates.md`, `docs/THIRD-PARTY.md` with
`vendor/licenses/`, `scripts/release-tree.sh`, `scripts/release-build.sh`, `scripts/release-check.sh`.

**Documentation and the manual**: `README.md`, `docs/design/*.md` (each ends with "Known limits"),
`docs/proved/*.md`, `manual/Manual/Guide/*.lean`, `manual/Manual/Architecture/*.lean` (among them
`Docs.lean`, "The Manual and Its Checks"), `manual/Manual/Meta/` (the checked roles and excerpts),
`manual/coverage.tsv`, `scripts/docs-build.sh`, `scripts/docs-coverage.sh`,
`scripts/feature-coverage.sh`, `scripts/api-coverage.sh`, `scripts/docs-ratchet.py`.

## 5. The editor's positive marks: the design to attack

**The claim.** A positive mark is the tab's double tick `✓✓` (and the ring `K+` and the dash `–` on a
tab), the tick, ring or dash beside a declaration in the gutter, and the `✓` of the status bar's check
item. Each is shown only for the *followed* tab (the active tab of the focused editor group,
`State.follows`), and is derived when it is drawn from an engine-side record (`Guard`, one per engine)
of a statement about exactly the lines that engine was handed, in that engine's present run, with its
inputs (the imported `.olean` files, by modification time and size) confirmed by the engine at the
current operation epoch and with the project's settings. No tab and no state field keeps a verdict.
Every other tab, hidden or shown in the other editor group, reads the engine item `ready` as `seen` and
shows a neutral dim dot `·` where it was clean when last followed. The double tick also needs the
buffer saved and the second checker's acceptance of that same generation (`MARKS.md`, "The rule of
the tick": one function, `DocVerdict.recheckAccepted`, for all four displays).

**What the documents call construction** (`MARKS.md`, "The construction"; the module docstring of
`Guard.lean`). The wrapped engine's `openDoc`, `update`, `restart`, `closeDoc` and `shutdown` drop the
statements of the documents they touch before the engine sees the call; `Guard.say` refuses a
statement when anything was handed to the engine since its status was read (a serial number) or when
the engine is pointed at another file than the tab's path leads to now; the record's fields are
private to its module. The board the tabs read is made in one function (`publish`), which reads each
file's identity from the disk again (`docIdentity`) and holds each statement against its engine at
that moment (`liveVerdict`); the reducer replaces its board as a whole; a `Board` can only be made by
`Board.ofRows`. "A record never says more than the bridge knows": whatever the bridge learns that is
not a confirmation (no answer within 1.5 s, a changed import, changed settings, another run, a path
that leads elsewhere, an error or a stop) takes the statement back in the record at once
(`Guard.qualify`).

**What the documents say is still held by a list or by asking.**

- By a list: "that a statement is *made* only on the grounds the next section lists (the status step of
  `poll` is one function, and its conditions are read there); and the questions the engine itself
  answers (`EngineStatus.finished`, `Engine.inputs`)" (`MARKS.md`). The writers of a record and the
  makers of a board are a list too: the reach gate's class `verdict` names the callers of `Guard.wrap`
  (`openOp`), `Guard.say` (`poll`), `Guard.qualify` (`takeInputs`, `poll`, `publish`) and
  `Board.ofRows` (`publish`, and `Scene.Build.said` for the theme previews' sample board).
- By asking, with bounds (`MARKS.md`, the table under "What is bounded in time and not impossible"):
  the followed tab's lines changed without its generation moving, or its engine ending or beginning
  another run (the next poll); a link on its path given another target (the first poll 250 ms after
  the path was last resolved); the project's settings, of the workspace and of every package on local
  disk (2 s, `Config.inputsPollMs`); a worker that stops answering while it states a finished check
  (its next question plus 1.5 s, 3.5 s in all); an import rebuilt outside IDEiL (2 s, followed tab
  only); the file on disk (2 s). The tabs that are not followed are read from their engines when a
  record changed, when trust may have changed, and at least once a second (`hiddenHoldMs`); their
  engines are asked about their imports only when a build IDEiL ran ends. "The next poll" is stated as
  at most 50 ms in the terminal and 200 ms in the GUI, plus up to 500 ms before the GUI draws a
  changed mark; the GUI figures are "derived from the loop's constants, not measured".

**How it is tested.** `LeanTests/VerdictOracle.lean` runs the real application loop and engine bridge
over a stub window, with stand-in engines that the bridge itself creates (`Config.spawn?`) and that
keep the ground truth; random operations (typing, Undo, Save, tab switches, files changed on disk with
nothing telling the editor, Replace in Files, renames, Stop Trusting, workers that die, are replaced,
fall silent or answer late, imports and lakefiles rewritten), then directed cases (`forced`,
`forcedRestart`, `noAnswer`, `ground`, `silentText`, `heldVisit` and others). After each operation it
waits until the bridge reports that it is at rest (`EngineBridge.quiescent`; reaching the cap of
20,000 steps is a failure of its own), and it finds a tab's engine by its own reading of the file's
real path. `scripts/verdict-plants.py` puts 24 old behaviours back one at a time into a scratch copy
and requires a stub check to fail on each. The terminal tests drive the real `ideil` with the real
supervised engine and checker. What the stand-ins leave out is stated in `MARKS.md` "What is not
detected" item 9, the design note's limit 10 and `docs/proved/README.md` "Limits" item 4: the real
engines' production of "finished" is tested end to end only by the terminal tests and the GUI flows.

### Questions on the marks (A)

A1. Answer every question in `docs/proved/QUESTIONS.md` (Q1 to Q27, Q2b, Q2c): a reproduction, or "no"
with the reason read from the code. Q1, Q2, Q4, Q12 and Q16 are the ones where a yes would be a wrong
result shown as right. Where a question's premise does not match the code as it stands (check in
particular Q1's `restoreDoc` and the two-tab case, Q2b's 500 ms and `sendHidden`, and Q9's statement that
a kept engine is asked about its imports only after a build IDEiL ran, against `askInputs`), say so: that is a finding about the documents; then answer the question against
the code.

A2. The property in `docs/proved/README.md`: "no display says or implies 'checked', 'proved',
'accepted' or 'matches' unless that is exactly and currently true." Search the whole tree for every
place a positive mark, a success colour, a full count or one of those words is produced (UI text, tab
and gutter marks, status bar, hovers, the notification of a press, the Problems tab, the Library, the
build panel, generated pages, the manual). List any route to one that `MARKS.md` or `SITES.md` does not
list, and any that is reached from "not busy and no error".

A3. **A statement that outlives what it describes.** Find a sequence after which the record holds a
statement, or the board a row, that a later draw reads as positive while the engine no longer holds
those lines, is in another run, or has stopped answering. Starting points: `Engine.Engine` has fields
that `Guard.wrap` does not intercept (`evalScratch`, `setParked`, `verify`, `kernelCheck`, `renameAt`
and others): can any of them change what the engine holds, or begin another run, without the serial
moving? `Guard.qualify` does not move the serial: can a `say` whose serial was read before a `qualify`
write `ready` over the statement taken back? The followed tab's row is built from the bridge's own
`Local.said` (`DocVerdict.record` in the status step), not read from the record: can `Local.said` say
`ready` while the record has taken the statement back?

A4. **Writers outside the list.** Is there any writer of a record or of `State.board` besides those the
class `verdict` lists? The class lists who *makes* a `Board` or calls the four primitives; it does not
list who *stores* one. Can an older `Board` value get back into `State.board` (a kept copy of a
`State`, the swapped state the other editor group is drawn from, `Scene.Build.said`'s sample board, an
`EngineUpdate` built elsewhere)? Can the class be bypassed: a structure update of `Board` or `Guard`
outside their modules, `unsafeCast`, an instance, a value reached through `Inhabited` or `deriving`,
test code linked into a product program? Use `lake exe ideil-reach try F.lean`. The reach gate reads
the modules under `Ideil/` and `IdeilGui/` and the `*Main.lean` roots: is everything the product links
among them?

A5. **Races.** The status read and the serial; a hand-over (`sendHidden` to a kept engine, a tab
switch, `onDocSwitched` with a second switch before the first was carried out); the inputs' round on
its own tasks (`startInputs`, `Shared.inputsSilent`, an answer that arrives after the 1.5 s wait, an
answer from before a restart); a re-check given up (`dropSilentCheck`, `Shared.checkOwner`); and the
reducer's idea of the followed tab against the bridge's (`State.follows` changes with a key press, the
bridge learns of it at the next poll). Find an interleaving after which a positive mark stands on text,
inputs or a run it is not about. The oracle's stand-ins can hold an answer (`holdFinish`, `holdAnswer`,
`holdUpdate`, `holdStatus`): which orders of events can they not produce?

A6. **Identity.** One file reached by two spellings (a linked folder, `/tmp` and `/private/tmp`, two
letter cases, two Unicode normalisations of a name, a macOS firmlink), two hard links of one file (two
real paths, one inode), a link on the path given another target, a file replaced by a rename over it,
a document whose file does not exist yet (`docIdentity` takes the nearest existing folder's real
path). Can two tabs share a statement, or a tab read a statement made of another file's text? Can two
open tabs ever share an `EditorDoc.uid` (a tab copied between editor groups, Open to the Side) between
the copy and the next `afterTick`?

A7. **Settings.** `Project.settingsScan` compares `lean-toolchain`, `lakefile.lean`, `lakefile.toml`
and `lake-manifest.json` of the workspace and of packages on local disk, by a 64-bit
non-cryptographic hash of the text plus time and size, at most 64 folders, 1 MiB a file and 8 MiB in
all; `MARKS.md` item 15 lists what is not compared. Find a change that alters a file's result and that
none of this sees: an elan override for the folder, an environment variable Lake or Lean reads, a file
a Lean lakefile `import`s, a package after the 64th, a toolchain elan picks without a
`lean-toolchain`, a lakefile option that reaches Lean another way. For each, does the double tick stay?

A8. **The bounds.** For each row of the bounds table in `MARKS.md` and each figure in the manual's list
(`manual/Manual/Guide/Marks.lean`: the link's "about a third of a second" in the terminal UI and "about
450 ms" in the window, "within about three and a half seconds", "within two seconds", "within about a second"), does the bound follow from the code
(`askInputs`, `startInputs`, `takeInputs`, `publish`, `Config`, the loops' constants in the terminal
and in the GUI)? Find a schedule that exceeds it: a round of questions still in flight when the next is
due, a slow `stat`, a poll that skips the step, the GUI's idle intervals. `VOCABULARY.md` says a tab's
mark is derived from the record of its engine: the followed tab's engine is read on every poll, the
file's identity every 250 ms (`Config.holdMs`), and the engines of the tabs that are not followed when
a record changed and at the first poll one second after the last such reading (`hiddenHoldMs`). Are
those figures what the code does, and does any matter for a positive mark?

A9. **The oracle.** Is the oracle's invariant independent of the product's bookkeeping, as its module
docstring says? It reads the marks through `State.tabCheck?` and `Chrome.declMark`, takes the shown
tab from the state, waits on the bridge's own `quiescent`, and gets its stand-ins through the
product's seam: could a defect in any of these make the oracle pass a wrong mark? It examines the
focused editor group's tabs (`s.docs`): which test holds a tab shown in the other group to no positive
mark, and is it enough? Is any plant in `verdict-plants.py` caught only by accident (another check
failing), and is there an old behaviour without a plant?

A10. **The limits as stated.** Compare the limits in `README.md` "Known limits", the manual's "Known
Limits" and the list before it, `MARKS.md` "What is not detected" (17 items) and
`docs/design/proved-and-marks.md` "Known limits" (13 items). Is any limit understated, or a case with
the same effect missing? Is every limit that a user relying on a tick needs to know in the README and
in the manual, and is each stated exactly (for example: imports identified by time and size, not
contents; the toolchain's own library assumed fixed; a reloaded file not re-checked; the settings
scan's caps and its hash; a worker that stops while busy reads as busy)?

### Questions on "proved" elsewhere (B)

B1. The design notes' known limits: `docs/design/second-checker.md` (9 items),
`docs/design/site-kernel-replay.md` (9) and `docs/design/proofs-package.md` (6). For each: is it as
narrow as stated, or can it be widened? Is it visible to a user where the mark is shown, or only in a
design note?

B2. The theorems in `proofs/`. For each theorem the manual's chapter lists
(`manual/Manual/ProvedProperties.lean`): (a) is it about the function the product calls, not a copy and
not a definition the compiler replaces (`@[implemented_by]`, `@[extern]`, `opaque` with a different
body)? Trace the call from a product entry point. (b) Can its hypotheses be met (an `example` should
show it), and does it say what its docstring and the chapter say? (c) List any theorem whose docstring
or chapter row says more than the statement.

B3. The axiom check. Write a new planted fault that `proofs-check.sh` should refuse and see whether it
does: an axiom reached only through an instance, a `sorry` behind `@[implemented_by]`, a declaration
added by `run_cmd` or `addDecl` without the kernel (`debug.skipKernelTC`), `decide +native` through a
macro, a theorem in a file the glob does not reach. Is the `leanchecker` replay of the built modules
sufficient for each?

B4. The second checker's program. A verdict is taken only from the program whose size and SHA-256 the
build recorded (`checkerPins`; `pinProblem?`, compared once per path, size and modification time). Can
a different program get a verdict counted: a file replaced between the comparison and the run, a
replacement that keeps the size and the time, a `LEAN_SYSROOT` or `ELAN_HOME` that points elsewhere
(Q12)? The site's kernel replay uses the project toolchain's `leanchecker`, which is not pinned
(`SITES.md`, `OPEN-CHOICES.md` item 9): does any page word its result as if it were?

B5. Generated sites: a site generated in the app from a hostile project (`tests/gui/hostile-project.sh`,
`tests/fixtures/replay-states`): can its declarations, docstrings or `informal-claims.json` make the page
show "proved", a check mark or green for something the replay did not accept? Read the fork at the
pinned revision for this (Q16 to Q21).

### Questions on the trust boundary (C)

C1. Answer Q13, Q14 and Q15 of `docs/proved/QUESTIONS.md` with a file you compile (`lake exe
ideil-reach try F.lean`), not by reading alone. Also: `Permit.installTrustDecision` is public and
refuses a second call. Can a module whose `initialize` runs before that of `Ideil.Project.Trust`
install a decision of its own in any program, and would the reach gate's class `mint` see it?

C2. Enumerate every place in `Ideil/`, `IdeilGui/` and `c/` that starts a process, loads or
elaborates code, opens a file or lists a folder. For each, is it behind a `Permit`, the bounded readers
(`Rt.IO.readUser`, `readControl`) or the walker (`Tree.walkWith`), or listed in
`LeanTests/Reach/Allow.lean` with a reason that holds? Is any listed reason false?

C3. Open the hostile project untrusted (`tests/gui/hostile-project.sh`, the `hostile` flow) and
observe, with process listings and file-access tracing of your choice: does anything start that the
folder chooses (Lake, an engine, git in the folder, the toolchain its `lean-toolchain` names, elan, a
blueprint build, a served site)? Does any read follow a link out of the folder? Is any file written in
it?

C4. `docs/SECURITY.md` section 1 says the same user's other processes are not a boundary. Check that
no document or UI text promises more, and that what S-12 claims holds (no test hook in the product, no
variable that names a trust file or switches trust off, a checker verdict only from the recorded
program): run `bash scripts/product-check.sh names` on a product build and look for `IDEIL_` variables
the product reads that the manual's environment page (`manual/Manual/Guide/Environment.lean`) does not
list.

C5. Untrusted bytes: the loopback server (token, `Host`, `Origin`, paths outside the root, encoded
`..`, links) and the served pages' content policy (S-24), web tabs (actions only after a pointer press
IDEiL saw), the terminal emulator (escape sequences that set the clipboard, the title or the window,
or spoof UI), Markdown and image preview, `.gitignore` and `.git/config` from an archive. Find one that
breaks a row of `docs/SECURITY.md`.

C6. The limits in `docs/design/workspace-trust.md` "Known limits" (seven items), among them the
check-then-open window for links in the walk and in Replace in Files. Is it reachable by a folder's
author alone, without a second local process? Is any other check made by path at one moment and used
later?

### Questions on the whole tree (D)

D1. Bounded work: `docs/HARDENING.md` lists the bounds on parsers and readers. For each, find an input
of size n for which work, memory or output grows faster than the bound says, or a reader without a
cap. Lean's `partial` definitions and `while` loops on untrusted input are a good place to start.

D2. Correctness defects of your choosing in the editor core (`Ideil/Core`, `Ideil/Edit`), the engine
(`Ideil/Engine`) and its process supervision, recovery and hot exit
(`docs/design/recovery-and-hot-exit.md`): data loss, a file written to the wrong place, a crash on a
valid file.

D3. Verify This Build (S-20; `Ideil/UI/VerifyBuild.lean`, `docs/design/build-manifests.md`): it
compares the hashes of this copy of IDEiL's files with its manifests, and the report says what a match
shows. Can a modified copy report "This build matches its build manifests."? Does any wording claim
more than an ad-hoc signature and manifests that ship with the copy support?

D4. The gates themselves: can a gate pass vacuously (a check with nothing to check, a self-test that
plants nothing, a list read from a file that can be empty)? `docs/design/gates.md` "Known limits" says
the feature matrix checks only that cited tests exist: pick five rows of `docs/FEATURES.md` and say
whether the cited test tests what the row says.

D5. Scripts and non-Lean helpers that read project files (`scripts/`, `tests/`): do any of them run
untrusted input as code, or run outside a scratch home?

### Questions on the documentation (E)

E1. **Give a list of every statement in `README.md`, `SECURITY.md`, `docs/` and the manual's guide
pages that is stronger than what the code and the proofs support**, with the file and line, the
sentence, and what is actually true.

E2. Statements described as tested or measured: pick five and run them. Say which you ran.

E3. Words: is "verified", "proved", "checked" or "accepted" used anywhere in a sense other than
`docs/proved/VOCABULARY.md` defines? Does any picture in `docs/proved/shots/` show a state the text
says cannot occur?

### Questions on the manual that ships in the tree (F)

The manual is a Verso site in `manual/` (its own Lake package), built by `scripts/docs-build.sh` and
shown in the app under Help ▸ Documentation. Its first build clones pinned packages (ask the operator
first); without a build, review its sources and say so.

F1. Accuracy against the code: `manual/Manual/Guide/Marks.lean` ("What IDEiL's Marks Mean and Do Not
Mean"), `Window.lean` ("The Window": the tab marks, the status bar and its hidden default),
`Files.lean` (the tab states), `HostileProjects.lean` ("Opening Projects You Did Not Write": workspace
trust) and `manual/Manual/ProvedProperties.lean` ("Proved Properties"). For each sentence that states
what a mark means, when it shows, what trust prevents or what a theorem says: is it true of the code?
List the ones that are not, with the code that contradicts them.

F2. The checked references: `{name}`, `{api}`, `{file}`, `{env}`, `{cfun}`, `{declSource}` and
`{declSig}` (`manual/Manual/Meta.lean`, `Meta/Roles.lean`, `Meta/Excerpt.lean`, `Meta/Checks.lean`),
which are said to fail the build when what they name changes. Can one be fooled: an excerpt that shows
other text than the source (`commandMatches`, a stale highlighted JSON), a name that resolves to
another declaration, a file role satisfied by an untracked or generated file, an `IDEIL_` variable
accepted from the wrong registry?

F3. The coverage machinery: `scripts/docs-coverage.sh`, `scripts/feature-coverage.sh`,
`scripts/api-coverage.sh`, `manual/coverage.tsv`, `scripts/docs-ratchet.py`. Can a `docs/FEATURES.md`
row, a module or a public declaration be counted as covered by a page that does not document it, or a
cited test be counted while it tests something else?

## 6. What to send back

One Markdown file. For each finding:

- **Severity**: S1 a wrong result shown as right, or the trust boundary broken; S2 another defect;
  S3 wording only.
- **Where**: file and line (in this export).
- **What**: the claim or the expected behaviour, and what happens instead.
- **Reproduction**: commands, or a minimal file or folder; say **run** (you ran it and saw the result)
  or **read** (inferred from the code).
- **Suggested fix**, if you have one, in a sentence.

Then: the list asked for in E1; the questions you answered "no", each with the reason; and a section
**Not reviewed** that names the topics, files and questions you did not reach and every command you
could not run, with why. Do not soften findings; do not summarise the project back.
