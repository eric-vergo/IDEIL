# What the attacks found, and what changed

Three passes attacked what the marks claim, in this order:

1. **A real-world example pass**: the generated site and the editor on a ported, publicly released,
   model-produced formalization (`docs/qa/round8/passes/PASS-X2-EXAMPLE.md`). It found the site's wording
   problems (section A). They drove the vocabulary (`VOCABULARY.md`) and the rewording.
2. **A QA pass** on the real bundles of both builds, by a tester who did not write the code
   (`docs/qa/round8/passes/PASS-QA-R8.md`). It found the inactive-tab mark (section B).
3. **An independent review** of the code that decides when a file is shown as checked, and of the trust gate,
   made after the fix of section B had landed. Its report is not a file in the repository; its findings are
   summarised in `docs/decisions/WP8-FX-V-verdicts-and-permits.md` and `docs/status/WP8-FX-V.md`, the rows
   `R8-RVV-*` of `docs/qa/BUGS.md`, and its terminal runs, re-run on the code before the fixes and after them,
   are in `docs/qa/round8/passes/fx-v/before/` and `after/`. It found sections C to I.

Found late, in neutral words: everything in sections C to I was found by the reviewer reading code and
driving the terminal UI, after the fix of section B had passed its own tests and landed; none of it had been
caught by a test. The first fix (B) made the verdict per document but still treated the absence of bad news
as a positive statement; the review showed five ways to see a wrong positive mark with it. Section J was found
while preparing this packet and is **open**.

Commit hashes are on the main branch of the repository.

## A. The site's words (the example pass)

| Id in `docs/qa/BUGS.md` | What was wrong | How it was shown | What changed | Tested now by |
|---|---|---|---|---|
| R8-X2-01 | with the site open, the challenge's statement edited and saved: the headline kept "Proved" beside the old statement until a Lake build | a hidden GUI flow on the example; shot `docs/qa/round8/passes/x2/x2_stale_fixed.png` | a save of the challenge asks for a check and regenerates the site | `LeanTests/CodeSiteUi.lean` ("a saved Comparator challenge while the site is shown asks for a check"); flow `codesite` |
| R8-X2-02 | "Theorem 2.28 … Proved": the site's own number read as the paper's (the paper's result is Theorem 2.2) | reading the site against the manuscript | a site generated from code numbers nothing; a written blueprint says "This site's Theorem 6.1" | fork test `tests/VersoBlueprintTests/BlueprintMeaning.lean`; `MATRIX.md` rows M6, E4 |
| R8-X2-03 | the challenge's docstring (an English sentence nobody checked) directly under "Proved", above the Lean statement | as above | verdict first, then "Lean statement, from the challenge", the axioms, then "Docstring in the challenge (not checked against the Lean statement)" | fork test; row M1 |
| R8-X2-04 | "Statement: completed" and "100% fully proved" on a site with no informal statement; definitions counted as proved; a Create-from-Code blueprint whose theorems all said "Statement to be written." also "100% fully proved" | as above | the counts of `SITES.md`; Create from Code leaves an empty statement | fork test; `LeanTests/CheckedWords.lean`; rows M6, M7 |
| R8-X2-05 | a blueprint from Create from Code lost the project's headline and said the project had no challenge | building the created blueprint | the created lakefile names the project root (`verso.blueprint.projectRoot`) | `LeanTests/CheckedWords.lean`; row M7 |
| R8-X2-06 | "check: declined: not implemented yet: use of the sorryAx axiom" read as a limit of the checker | the editor on the challenge | "check: skipped: the file uses sorry" | `LeanTests/CheckedWords.lean`; scenario `QA2-01_check_verdict_fits_status_bar` |
| R8-X2-07 | site titled "Readme" | the site | the package's name | fork test; row M6 |
| (decision) | a proof from a project axiom got the headline's green "Proved" with a side note | reading the code | "Lean statement proved" needs every axiom permitted; a node resting on an extra axiom or compiled code gets `⚠` | fork test; row M5 |

## B. The inactive-tab mark (the QA pass)

- **What was wrong.** With the status bar hidden, a file that the re-check or a kernel replay rejected showed
  `✓` in the success colour on its tab, with the hover "Checked: no errors or warnings, accepted by the
  kernel", as soon as another tab was active. The terminal UI showed `K.lean ✓` likewise. The tab read the
  engine-wide items, which describe the active document, and fell back to "passed" for any other tab with
  declaration statuses.
- **How it was shown.** A GUI flow and a terminal scenario on a file with a theorem resting on a declaration
  added under `debug.skipKernelTC` (`docs/qa/round8/passes/qa-r8/kernel_inactive_gui.flow.txt`,
  `kernel_inactive_tabs.png`, `kernel_inactive_tui.scenario.txt`), confirmed by a second tester.
- **What changed** (commit `5ba80cf4`, "Tab check marks only for a current verdict of the same document"). The
  engine, kernel and re-check items are kept with each document at its text's generation
  (`EditorDoc.verdict`, `DocVerdict.record`); a tab changed while hidden shows `?`; a re-check answer of an
  older version is not shown as current; the empty Problems tab counts the unchecked files; "No sorry" waits for
  a scan; Verify This Build names what it could not check (rows R8-FXQA8-01, -02).
- **Tested now by.** `LeanTests/VerdictCurrency.lean`, `LeanTests/TabCheckStates.lean`,
  `LeanTests/StatusBarHidden.lean`.
- **Note on the record.** `docs/qa/BUGS.md` holds R8-QAR8-01 to -04 twice: once **fixed** and once with
  the original **open** text further down. The fixed rows are current; the open ones are stale duplicates.

## C. Changed imports (R8-RVV-01, P1)

- **Wrong.** A tab stayed checked after a file it imports was changed and rebuilt outside the editor (or by a
  build): the verdict named no inputs.
- **Shown.** `B.lean` imports `A.lean`, shown checked; `A` changed so that `B`'s theorem is false and rebuilt
  with `lake` in a terminal (`lake build` then fails on `B`); the tab still said `B.lean ✓` and the gutter `✓✓`
  (`docs/qa/round8/passes/fx-v/before/stale.log`).
- **Changed** (commit `63f67d3e` and follow-ups). The engine lists the `.olean` files its header imported, with
  modification time and size; the bridge asks before it reports ready and then every 2 s; a change restarts the
  shown file's check ("Checking again: P.A was rebuilt since this file was checked") and marks a hidden one `?`
  (`MARKS.md`). After: `B.lean ⊗2` (`fx-v/after/stale.log`). Alternatives weighed: a counter bumped by IDEiL's
  own builds (blind to a terminal build), hashing the import closure (gigabytes for a Mathlib file), a file
  watcher (events can be lost).
- **Tested now by.** `tests/pty/test_verdict_currency.py` `test_changed_import`; `LeanTests/VerdictOracle.lean`
  (the oracle fails when the check is disabled: `docs/qa/round8/passes/fx-v/oracle-mutations.log`, mutation 1).
- **Left as limits**: an edited but unbuilt import; contents not hashed; the external engine (`MARKS.md`, "What
  is not detected", items 2 to 5).

## D. The dead worker (R8-RVV-02, P1, with R8-RVV-07)

- **Wrong.** A worker whose output had ended read as ready and clean for up to a second (`busy = alive && busy`
  with no error reported yet), and that window re-armed the automatic restart: a file whose `#eval` ends the
  worker cycled checking, check mark, error for ever. The same window existed between a worker's start and its
  first document (the respawn race).
- **Shown.** `fx-v/before/crash.log`: the tab's marks over time `⟳ K⟳ ✓ ✗ ⟳ ✓ ✗ ⟳ ✓ …`.
- **Changed** (commit `63f67d3e`). "Finished" is the engine's own statement for a named version
  (`EngineStatus.finished`); silence is busy; the restart is re-armed only by a stated finish: one automatic
  restart, then stopped. After: `⟳ ✗ ⟳ ✗` and stays `✗` (`fx-v/after/crash.log`).
- **Tested now by.** `test_dead_worker_never_reads_as_checked`; the oracle's silently dying worker (mutation 2).

## E. Kernel wording (R8-RVV-03, P2)

- **Wrong.** "Accepted by the kernel" and the check mark were shown for Lean's inline kernel alone. An unsaved
  forgery (a theorem of `False` whose proof is a constant added with `debug.skipKernelTC`) showed the check
  mark, permanently with the re-check switched off, and its gutter kept a tick after the re-check rejected the
  file.
- **Shown.** `fx-v/before/unsaved.log`, `opened_checker_off.log`.
- **Changed** (commit `63f67d3e`; the words fitted to the vocabulary in commit `7cc9aba8`). Two positive marks:
  `✓✓` in the success colour only for a saved text that an independent check accepted in this version; a dim
  `✓` for elaborated only. No tick on any declaration of a file the re-check rejected.
- **Tested now by.** `test_unsaved_forgery_gets_the_weaker_mark`, `test_checker_off_never_gets_the_stronger_mark`,
  `LeanTests/TabCheckStates.lean`, the oracle (mutation 3: counting the inline kernel as the acceptance).
- **Not fully closed: see J.**

## F. The version tag (R8-RVV-04, P2)

- **Wrong.** A recovery copy restored into a hidden tab changed its text without moving its version tag, so the
  tab kept its mark and its engine was not sent the text.
- **Changed** (commit `63f67d3e`). The tag moves inside the one function that changes a tab's lines,
  `EditorDoc.withText`, so no caller can forget it.
- **Tested now by.** `LeanTests/VerdictOracle.lean`: a static table counts every direct assignment of a tab's
  buffer per file, so a new one must be classified; the restore operation in the random runs (mutation 4: the
  tag moved by the caller only).

## G. Blueprint freshness (R8-RVV-05, P2)

- **Wrong.** Freshness "unknown" (no verdict yet, a failed check, no site) looked like "fresh" (fresh is shown
  by the absence of a badge).
- **Changed.** "freshness unknown", a `?` badge, the banner "Whether this page is up to date is not known: no
  check of its sources has answered".
- **Tested now by.** `LeanTests/HiddenBarSignals.lean`.

## H. The property test shared the code's assumptions (R8-RVV-06, P3)

- **Wrong.** The earlier property test generated engine states for the reducer, so it shared the reducer's
  assumptions about what the engine reports.
- **Changed.** `LeanTests/VerdictOracle.lean` drives the real application loop and the real bridge with stand-in
  engines that keep the ground truth (which text and inputs a check was of, whether the worker is alive); four
  planted pre-fix behaviours each make it fail (`oracle-mutations.log`). Its limit: the engines are stand-ins
  (`MARKS.md`, "What is not detected", item 9).

## I. The trust gate passed with gates removed (R8-RVV-08 to -11, -14; SECURITY S-33)

- **Wrong.** The gate that keeps a folder's code from running before it is trusted was a script that matched
  words (`scripts/spawn-check.py`): it passed with a trust check removed when another use of the word stayed in
  the declaration; it did not see a start behind `open … in`, a raw `Lean.loadDynlib`, or a C start through a
  function pointer; code loaded into IDEiL's own processes was outside it. The hostile flow's detectors could
  not see Lake run by full path, found the instance by a name search, and no run showed that a missing gate
  would be noticed. Also: a Lake lookup in flight outlived Stop Trusting; the blueprint freshness check had no
  trust check; the worker could be found on `PATH`; a restricted folder's terminal started in the folder,
  where a shell prompt runs `git` with the repository's settings; the user's commit from IDEiL ran the
  repository's filter drivers.
- **Shown.** The reviewer's seven planted bypasses, listed in `docs/status/WP8-FX-V.md` ("The trust gate").
- **Changed** (commit `c300d163` and follow-ups). The gate is a type: starts of a folder's code take an
  `Ideil.Rt.Permit e`, whose constructor is private and which only `Permit.ask` makes from the one trust decision
  installed at start (`Ideil/Rt/Permit.lean`; `Ideil/Project/Trust.lean` `decide`). A start site without its check
  does not compile. The script lists what goes around a permit. The other items: a lookup asks again every
  250 ms and kills its process tree on a refusal; the freshness check asks trust; the worker is found beside
  IDEiL only; a restricted folder's shell starts in the home folder with a notice; commit, stash, add and reset
  are refused in a repository whose own configuration defines a filter driver.
- **Tested now by.** `scripts/spawn-check.py --selftest` (ten text plants) and `--plants` (eight removals the
  compiler refuses; `docs/qa/round8/passes/fx-v/spawn-plants.log`); `tests/gui/t1b.sh hostile` with one gate
  open at a time in the test build (`IDEIL_TRUST_HOLE`), each detector required to fire
  (`fx-v/hostile-flow.log`); `LeanTests/WorkspaceTrust.lean`, `LeanTests/TermToolchain.lean`, the git tests.
- **Partly**: the site generator and the extraction are not opened by the hostile flow (the hostile project has
  no build for them to read); they are held by the type and by unit tests in a restricted folder.
- **Not recorded**: the review's items numbered 12 and 13 appear in no repository file; this packet could not
  say what they were.

## J. Open: the dim tick's hover states a kernel verdict

Found while preparing this packet, by reading the code against the decision; not fixed (this packet changes no
product code).

- **What is wrong.** The hover of the dim `✓` (`Ideil/UI/State/TabCheck.lean` `describe`, `.elaborated`) says
  "No errors or warnings; accepted by Lean's kernel while it was elaborated, not re-checked by a second checker:
  …", and the manual's marks page says the same ("Lean's kernel accepted it while it was elaborated",
  `manual/Manual/Guide/Marks.lean`). The decision that defines the state, and the module docstring of the same
  file, say "`elaborated` claims no kernel verdict", because a file can switch the kernel off. In the forged
  buffer of section E, which still shows the dim `✓` while unsaved (and saved with the re-check off, and on the
  external engine), the forged constant was never seen by any kernel.
- **How to show it.** `tests/pty/test_verdict_currency.py` `test_checker_off_never_gets_the_stronger_mark`
  produces the state; the packet's shot of it with its hover is listed in `MATRIX.md`.
- **Possible directions, for the owner** (`OPEN-CHOICES.md` item 3): drop the kernel clause from the hover and
  the manual; or keep it only when the file contains no `debug.skipKernelTC` and no `addDecl`; or show no tick
  at all without a second checker.

## J2. Open: with the kernel switched off, the manual and the tab say nothing checked the file

Found by this packet's screenshot run. With `IDEIL_KERNEL=skip` the re-check still runs and accepts; the gutter
shows green double ticks, the tab `K-` "not checked by the kernel", and the manual says "nothing checks the
declarations" (`MARKS.md` O-2, shot `shots/p2-11-kernel-skip-hover.png`). An understatement, not an
overstatement; listed because the displays contradict each other and the manual.

## K. Other records found inconsistent while preparing this packet

- The nine browser shots that `docs/qa/round8/passes/x5/CHECK.md` lists were never in the repository: the
  ignore rule `docs/qa/**/*.png` swallowed them. This packet regenerates them on fresh sites and un-ignores that
  folder.
- `docs/research/round7/SECURITY.md` has rows S-26 to S-31 and S-33; there is no S-32.
- After a worker that kills itself, the message "Engine worker stopped and was restarted: the diagnostics shown
  are from before, until the file is checked again" stays on screen while the tab and the engine item already
  say stopped (the one automatic restart did happen; the message does not say that it then stopped too). Seen in
  `shots/p2-06-stopped-hover.png`.
- In the GUI gutter the double tick is drawn only when the line-number column is wide enough (in practice a file
  of 100 lines or more); otherwise an accepted theorem shows a single tick in the success colour (`MARKS.md`).
- `manual/Manual/Guide/Window.lean` describes the tab's `?` only as "its text changed after its last check while
  it was not shown"; the second meaning (the check is no longer confirmed: an import rebuilt, the engine silent)
  is in `manual/Manual/Guide/Marks.lean` but not there.
