# Review brief: IDEiL (an exported source tree)

**For the operator:** review output stays private until the repository is public.

You are reviewing the source tree of IDEiL, an editor for Lean 4 written in Lean 4. You are given an
export of one commit as a folder with a single commit and no history. Review the code and documents in
that folder only. Paths below are relative to its root. Work against the code, not against the
documents' description of it, and try to break the claims rather than read them. Be blunt; a "no, and
here is why" is as useful as a counterexample.

## 1. What the project is and claims

From `README.md`:

- "IDEiL is an editor for Lean 4, written in Lean 4. It comes as a terminal editor (`ideil`) and as a
  Mac app (`IDEiL.app`, drawn with raylib), both on one code base."
- "**Status: preview.** ... The app runs on macOS on Apple silicon only, IDEiL is tied to one Lean
  version, and its interfaces and file formats may change."
- On theorems: "Each theorem is about named functions that the product calls ... It is a statement
  about those functions and no more", and `scripts/proofs-check.sh` "fails unless every declaration of
  the package rests only on Lean's three standard axioms ... no `sorry`, no axiom of the package's own,
  no `native_decide`." Also: "**The program as a whole is not verified.**"
- On marks: the tick `✓✓` means "a second checker accepted it in this version, with everything it uses
  ... shown only while the engine says it has finished this text"; "A site says *proved* ... only for a
  declaration that replay covers and accepted, and under which it found no axiom outside Lean's
  standard three." "A mark is never inferred from the absence of errors. That rule is tested ... not
  proved."
- On trust: "A folder is in *restricted mode* until you trust it: IDEiL then starts nothing the folder
  chooses and loads none of its code. Restricted mode is IDEiL's own rule, not a guarantee from the
  operating system."

## 2. Building and running the tests

The README's own commands (macOS 26 on Apple silicon, Xcode command line tools, elan with Lean 4.35.0;
for the app raylib 6.2 from Homebrew; for the tests Node 22 and Python 3 with `pexpect` and `pyte`):

```sh
bash scripts/bootstrap.sh          # downloads: elan if missing, the pinned toolchain, test packages,
                                   # a pinned lean4lean clone into vendor/lean4lean (read it first)
lake build                         # first build clones LeAnTeX and PILean at the pinned revisions
lake build ideil-gui
.lake/build/bin/ideil --version
lake build ideil-product ideil-gui-product ideil-engine   # the product build: honours no test hook
bash scripts/bundle-app.sh --no-docs --no-generator
bash scripts/qa.sh --quick         # the build with warnings as errors, unit, stub, terminal, engine
                                   # and fuzz suites, proofs, static and documentation checks, manual
bash scripts/proofs-check.sh       # builds proofs/, replays it with leanchecker, checks axioms
```

Expected: `qa.sh --quick` prints one line per stage and a summary with every stage passing;
`proofs-check.sh` exits 0. The suites run under a scratch home (`source scripts/home-isolate.sh` before
running anything by hand; then call the toolchain's binaries by full path, not elan's proxies). The
focused end-to-end tests of the marks, from `docs/proved/README.md` "How to reproduce":

```sh
python3 -m unittest discover -s tests/pty -p test_verdict_currency.py
python3 -m unittest discover -s tests/pty -p test_project_settings.py
lake build ideil-gui-test
IDEIL_TEST_UNITS=VerdictOracle.run,TabCheckStates.run,CheckedWords.run .lake/build/bin/ideil-gui-test
lake exe ideil-reach check        # the reach gate (also: selftest, plants)
lake exe ideil-reach try F.lean   # what the gate says of a file compiled against the built tree
bash tests/gui/app-flows.sh <out-dir> trust hostile replay   # hidden GUI instances
```

The first steps download (bootstrap, the first `lake build`). If your environment restricts the
network, ask the operator before running them. If you cannot build at all (for example, not on macOS),
say so at the top of your answer, review by reading, and mark every finding **run** or **read**.

## 3. Scope

Four topics, in this order of stakes. Answer all four; if you run short, say which you did not reach.

1. What the tools present as proved, checked or verified: `docs/proved/` and the code it points to.
2. The trust boundary: workspace trust, the `Permit` type, the reach gate, `SECURITY.md`,
   `docs/SECURITY.md`.
3. The whole tree: correctness, bounded work on untrusted input, the C layer, the scripts.
4. The documentation: `README.md`, `docs/design/`, `docs/proved/`, the manual's sources in `manual/`.

(Two libraries IDEiL depends on, LeAnTeX and PILean, and its verso-blueprint fork are reviewed
separately; read them here only where IDEiL's claims depend on them. `fork:` paths in `docs/proved/`
are in the fork at the revision `generator/lake-manifest.json` pins; `pilean:` paths in PILean at the
revision `lake-manifest.json` pins.)

## 4. Where to start

**Marks and "proved"**

| File | Why |
|---|---|
| `docs/proved/README.md`, `VOCABULARY.md` | the property to attack, and what each check claims and trusts |
| `docs/proved/MARKS.md`, `SITES.md`, `MATRIX.md` | every mark with its condition, code and tests |
| `docs/proved/QUESTIONS.md` | 29 starting points (Q1 to Q27 with Q2b, Q2c) |
| `Ideil/UI/State/TabCheck.lean` | which tab mark a state gets (`checkOf`) |
| `Ideil/UI/EngineBridge/Poll.lean`, `Ops.lean`, `Kernel.lean` | how an answer becomes a verdict |
| `Ideil/Engine/Supervised.lean` | `handleMsg`: when "finished" is kept |
| `Ideil/UI/Chrome.lean`, `Ideil/UI/View/StatusBar.lean` | `declMark`, `checkShown` |
| `Ideil/Kernel/Verify.lean`, `Ideil/Kernel/CheckerPins.lean` | which checker program counts |
| `LeanTests/VerdictOracle.lean`, `LeanTests/VerdictCurrency.lean`, `tests/pty/test_verdict_currency.py` | the tests of the rule |
| `manual/Manual/Guide/Marks.lean` | what a user is told |

**The theorems about the code**: `proofs/IdeilProofs/` (one folder per layer), `proofs/ProofsCheck.lean`,
`scripts/proofs-check.sh`, `tests/fixtures/proofs/` (planted faults), `manual/Manual/ProvedProperties.lean`
(generated), `docs/design/proofs-package.md`, `docs/STYLE.md` "Proofs".

**Trust**

| File | Why |
|---|---|
| `SECURITY.md`, `docs/SECURITY.md`, `docs/HARDENING.md` | what is promised, row by row |
| `docs/design/workspace-trust.md` | the design, "What the gate does not establish", limits |
| `Ideil/Rt/Permit.lean` | the type: `ask`, `ofInvocation`, `spawn`, `run`, `notInstalled` |
| `Ideil/Project/Trust.lean` | the decision and its `initialize` |
| `LeanTests/Reach.lean`, `LeanTests/Reach/Rules.lean`, `Allow.lean`, `Plants.lean`, `CObjects.lean` | the check of the built program |
| `Ideil/Rt/Proc.lean`, `Ideil/Rt/IO.lean`, `Ideil/Project/Tree.lean` | starts, bounded reads, the walker |
| `Ideil/Project/Serve.lean` | the loopback server |
| `Ideil/Rt/TestHooks.lean`, `Ideil/Rt/TestBuild.lean`, `ProductMain.lean`, `EngineProductMain.lean`, `scripts/product-check.sh` | the product honours no test hook |
| `manual/Manual/Guide/HostileProjects.lean`, `tests/gui/hostile-project.sh`, `tests/pty/test_trust_restart.py` | what a user is told, and the hostile fixture |

**Whole tree**: `README.md` "Layout", `lakefile.lean`, `scripts/layers.txt` with `scripts/layer-check.sh`,
`c/` (every file under 100 lines), `docs/PURITY.md` (every non-Lean file and why), `docs/FEATURES.md`,
`scripts/qa.sh`, `docs/design/gates.md`, `docs/THIRD-PARTY.md` with `vendor/licenses/`.

**Documentation**: `README.md`, `docs/design/*.md` (each ends with "Known limits"), `docs/proved/*.md`,
`manual/Manual/Guide/*.lean`, `manual/Manual/Architecture/*.lean`.

## 5. Questions, by stakes

### A. Marks and "proved" (highest)

A1. Answer every question in `docs/proved/QUESTIONS.md` (Q1 to Q27, Q2b, Q2c). For each: a
reproduction, or "no" with the reason read from the code. Q1, Q2, Q4, Q12 and Q16 are the ones where a
yes would be a wrong result shown as right.

A2. The property in `docs/proved/README.md`: "no display says or implies 'checked', 'proved', 'accepted'
or 'matches' unless that is exactly and currently true." Search the whole tree for every place a
positive mark, a success colour, a full count or one of those words is produced (UI text, tab and gutter
marks, status bar, hovers, the Library, the build panel, generated pages, the manual). List any route to
one that `MARKS.md` or `SITES.md` does not list, and any that is reached from "not busy and no error".

A3. The known limits. For each numbered limit in "Known limits" of `docs/design/proved-and-marks.md`
(11 items), `docs/design/second-checker.md` (9), `docs/design/site-kernel-replay.md` (9) and
`docs/design/proofs-package.md` (6): is the limit as narrow as stated, or can it be widened (a case it
does not mention with the same effect)? Is the limit visible to a user at the place the mark is shown,
or only in a design note?

A4. The theorems in `proofs/`. For each theorem the manual's chapter lists
(`manual/Manual/ProvedProperties.lean`): (a) is it about the function the product calls, not a copy and
not a definition the compiler replaces (`@[implemented_by]`, `@[extern]`, `opaque` with a different
body)? Trace the call from a product entry point. (b) Is it non-vacuous: can its hypotheses be met (an
`example` should show it), and does it say what its docstring and the chapter say? (c) List any theorem
whose docstring or chapter row says more than the statement.

A5. The axiom check. Write a new planted fault that `proofs-check.sh` should refuse and see whether it
does: an axiom reached only through an instance, a `sorry` behind `@[implemented_by]`, a declaration
added by `run_cmd` or `addDecl` without the kernel (`debug.skipKernelTC`), `decide +native` through a
macro, a theorem in a file the glob does not reach. Is the leanchecker replay of the built modules
sufficient for each of these?

A6. Generated pages: a site generated in the app from a hostile project (`tests/gui/hostile-project.sh`,
`tests/fixtures/replay-states`): can its declarations, docstrings or `informal-claims.json` make the page
show "proved", a check mark or green for something the replay did not accept?

### B. The trust boundary

B1. Answer Q13, Q14 and Q15 of `docs/proved/QUESTIONS.md` with a file you compile (`lake exe ideil-reach
try F.lean`), not by reading alone.

B2. Enumerate every place in `Ideil/`, `IdeilGui/` and `c/` that starts a process, loads or elaborates
code, opens a file or lists a folder. For each, is it behind a `Permit`, the bounded readers
(`Rt.IO.readUser`, `readControl`) or the walker (`Tree.walkWith`), or listed in `LeanTests/Reach/Allow.lean`
with a reason that holds? Is any listed reason false?

B3. Open the hostile project untrusted (`tests/gui/hostile-project.sh`, the `hostile` flow) and observe,
with process listings and file-access tracing of your choice: does anything start that the folder
chooses (Lake, an engine, git in the folder, the toolchain its `lean-toolchain` names, elan, a blueprint
build, a served site)? Does any read follow a link out of the folder? Is any file written in it?

B4. `docs/SECURITY.md` section 1 says the same user's other processes are not a boundary. Check that no
document or UI text promises more than that, and that what S-12 still claims (no test hook in the
product, no variable that names a trust file or switches trust off, a checker verdict only from the
recorded program) holds: run `bash scripts/product-check.sh names` on a product build and look for
`IDEIL_` variables read by the product that the manual's environment page does not list.

B5. Untrusted bytes: the loopback server (token, `Host`, `Origin`, paths outside the root, encoded
`..`, links), web tabs (actions only after a pointer press IDEiL saw), the terminal emulator (escape
sequences that set the clipboard, the title or the window, or spoof UI), Markdown and image preview,
`.gitignore` and `.git/config` from an archive. Find one that breaks a row of `docs/SECURITY.md`.

B6. The limits of `docs/design/workspace-trust.md` "Known limits": the check-then-open window for links
in the walk and in Replace in Files. Is it reachable by a folder's author alone, without a second local
process? Is any other check made by path at one moment and used later?

### C. The whole tree

C1. Bounded work: `docs/HARDENING.md` lists the bounds on parsers and readers. For each, find an input
of size n for which work, memory or output grows faster than the bound says, or a reader without a cap.
Lean's `partial` definitions and `while` loops on untrusted input are a good place to start.

C2. Correctness defects of your choosing in the editor core (`Ideil/Core`, `Ideil/Edit`), the engine
(`Ideil/Engine`) and its process supervision, recovery and hot exit (`docs/design/recovery-and-hot-exit.md`):
data loss, a file written to the wrong place, a crash on a valid file.

C3. The gates themselves: can a gate pass vacuously (a check with nothing to check, a self-test that
plants nothing, a list read from a file that can be empty)? `docs/design/gates.md` "Known limits" says
the feature matrix checks only that cited tests exist: pick five rows of `docs/FEATURES.md` and say
whether the cited test tests what the row says.

C4. Scripts and non-Lean helpers that read project files (`scripts/`, `tests/`): do any of them run
untrusted input as code, or run outside a scratch home?

### D. Documentation

D1. **Give a list of every statement in `README.md`, `SECURITY.md`, `docs/` and the manual's guide
pages that is stronger than what the code and the proofs support**, with the file and line, the
sentence, and what is actually true.

D2. Statements described as tested or measured: pick five and run them. Say which you ran.

D3. Words: is "verified", "proved", "checked" or "accepted" used anywhere in a sense other than
`docs/proved/VOCABULARY.md` defines? Does any picture in `docs/proved/shots/` show a state the text says
cannot occur?

## 6. What to send back

One Markdown file. For each finding:

- **Severity**: S1 a wrong result shown as right, or the trust boundary broken; S2 another defect;
  S3 wording only.
- **Where**: file and line (in this export).
- **What**: the claim or the expected behaviour, and what happens instead.
- **Reproduction**: commands, or a minimal file or folder; say **run** (you ran it and saw the result)
  or **read** (inferred from the code).
- **Suggested fix**, if you have one, in a sentence.

Then: the list asked for in D1; the questions you answered "no" with the reason; and a section **Not
reviewed** that names the topics, files and questions you did not reach and every command you could not
run, with why. Do not soften findings; do not summarise the project back.
