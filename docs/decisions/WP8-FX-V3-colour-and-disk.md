# WP8-FX-V3: colour follows the replay, and a tab follows its file

Status: accepted (round 8, batch FX-V3). It closes what `WP8-FX-V2-replay-and-marks.md` left open
about what the marks claim. The rule is unchanged: a display says what was looked at, by what,
and no more; a positive statement is never inferred from the absence of bad news; colour counts
as a statement.

## 1. A site's success colours follow the kernel replay

**What was wrong.** The dependency graph's fills, the progress bars and the Blueprint Summary's
cards were green from `sorry`-freedom alone, also on a site whose replay rejected the build or
ran none.

**The rule.** A success colour is drawn only where a kernel replay accepted the Lean code
concerned.

- **A node** (its fill and border in the graph, its mark, the status chips of its Lean code): the
  check mark's rule. Green needs Lean code without `sorry` and an accepted replay that covers the
  module of every Lean declaration of the node. The graph's darker fill, "dependencies too",
  needs the replay to cover every node the node depends on as well; otherwise the node is drawn
  as complete on its own.
- **Counts, bars and legends** are about every node at once: green only when the replay
  accepted the build and leaves no node with Lean code uncovered. Otherwise grey, each entry
  with "as the compiled files report, not replayed by a kernel", and the reason once per page.
- **After a rejected replay** nothing is green; the headline and the sentence beside the counts
  are in the error colour, fills, bars and cards are grey, and the entries say "this build was
  rejected by the kernel checker".

**Per-node colour on a partly rejected project: no.** `leanchecker` stops at its first problem.
The result of a rejected replay records no module as accepted, and which declarations rest on
the rejected one is not known. So a rejection stands against every node, as it already does for
the check mark. Per-node colour exists only under an accepted replay, for the nodes it does not
cover. This is the simplest rule that is sound: one question per node ("did an accepted replay
cover its modules?"), and for anything that sums nodes one question per site.

**How** (fork pull request #11). Every success colour is a custom property with two values. The
property the stylesheets use carries the neutral value; it takes the green value only inside an
element with the class `bp_replay_accepted` (or the attribute `data-bp-replay-scope="accepted"`),
and `bp_replay_none` / `bp_replay_rejected` switch it back inside such an element. The generator
writes the class on a graph node (with the node's `replay` field and its concrete colours), the
attribute on a node's block, and the site's state on the Project Stats page, the Blueprint
Summary and the graph's legend. A page, an element or a custom stylesheet that carries none of
these shows no green: the neutral value is the default, so a forgotten mark fails towards grey.
The code that puts text into the graph's node view is not touched.

Alternatives weighed: a page-wide marker in the document head read with `:has()` (one place,
but a browser without `:has()` would then keep the green of the base tokens unless the logic is
inverted, and a node inside an accepted page could not be told apart); recomputing the graph's
statuses with the replay as a condition of "formalized" (the statuses are also the query
interface and the counts' data: they say what the compiled files report, and stay that); a
separate bar segment for "without sorry, not replayed" (more precise than one grey bar with a
sentence, and more to read; the uncovered nodes are listed on the Project Stats page instead).

## 2. A code block in a file that is never compiled

A declaration written in a code block of the blueprint's own text had no module recorded with
it, so an accepted replay counted as covering it. The block now records the module it was
elaborated in. A node gets a positive mark only if the module of every declaration is known and
was among the replayed modules; otherwise the neutral mark with the reason "not part of a
replayed module: …".

## 3. Every open tab is compared with its file

**What was wrong.** A re-checked file rewritten by another program kept the double tick while
its tab was hidden. The two-second look at the disk covered the shown tab only; every tab was
looked at when the window came to the front, an event a terminal does not report.

**Now.** Every open tab is compared with the disk every two seconds (one `stat` per tab), in
both front ends. An unmodified tab is reloaded; hidden, it then has a new text generation and
the mark `Δ` until it is shown. A modified tab keeps its text and is told once. A tab whose file
is gone keeps its text as unsaved changes ("NAME: file deleted on disk (Save writes it again)"),
as VS Code does, so nothing says of it that a saved version was checked.

Alternatives weighed: one hidden tab per round, as the engines' inputs are asked (a `git
checkout` of thirty open files would then take a minute to show; a `stat` costs far less than
an engine question); a file-system watcher (events can be lost, and there is none in the
terminal build today); keeping a deleted file's tab clean with a mark of its own (a new state
for a rare case, where "unsaved" already says the true thing).

Limits, stated in the packet's `MARKS.md`: a file is identified by its modification time to the
nanosecond; a reloaded file is not re-checked by the second checker until it is saved from
IDEiL, so it ends at the dash.

## 4. Smaller ones

- The message of a worker that stops again after its one restart is tested end to end; the
  product needed no change.
- One golden (`pane_math`) was re-recorded: beside an accepted declaration the gutter now draws
  the double tick, and the engine item's idle mark is the word.

## Defaults taken, pending the owner's review

1. Grey is the neutral palette (slate), in both themes; the darker "dependencies too" fill
   keeps white text.
2. One uncovered node turns the site's counts, bars and legends grey (the alternative: a
   segment of its own).
3. The work queue's "ready" stripe is the graph's blue for "ready" instead of green.
4. A deleted file's tab becomes an unsaved tab (VS Code's behaviour) rather than closing or
   getting a mark of its own.
5. The disk is looked at for every open tab every two seconds.

## Not closed

- A node whose proof rests on a project axiom or on compiled code is counted, and under an
  accepted replay filled green, as "Lean complete", while its mark is `⚠`
  (`docs/review/round8/proved-packet/OPEN-CHOICES.md` item 2).
- A file replaced by one with the same modification time to the nanosecond is not noticed.
