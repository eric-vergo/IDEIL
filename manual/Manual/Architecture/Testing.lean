/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Project.Tree
import Ideil.Rt.IO

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The Test System" =>
%%%
tag := "arch-testing"
htmlSplit := .never
%%%

IDEiL is tested in layers, from pure functions to the real app driven by a script, and its
repository is held to a handful of *gates* — checks that fail the build of a release when a rule is
broken, rather than documents that ask people to follow it. {file}`scripts/qa.sh` runs all of them
that
need no display (about eight minutes); the GUI suites run their windows as background instances,
and only the few checks that need the visible screen or real input take a lock.

The layering follows from the architecture. Because the editor is a pure reducer
({ref "arch-overview-reducer"}[The Pure Reducer]), most of its behaviour can be tested by feeding it
events and comparing states and frames, without a terminal or a window; only what lies outside the
reducer — the shells, the operating system, the engines' processes, the pixels — needs the slower
layers.

# The Test Layers
%%%
tag := "arch-testing-layers"
%%%

: Unit — `ideil-test` ({file}`LeanTests/Unit.lean`)

  The core, the lexers, the terminal layer, the runtime's pty calls, the project services' pure
  parts and the reducer driven by keys: open, type, save, undo, find, the file tree, git, the diff,
  the terminal emulator against its fixtures.

: Stub — `ideil-gui-test` ({file}`LeanTests/Gui.lean` and the modules it runs)

  The GUI shell's own loop on a *stub backend* ({api}`IdeilGui.Stub`), which records what would be
  drawn and lets the test inject input: the menus, mouse handling, dialogs, the pixel chrome, the
  web tabs, math rendering, the find bar, sessions, themes — each in a test module of its own. The
  stub runs the same code as the real app, and the scripted-GUI step language (below) runs on it
  too, so a script can be checked without a window.

: Engine — `ideil-engine-test`, {file}`tests/engine/run.sh`

  The engines' pure helpers that need `Lean.*`, then the three engines against fixture files with
  expected outputs, and the supervised engine against the embedded one directly; the watchdog
  through `ideil-engine --watch` ({ref "arch-engine-tests"}[The Engines]).

: Runtime, interpreter, kernel — `ideil-rt-test`, `ideil-interp-test`, {file}`tests/kernel/run.sh`

  File and process calls against the real system; the IR interpreter against Lean's own evaluator
  on a corpus of fifty programs; the second checker, con-leche, and the rule that judges its
  answers ({ref "arch-kernel-tests"}[Kernel Checks]).

: Fuzz — `ideil-fuzz` ({file}`LeanTests/FuzzMain.lean`, {file}`LeanTests/Fuzz/`)

  Random inputs for every parser and pure helper that reads text IDEiL did not write, each
  checked against an oracle; failing inputs are shrunk and kept as regression cases
  ({ref "arch-testing-fuzz"}[Fuzzing]).

: Pty — `python3 -m unittest discover -s tests/pty`

  The real terminal editor `ideil`, run in a pseudo-terminal and read through the `pyte` terminal
  model: 136 *scenarios* in {file}`tests/scenarios/` and Python test modules for the flows that need
  more
  (projects and builds, blueprints, crashes and recovery, the engines in the editor, a Mathlib
  project when `IDEIL_MATHLIB_DIR` is set, a stress run).

: Scripted GUI — {file}`scripts/gui-smoke.sh`, {file}`scripts/gui-regress.sh`

  The real macOS app under a step script, with screenshots, assertions on the app's state, pixel
  checks and golden images.

Every test executable switches off the user's settings files before it runs (each settings module
has a `disabled` flag), and the pty suite and the GUI scripts set the corresponding `IDEIL_*`
variables to `off`, so no test can read or change a user's configuration.

# Scenarios
%%%
tag := "arch-testing-scenarios"
%%%

A scenario is a text file of steps run against the terminal editor in a pseudo-terminal of a given
size: open a file, type, press keys, wait for text, check a screen row against a regular expression,
check a file's contents on disk, take a screenshot, wait for the exit code.

```
open $TMP/new.lean
expect_row -1 ^IDEiL  .*new\.lean  Ln 1, Col 1
type theorem t : 1 = 1 := rfl<Enter>-- ∀ x, x = x
expect Ln 2, Col 14
key C-s
expect Saved
assert_file $TMP/new.lean theorem t : 1 = 1 := rfl\n-- ∀ x, x = x\n
key C-q
wait_exit 0
```

The runner ({file}`tests/pty/harness_py.py`) gives each scenario its own temporary directory, a time
limit, and the isolation variables. Scenarios are the regression tests of choice for a reported
bug: the bug's steps become a file, and the file stays.

For interactive investigation, {file}`tests/harness/` drives the same binary from the command line —
a
daemon that runs the app under a pty, an `xterm.js` oracle for the text, cursor and attributes, and
a headless browser for PNG screenshots of the terminal — so that a person or a script can explore
the terminal editor step by step and turn what they find into a scenario.

# Scripted GUI Runs
%%%
tag := "arch-testing-gui"
%%%

The macOS app reads a step script from {env}`IDEIL_GUI_SCRIPT` ({api}`IdeilGui.Script`): `wait`,
`key`,
`type`, `mouse press|release|drag|wheel` at a cell or *at a named target*, `move`, `menu <Menu>
<Item>`, `resize`, `shot <png>`, `quit`, and two assertion steps, `expect` and `probe`, which read
the state and the composed screen of the last frame
({api}`IdeilGui.Probe`: the active tab, the cursor,
the overlay, the panel, the messages, the web tabs, …) and wait until a condition holds or fail the
run. The script's events are injected into the real event loop at frame boundaries; real input
still flows. A pointer step may aim at a point near a target, `mouse <kind> @<name> by <dx> <dy>`
and `move @<name> by <dx> <dy>` (an offset in points from the target's centre). Among the targets
are `pick.close:<k>` (a quick-pick row's `×`) and `gutter.mark:<line>` (the diagnostic mark of a
shown line, 1-based); among the probe keys `image` (`fit`, `300%`), `scroll` (the focused editor's
first shown line, 1-based), `cell` (the editor font's cell in hundredths of a point) and `masks`
(`masks N bytes B evicted E refused R within caps`, the formula mask store). `masks <n> <w> <h>`
stores masks of that size, and `web <id> flood <n> <link>` (test build only:
`ideil_gui_webview_flood`
in {file}`c/ideil_gui_testhooks.c`, a stand-in in {file}`c/ideil_gui_nohooks.c`) queues in one
native call `n`
lines a page could cause in bulk, then a press in the page and a jump to `link`, which the web
gate's flow ends with. A `quit` step repeats its Ctrl-Q confirmation every 30 frames, at most ten
times.

```
resize 140 40
wait 1500
mouse press @text:bar_:=_1 left 2
mouse release @text:bar_:=_1
menu Edit Find
expect find ~ /5 case=smart word=false regex=false
mouse click @find.word
expect find ~ /4 case=smart word=true regex=false
shot find_bar_word.png
```

*Named targets* are what make such scripts robust: every clickable part of the pixel chrome — a
tab, a button, a toggle, a line of text — registers a name with its rectangle, and a step can say
`@find.word` instead of a pixel position, so a change of layout does not break the script, while a
target that disappeared does. Each user-visible feature gets a *mouse-only* script (only `wait`,
`move`, `mouse`, `menu`, `resize`, `shot`, `quit` and assertions), so that everything can be reached
without a keyboard shortcut. The named targets are part of the user interface's hit testing,
documented with it ({ref "arch-ui-chrome-targets"}[Named Targets]).

{file}`scripts/gui-smoke.sh` runs a smoke script and the per-feature scripts;
{file}`scripts/gui-regress.sh`
runs regression scripts with pixel checks on their shots, and the *golden-image* comparison
({file}`tests/gui/golden.sh`): the chrome's stable states — the empty window, a project, split tabs,
the
problems panel, the palette, a tab menu, the find bar, the rendered math — at a fixed size and
theme, compared with `tests/gui/golden/*.png` within a small per-channel tolerance, with the
blinking cursor and the timing-dependent status card masked. Running it with the text renderer
switched (`GOLDEN_ENV=IDEIL_UI_TEXT=stb`) must make it fail, which shows the comparison is sharp
enough. Updating the goldens is an explicit flag, and the new images are reviewed before they are
committed.

A further golden pins the GUI's hit testing without pixels: for a matrix of chrome states, the stub
suite probes a grid of window points and digests what a press, a drag and a hover at each point
would do, along with the named targets and the composed frame, and compares the digests with
{file}`tests/digests/hit-digests.txt`. A refactor of the hit path or the painters must leave every
digest
unchanged; a change that is meant to change them says so and regenerates the file.

Real input — clicking from another app, physical window drags — is checked by hand or with
{file}`scripts/mac-drive.sh`, which posts events only to a process it started, after checking that
the
window is frontmost and the pointer inside it, from an allow-list of keys.

Scripted runs are background instances, which are never active and never on a screen, so many run
at once; only what activates an app, posts real input or needs the frontmost window takes the GUI
lock (`/tmp/ideil-gui.lock`), so two such runs never compete for the screen
({ref "arch-gui-testing-parallel"}[Many Runs on One Machine]). `gui-lock.sh run --waited FILE`
records how long a run waited for the lock, and `scripts/mac-smoke.sh --selftest` checks the
smoke runner without a window.

The manual's screenshots are taken by the same scripts: {file}`scripts/docs-shots.sh` runs the
`tests/gui/docs_*.txt` flows hidden and writes their shots into the manual's image folder;
`bash scripts/docs-shots.sh --list` prints the flows a run without names takes, which leaves out
the `docs_*_mouse.txt` flows ({file}`scripts/gui-smoke.sh`'s smoke flows, not pictures).

# The Feature Registry
%%%
tag := "arch-testing-features"
%%%

{file}`docs/FEATURES.md` is a matrix with one row per registered feature — every palette command,
menu
entry, key binding, mouse target and setting — and one column per test layer, each cell naming the
tests that exercise it (by check name, scenario, test method or script). The registry is read from
the code, not maintained by hand: `ideil-features` ({file}`LeanTests/FeatureDump.lean`) prints the
command
table, the macOS menu bar and the terminal's menu tree, the key map and its chords, and the
configuration keys, and {file}`scripts/feature-coverage.sh` checks the matrix against it. It fails
when a
feature has no row, when a row names a feature that is gone, and when a row cites a test that does
not exist. A new command without a test therefore cannot land unnoticed, and a renamed test cannot
silently orphan its rows.

The manual has the same discipline ({ref "arch-testing-gates"}[Gates]): every row of the matrix must
map to a section of the User Guide, and the Key and Command References are generated from the same
registry.

# Fuzzing
%%%
tag := "arch-testing-fuzz"
%%%

An opened project's files, the output of the tools run on it, the bytes a program prints in the
terminal and the requests a local process sends to the site server are all input IDEiL did not
write. `ideil-fuzz` feeds the code that reads them random inputs and checks each result against an
*oracle*: a round trip (decoding what the encoder wrote, parsing what the printer wrote), a
reference (the linear {file}`.gitignore` glob against the backtracking definition it replaced, the
find
bar's matcher against a set-based matcher, the diff against a longest common subsequence), an
equivalence (a stream fed whole or in reads of any size, a lexer cache updated after an edit or
built from scratch) or an invariant (spans inside their line and in order, the terminal's cursor
inside its grid, an allowed web action after a recent press, a recovery copy's name one safe path
component). `ideil-fuzz --list` names the targets and what each checks.

Every input is a byte string. A target's generator writes bytes biased towards its grammar (the
delimiters, escapes and keywords that change its state), and a target that needs parameters — a
grid size, an edit, how a stream is cut into reads — reads them from the input's first bytes,
zero past the end, so every byte string is an input of every target. That keeps one shrinker and
one file format for all of them. A check also fails when the code under test panics: an index out
of range prints a message on Lean's standard error and goes on, so the harness points that stream
at a buffer while each input runs.

A failing input is *shrunk* — chunks deleted, then single bytes replaced by simpler ones, as long
as it still fails — and written as `tests/fixtures/fuzz/<target>/<hash>.bin`. Every run replays the
stored cases first. A case named `open-<hash>.bin` is a defect that is known and not fixed: it is
replayed and reported but does not fail the run, and its target says which inputs show it, so
the random inputs that hit it are counted rather than failed; the fix removes both marks.

Inputs too large for the random targets run once each and are timed: nesting a hundred thousand
deep, a megabyte of one delimiter, a hundred thousand terminal parameters, a glob of twenty stars.
They catch a recursive parser that would exhaust the stack and a scan that has turned quadratic.

The `fuzz` stage of {file}`scripts/qa.sh` runs the replay, a self-test of the harness (bugs planted
in
copies of two real parsers must be found and shrunk to the smallest failing input, a planted panic
caught, a written case replayed), the extreme inputs and every target on a fixed number of inputs
from a fixed seed, so the stage is the same on every run. {file}`scripts/fuzz-long.sh` runs the
targets
on request at fresh random seeds with longer inputs for a given time, printing each seed it used.

A target whose oracle refuses most random inputs before its real check (a recovery copy's header, a
settings or session file) says which inputs reach that check (`Target.reaches`) and the smallest
share of a run that must (`Target.minReachPct`): a run below the floor fails, so a generator that
drifts away from the grammar cannot pass by testing nothing. The `recovery-copy` and
`settings-session` targets mutate well-formed files (`Gen.mutate`) so that about half of their
inputs reach the check, and the harness's self-test plants bugs in copies of the copy and session
writers that the run must find. The `library-record` target writes and reads back the Library's
download record: every value within its rules, five lines, a round trip.

# Gates
%%%
tag := "arch-testing-gates"
%%%

: `build` — `lake build --wfail`

  Every target, test executables included, with warnings as errors; every C and Objective-C object
  is compiled with `-Werror`.

: `purity` — {file}`scripts/purity-check.sh`

  The toolchain's runtime IO appears only on the allow list of {file}`docs/PURITY.md` and never
  under
  {file}`Ideil/Rt/`; every C file is under a hundred lines; every non-Lean file in the repository is
  in
  the ledger, with a header comment, a purpose and a comment on every function; and the manual's
  Non-Lean Surface part matches the ledger ({ref "arch-overview-io"}[Where IO Happens]).

: `brand`

  The product is written *IDEiL* in everything a person reads; environment variables stay
  `IDEIL_*` and Lean names {api}`Ideil`. The gate has a self-test.

: `feature-coverage`, `docs`

  The feature matrix above; and {file}`scripts/docs-build.sh`, which builds this manual (a warning
  fails
  it — a missing docstring, a broken reference, an example whose output changed), checks the site,
  and runs {file}`scripts/docs-coverage.sh`: every feature row has a User Guide section, every
  `IDEIL_*`
  variable is described, the generated references are current, and every module outside the user
  interface is described by an Architecture chapter.

: `proofs` — {file}`scripts/proofs-check.sh`

  The theorems about IDEiL's code, in the separate Lake package {file}`proofs/`, build with warnings
  as
  errors with the pinned toolchain by full path (the stage fails when it is missing; elan's
  proxies are never called); every constant the package declares is exported with the
  toolchain's `leanexport` and judged by con-leche (`ideil-engine --check-export`, the editor's
  rule), so a declaration Lean's kernel never checked fails the stage; every
  declaration rests only on `propext`, `Classical.choice` and `Quot.sound`; the sources,
  examples included, are scanned for what the rule bans (`sorry`, `native_decide`, `bv_decide`,
  `warn.sorry`, `debug.` options, `addDecl`, metaprogram commands), and no theorem may be about a
  definition the compiler replaces; every theorem has a docstring; and the chapter
  {ref "proved-properties"}[Proved Properties] (its theorems chosen by kind and origin, not by
  name) and the API pages' links to it are current. The check is a Lean program
  ({file}`proofs/ProofsCheck.lean`) with a self-test on planted faults
  ({file}`tests/fixtures/proofs/`).

: `abbrev-sync`, `casefold-sync`, `theme-sync`, `art-sync`

  The generated abbreviation table, the case-folding table ({file}`Ideil/Core/CaseFold.lean`, from
  the Unicode data) and the VS Code theme tables are regenerated from their sources and must match
  the committed ones. The pictures are Lean values drawn by `ideil-art`
  ({file}`IdeilArt/Main.lean`, with PILean): `ideil-art check` renders the app icon set, the Welcome
  page's mark, both
  disk-image backgrounds and the drawn file icons, compares the SHA-256 of each with
  {file}`tests/art/hashes.txt` (written by `ideil-art check --record`), asserts that black and white
  label text both reach 4.5 to 1 on the disk image's label plates, that the plates sit at the label
  rows and that every letter the art needs has a drawn glyph. `ideil-art check --selftest` plants a
  changed pixel, a changed recorded hash, a missing picture and a text without glyphs, and expects
  each to be found.

: `dmg-layout`, `dmg-build`

  The disk image's window layout: {file}`tests/build/dmg_layout_test.py` reads what
  {file}`scripts/dmg-layout.py` writes back with the independent reader
  {file}`scripts/dmg-layout-read.py`
  (every field, Finder's record order, planted faults, hostile input) and checks the background
  alias on a scratch HFS+ image. {file}`tests/build/dmg_build_test.py` builds the designed image
  through
  {file}`scripts/dmg-build.sh`, the code path of `bundle-app.sh --dmg`, around a small stand-in app,
  checks the shipped image on its own (the items, the hidden picture equal to a fresh render, the
  volume icon and its custom-icon bit, the layout read back, the `.sha256` file), and expects a
  moved icon, a missing picture, a missing volume icon, a cleared custom-icon bit, an extra file
  and the read-write form each to be reported; a step that fails while the image is attached must
  leave nothing attached. It watches `/Volumes` and `hdiutil info` while the image is built
  (`MountWatch`): nothing may be mounted there, and the test takes case names to run a part. Every
  image is attached under `/tmp` with `-nobrowse -noautoopen`; Finder is never involved.

: `home-leak`, `crashdump`

  A test executable run with a throwaway home directory must leave it empty (every shard of the stub
  suite runs this way, below); and a QA run must
  leave no new crash dumps behind ({file}`scripts/crashdump-check.sh`, which only reads the crash
  folders). Test scripts detach from an inherited crash reporter first, so a child that aborts
  writes a small report instead of a full memory dump. A test whose own child crashes on purpose
  starts it under a handler of the test's own that answers the crash as handled
  (`QuietCrashes` in {file}`scripts/crashpad_off.py`; `App(quiet_crash=True)` in the terminal
  harness), so
  the system writes no report and shows no dialog for it; the children IDEiL starts itself still
  reach the system's reporter, since IDEiL resets their crash ports under any inherited handler.

: `toolchain-suites`, `elan-default`

  No suite depends on the toolchain `elan default` names. {file}`scripts/env.sh` (sourced by
  {file}`scripts/home-isolate.sh`, so by every suite; {file}`scripts/home_isolate.py` is its Python
  twin) puts
  the `bin` of the toolchain the checkout's {file}`lean-toolchain` names first on `PATH`, found in
  elan's
  folder by name without asking elan. A fixture names its own toolchain in its
  {file}`lean-toolchain`;
  its tests run that toolchain by full path, or skip and name it when it is not installed.
  {file}`scripts/toolchain-suites-check.py` fails on a bare `lean`, `lake` or `elan` that could
  reach
  elan's choice, on a Lake project among the fixtures without a {file}`lean-toolchain` and on elan's
  proxies ahead of the pinned toolchain, and probes the set-up under a fake elan whose default is
  another toolchain; its rule H requires {file}`proofs/` and {file}`manual/` to name the root's
  toolchain and
  checks their pins of shared packages. {file}`scripts/elan-default-check.sh` (a row of
  {file}`scripts/accept.sh`) runs
  `qa.sh --quick` and the engine suite under a scratch `ELAN_HOME` whose default is the
  4.36.0-rc2 toolchain, with the installed toolchains linked in read-only folders.

: `merge-markers`

  {file}`scripts/merge-marker-check.py` fails when a tracked text file holds the opening or closing
  marker line of an unresolved merge; its self-test plants a conflict in a scratch repository.

: `release-check`

  {file}`scripts/release-check.sh` reads the tracked files as they would be published
  ({file}`scripts/release-tree.sh` exports that tree) and fails on a machine path, a work
  identifier or workflow word, a path a text names that the tree does not hold, a file over 1 MiB
  or a missing {file}`README.md`, {file}`LICENSE` or {file}`SECURITY.md`; accepted hits are rows of
  {file}`scripts/release-allow.txt`, and its self-test plants one fault per rule.

: `reach`, `product-names`, `gui-flows`

  Checks of the code's shape. The reach gate ({file}`LeanTests/Reach.lean`, `lake exe ideil-reach`)
  reads the environment and the C objects the build produced. For each kind of effect (a process
  start, a load of native code, an import of compiled modules, an elaboration, an evaluation, a
  file open, a folder listing, the making of a permit, and the writing of what an engine says of
  a document or the making of the board the tabs' marks are derived from) it finds every
  declaration from which a
  primitive of that kind is reachable along the references the compiler follows
  (`@[implemented_by]`, `@[csimp]` and the unsafe twin of a `partial def` among them), and requires
  it to be a function that takes a permit ({api}`Ideil.Rt.Permit`) or to be named with its kind
  and reason in {file}`LeanTests/Reach/Allow.lean`, up to the first function that takes a permit
  or is listed as sealed (what lies behind those is not examined). A kind is *sealed* (IDEiL's
  own program on its
  own files, the user's own action, a bounded reader such as {name}`Ideil.Rt.IO.readUser`, the one
  walk {name}`Ideil.Project.Tree.walkWith`: nothing is followed beyond it) or *open* (a primitive
  or a step towards a gate: whatever refers to it is checked in turn); a listing named as one level
  may not be recursive. Every `@[extern]` must bind a symbol IDEiL's own C defines. For C and
  Objective-C the symbols each object imports are compared with the record
  {file}`scripts/c-symbols.txt`, an import that starts, looks up, opens or lists needs a reason,
  the objects' string constants are scanned for a short list of names, an object's code must lie
  in its text section alone, and that section may hold no system-call instruction.
  The same gate checks the theorems of {file}`proofs/` against the shipped programs
  ({file}`LeanTests/Reach/Theorems.lean`): each program's root is imported, what its code can run
  is computed from `main` and the module initializers, and every theorem must mention a
  definition one of them runs (with the other IDEiL definitions it mentions written only to state
  the property), or be named with why in {file}`LeanTests/Reach/Allow.lean`.
  `selftest` compiles plants (Lean, C, Objective-C) and requires each to be reported; `plants`
  removes a trust check from each start site in turn and requires the compiler to refuse the
  module. What the gate does not establish is stated in {file}`LeanTests/Reach/Rules.lean` and
  {file}`LeanTests/Reach/CObjects.lean` ({ref "guide-hostile-projects"}[Opening Projects You Did
  Not Write]). {file}`scripts/product-check.sh` (`names`, `static`) holds every `IDEIL_` variable
  the product's sources and programs name to the environment page of this manual: none
  undocumented, none a test hook's.
  {file}`scripts/gui-flow-check.py` keeps the scripted GUI flows honest from their text:
  no step aims at a window position (a named target, with an offset if needed), a flow that acts has
  at least one `expect`, an `expect` pattern has no run of spaces (the parser joins a step's words
  with one space), a `*_mouse.txt` flow is mouse-only, a flow that puts a page's code into the
  Scratchpad checks that Enter is refused and runs it with the Run button before it expects result
  rows, `docs-shots.sh --list` takes no mouse-only flow, and no page served from
  {file}`tests/fixtures/web/` has an inline script in its body, which the content policy would never
  run
  (`served-policy.html` keeps one on purpose); and no flow, served page or runner source pins a line
  number of IDEiL's own source (`Ideil/…/X.lean:<line>`, or `expect cursor = <line>:…` in such a
  file), which moves whenever the file changes: the runner computes the line from the file it
  copies. Both have allow-lists with a reason per entry and a
  self-test.

: `registry`, `gate-selftest`

  The lists that many branches add to are generated or merged with git's `union` driver
  ({file}`.gitattributes`): the stub suite's units, the default GUI flows
  ({file}`tests/gui/smoke-flows.list`,
  {file}`tests/gui/app-flows.list`), {file}`manual/coverage.tsv`, the recorded digests, the ledger
  of
  {file}`docs/PURITY.md`, the allow-lists and the tables of {file}`docs/FEATURES.md`.
  `scripts/gen-registry.py --check` fails on a line or a key kept twice (what a union merge of two
  edits of one line leaves), on a listed flow without its arm in the runner and on a list without
  its merge rule; its self-test makes two scratch branches that each add to every list and merges
  them. Test modules need no entry in the lakefile: one library covers every module under
  {file}`LeanTests/`. {file}`scripts/gate.sh` is the one gate a change runs before it is
  merged (the build
  with warnings as errors, the change's own tests with the stub units that pin recorded values
  across themes, every fast static and documentation check `qa.sh --quick` runs: these checks and
  their self-tests, the syncs, `doc-check`, `feature-coverage`, the API pages; the proofs when the
  branch changed {file}`proofs/` or a module they import; the digests' guards and the manual build
  when
  asked). Its summary names the `qa.sh --quick` stages it did not run; the whole suites run in the
  full gate, {file}`scripts/qa.sh`. The second stage checks the summary on stand-in steps and
  that every stage of `qa.sh` is named in the gate as run or as left out.

: `par-selftest`, `fuzz`, `trust-suites`, `auto-blueprint`, `provenance`, `th-provenance`

  `par.py` ends each job's process group with the job (below); the fuzz targets (above); every
  suite's trust set-up ({ref "arch-project-trust"}[Workspace Trust]); the extractor on its fixture;
  the build manifests without a bundle; the theme designer's provenance on the presets.

: `accept.sh`

  The whole acceptance (the build, `qa.sh`, the engine suite, the bundle checks, the GUI smoke and
  regression runs, the menu check, idle CPU, crash dumps, the home guard) on the product build and
  the test build. A check the run cannot make (a missing fixture, a tool that is not there) is a
  `SKIPPED` row with its reason, never a silent pass, and the last line counts it as not passed:
  `ACCEPT FAIL (N of M checks not passed: F failed (…), S skipped (…))`; `ACCEPT PASS` only when
  every check passed. `bash scripts/accept.sh --selftest` checks those rows and the last line on
  made-up rows, and the hand-over between the bundle checks, without running a check (the
  `accept-selftest` stage of `qa.sh`).
  {file}`scripts/elan-default-check.sh` denies the network except the loopback names (`NO_PROXY`).

The gates are shell or Python, not Lean, on purpose: each must run before anything is built, or
around binaries from outside, and each says so in its header.

# How the Gate Runs the Suites
%%%
tag := "arch-testing-gate-run"
%%%

{file}`scripts/qa.sh` builds first, one target after the other, then hands its test stages to
{file}`scripts/par.py`, which runs them side by side. It starts the long stages first, runs at most
a few
*heavy* ones at once (those that start a build or many processes of their own: the pty suite, the
manual, the doc check, the engine suite, the auto-blueprint fixtures), and starts fewer stages
while the load average is above the number of cores, so a gate beside other gates does not starve
its own stages into their time limits. Every stage has a limit at least one and a half times the
longest run seen beside other gates; a failed test binary runs once more alone, again through
`par.py`, and is reported `ok(retried)` with the checks that failed the first time. `par.py` runs
each job in a process group of its own and ends the group when the job ends, so no child of a
finished or timed-out stage runs on; the stage `par-selftest` ({file}`tests/build/par_groups.sh`)
checks
that. A terminal scenario's alarm is the larger of 90 s and three times its longest `timeout`
step.

The stub suite's units are the lines of `LeanTests.StubUnits.all`, written `units% do`
({ref "arch-testing-layers"}[The Test Layers]; {file}`LeanTests/Support/Units.lean`): each of its
lines
that calls a test module with the check callback is a *unit*, numbered in order. A new module adds
one line there, anywhere in the list, and {file}`scripts/gen-registry.py` writes the file's imports
from
the lines; the file is merged with git's `union` driver, so two branches that each add a unit merge
without a conflict, and the stage `registry` fails on a unit listed twice or imports out of step.
The gate runs the suite as four shards that share the units out as they go: each unit runs in the
shard that claims it first (a folder entry per unit), the costliest first by the previous run's
unit times, so the shards end close together whatever a
module costs, and together they run every unit once; the gate checks that the claims cover every
unit. Each shard runs under a throwaway home directory that must stay empty, so the home-leak
guard covers every check while the suite runs once. The unit suite is written in units the same
way: the stage `unit` runs its untimed units (`IDEIL_TEST_SHARD=1/1`) and `unit-timing` its timing
units, one after the other under the timing lock, late in the run. A timing unit picked by name
(`IDEIL_TEST_UNITS`), or run in a run of every unit, is judged by the timing stage's rule below
(the lock, one retry, *not comparable* above `IDEIL_TIMING_MAX_LOAD`), wherever it runs. A unit
that throws is one failed check (`FAIL: unit <name> ended with an error`, `guardUnit` in
{file}`LeanTests/Support/Units.lean`) and the units after it run; a name in `IDEIL_TEST_UNITS` that
matches no unit is a failed check. The stub main installs a hook table that reads no hook, so the
frame loop keeps frames for the probes and the `@text:` targets as the test build does. Single
test modules have selectors of their own for a change's own runs (`IDEIL_LONG_LINES_ZOOM_ONLY=1`,
`IDEIL_WORKSPACE_TOOLCHAIN_ONLY=1`, `IDEIL_MATH_COST_ONLY=1`, `IDEIL_THEME_SLOTS_ONLY=1`, …), and
the long-line bench
runs with `IDEIL_LONG_LINE_BENCH=1` (`IDEIL_LONG_LINE_PROFILE=<kind>`, `IDEIL_LONG_LINE_N`).
Selectors are for a change's own runs only: the stub check `TestEntryPoints` names every `run` or
timing entry point under {file}`LeanTests/` that no main's unit lines reach, so a module only a
selector
runs fails the gate.

A unit whose function's last name component contains `timing` bounds a measured time. These run
in one stage of their own, `gui-timing`, one after the other, each under the machine-wide timing
lock (`/tmp/ideil-timing.lock`), started once the other stages have started and few still run. When
such a check fails while the load average stays above the number of cores (the processes then wait
for a core, and a measured time measures the wait), its unit runs once more; when it fails
again above that load it is reported *not comparable* instead of failed (the stage passes and names
it); at or below that load a failure fails the gate. A latency bound checked outside the timing
stages goes through `loadBoundCheck` ({file}`LeanTests/Support/Units.lean`), which reports a failure
above
that load the same way; the functional half of such a property is a check of its own, with a wait
that does not measure the machine.

The engine suite's scheduling checks (`ideil-engine-test --spawn-class`, the pool bridge) measure
the class a child runs at; they fail with the reason at a raised nice level, which is where a shell
detached with `&` puts its jobs, so a gate is started as an ordinary command. The parity runner's
idle-CPU row is refused at a raised nice level the same way. The smoke flow `child_fds` and
{file}`tests/pty/test_child_fds.py` check that a child gets only its three descriptors and that a
build
ends with the editor.

# Modules
%%%
tag := "arch-testing-modules"
%%%

The test code lives outside the {api}`Ideil` library: {file}`LeanTests/` (the test executables'
mains and
modules, and `LeanTests/Support`, the shared helpers: the check callback and counter, event
builders, mouse helpers, GUI fixtures, temporary directories, and `ctorNames%`
({file}`LeanTests/Support/Ctors.lean`: the constructors of an inductive type read from the type, for
the
tables that must cover every constructor); `LeanTests/Fuzz`, the fuzz harness
and its targets), {file}`tests/` (fixtures, scenarios, the
pty suite, the engine and kernel suites, the GUI scripts and goldens, the terminal harness) and
{file}`scripts/` (the gates and the suite runners). The two production modules written for the tests
are
{api}`IdeilGui.Script` and {api}`IdeilGui.Probe` in the GUI shell, and {api}`IdeilGui.Stub`, the
stub backend.
