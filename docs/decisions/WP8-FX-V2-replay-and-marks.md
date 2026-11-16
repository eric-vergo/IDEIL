# WP8-FX-V2: a kernel replay behind "proved", and a mark that is not a tick

Status: accepted (round 8, batch FX-V2). It closes the three places where a display said more
than was established, or contradicted the documents, that the review packet
(`docs/review/round8/proved-packet/`) found: `MATRIX.md` row M10, `MARKS.md` O-1 and O-2. It
changes two earlier decisions: `WP8-R8-X5-what-proved-means.md` (the headline's "proved", item 6 of
the vocabulary and default 2) and `WP8-FX-V-verdicts-and-permits.md` (the weaker positive mark).
The rule is the one those adopted: a display says what was looked at, by what, and no more; a
positive statement is never inferred from the absence of bad news.

## 1. A site says "proved" only after a kernel replay

**What was wrong.** The headline's "Lean statement proved" and a node's check mark were computed
from compiled modules alone: same statement, no `sorry`, permitted axioms. A solution that proves
its theorem from a constant added with the kernel switched off (`set_option debug.skipKernelTC
true` with `Lean.addDecl`) has all three, so the site said "Lean statement proved", "no axioms"
and "Lean proof complete" for a proof the toolchain's `leanchecker` rejects. The footnote was
true; the badge was not.

**What is computed now** (fork: `Informal.Stats.replayBuild`, `Informal.Replay`). While a site is
generated, the generator runs the toolchain's own `leanchecker` on the project's own compiled
modules: the project's modules in the environment the site is generated from, the modules the
Comparator solution rests on, and every module of the project those import. For each module
`leanchecker` loads the imports and checks every constant the module adds again in Lean's kernel,
in a process of its own. Lean 4.35.0 and 4.36.0-rc2 both ship it in the toolchain's `bin` (with
`leanchecker-paranoid`, `con-leche`, `con-ron`, `lean4lean`, `nanoda_bin`); its source is the
toolchain's `src/lean/LeanChecker.lean`, the same in both.

- **"Lean statement proved"** needs the comparison's conditions and an accepted replay that
  covers the modules the solution rests on. **A check mark on a node** needs Lean code without
  `sorry`, no axiom beyond the standard three, and an accepted replay that covers the node's
  module.
- **Rejected**: the headline says "Proof rejected by the kernel checker", with the checker's
  message, in the error colour; every node that would have had the check mark gets `⊘` "not
  accepted: leanchecker rejected this build (module M)". The checker stops at its first
  problem, so which other modules are sound is not known; no node keeps a positive mark.
- **No verdict** (no checker found, stopped at the time limit, switched off, the checker could
  not run, or a generator that ran no replay): "Same Lean statement as the challenge; no sorry;
  permitted axioms: as the compiled files report, not replayed by a kernel", with the reason
  under it; nodes get `◇` "without sorry, as the compiled files report; not replayed by a
  kernel (reason)".
- The Project Stats page has a band "Kernel replay": the result, the checker with its Lean
  version, its message, the modules replayed, and what a replay leaves trusted.

**What stays trusted after an accepted replay**, as the page says it: the checker and Lean's
kernel in it (a kernel bug is shared with the elaborating `lean`); the compiled modules of
everything outside the project (Lean's own library, Mathlib, other dependencies), which are
loaded as imports and not replayed; and Lean's elaborator for the step from the source text to
the compiled module (the replay is of the `.olean` files, as they were when the site was
generated; no exporter is involved on this route). It says nothing about what a statement
means. `leanchecker --fresh` and `lake comparator` replay the imports too; neither is run.

**Where it runs.** In the generator (`vbp build` passes `--kernel-replay` to the project's
generator; `vbp code-site` replays unless `--no-kernel-replay`), so a site built outside IDEiL
says the same. IDEiL's generation of a site from code gives the generator the project's Lean
installation (`LEAN_SYSROOT`), where the generator finds the checker; nothing is asked of elan. A
written blueprint is built by the project's own VersoBlueprint, so its site gains the replay when
the project moves its pin.

**Is replaying every module affordable?** Measured with the pinned toolchain's `leanchecker`, one
run each, whole project, on the development machine under other load (load average 12 to 15 of
24 cores):

| Project | Modules replayed | Wall | CPU (user + system) |
|---|---|---|---|
| the example port (`OAI.FiniteCongruence`) | 3 | 7 s | 7 s |
| Rokicki's constant, with its blueprint | 17 | 35 s | 213 s |
| Noperthedron, with its blueprint | 63 | 158 s | 795 s |
| the Prime Number Theorem project copy | 104 | 267 s | 1,617 s |

Most of the CPU is system time: `leanchecker` loads the whole import closure once per module,
all modules at once. The cost is paid once: an accepted module is recorded under a SHA-256 key
of its compiled files, the keys of the project's modules it imports, the checker and the
sizes and modification times of the compiled modules outside the project, and a later build
replays only what changed and what imports it. `leanchecker` also looks for each of its
arguments in every directory of the search path (ten seconds per argument on Mathlib), so the
generator names the modules by as few prefixes as cover exactly them and orders the search path.

So: **every project module is replayed by default**, at a lower priority (`nice`), with a time
limit; a replay stopped at the limit is the stated state "did not finish within N s", never
accepted. The generator's own limit is 900 s. IDEiL's generation of a site from code gives it
480 s (`Ideil.Project.CodeSite.replaySeconds`: two minutes less than the ten minutes the
generator may run, so that a replay that does not finish still leaves a site that says so). A
project of Mathlib's size will not finish and gets the neutral words with that reason;
`VERSO_BLUEPRINT_KERNEL_REPLAY_SECONDS` in IDEiL's environment sets another limit.

Alternatives weighed: replaying only the solution's closure (the headline would be covered, but
node marks would need a second rule; the whole project costs little more for the projects
measured); `leanchecker --fresh` on the solution (replays Mathlib: far beyond a site build);
running the replay in IDEiL instead of the generator (a site built with `vbp build` outside IDEiL
would keep the old badge); keeping "proved" with a stronger footnote (a badge is read before its
footnote: this was the defect); a 64-bit hash for the record (Lean's `Hashable`: a module must
not be taken for another, so the record uses SHA-256).

## 2. The `elaborated` state claims no kernel verdict, and is not a tick

**What was wrong.** The hover of the dim tick and the manual said "accepted by Lean's kernel
while it was elaborated". The state's own definition says it claims no kernel verdict: IDEiL
does not know, per declaration, whether the kernel saw it, and the forged constant of the test
never reached one.

**The words.** `elaborated` now claims exactly: "Lean's elaborator reported no errors or
warnings for this text; not checked by a second checker: WHY". Nothing in that state uses the
words kernel, accepted, verified or proved: the tab's hover and toast, the gutter's message
("no errors reported by Lean's elaborator; not checked by a second checker"), the manual.

**The glyph.** The state is no longer a tick. On a tab and in the gutter it is a dash (`–`,
the codicon `dash`), dimmed; the double tick, in the success colour, is the only tick, and it
means one thing: a second checker accepted this saved text.

The argument. A tick is read as "this is right", whatever its colour and whatever its hover
says; the earlier defect was exactly a dimmed tick beside a forged theorem. What the state
establishes is the absence of bad news from one program, the elaborator, which also runs the
file's own code. The project's rule gives that no positive mark. Against the change stood that
this is the state most users are in most of the time (they type; the re-check runs on save),
and that a mark they see constantly should be calm: a dash is as calm as a dim tick, and it is
honest about being the lesser state. It also makes the two states differ by shape at every
gutter width and for a reader who does not see colour, which the dim and the green tick did
not. A ring was rejected because the engine item already uses `○` for an engine that is not
up; a dot because the tab's unsaved mark is a dot; no mark at all because "finished without a
report" and "not looked at yet" must stay distinguishable.

In the gutter an accepted declaration now always has the double tick's meaning: the GUI draws
`check-all` where the column has room and `check` where it has not, and both are ticks; a
declaration that only elaborated has the dash. A definition accepted by the second checker has
the same mark as an accepted theorem.

## 3. The kernel switched off: one story

**What was wrong.** With `IDEIL_KERNEL=skip` the re-check still ran and accepted; the gutter
showed double ticks, the tab `K-` "not checked by the kernel", and the manual said nothing
checked the declarations.

**Now.** The mark follows the rule: what counts is what was checked. A saved file the second
checker accepted is `✓✓` on its tab as in its gutter, and the hover says both things: "…
re-checked by a second checker (the re-check on save), which accepted it; Lean's own kernel was
switched off while it was elaborated". Without that acceptance the tab is `K-`, in the warning
colour: "No errors or warnings from Lean's elaborator; Lean's own kernel is switched off, and
no second checker has checked this text: WHY". The status items say the same in parts
(`kernel: NONE`, `check: con-leche ✓ N`), and the manual's row for `kernel: NONE` says what was
skipped (the kernel inside the elaborating process), what still runs (the re-check after a
save) and what the mark then is.

## 4. Smaller ones

- The two meanings of `?` on a tab have marks of their own: a text changed since its last check
  is `Δ` (the codicon `diff-modified`), a check that is no longer confirmed stays `?` (the
  codicon `question`; both were the codicon `history`); each hover gives the specific reason.
- A headline is called proved only when the solution module itself is among the replayed
  modules, and a node whose declaration has no known module (declared in the file that captured
  the site's data, which need not be compiled) keeps the neutral mark.
- The error message of a worker that stops again after its one automatic restart says so
  ("… (stopped again after its one automatic restart; Cmd-R restarts)"). Not seen in a run.
- The manual's page on the window gives both meanings.
- The figure of the tab's states (`verdictPicture`) reads the first clause of each
  constructor's doc string; the doc strings now start with a clause that reads on its own.

## Not closed

- The dependency graph's fills, the progress bars of the Project Stats page and the Blueprint
  Summary ("Lean complete", "Fully closed") are drawn and worded from `sorry`-freedom as the
  compiled files report it, on every site, also one whose replay rejected the build. They carry
  no check mark and never say proved, and the page's explanation says that the count is not a
  check by a kernel; a reader who goes by colour still sees green on a rejected build.
- A node whose Lean code is written inside the blueprint's own text (a literate code block) has
  no module recorded with it: it gets the check mark under an accepted replay, which covers the
  chapter modules; a block in a file that is run as a script and never compiled would not be
  covered and would still get it.
- The fork's `ProvedStatus.proved` and the data token `proved` of a declaration's status in
  `code-site.json` keep their names: they are data, not shown.

## Defaults taken, pending the owner's review

1. Every project module is replayed by default; the limit is 900 s.
2. A rejected replay takes the positive mark from every node of the site, not only from the
   nodes of the rejected module.
3. The neutral node mark is `◇`; the rejected one `⊘`.
4. The elaborated state is a dash; the double tick stays double (a single green tick would now
   be unambiguous too).
5. With the kernel switched off, an accepted re-check gives the double tick (the alternative:
   keep a warning mark as long as the kernel is off, whatever the re-check says).
6. The site's counts keep the words "Lean complete" and the bar its colours: they count
   `sorry`-freedom as the compiled files report it, and the page says so; no count is called
   proved.
7. The replay's record is written into the project's build directory by `vbp build`; IDEiL keeps
   it with the generated site instead, so that generating a site writes nothing into the
   project.
