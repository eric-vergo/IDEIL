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
- **Closed by section J.**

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

## J. The dim tick's hover stated a kernel verdict (closed)

Found while preparing this packet, by reading the code against the decision.

- **What was wrong.** The hover of the dim `✓` said "No errors or warnings; accepted by Lean's kernel while it
  was elaborated, not re-checked by a second checker: …", and the manual's marks page said the same. The decision
  that defines the state, and the module docstring of the same file, say "`elaborated` claims no kernel verdict",
  because a file can switch the kernel off. In the forged buffer of section E, which showed the dim `✓` while
  unsaved (and saved with the re-check off, and on the external engine), no kernel ever saw the forged constant.
- **How it was shown.** `tests/pty/test_verdict_currency.py` `test_checker_off_never_gets_the_stronger_mark`
  produces the state; the hover's text was read from the app.
- **What changed** (`docs/decisions/WP8-FX-V2-replay-and-marks.md` §2). The state now claims exactly "Lean's
  elaborator reported no errors or warnings for this text; not checked by a second checker: WHY"; none of its
  words say kernel, accepted, verified or proved (hover, toast, the gutter's message, the manual). And it is no
  longer a tick: a dimmed dash (`–`, the codicon `dash`) on the tab and in the gutter. The double tick is the
  only tick.
- **Test.** `LeanTests/TabCheckStates.lean` ("the hover text of each new state is its own": the four words are
  absent from the state's text; "an unconfirmed check is marked ?": the only mark with a tick is the accepted
  state's, and the state's codicon is `dash`); `LeanTests/CheckedWords.lean` (the gutter's message); the two pty
  tests named above now end on `–`.

## J2. With the kernel switched off, the displays disagreed (closed)

Found by this packet's screenshot run. With `IDEIL_KERNEL=skip` the re-check still ran and accepted; the gutter
showed green double ticks, the tab `K-` "not checked by the kernel", and the manual said "nothing checks the
declarations".

- **What changed** (`WP8-FX-V2-replay-and-marks.md` §3). The mark follows what was checked. A saved file the
  re-check accepted has `✓✓` on its tab as in its gutter, and the hover names what was skipped: "… re-checked by
  a second checker (the re-check on save), which accepted it; Lean's own kernel was switched off while it was
  elaborated (kernel: NONE)". Until the re-check accepts, the tab is `K-`: "No errors or warnings from Lean's
  elaborator, but not checked by any kernel: Lean's own kernel is switched off (kernel: NONE), and no second
  checker has checked this text: WHY". The manual's row for `kernel: NONE` says the same.
- **Test.** `LeanTests/TabCheckStates.lean` ("kernel off and the re-check accepted is passed, and says what was
  skipped", "kernel off without an accepted re-check is not checked by any kernel", and the table of every
  combination); `LeanTests/VerdictCurrency.lean` (the property's model);
  `tests/pty/test_verdict_currency.py` `test_kernel_off_marks_follow_what_was_checked` (the real engine: tab and
  gutter both `✓✓` after the save, `K-` after an edit).

## J3. The site said "Lean statement proved" for a forged proof (closed)

`MATRIX.md` row M10, built for this packet: a solution that proves its theorem from a constant added with the
kernel switched off got "Lean statement proved", "no axioms" and a check mark on its node, while the pinned
toolchain's `leanchecker` rejects the module.

- **What changed** (`WP8-FX-V2-replay-and-marks.md` §1; fork pull request #10). The generator runs `leanchecker`
  on the project's own compiled modules while the site is generated. "Proved" and a node's check mark need an
  accepted replay of the modules concerned; a rejected replay gives "Proof rejected by the kernel checker" with
  the checker's message; no verdict of a replay gives the neutral words with the reason (`SITES.md`).
- **Test.** Fork: `tests/VersoBlueprintTests/BlueprintKernelReplay.lean` (the real checker on an honest and a
  forged fixture: accepted, rejected, no checker, stopped at the limit). IDEiL: the flow `replay` of
  `tests/gui/t1b.sh` (the four states on sites generated in the app from `tests/fixtures/replay-states`, built in
  the test).
- **Left open then, closed since:** the colours (J4) and a code block in a file that is never compiled (J5).

## J4. Success colours did not follow the replay (closed)

- **What was wrong.** On a site whose replay rejected the build, or ran none, the graph's fills, the progress
  bars and the Blueprint Summary's "Fully closed" were green: they were drawn from `sorry`-freedom alone. Found
  by the independent check of the replay's states.
- **What changed** (fork pull request #11; `SITES.md` "Colour"). A success colour is a custom property whose
  green value applies only inside an element marked as accepted. A node is green by the check mark's rule;
  counts, bars and legends only when the replay accepted the build and covers every node; after a rejection
  nothing is green and the sentence beside the counts is in the error colour; without a verdict every entry
  that would be green says "as the compiled files report, not replayed by a kernel".
- **Test.** Fork: `tests/VersoBlueprintTests/BlueprintKernelReplay.lean` "Colour follows the replay" (the
  tokens, the scope rules, the classes and words per state); `tests/browser/test_kernel_replay_colours.py`
  (computed colours of an accepted, a rejected and an unreplayed site, light and dark: no greenish colour on
  any page of the last two). IDEiL: the flow `replay` reads the bar's, the page's and the graph nodes' computed
  colours per state.

## J5. A code block in a file that is never compiled could get the check mark (closed)

- **What was wrong.** A declaration written in a code block of the blueprint's text had no module recorded
  with it, so an accepted replay counted as covering it whatever file the block was in.
- **What changed.** The block records the module it was elaborated in; a node is covered only when every
  declaration's module is known and among the replayed ones. Otherwise the neutral mark with the reason "not
  part of a replayed module".
- **Test.** Fork: `BlueprintKernelReplay.lean` "A code block in a module that was not replayed" (a fixture
  block: its module recorded; the mark, the block's attribute and its link's symbol under a replay that
  covers the module, one that does not, and none).

## J6. A hidden tab kept the double tick over a file changed on disk (closed)

- **What was wrong.** A re-checked file (`✓✓`) rewritten by another program kept the double tick while its
  tab was hidden: the two-second look at the disk covered the shown tab only, and the look at every tab ran
  when the window came to the front, which a terminal never reports. Seen in the terminal UI while this
  packet's shots were retaken.
- **What changed.** Every open tab is compared with the disk every two seconds (`Ideil/UI/App/Loop.lean`
  `afterTick`, `Shell.diskPollMs`). A reloaded hidden tab has a new text generation, so its mark is `Δ`. A
  file that is gone leaves its tab with unsaved changes (`RunDisk.goneDoc`), which has no positive mark.
- **Test.** `LeanTests/VerdictOracle.lean`: the operations "disk" and "gone" (nothing tells the editor), the
  stronger mark requires the file to hold the tab's text, `planted` (a loop that does not look: the oracle
  finds the stale double tick), `diskUnits` (the tick function both loops share).
  `tests/pty/test_verdict_currency.py`: changed while hidden, while shown and with unsaved edits, deleted or
  replaced by a rename, and a `git checkout` of three open files.

## J7. A re-check's answer about one text could mark another (closed)

- **What was wrong.** The oracle (`LeanTests/VerdictOracle.lean`) once reported, in a run under load, a tab
  with the double tick after an Undo while its stand-in engine's last re-check was of the text before the
  Undo. It was a defect of the bridge, not of the test. A report is stamped with the generation of the text
  last handed to the engine, which moves when the hand-over starts; the re-check's answer was compared with
  the operation epoch, which moves when the hand-over ends. An answer that arrived in between was recorded as
  an acceptance of the text on its way. In the terminal UI with the real engine and checker, a saved theorem
  of `False` showed `✓✓` (save twice while a re-check runs, edit into an accepted text, Undo as the answer
  about the edited text arrives). The same runs under load showed a second gap: a text handed over and
  finished between two reads of the engine's status was reported checked with the diagnostics of the text
  before it for up to half a second.
- **What changed.** A re-check's or replay's answer is a verdict only at the epoch and the generation its
  question started at, with no operation in flight (`Ideil/UI/EngineBridge/Poll.lean`, the `checkAnswer`
  branch; `Local.checkRunGen?`). A poll that finds the engine not busy at another operation epoch than the
  last such poll did ends a "busy" even when none was seen, so the diagnostics of a text are read before it is
  reported checked (`Local.idleEpoch?`). Decision record:
  `docs/decisions/WP8-FX-ORACLE-answers-and-versions.md`.
- **Test.** `LeanTests/VerdictOracle.lean` `forced` (the stand-in holds the answer and the hand-over: three
  orders) and `forcedFast`; `tests/pty/test_verdict_currency.py` `test_recheck_answer_before_an_undo`,
  `_with_an_undo`, `_after_an_undo` (the real checker with its answer held back by the test). Before the
  change: the forced orders fail every time, the terminal test in three rounds of five. Under load (16 runs at
  once beside 24 CPU-bound processes) the oracle failed in 6 and 19 of 64 runs on the second gap before its
  change and in 0 of 64 after.

## J8. The replay could check another file, and never checked a dependency (closed)

- **What was wrong.** An independent review of the released build produced "Lean statement proved" for a false
  theorem in two ways. (1) The per-module replay ran `leanchecker` on a search path ordered by the number of
  files in each directory; a dependency's build folder with more files and a harmless compiled file of the
  solution module's name was checked in place of the project's forged solution, and the acceptance was matched
  by the module's name. (2) The replay covered the project's own modules on top of their imports, so a theorem
  resting on a dependency's constant that no kernel saw had every constant of its own module accepted.
- **What changed.** The replay checks what the site's declarations and the judged theorems depend on,
  wherever that is: the compiled modules are loaded once, in a worker process; the comparison with the
  challenge and the axioms are taken from that environment; the declarations are exported from it with every
  constant they depend on; and `leanchecker --from-export` checks the export from an empty environment. The
  checker resolves no module name. A module with compiled files in two directories of the search path gives
  no verdict. A node that rests on an axiom outside the standard three is no longer green. The record of
  accepted checks is keyed by the export's SHA-256 and kept outside the project. Fork pull requests #14 and
  #15; decision record `docs/decisions/WP8-FX-SITE-replay-what-is-reached.md`; `SITES.md` "The kernel replay".
- **Test.** Fork: `BlueprintKernelReplay.lean` (a forged constant in a dependency: rejected, naming it, while a
  declaration that does not depend on it is accepted; one module name with two files, in both orders of the
  path, with a symbolic and a hard link; an axiom; the record not reused for another export; the limits).
  Here: the flow `replay` of `tests/gui/t1b.sh`, states `forgeddep` and `namesake`, built from
  `tests/fixtures/replay-states`; `MATRIX.md` rows M12 and M13. Both reproductions gave "proved" before the
  change; a non-author re-ran them and seventeen variations against the fork's branch and found no false
  "proved".

## K. Other records found inconsistent while preparing this packet

- The nine browser shots that `docs/qa/round8/passes/x5/CHECK.md` lists were never in the repository: the
  ignore rule `docs/qa/**/*.png` swallowed them. This packet regenerates them on fresh sites and un-ignores that
  folder.
- `docs/research/round7/SECURITY.md` has rows S-26 to S-31 and S-33; there is no S-32.
- After a worker that kills itself, the message "Engine worker stopped and was restarted: …" stayed on screen
  while the tab and the engine item already said stopped. Changed: the error message of a worker that stops
  again after its restart says so ("engine error: … (stopped again after its one automatic restart; Cmd-R
  restarts)", `Ideil/UI/EngineBridge/Poll.lean` `stoppedAgainNote`). Seen in a run and tested end to end
  (`tests/pty/test_verdict_currency.py` `test_worker_that_stops_again_says_so`: the message, the stopped item
  and tab, no further restart, Restart Engine starts a worker again).
- In the GUI gutter the double tick is drawn only when the line-number column is wide enough; otherwise an
  accepted declaration shows a single tick. Since the state without a second checker is now a dash, a tick of
  either width means "accepted by a second checker", and the two states differ by shape at every width.
- `manual/Manual/Guide/Window.lean` now gives both of the former meanings of `?`, which have marks of their own
  (`Δ` changed since its last check, `?` no longer confirmed).
