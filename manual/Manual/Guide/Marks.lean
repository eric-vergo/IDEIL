/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "What IDEiL's Marks Mean and Do Not Mean" =>
%%%
tag := "marks"
htmlSplit := .never
%%%

A check mark in the editor, a green node on a blueprint site and the word *proved* on a project's
front page each report something a program looked at. None of them says that a theorem of a paper
has been proved. This page says what each mark reports, what it takes on trust, and what no tool
in IDEiL checks. The generated sites link here from *What this means*.

The short version:

* A Lean check establishes a *Lean statement*: a term in Lean's language.
* Whether that statement says what a paper, a docstring or a blueprint says is a judgement a
  person makes by reading both. No tool compares them, and no mark in IDEiL depends on it.
* Every mark is about one build: one Lean version and one set of dependency revisions.

# Seven Things That Are Not the Same
%%%
tag := "marks-kinds"
%%%

:::table +header
* * What
  * Established by
  * Takes on trust
* * No errors
  * Lean's elaborator reported no error for the text as it is
  * the elaborator and every program the file runs while it is elaborated; a `sorry` is a warning,
    not an error
* * Lean's kernel while the file is elaborated
  * the kernel type-checks each declaration it is given as the file is elaborated; it is always
    on. IDEiL shows nothing of its own for it, no mark and no status item: it does not know which
    declarations the kernel saw
  * the kernel, the process it runs in, the file's own code, which can keep a declaration from
    the kernel, and the compiled files of every import, which are loaded and not checked again
* * Accepted by a second checker
  * the file's declarations, with everything they use, exported and checked by con-leche, a
    checker of the Lean toolchain written in Lean (`check: con-leche ✓`). This re-check runs after
    every save, and once after a file is opened or its engine starts again when the file has no
    errors, each time while its tab is shown and its engine is at rest. It counts as an acceptance
    only when con-leche says it accepted every declaration IDEiL wrote into the export
  * the exporter, which runs inside the engine, and con-leche's build (its compiler, runtime and
    arithmetic library, which its own theorem does not cover). On a generated site the checkers
    are the `con-leche` and `con-ron` of the project's own toolchain (the programs found there,
    in the elan folder the environment names, not compared with a recorded hash as the editor's
    checker is): the generator exports the declarations of the site's nodes and the judged
    theorems with everything they use, in the project, in its dependencies and in Lean's own
    library, and each checks the export from its own built-in prelude while the site is
    generated; both take on trust the export, which the generator writes
* * No `sorry`
  * `sorryAx` is not among the axioms the declaration depends on
  * the compiled files, as above
* * Which axioms
  * the list Lean reports (`#print axioms`)
  * the compiled files, as above
* * Same Lean statement as a challenge
  * the solution's theorem and the definitions it uses are the same terms as the challenge's
  * for a site's headline: the compiled files of the build the site was generated from
* * The Lean statement says what the paper says
  * nobody but a reader
  * nothing here
:::

Each row is weaker than it sounds in one way. A declaration without errors may use `sorry`. A
kernel only checks what it is given: a file can switch it off for a declaration
(`set_option debug.skipKernelTC true`), which the second checker catches and the kernel does not.
The second checker trusts the export it is given. An axiom list is read from compiled files. And
a statement that is proved may not be the statement you think it is.

# Axioms
%%%
tag := "marks-axioms"
%%%

IDEiL and the sites sort the axioms a declaration depends on into four kinds:

: The standard three

  `propext`, `Classical.choice` and `Quot.sound`: what ordinary mathematics in Lean uses.

: `sorryAx`

  A `sorry` somewhere in the declaration or in something it uses: the proof is not finished.

: The result of compiled code

  `native_decide` and `bv_decide` compile a computation, run it, and add an axiom that states its
  result, named `<declaration>._native.<tactic>.ax_<n>`. The proof then also trusts Lean's compiler
  and the code that ran. (Lean 4.34 and earlier used the axioms `Lean.ofReduceBool` and
  `Lean.trustCompiler` for this; Lean 4.35 and 4.36 do not have them.)

: Any other axiom

  For example one the project declares. Everything proved from it holds only if it does.

An axiom outside the standard three is never hidden behind a check mark: on a site the node gets
a warning mark that names it, and the headline does not say *proved*.

# In the Editor
%%%
tag := "marks-editor"
%%%

:::table +header
* * You see
  * It means
  * It does not mean
* * `idle` after the engine's name
  * the running engine says it has finished the file as it is now, with the imports as they were
    built when IDEiL last asked it (the list after this table says how long a change outside
    IDEiL can go unnoticed)
  * that the file has no errors
* * `–` (a dim dash) beside a theorem
  * Lean's elaborator finished its proof without errors or `sorry`
  * that con-leche has accepted it: a file can keep a declaration from Lean's kernel. The dash is
    not a tick
* * `✓✓` beside a theorem or a definition
  * a second checker accepted it in this version, with everything it uses (the re-check, which
    runs after each save, and when a file's check ends without errors after it was opened or its
    engine started again). It is the only tick, shown only while the engine says it has finished
    this text; where the gutter is narrow it is drawn as a single tick. A definition without
    problems that no second checker has seen has no mark. Every constant the declaration
    introduced went into the export: a declaration with one that did not has `∅` instead
  * anything about what its statement means, or what it defines
* * `∅` (dim) beside a declaration
  * con-leche accepted what the re-check gave it of this version, and this declaration holds
    something it never sees: an `unsafe` declaration, the body of a `partial` definition, an
    `example` (also one under `#guard_msgs in` or made by a macro: then `∅` is at the command
    that made it), a declaration Lean elaborated whose constant it did not keep (a `recall`), or
    a command of which Lean kept no record of what it elaborated. A press says *not judged by
    con-leche: an `unsafe` declaration is not in the export, so only Lean's own kernel can have
    checked it* (or the same of a `partial` definition's body, of an `example`, of a declaration
    whose constant was not kept; of a command not seen it says *Lean kept no record of what this
    command elaborated*)
  * that it was checked by a second checker, or that it is wrong. It is not a tick
* * `?` beside a declaration
  * it uses `sorry`, itself or through something it uses
  * that it is wrong
* * `check: con-leche ✓ 3066`
  * the checker accepted the file's declarations and what they use: 3066 declarations
  * that the imports it did not need were checked
* * `check: partly judged: con-leche accepted 4, 2 not judged`
  * the checker accepted the file's declarations it was given (4 of the file's declarations in
    full) and what they use, and 2 items of the file are not in the export (`unsafe`
    declarations, `partial` definitions' bodies, `example`s)
  * that the whole file was checked by a second checker: there is no tick
* * `check: skipped: the file uses sorry`
  * the checker gives no verdict on a file with a `sorry`, so nothing was re-checked
  * that the proofs without `sorry` in the file are wrong
* * `check: no answer: fuel exhausted: whnfCore`, `K-` on a tab
  * con-leche gave no answer: here its fuel ran out on a proof (a deep `decide +kernel`
    computation) that Lean's kernel accepted. Also for a declined file (an axiom it does not
    take) and a run that ended without a verdict
  * that the file is wrong: it is neither accepted nor rejected
* * *Goals accomplished*
  * no goals remain at this point of the proof, as Lean's elaborator sees it
  * that the theorem's declaration is finished
* * `–` (a dim dash) on a tab
  * Lean's elaborator reported no errors or warnings for the tab's text as it is now, with its
    imports as they were built when IDEiL last asked the file's engine
    ({ref "files"}[Files, Tabs and Editor Groups] lists the tab's states)
  * that con-leche accepted this version: an unsaved file, and a file checked with the re-check
    switched off, never get more than this. It is not a tick
* * `✓✓` on a tab
  * no errors or warnings, the file is saved, and a second checker accepted this same version
    (the re-check). Only the tab you are working in can show it: the tab in front of the
    editor group that has the focus, whose engine IDEiL reads all the time
  * anything about another tab, an earlier text, or imports that were edited but not built again
    (Lean itself would still use the built ones). A file with an item the re-check never sees
    (an `unsafe` declaration, a `partial` definition's body, an `example` wherever Lean
    elaborated it) never shows it, except for an `example` that a command's own code
    elaborates and then removes Lean's record of (Known Limits)
* * `K∅` (dim) on a tab; in the GUI a closed eye
  * no errors or warnings, the file is saved, con-leche accepted the declarations it was given of
    this same version, and the file holds items it never sees. The hover says *con-leche accepted
    N declarations of this saved version; M items were not judged (…): not in the export, so
    only Lean's own kernel can have checked them*, naming the first three
  * that the file was checked by a second checker as a whole: it is not a tick
* * `·` (a dim dot) on a tab
  * the tab is not in front, and it had no errors or warnings when it last was. That is all it
    says: whatever the tab showed then (`✓✓`, `–`, `K⟳`, `K-`) is this one mark, in the
    dim colour, because nothing confirms a file while you are not looking at it. The warning
    colour of `K-` (the re-check gave no verdict) goes with it, as its claim of a clean check
    does; it is back when the tab is shown. A rejection by the re-check (`K✗`), errors and
    warnings stay on a hidden tab, as do `?`, `Δ`, `⊘` and `L?`. The dot sits right after the name;
    an unsaved tab's larger dot is at the tab's right edge, where its close button goes. Show the
    tab and
    its engine is asked again before any tick is drawn; when nothing changed the tick is back at
    once, without a new check of the file
  * that the file is checked now, or that a second checker accepted it: a hidden tab never
    shows a tick. Errors and warnings of a hidden tab are still shown as counts
* * `⟳` on a tab
  * on the tab you are looking at: its file is being checked, or its check has ended and IDEiL
    is still confirming what it rests on (its imports, Lake's answer). On any other tab: its
    engine itself says it is checking, read within the last second
  * that anything is wrong, or that a hidden file is checked while you wait: a hidden tab whose
    check ended unread says `?` or `Δ`, never `⟳`
* * `Δ` on a tab
  * its text changed since its last check, while it was not shown; it is checked when the tab is
    shown
  * that it has a problem
* * `?` on a tab
  * no running engine stands behind what the tab showed (an import was built again; the
    project's `lean-toolchain` or lakefile changed; its engine ended, does not answer, or
    started again by itself; its second check had not ended when you left the tab; no engine is
    kept for it, as after a rename; the same file is open in another tab); it is checked again
    when the tab is shown
  * that it has a problem
* * `[no project settings]` after the engine's name, `L?` on a tab (a question mark in the
    window)
  * Lake gave no answer for the file (an import is not built, Lake's lookup failed, took longer
    than its limit or was stopped), so the engine elaborated it without the options the project
    sets and against the built files it could find. Errors found that way are shown as errors.
    Nothing else is: no dash and no tick on the tab or beside a declaration, and the check
    item reads `- (no project settings)` where it would hold a tick. The tab's hover
    gives Lake's reason. {cmd}[Lean: Restart Engine] asks Lake again; a build IDEiL ran does so
    by itself
  * that the file is wrong, or that it is right: with the project's own options Lean may accept
    what was refused here and refuse what was accepted
* * `⟳ [awaiting Lake]` after the engine's name
  * the file's engine started at once with the settings Lake gave another file of the project
    and has finished, and Lake's own answer for this file has not arrived yet. Until it does the
    file is shown like one Lake gave no answer for: errors as errors, no dash and no tick on the
    tab, beside a declaration or in the check item. When the answer differs the
    engine starts again with it. While Lake's lookup itself runs (the engine is not started
    yet, as after a change of the project's settings) the tab says `⟳` and nothing positive
    stands beside a declaration either, whatever the tab showed on its last visit
  * that anything is wrong: it lasts as long as one Lake lookup
* * *Printed statements match* in the Comparator audit
  * the two open files declare the same names with the same printed types, without `sorry` or an
    extra axiom ({ref "comparator"}[The Comparator Audit])
  * that the terms are the same: two different terms can print alike. It is a drafting aid
* * *matches* in Verify This Build
  * the files of this copy of IDEiL are the ones its build manifests list
  * anything about a Lean project
:::

A re-check is about the saved file: with unsaved edits the label reads `check: - (unsaved)`. The
label keeps its `✓` only while the tab's double tick could be shown for the same reason: after an
Undo back to the saved text it reads `check: - (text changed)` until the next save, and while the
engine checks the file again or has stopped, `check: - (not confirmed)`. The tick beside a
declaration follows the same rule: it is gone while the file is checked again, while a re-check
runs, and with unsaved edits.

A mark is the word of an engine that still serves the tab, and no tab keeps one of its own:
each time a mark is drawn it is taken from what the engine of the tab's file says then, of that
tab and of the very lines the engine was given, and a positive mark (the tick, the dash) is drawn
only for the tab you are working in, whose engine IDEiL reads all the time; in a
split window that is the tab in front of the group that has the focus, and the tab shown in the
other group shows `·` and no marks of that kind beside its declarations. Beside a declaration,
such a mark also needs the engine to have confirmed a finished check since the tab was shown:
from the moment you show a tab, restart its engine or stop trusting its folder, until its engine
confirms again, the gutter shows only what was found wrong and the declarations still being
elaborated, never a tick or dash of the visit before. While a file you have edited is
checked again, the dash beside a declaration above the edit stays: the engine confirmed this visit
and the text up to it is unchanged. When that engine goes
away or holds something else, the mark is gone with it: a tab whose file or folder you rename in the
Explorer says `?`
until it is shown and checked under its new name; after {cmd}[Workspace: Manage Trust…] and
*Stop Trusting* every Lean tab of the folder shows `⊘`, the hidden ones too; and when IDEiL
replaces a file's worker (it grew too large, or did not stop) nothing the worker before said
counts for the new one: the tab reads `⟳` and the ticks are gone until the new worker has checked
the file and the second checker has accepted it again. The dim dash beside a declaration is shown
only while an engine checks or has checked the file: not while the file's engine is stopped, the
tab says `?`, or the folder is restricted.

Some things change without anyone telling IDEiL, and it finds them by asking; until it has
asked, a mark is the one from before.

* *The tabs that are not in front* show no tick, so nothing below can leave a wrong tick on
  them. Their engines are read once a second: a hidden tab whose worker ended turns from `·` to
  `?` within about a second in the terminal UI (the window redraws a mark that changed with
  nothing typed or moved at most twice a second, so there it can take half a second more).
  Their engines are asked about their imports only when a build IDEiL ran ends; anything else
  is found when the tab is shown.
* *A worker that stops answering without ending* (it is stopped, or hangs) after it finished
  the file you are looking at: found when IDEiL next asks about the imports and gets no answer
  for a second and a half, which is within about three and a half seconds. The tab says `?`,
  "its engine does not answer", the engine item reads `○ (not answering)`, and the dashes
  beside its declarations go. The file shown next is not held up by it, nor is its second check:
  a re-check that is out with that worker is given up when another tab asks for one, and runs
  again when its own tab is shown. A worker that stops answering while it is still checking the
  file reads as checking. If it was stopped while its tab was not in front, nothing finds it
  until the tab is shown; a re-check of another tab can then wait for it (its 30 s limit, and
  up to ten minutes for a large export). {cmd}[Lean: Restart Engine] on that tab, or closing it,
  ends the wait.
* *The project's settings*: `lean-toolchain`, the lakefile and `lake-manifest.json`, of the
  project and of every package it has on disk (one required by path, one cloned under
  `.lake/packages`). A change is noticed within two seconds: the file you are looking at
  is checked again by itself, with the project's settings read again, and every other tab of
  the project says `?` until you show it, also when the change would not alter that file's
  result.
* *An import built again outside IDEiL*: within two seconds for the file you are looking at.
  This holds also when the file was checked while the build was still writing its imports and
  the check could not load them: what it looked for is watched, and when the build has written
  it the file is checked again by itself, with no Restart Engine.
  An imported source that is edited and not built changes no mark: Lean itself would still use
  the built file.
* *A symbolic link on the path of the tab you are looking at, given another target*: the path is
  looked at again every 250 ms, and the file the tab now names is then checked. In the terminal
  UI that is within about a third of a second (250 ms plus a poll at most 50 ms later). In the
  window the bridge is polled every 100 ms while input or frames are recent and every 200 ms
  otherwise, so the change is noticed within about 450 ms, and a mark that changed with nothing
  typed or moved is drawn at most half a second after that. These figures are derived from the
  loops' constants, not measured.
* *A project on another Lean version* is checked by that version's own language server. A
  build made outside IDEiL is not noticed there, also for the file you are looking at.

One file has one tab. Opening a file that is already open under another spelling of its path
(through a linked folder, as `/tmp/…` and `/private/tmp/…`, in another letter case on a volume
that ignores case), also from the command line or a saved session, shows the tab it has.

# Known Limits
%%%
tag := "marks-known-limits"
%%%

What the marks above leave out, and stays so:

* A project whose theorems the second checker declines (for example a Mathlib project in
  `module` form, where it reports a non-standard axiom) settles its files at `K-` and never shows
  `✓✓`; the reason is in the tab's hover.
* The second checker never sees an `unsafe` declaration, a `partial` definition's body (the
  opaque constant of its name is checked; its body is the compiler's helper, which is left out)
  or an `example` (it adds no constant). The compiler's copy of a recursive definition is left
  out too; the definition itself is checked, so it is not counted. A declaration whose compiled
  code an `@[implemented_by]` or `@[extern]` replaces, an `opaque` constant and an `initialize`d
  reference are checked by their definitions in Lean's logic, not by the code that runs, which
  may be an `unsafe` function: such a declaration keeps its tick.
  Commands that are not declarations (notation, macros, `initialize`, `run_cmd`) are not
  counted as declarations; the safe constants they add are in the export.
* IDEiL finds an `example` wherever Lean records that it elaborated one: written in the file,
  under `#guard_msgs in`, `open … in` or `set_option … in`, made by a macro or `macro_rules`,
  or elaborated through `elabCommand` by `run_cmd`, an `elab` command or a tactic. It also counts
  a declaration Lean elaborated whose constant was not kept (a `recall`, or a command that puts
  the environment back) and a command of which Lean kept no record (information trees switched
  off). It cannot see an `example` that a command's own code (a command elaborator, `run_cmd`, a
  tactic) elaborates and then removes the record of: by switching information trees off around
  it (`withEnableInfoTree false`, or the same done by hand), by emptying, replacing or putting
  back Lean's information state or its whole saved state, by calling `elabCommandTopLevel` after
  it, or by adding the declaration with `addDecl` and putting the environment back. A file that
  does this can show `✓✓`; the tick then covers every declaration that stayed in the file's
  environment, not what that code checked and threw away.
* A project on another Lean version runs on that version's own language server: its strongest
  mark is the dash `–`, it has no gutter marks, and a build made outside IDEiL is not noticed
  there. One server serves every file of the project, so a hidden tab keeps its `·` when only its
  file's worker inside the server ended, until the tab is shown.
* Any change of a project's settings (`lean-toolchain`, a lakefile, `lake-manifest.json`, also a
  package's) makes every tab of the project be confirmed again when it is shown, also when the
  change would not alter that file's result.
* An imported source that is edited but not built changes no mark.
* Imports are identified by their modification time and size, not by their contents: a rebuilt
  import that keeps both is not noticed. A file written while or after the import was loaded
  counts as changed. The toolchain's own library (Lean's files, not Mathlib) is assumed not to
  change while IDEiL runs, and is not watched.
* A file on disk is identified by its modification time. One replaced by another file with the
  same time, to the nanosecond, is not noticed, and until the next look at the disk (about every
  two seconds) a tab still shows the mark from before. A file that changed and can no longer be
  read (not UTF-8, too large) keeps its tab's text as unsaved changes, and the message line says
  why.
* The scan of a project's settings follows at most 64 package folders, reads at most 1 MiB of a
  file and 8 MiB in all, and compares a 64-bit hash of each file's text (not a cryptographic one:
  a pair of texts made to collide is not defended against) together with its time and size. A
  file that a Lean lakefile imports, a toolchain that elan picks for a project without a
  `lean-toolchain`, and a package required by a path the lakefile computes are not compared.
  Lake's answers that IDEiL keeps for a project are used again only while those files are the
  same, their texts included.
* A file reloaded from disk is not checked again by the second checker: after a change made
  outside it stays at the dash until you save it here or its engine starts again. In a tab that
  is not in front, the new text is confirmed only when the tab is shown (it says `Δ` until then).
* An earlier acceptance of identical text is not reused. After an Undo back to text the second
  checker accepted, the tab shows the dash until the next save. A file written again on disk with
  the very text its tab holds is a reload too: the tab shows the dash, and the tick returns after
  the re-check (a save, or a new run of its engine).
* The second checker checks the saved file and the imported declarations it uses, in the
  engine's own process, which runs the project's macros and `run_cmd`s; imported declarations the
  file does not use are not checked. A declaration forged with the kernel switched off is
  therefore caught only when the file is saved with the re-check on: unsaved, with the re-check
  off, or on another Lean version, the dash claims only that Lean's elaborator reported no
  errors, which is true of that text.
* A deep computation can be beyond con-leche: a `decide +kernel` proof Lean's kernel accepts may
  exhaust its fuel, and the file then says *con-leche gave no answer* and has no tick.
* A declaration whose `sorry` follows an error elsewhere in the file shows no mark (a heuristic:
  the error makes the elaborator use `sorryAx`); the tab shows the file's errors either way.
* Two tabs of one file can come to exist after both are open (a link created or given another
  target, Save As onto another spelling). They do not share a buffer: the engine holds the text
  of the one shown last, only that tab can show a mark, and the other says `?`.
* The Sorry Tracker is a text search, and the Comparator audit compares printed types, not
  definition bodies.
* Re-checks run one at a time for the whole editor. A re-check out with a worker that stopped
  while its tab was hidden is not found before that tab is shown, and holds the next one up to
  its limit; Restart Engine on that tab, or closing it, ends the wait.

# On a Generated Site
%%%
tag := "marks-site"
%%%

The site of a blueprint, and the site IDEiL generates for a project without one
({ref "blueprint-generated-site"}[A Site for Any Project]), show a status for every node. *What
this section says of a site's marks holds for the sites of the generator with the two-checker
replay*: those IDEiL generates from code with its bundled generator, and written blueprints a
project builds with the fork's VersoBlueprint at the revision IDEiL pins. A project
that pins upstream verso-blueprint or another revision (the fork's Lean 4.35 revision included)
builds its site with that generator, whose
*proved*, check marks and green fills follow its own rules: one checker behind them, or no replay
at all. When IDEiL serves a site it reads which generator wrote it from the site's Project Stats
page (its schema, which must be exactly 9, the schema of the generator IDEiL ships); for a site
whose page has another schema (a site of an earlier revision of the fork has schema 8), or that
has no such page, the row above the page in IDEiL's own window says *This site's marks come
from the project's own generator (…); IDEiL has not checked them*, with the reason. VS Code has
no such row. The page is the generator's own record: a generator that writes a false one is not
detected, and a page opened in the system browser has no row. The generator reads the status from
the compiled files of the build, and it runs a *kernel replay*: it loads the compiled modules,
exports the Lean declarations of the site's nodes and the theorems the headline judges together with
every constant they depend on (in the project, in its
dependencies, Mathlib included, and in Lean's own library), and the project toolchain's two
checkers, `con-leche` and `con-ron`, each check all of them again, starting from its own
built-in prelude. A site says *proved*, and draws a check mark or a green fill, only for a
declaration that replay covers and both checkers accepted, and under which it found no axiom
outside Lean's standard three: a declaration that rests on another axiom is not exported and
not checked. The Project Stats page has a band *Kernel replay* with its result, each checker
with its Lean version and the first digits of its program file's SHA-256, how many constants
were checked and where they come from, the declarations checked and those left out, and what a
replay leaves trusted: the export as the generator writes it, `con-leche` (written in Lean)
with the Lean compiler and runtime it is built with, `con-ron` (written in Rust) with the Rust
compiler and allocator it is built with, and Lean's elaborator for the step from the source to
the compiled file. `con-ron` is a second implementation of `con-leche`'s design, so a flaw in
that design is not caught by running both. Constants that no node and no judged theorem depends
on are not checked.

: `✓` on a node

  The node's Lean declarations, with everything they use, contain no `sorry`, and the kernel
  replay checked them with everything they depend on, and both checkers accepted. A theorem's
  tooltip says *Lean proof complete … checked again by con-leche and con-ron (Lean 4.36.0), with
  everything it depends on, and both accepted it*, a
  definition's *Lean definition complete*; a definition is never called proved.

: `◇` on a node

  No `sorry`, as the compiled files report, and no accepted replay behind it. The tooltip says
  why: the project's Lean ships neither checker, the replay did not finish within its time
  limit or went over its memory limit, it was switched off, the site was built without one, a
  module has compiled files in two places, or the declaration is not in the compiled modules
  that were loaded.

: `⊘` on a node

  A kernel checker rejected the build, or the two checkers disagree on it. No node keeps a check
  mark then: a checker names the first declaration it rejects, so what else it would have
  rejected is not known. The problem can be in a
  dependency: a proof that rests on a declaration the kernel never saw is rejected wherever that
  declaration is.

: `◌` on a node

  The node's Lean source, or the source of a module of the project that its module imports,
  directly or not, changed since the build, or no build record says which source was compiled.
  What the compiled files report, and what the replay checked, is about the modules as they
  were built, not the sources as they read now, so nothing about the node is shown as checked;
  the tooltip names the module that changed. When such a module is one the solution of a
  Comparator challenge rests on, the headline is *Not compared* and names it: build the
  project again after an edit.

: *Lean complete* on the Project Stats page

  A count of nodes whose Lean code has no `sorry`, as the compiled files report it, with or
  without a replay. No count is called proved.

: `⚠` on a node without a `sorry`

  The Lean code rests on an axiom outside the standard three, or on the result of compiled code.
  The tooltip names it and says that the replay checks only what rests on Lean's standard three
  axioms alone, so the node was not checked and is never green: its fill in the dependency
  graph is grey, and one such node keeps the site's counts, bars and legends grey, with a
  sentence that says so.

: *Lean statement proved* in the headline

  The solution states the same Lean terms as the challenge the band is about, without `sorry`
  and without an axiom the challenge does not permit ({ref "blueprint-stats-headline"}[The
  Headline and the Comparator Challenge]), and both checkers of the kernel replay accepted the
  solution's theorem with every constant it depends on, in the project, in its dependencies and
  in Lean's own library. The comparison and the axioms are taken from the same loaded modules
  as the export that was checked. `lake comparator` does more: it builds the project from its
  sources in a sandbox, and with `--paranoid` runs five more checkers
  (`leanchecker-paranoid`, `lean4lean`, `nanoda`, `con-leche`, `con-ron`). Run it, on Linux,
  before you rely on
  a result.

: *Not accepted: a kernel checker rejected this build* in the headline

  The comparison's conditions are met, and the replay rejected the build (one checker or both;
  when one accepted and the other rejected, the headline says *the two kernel checkers disagree
  on this build*): the card shows the rejecting checker's message, which names the declaration.
  This is what a proof that rests on a declaration the kernel never saw looks like, in the
  project or in a dependency.

: *Same Lean statement as the challenge; no sorry; permitted axioms …* in the headline

  In full: *Same Lean statement as the challenge; no sorry; permitted axioms: as the compiled
  files report, with no verdict of a kernel replay* (a replay was started and stopped) or *…,
  not replayed by a kernel* (nothing was replayed). The comparison's conditions are met and no
  replay gave a verdict that covers the theorem; the line under it says why.
  It is not *proved*.

: *…; not checked by the kernel replay: it rests on an axiom …* in the headline

  The comparison's conditions are met as the compiled files report, but the theorem rests on an
  axiom outside Lean's standard three, which the verdict names, also when the challenge permits
  it. Both checkers decline an export that uses such an axiom, so the theorem was not checked
  and is not *proved*.

: *Informal statements: 20 of 52 nodes have one*

  A count of nodes with prose. It is followed by *No tool has checked any of them against the
  Lean statements*, which is always true.

: Numbers

  A written blueprint numbers its statements as its author chose. A site generated from code
  numbers nothing: its nodes are named by their declarations, so that no number there can be
  taken for the number of a result in a paper.

: *This page reports on one build*

  The Project Stats page names the Lean version and the dependency revisions under the project's
  name. A port to another Lean version, or the same project with other revisions, is another
  build; a site made from a port says nothing about the original release.

: The checkers a site names

  The site's two checkers are the project toolchain's own `con-leche` and `con-ron`, found in the
  project's installation under elan, whose folder (`ELAN_HOME`) the environment IDEiL was started
  with decides. They are not pinned or compared with a recorded hash, as the editor's second
  checker is: an elan folder whose toolchain holds other programs under those names makes the
  site report their answers. The Project Stats page names each with its Lean version and the
  first digits of its program file's SHA-256.

# Informal Text Beside a Lean Statement
%%%
tag := "marks-informal"
%%%

Informal text is shown with its source, wherever it stands beside Lean code:

:::table +header
* * Label
  * Where the text comes from
* * *Informal statement from the blueprint*
  * a statement written in a Verso blueprint
* * *… from the project's TeX blueprint*
  * a `leanblueprint` folder's TeX
* * *… from a blueprint attribute*
  * the docstring inside a `@[blueprint]` attribute
* * *… from the docstring*
  * the declaration's docstring
* * *Docstring in the challenge*
  * the docstring of a theorem in the Comparator challenge
* * *Author's claim*
  * the project's `informal-claims.json`
:::

Beside each stands the sentence *No tool has checked that this text says the same as the Lean
statement.* On chapter pages it is shortened to *not checked against the Lean statement*.

## Saying Which Result a Declaration Is Meant to State
%%%
tag := "marks-claims"
%%%

A project can name the result of a paper that a declaration is meant to state, with the paper's
own number, in a file `informal-claims.json` at its root:

```
{
  "source": { "title": "…", "authors": "…", "version": "v2", "url": "https://…" },
  "claims": [
    { "declaration": "Project.main_theorem",
      "reference": "Theorem 2.2",
      "statement": "The informal statement, as plain text.",
      "attestations": [
        { "by": "A. Reader", "date": "2026-01-31", "note": "compared with v2" } ] }
  ]
}
```

Only `declaration` is required. The site shows the claim under the caption *Author's claim* on the
headline card, in the node's view and on its chapter page: the reference, the statement, and the
unchecked sentence. The file is separate from a challenge's `comparator.json` on purpose: that file
configures a
judgement a tool makes, and nothing in a claim is judged.

An *attestation* records that a named person says they compared the claim with the Lean
statement. It is shown as *Attested by A. Reader, 2026-01-31: compared with v2*, followed by *An
attestation is a person's statement, not a check.* IDEiL does not verify who wrote it, and no
mark, colour or count changes because of it. Without one the site says *Nobody has recorded
comparing it with the Lean statement.*

# Before You Rely on a Result
%%%
tag := "marks-rely"
%%%

1. Read the Lean statement, and every definition it uses, yourself. The headline card lists the
   challenge's definitions for this.
2. Look at the axioms.
3. Look at the *Kernel replay* band: accepted, by which checkers, how many constants and from
   where. Then, on Linux, run `lake comparator` in the project (or `lake check` for a project
   without a challenge). They build from source in a sandbox.
4. Compare the Lean statement with the paper's. This is the step no program does.

Opening a project you did not write runs its code when it is built:
{ref "workspace-trust"}[Workspace Trust] is about that.
