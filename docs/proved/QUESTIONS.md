# Questions for a reviewer

Each question is meant to be acted on: a sequence to find, a function to read, a site to build. Where a
starting point is known it is given. Answers that say "no, and here is why" are as useful as counterexamples.
Questions 22 to 24 are about this packet itself.

## The editor's marks

**Q1.** Find a sequence of user actions after which a tab shows the double tick `✓✓` for text that the second
checker never saw. Starting points: an engine report is stamped with the generation the bridge *last handed to
the engine* (`EngineUpdate.gen` = `Local.sentGen`); a re-check's answer is taken as a verdict only when that
generation is the one recorded when the re-check started (`Local.checkRunGen?`), the operation epoch is
unchanged and no operation is in flight (`Ideil/UI/EngineBridge/Poll.lean`, the `checkAnswer` branch; `runOp`
in `Ops.lean` moves the epoch when an operation *ends*, and one sequence that got through the epoch test alone
is `HISTORY.md` J7). Is there another answer that is matched by the epoch alone and can lead to a positive
mark (the inputs' answer, `takeInputs`; the declaration statuses merged with the checker's verdict,
`mergeKernel`, whose ticks the UI keeps for the lines above the first changed one)? Try: an edit and a
save landing between the export and the verdict; the same file open in both editor groups
(`State.mapAllDocs` records a report for every tab whose path matches); Save As; a reload from disk with the
same bytes; undo back to the saved text; Restart Engine while a re-check runs; a hidden tab returning to its
kept engine (`restoreDoc`).

**Q2.** Find a sequence after which a tab shows any positive mark (the double tick, or the dash that says only "no errors or warnings reported") while the engine's last
stated finish was of a different text, or while its worker is dead. The supervised engine keeps
`State.finished` only when the worker's push names the version this side *last gave it*
(`Ideil/Engine/Supervised.lean` `handleMsg`): is `current` always updated before the mutation is sent, and is a
push for version `v` that arrives after `update v+1` was queued but before `mutate` ran possible?

**Q2b.** The bridge learns that a text is finished from the end of "busy", and reads the diagnostics then;
between such moments it reads them every 500 ms. A poll that is not busy at another operation epoch than the last
such poll counts as an end of "busy" too (`Local.idleEpoch?`, `HISTORY.md` J7). Is there another way for the engine item to say `ready` at a
generation whose diagnostics were not read: a worker replaced by its watchdog, a restart, a return to a kept
engine whose text was sent while hidden (`sendHidden`)?

**Q3.** Does `Engine.EngineStatus.finished` have any producer other than a live worker for the current version
(supervised), the reporter of the current generation (embedded) and the live server's answer for the current
version (external)? Search every construction of `EngineStatus` and every write of `finished`, including test
hooks and stand-ins reachable from the product build.

**Q4.** The re-check exports the environment from the engine's own process, where the project's macros,
elaborators and `run_cmd`s run. Can a file arrange for the export to differ from what it elaborated (for
example a `run_cmd` that replaces a constant after the forged one was added, or an `initialize` in an
imported module that changes what `LeanExport` writes), so that con-leche accepts and the tab shows `✓✓`?
What would `leanchecker --fresh` say on the same module?

**Q5.** Find a state in which the status bar's check item (`check: con-leche ✓ N`, a text label shown while the
buffer is not dirty, `Ideil/UI/View/StatusBar.lean` `checkShown`) and the tab's mark (data with its
generation) disagree. Does either then say more than is true?

**Q6.** The state without a second checker now says "Lean's elaborator reported no errors or warnings for this
text; not checked by a second checker: WHY" and is drawn as a dash (`HISTORY.md` J). Is that true in every state
that produces `TabCheck.elaborated` on every engine route (`VOCABULARY.md`, the route table), including a buffer
that uses `debug.skipKernelTC`? Does the dash read as neutral to you, or as "nothing happened"?

**Q7.** With `IDEIL_KERNEL=lean4lean` a passed replay of this generation also gives `✓✓` (`TabCheck.lean`
`kernelOf`). The replay runs in the engine's process and does not cover imported constants, while the re-check
covers the dependency closure in another process. Should the two get the same mark? Which one catches the
forged constant of `tests/pty/test_verdict_currency.py`?

**Q8.** Imports are identified by modification time and size (`Engine.inputs`). Rebuild an import so that its
`.olean` changes but keeps both (same size; `touch -r`; a rebuild within the file system's time resolution).
Does any tab keep `✓✓`? Is the rule "a file written while or after the import ran counts as changed" correct
at the clock's resolution?

**Q9.** With N hidden tabs, one kept engine is asked per 2 s round (`askInputs`). How long can a hidden tab keep
its old mark after an import it uses was rebuilt in a terminal? Is that bound stated or tested anywhere?

**Q10.** On the external engine (a project on 4.34.1, plain `lean --server`), rebuild an import in a terminal.
How long does the tab keep its dash (`–`), and does anything on screen tell the user that imports are not watched
on this route?

## The trust gate

**Q11.** Can a trust decision obtained for folder A be used to start a process in folder B? `Permit e` carries a
`subject` string, but `Permit.spawn` and `Permit.run` (`Ideil/Rt/Permit.lean`) do not compare it with the
`SpawnArgs` they are given (`cwd`, arguments, environment). Check every `Permit.ask` call site: is the path asked
about always the folder whose code the process will run, and is a permit ever kept and reused for a later start?

**Q12.** Can code outside `Ideil.Rt.Permit` obtain a `Permit` without `Permit.ask`: through
`Permit.ofInvocation` outside the engine program's root module, `unsafeCast`, an instance that provides a
default value, anonymous-constructor or structure-instance syntax against the private constructor, or a
`Permit` stored and returned by a helper? For each, does `scripts/spawn-check.py` (or the compiler) refuse it?

**Q13.** Is the trust decision always installed before the first start site can run, in every executable
(`ideil`, `ideil-gui`, `ideil-engine`, the test mains)? It is installed by an `initialize` in
`Ideil/Project/Trust.lean`; what does a process that never imports that module do, and is that fail-closed
(`Permit.notInstalled`)?

## The generated site

**Q14.** Build a project whose site says "Lean statement proved" where `lake comparator` would reject it, other
than by the kernel-off forgery of `MATRIX.md` rows M10, M12 and M13 (in the solution, in a dependency, behind
a second file of the solution module's name), which the site's kernel replay now rejects or refuses. The
replay loads the `.olean` files the project's build wrote, in a worker process, exports the judged theorem
and the nodes' declarations with every constant they depend on, and has `leanchecker --from-export` check the
export from an empty environment; an export identical, byte for byte, to one a checker accepted is not checked
again (`SITES.md`, "The kernel replay"). Can you get "proved" past it: through the export (the generator
writes it and nothing reads it back), through the record, through a constant the theorem does not depend on
but its meaning does, through the worker, through a declaration in the file that generates the site? Other starting points in `fork:src/VersoBlueprint/Stats/Comparator.lean`:
a compiled challenge older than its source with an edit inside a statement (`matchesSource` compares only name
ranges); a challenge import compiled against another version of a module; `definition_names` holes; private
names; `env.header.isModule` choosing `exported` over `complete`; a solution whose module is in the import
closure under another name.

**Q15.** Without `theorem_names`, the judged theorems are the challenge's *authored* theorems (`isAuthored`: has a
declaration range, not an internal name). Can a challenge state a theorem that is not judged at all, so that the
headline shows "Lean statement proved" for the others and says nothing about it?

**Q16.** Can a node get `✓` on a site while its Lean code depends on `sorry` or an extra axiom through something
the inspection could not read (`fork:src/VersoBlueprint/SorryAnalysis.lean` `inspectSorryDependencies` is
meant to say "needs a look" then)?

**Q17.** "Lean complete" counts a node resting on a project axiom or on compiled code (`SITES.md`, counts),
while its mark is `⚠`. Would a reader of "Lean complete: 32 of 32 theorems" be misled on such a project? Build
one and read the Stats page as a newcomer would.

**Q18.** Is there a display a careful mathematician could read as claiming that the Lean statement equals the
paper's theorem? Look in particular at the headline card of a project with an author's claim ("Author's claim",
"Theorem 2.2 … of [title]", next to "Lean statement proved"), the node view, the front page, and the site's
title and description.

**Q19.** Can `informal-claims.json` make the page show more than text: markup, a link other than a web address,
a claim shown under a different declaration than the one it names, an attestation rendered as anything but a
person's statement? The renderer is `fork:src/VersoBlueprint/ClaimView.lean`; the fixture with a hostile
statement is matrix row M9.

## Figures

**Q20.** `figure_proves sineFigure thm` accepts any proved theorem whose type mentions `sineFigure` or a
declaration of its module that `sineFigure` uses directly (`pilean:PILean/Trust/Attr.lean`
`figureTheoremProblem?`). Does a trivial theorem (`sineSeries = sineSeries`) pass? If it does, is *Proved by*
under a figure on a site an overclaim, and what would a better tie check?

**Q21.** Is the sine figure's theorem still true to its caption ("The sine from 97 exact samples") and its
docstring? Read `sineFigure_spec` (`FIGURES.md`): the samples are of the Taylor polynomial; the bound is on the
exact polyline, not on the drawn pixels. Is the figure, as drawn, within what a reader of the caption would
assume?

## This packet

**Q22.** Which claims in this packet are read from code and were not run? (The packet marks several; find the ones
it does not mark.) Pick three and run them.

**Q23.** The site checks of `MATRIX.md` test for listed sentences present and a short list of forbidden ones
absent. Find a sentence on any page of the nine sites (front page, chapter pages, graph legend, Stats) that
says more than is true and is on no list.

**Q24.** The packet's editor screenshots come from the test build (the product honours no test hook, `README.md`);
the site screenshots from sites generated for this packet. Is any mark different in the product bundle? Is
there anything the packet's limits section leaves out that you would have wanted verified before relying on it?
