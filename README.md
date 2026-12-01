# IDEiL

IDEiL is an editor for [Lean 4](https://lean-lang.org), written in Lean 4. It comes as a terminal
editor (`ideil`) and as a Mac app (`IDEiL.app`, drawn with raylib), both on one code base: goals and
messages beside the source, go to definition, completion, a build panel, git marks, a terminal, a
Markdown and formula preview, a theme designer, and a reader for a project's blueprint site.

**Status: preview.** The source is published so that others can read, build and judge it. The app
runs on macOS on Apple silicon only, IDEiL is tied to one Lean version, and its interfaces and file
formats may change. There is no released binary.

## What you need

A Mac with Apple silicon and macOS 26 or later. Besides what macOS ships (bash, `awk`, `sed`, `shasum`,
`hdiutil`, `plutil` and the like), these are named by the commands in this file.

Required to build and run the app and the terminal editor:

- The Xcode command line tools (`clang`, `git`, and what bundling uses: `codesign`, `iconutil`, `otool`,
  `install_name_tool`, `strip`).
- [elan](https://github.com/leanprover/elan), with Lean 4.36.0 (the version `lean-toolchain` names).
  IDEiL does not bring its own Lean: it uses the toolchains elan keeps in `~/.elan`, and the scripts stop
  when the pinned one is missing.
- For the app: raylib 6.2 from Homebrew (`brew install raylib`). The build checks the files it links
  against the hashes in `lakefile.lean` (`raylibPin`) and stops on another raylib; `RAYLIB_PREFIX`
  names a raylib somewhere else.
- Python 3 (`python3`).

Required by `bash scripts/qa.sh` (checked once before any stage runs: it names every missing tool and
runs nothing):

- GNU `timeout` (or `gtimeout`), from GNU coreutils (`brew install coreutils`): macOS has none, and
  every stage runs under it.
- The Python modules `pexpect` and `pyte` (`python3 -m pip install pexpect pyte`), for the terminal
  suite (`tests/pty`); `qa.sh --no-pty` leaves that suite out and then needs neither.

Optional:

- Node 22 (`node` and `npm`): with it on `PATH`, `scripts/bootstrap.sh` also installs the npm packages
  of `tests/harness` and Playwright with Chromium; without it the script leaves those two steps out,
  says so, and does everything else. The browser harness (`tests/harness`) and the comparison with
  VS Code (`tests/parity/vscode`) use them; `lake build`, `qa.sh`, `gate.sh`, `bundle-app.sh` and
  `docs-build.sh` do not.
- `IDEIL_QA_DOCS=off` (or `qa.sh --no-docs`) leaves the manual's build out of `qa.sh`; the manual needs
  no further tool, only its pinned packages.

## Building

```sh
bash scripts/bootstrap.sh
lake build
lake build ideil-gui
```

`scripts/bootstrap.sh` installs elan if it is missing and the pinned Lean toolchain (elan's default
toolchain is left as it is), the Python packages of the terminal suite (`pexpect`, `pyte`), the Node
packages of the browser harness when Node is installed (Playwright with Chromium among them). Read
the script before you run it: it downloads.

The first `lake build` clones two libraries at the revisions `lake-manifest.json` pins (LeAnTeX and
PILean, see below) into `.lake/packages`; later builds use no network. It builds the terminal editor
and the engine worker; `lake build ideil-gui` builds the app's program.

```sh
.lake/build/bin/ideil --version
.lake/build/bin/ideil path/to/a/project
.lake/build/bin/ideil-gui path/to/a/project
```

These are the test builds, which the suites drive through test hooks (environment variables). What
a user is given honours none of them:

```sh
lake build ideil-product ideil-gui-product ideil-engine
bash scripts/bundle-app.sh --no-docs --no-generator
```

The second line writes `dist/IDEiL.app` (signed ad hoc) and `dist/ideil` without the manual and
without the blueprint site generator. `dist/ideil` is the terminal editor's product build; the
engine worker is inside the app and not beside it, so this copy checks files with the embedded
engine (Lean inside the editor's own process) and says so, with what differs, when it starts. With
the manual and the generator:

```sh
bash scripts/docs-build.sh
bash scripts/generator-build.sh
bash scripts/bundle-app.sh --no-books
```

The first two build the manual (`manual/`, a Verso document) and the site generator
(`generator/`). Each is its own Lake package with its own pinned dependencies: the manual's first
build clones them; `generator-build.sh` takes its packages from this machine and clones them only
when given `--fetch`. Without `--no-books` the bundle also holds the Lean Language Reference to
read offline, which `scripts/books-build.sh` builds from a source it clones when given `--fetch`
(the script's header says how). [`docs/MAC-APP.md`](docs/MAC-APP.md) describes the bundle, its
signature and the disk image.

## Tests

```sh
bash scripts/qa.sh --quick
```

runs the build with warnings as errors, the unit suites, the suite that drives the GUI's code
without a window, the terminal suite (the real `ideil` in a pseudo-terminal), the engine's unit
program (`ideil-engine-test`), the
fuzz targets, the proofs with their axiom check, the static checks (style, layering, the ledger of
non-Lean files, the reach of the built programs, documentation coverage) and the manual's build. It
prints one line per stage and one summary line. The suites run under a scratch home folder and do
not read or write your
settings.

```sh
bash tests/engine/run.sh
```

runs the engine suite, which the quick gate leaves out: the engine program in its three modes
against fixtures, and against the language servers of other Lean versions where those toolchains
are installed.

```sh
bash scripts/proofs-check.sh
```

builds `proofs/` alone, exports its constants with `leanexport`, has con-leche check the export and checks
its axioms. The
suites that drive the built app through scripted flows, as hidden windows, are described in
[`docs/QA-GUI.md`](docs/QA-GUI.md).
[`docs/FEATURES.md`](docs/FEATURES.md) lists the features against the tests that cover them, by
test layer; a row counts as covered when one of the four test layers has a test, and cells
without one say `none`.

## What is proved, and what is not

`proofs/` is a Lake package of theorems about IDEiL's own code, shown in the manual's chapter
*Proved Properties* (`manual/Manual/ProvedProperties.lean`).

- Each theorem is a statement about named functions of IDEiL's source and no more: for example
  the text buffer's edits, undo, the wheel's bookkeeping, the parsing of a `lean-toolchain` file,
  the buttons the Library offers. The gate checks every statement against what the shipped
  programs run (`lake exe ideil-reach check`, from the built environments). Of the 189 theorems,
  179 are about functions a shipped program runs; a definition a statement mentions that no
  shipped program runs (a predicate such as the buffer's invariant, a formula of what the C layer
  packs, a reference reader), including one made in `proofs/`, must be named there as a
  specification with what it states, so a theorem about a copy of a product function cannot pass
  unnoticed. One theorem is named as not about what runs (`LeanTests/Reach/Allow.lean`:
  `wheelRun_total`, a run of wheel events through the reducer's steps folded by a function written
  in `proofs/`; the step it folds has its own theorem, `take_total`). Nine are lemmas about Lean's
  own string, list and array operations that IDEiL's code uses.
- `scripts/proofs-check.sh` (with `proofs/ProofsCheck.lean`) fails unless every declaration of
  the package rests only on Lean's three standard axioms, `propext`, `Classical.choice` and
  `Quot.sound`: no `sorry`, no axiom of the package's own, no `native_decide`. The built modules
  are exported and checked by con-leche first.
- **The program as a whole is not verified.** Most of IDEiL (the drawing, the engine's use of Lean,
  the C and Objective-C layer, everything that talks to the system) has tests and no theorem.
  [`docs/SECURITY.md`](docs/SECURITY.md) says row by row which behaviour has a test and which also
  has a theorem, and lists what was not verified.

IDEiL also shows marks about *your* Lean files. The manual's page *What IDEiL's Marks Mean and Do
Not Mean* (`manual/Manual/Guide/Marks.lean`) defines them; in its words:

- "A Lean check establishes a *Lean statement*: a term in Lean's language. Whether that statement
  says what a paper, a docstring or a blueprint says is a judgement a person makes by reading both.
  No tool compares them, and no mark in IDEiL depends on it."
- The tick in the editor (`✓✓`) means that "a second checker accepted it in this version, with
  everything it uses (the re-check, which runs after each save, and when a file's check ends without
  errors after it was opened or its engine started again). It is the only tick, shown only while the
  engine says it has finished this text". It says nothing "about what its statement means, or what
  it defines". Only the tab you are working in shows a tick: a tab that is not in front shows a dim
  dot where it had no errors or warnings when it last was, and is checked again when shown.
- "A site says *proved*, and draws a check mark or a green fill, only for a declaration that replay
  covers and both checkers accepted, and under which it found no axiom outside Lean's standard three."
  The replay is the project toolchain's `con-leche` and `con-ron` on an export the generator writes
  (the two share their design); the page says what that leaves trusted.

A mark of acceptance (the tick, *proved*) is never inferred from the absence of errors; the dim dash
(`–`) is the one mark that says exactly that, "Lean's elaborator reported no errors", and it is not a
tick. No tab keeps a mark: each one is derived, when it is drawn, from what the engine that holds
the file says then of that tab and of the lines it was given (`docs/proved/MARKS.md`, "The
construction", with how long a mark can stand after a change nothing tells the editor about). That
rule is tested
(`LeanTests/VerdictOracle.lean`, `LeanTests/VerdictCurrency.lean`,
`tests/pty/test_verdict_currency.py`, `tests/pty/test_verdict_ground.py`), not proved.

[`docs/proved/VOCABULARY.md`](docs/proved/VOCABULARY.md) defines each kind of check and what it
trusts; the rest of [`docs/proved/`](docs/proved/README.md) lists every mark with the condition
under which it shows, the states tested with a screenshot of each, and questions for a reviewer who
wants to make a mark say more than is true.

## Known limits

- The app is for macOS on Apple silicon only. The terminal editor is meant to run wherever Lean
  does; the suites are run on macOS.
- IDEiL itself is built with Lean 4.36.0 and needs that toolchain installed. A project on another
  Lean version is checked by that version's own language server; the manual's section *Toolchains
  and Engines* says what works there.
- IDEiL installs no toolchain and downloads nothing unless asked (the Library's *Get*, a build you
  start in a trusted project).
- Checking a Lean file runs code the project supplies, without a sandbox. A folder is in
  *restricted mode* until you trust it: IDEiL then starts nothing the folder chooses and loads none
  of its code. Restricted mode is IDEiL's own rule, not a guarantee from the operating system; it
  does not cover what you open or type yourself (a file you open by name, a command in the terminal
  panel, your own git commands). The manual's page *Opening Projects You Did Not Write* and
  section 4 of [`docs/SECURITY.md`](docs/SECURITY.md) say what is and is not covered.
- A check mark on a tab says what the file's engine said when IDEiL last asked it, and some
  changes are found only by asking ([`docs/proved/MARKS.md`](docs/proved/MARKS.md) has every
  bound):
  - Only the tab you are working in shows a tick. An import built again outside IDEiL is noticed
    within two seconds for that file; the files of the other tabs are asked about when they are
    shown, before any tick is drawn.
  - An imported source that is edited and not built changes no mark: Lean itself would still use
    the built file.
  - Any change of the project's settings (`lean-toolchain`, a lakefile or manifest, of the
    project or of a package it has on disk) turns every hidden tab of the project to `?` until
    it is shown, also when the change would not alter the file's result.
  - A worker that stops answering without ending is found after about three and a half seconds
    when it had finished the file; one that stops while it is still checking reads as checking.
  - A project on another Lean version is checked by that version's own language server. A build
    made outside IDEiL is not noticed there, its strongest mark is the dash `–`, and it has no
    marks beside declarations.
  - A project whose theorems the second checker declines (for example a Mathlib project in
    `module` form, where it reports a non-standard axiom) settles its files at `K-` and never
    shows `✓✓`.
  - The second checker never sees an `unsafe` declaration, the body of a `partial` definition
    (the opaque constant of its name is checked; the body is the compiler's helper) or an
    `example` (it adds no constant). Such a declaration gets `∅` (dim, never a tick) beside it,
    and a file holding one shows `K∅` on its tab, with the number of declarations con-leche
    accepted and the items it did not judge, instead of `✓✓`. An `example` is found wherever
    Lean records that it elaborated one (under `#guard_msgs in` or `open … in`, from a macro,
    from `run_cmd` or an `elab` command), and so are a declaration whose constant Lean did not
    keep (a `recall`) and a command of which Lean kept no record. Not found: an `example` that a
    command's own code elaborates and then removes the record of (information trees switched off
    around it, Lean's information state or its saved state emptied, replaced or put back,
    `elabCommandTopLevel` called after it, or `addDecl` with the environment put back); such a file can show `✓✓`, which then covers every
    declaration that stayed in the file's environment. A declaration whose compiled code an
    `@[implemented_by]` or `@[extern]` replaces, an `opaque` constant and an `initialize`d
    reference are judged by their definitions in Lean's logic, not by the code that runs: such a
    declaration keeps its tick even when the code that runs is an `unsafe` function.
    Commands that are not declarations (notation, macros, `initialize`, `run_cmd`) are not
    counted; the safe constants they add are in the export and judged.
  - A blueprint site's marks are its generator's. The two-checker statement (a site's "proved"
    needs both con-leche and con-ron to accept) covers sites IDEiL generates from code with its
    bundled generator, and written blueprints a project builds with the fork's VersoBlueprint at
    the revision IDEiL pins or later. A project that pins upstream verso-blueprint or an older
    revision draws its site's marks by that generator's own rules (one checker, or no replay).
    IDEiL reads which generator wrote a site from its Project Stats page when it serves it, and
    for any site whose page does not have the two-checker generator's schema the web tab's row
    says "This site's marks come from the project's own generator (…); IDEiL has not checked
    them". The page is the generator's own record: a generator that writes a false one is not
    detected, and a page opened in the system browser has no such row.
  - A project's Comparator challenges are read in the one layout the generator accepts, a folder
    `Comparator/<Name>/` per challenge with its `Challenge.lean`, `Solution.lean` and
    `comparator.json`; a project may have several, and each has its own verdict on the Project
    Stats page and its own Comparator page. The generator refuses a project off that layout and
    IDEiL's message line names the rule; for the older single-challenge layout, Blueprint: Migrate
    Comparator Layout… shows the generator's moves and makes them only once you confirm.
  - The site's two checkers are the project toolchain's own `con-leche` and `con-ron`, found
    under `ELAN_HOME`; they are not pinned or compared with a recorded hash, as the editor's
    second checker is.
  - Imports are identified by their modification time and size, not by their contents: a rebuilt
    import that keeps both is not noticed. The toolchain's own library is assumed not to change
    while IDEiL runs.
  - A file is identified by its modification time too: one replaced by another file with the
    same time, to the nanosecond, is not noticed, and for up to two seconds after a change on
    disk a tab still shows the mark from before.
  - The scan of a project's settings follows at most 64 package folders and compares a 64-bit
    hash of each file's text (not a cryptographic one) with its time and size: a settings file
    rewritten with the same size and time is a change. Past those caps nothing is said: the
    lakefile edits of a package beyond the 64th are not seen, and a settings file over 1 MiB, or
    one read after 8 MiB of settings in all, is compared by its time and size alone. Lake's cached answers for a file and the
    project record are keyed on the same scan. A file a lakefile imports and a toolchain elan picks
    without a `lean-toolchain` are not compared.
  - A file reloaded from disk is not checked again by the second checker; it stays at the dash
    until you save it here or its engine starts again, also when the text on disk is identical, and
    in a tab that is not in front the new text is confirmed only when the tab is shown. A reload
    that cannot read the file (it is not UTF-8, or too large) keeps the tab's text as unsaved
    changes and says so once. An earlier acceptance of identical text is not
    reused: after an Undo back to accepted text the tab shows the dash until the next save.
  - The second checker checks the saved file and the imported declarations it uses, in the
    engine's own process, which runs the project's metaprograms. A declaration a file adds with
    Lean's own kernel check switched off (`debug.skipKernelTC`) is caught only when the file is saved
    with the re-check on; before that
    the dash claims only that Lean's elaborator reported no errors.
  - A declaration whose `sorry` follows an error elsewhere in the file shows no mark. Two tabs of
    one file that come to exist after both are open do not share a buffer: only one can show a
    mark and the other says `?`. The Sorry Tracker is a text search.
  - Re-checks run one at a time for the whole editor. A re-check out with a worker that stopped
    while its tab was hidden holds the next one up to its limit; Restart Engine on that tab, or
    closing it, ends the wait.
- Go to Symbol in Workspace is ordered by a port of VS Code's fuzzy scorer, and the wheel and
  split view follow ports of VS Code's logic ([`docs/THIRD-PARTY.md`](docs/THIRD-PARTY.md) names
  the sources). Behaviour modelled on VS Code is not a claim of identical behaviour.
- The app is signed ad hoc by the build; there is no notarised download.

## Security

To report a suspected vulnerability, see [`SECURITY.md`](SECURITY.md). Please do not open a public
issue for it.

## Related repositories

- [LeAnTeX](https://github.com/eric-vergo/LeAnTeX): TeX math layout in Lean. IDEiL draws formulas
  with it (in the fonts of KaTeX, `vendor/katex`).
- [PILean](https://github.com/eric-vergo/PILean): an image library in Lean. `ideil-art` draws
  IDEiL's icon and pictures with it, and the manual its figures.
- Forks of [Verso](https://github.com/leanprover/verso),
  [SubVerso](https://github.com/leanprover/subverso) and
  [verso-blueprint](https://github.com/leanprover/verso-blueprint), under
  `github.com/eric-vergo`: the manual and the bundled site generator are built against them at the
  revisions the manifests in `manual/` and `generator/` pin. The forks carry changes that are meant
  to be offered upstream; IDEiL does not depend on them staying forks.

All are pinned by revision in the `lake-manifest.json` files, so a build takes exactly those
revisions.

## Layout

| Path | What |
|---|---|
| `Ideil/` | the editor: core data structures, the Lean lexer, the terminal layer, editing, the UI reducer and views, the runtime, the second checker, the engines, projects |
| `IdeilGui/`, `c/` | the app's shell on raylib, and a thin C and Objective-C layer ([`docs/PURITY.md`](docs/PURITY.md) lists every non-Lean file and why it exists) |
| `IdeilArt/` | the icon and pictures, drawn in Lean |
| `LeanTests/`, `tests/` | the suites |
| `proofs/` | theorems about the code |
| `manual/` | the manual: user guide, architecture, API reference (in the app: *Help ▸ Documentation*) |
| `generator/` | the blueprint site generator the app ships |
| `scripts/` | build, bundle and check scripts |
| `mac/`, `vendor/` | bundle resources; vendored third-party files with their licences |

[`docs/design/`](docs/design/) holds a design note per topic (the problem, the design, the
alternatives rejected, what is tested and proved, known limits), and `docs/measurements/` the
measurement records they cite. [`docs/STYLE.md`](docs/STYLE.md) is the code style (Mathlib's, with
the project's additions) and [`docs/THEMES.md`](docs/THEMES.md) the theme file format.

## Licence

IDEiL is released under the Apache License 2.0 ([`LICENSE`](LICENSE)). Third-party code, fonts and
data, with their licences and where each is used, are listed in
[`docs/THIRD-PARTY.md`](docs/THIRD-PARTY.md); the licence texts are in `vendor/licenses/`.

Authors: Eric Vergo (Two-Circle Solutions) and Claude (Anthropic).
