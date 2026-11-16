# WP8-FX-V: what "checked" may mean, and the trust gate

Seat of batch FX-V, worktree `/Users/eric/Github/IDEIL-wt-r8-fxv`, branch `wt-r8-fxv`, from main
`86a31729`. The findings are the independent review RV-V's (its evidence:
`docs/qa/round8/passes/fx-v/before/`, the reviewer's terminal runs re-run on the head before the
fixes). The decisions: `docs/decisions/WP8-FX-V-verdicts-and-permits.md`.

## State

| Item | State |
|---|---|
| A1 changed imports | done: the engine lists the `.olean` files it imported, the bridge asks; `test_verdict_currency.py` `test_changed_import`, the oracle |
| A2 dead worker, restart cycle, A7 respawn race | done: `EngineStatus.finished`; one automatic restart, then stopped |
| A3 kernel wording | done: `passed route` (`✓✓`) and `elaborated why` (`✓`, dimmed); no tick on a rejected file's declarations |
| A4 text without a version change | done: `EditorDoc.withText`; the static table and the oracle |
| A5 blueprint freshness unknown | done: "freshness unknown", a `?` badge, a banner |
| A6 the oracle property test, the engine item's idle mark | done: `LeanTests/VerdictOracle.lean`; the mark is the word `idle` |
| B8 the trust gate | done: `Ideil.Rt.Permit`; `scripts/spawn-check.py` (`--selftest`, `--plants`) |
| B9 the hostile flow's evidence | done for six gates; the generator and the extraction are not opened by the flow (below) |
| B10 lookup stops with trust, no `PATH` fallback, the blueprint check's own gate | done |
| B11 git filters and the user's commit | done: refused in a repository that defines filter drivers |
| B14 a restricted folder's terminal | done: starts in the home folder with a notice |
| C the guide page, SECURITY rows | done |
| Gate, merge, landing | see "Gate" |

## The state model as built

A tab's mark while the status bar is hidden (`Ideil/UI/State/TabCheck.lean`), most urgent first:

| Mark (terminal; codicon) | State | Exact meaning |
|---|---|---|
| `RO` (lock) | read-only | no engine checks the file |
| `⊘` (shield) | restricted | the folder is not trusted: nothing is checked |
| `✗` (circle-slash) | stopped | the worker stopped or failed and is not restarted by itself any more |
| `?` (history) | unconfirmed | the last check is no longer confirmed: an import was rebuilt, a hidden tab's worker does not answer, or no engine is kept for a hidden tab; checked again when shown |
| `⟳` (sync) | checking | no finished check of this text yet (also: the engine has not confirmed its inputs yet, or its worker ended and the exit is not reported yet) |
| `?` (history) | outdated | the text changed since the report (a hidden tab) |
| `⊗N` | errors | the finished check of this text has N errors |
| `K✗` (error) | rejected | no errors, but a kernel rejected it (the lean4lean replay, the re-check; "of an earlier version" when so) |
| `⚠N` | warnings | no errors, N warnings |
| `K⟳` (clock) | kernel pending | a replay or re-check of this text is still to come |
| `K-` (unverified) | no kernel | the kernel check is switched off, or the re-check declined or failed |
| `✓` dimmed (check) | elaborated | finished for this text and confirmed inputs, no errors or warnings, Lean's inline kernel only: not re-checked (unsaved, re-check off, no checker on this route, not run yet, changed since) |
| `✓✓` success colour (check-all) | passed | the same, the buffer saved, and this text re-checked and accepted by the independent checker or the lean4lean replay |

Gutter: `✓✓` success colour only for a declaration an independent check accepted in this version;
`✓` dimmed for one that only elaborated; nothing positive on any declaration of a file the re-check
rejected. Engine item: `<kind> idle` once the engine stated the check finished and confirmed its
inputs; `⟳` until then; `✗` stopped.

Detected: a rebuilt import (by the `.olean`'s modification time and size, asked every 2 s for the
shown tab, one hidden tab's engine per round, all at a build's end; a file written while the import
ran counts as changed). Not detected: an import edited but not rebuilt (Lean itself would use the old
`.olean`: the mark says what Lean would say); on the external engine, a build made outside IDEiL.

For the wording batch (R8-X5), the provisional labels of the new states: `TabCheck.describe` of
`elaborated`, `passed`, `unconfirmed`; `RunMouse.declStatusText` (", not accepted: the re-check rejected this file"); `RunBlueprintFresh.unknownLabel` and `unknownBanner`;
`EngineBridge.inputsChangedMessage`; `EngineBridge.unconfirmedWhy`; the image verdict "matches its
manifest"; `TrustPrompt.afterTrust`; `restrictedShellNotice`; `Git.filtersRefusal`.

## The trust gate

By type (`Ideil.Rt.Permit`, the compiler refuses a start without its check): the supervised
worker, `lean --server`, the built-in engine and the libraries and plugins it loads, Lake's
lookups, `lake build`, the blueprint builds and serve run, git with the folder's configuration,
the site generator, the extraction worker and script. By listing (`scripts/spawn-check.py`):
IDEiL's own tools by full path, the user's shell, URL opener and bin (the ungated primitives);
Lean's `IO.Process`; raw loads; `Permit.ofInvocation` (the engine program's own start);
the test switches; every C mention of a start or load function, counted per function.

The reviewer's seven plants: engineGate removed before `createUngated` (compile error); `st.gate`
removed from `Supervised.spawn` with a local `gate` left (compile error); git's trust result
discarded in `runJob` (compile error); `open IO in Process.spawn` (listing); `open Ideil.Rt.IO in
spawn sa` (listing, as `spawnUngated`); `Lean.loadDynlib` of a folder path (listing); C `dlopen`
and `posix_spawn` through a function pointer (listing).

The hostile flow (`tests/gui/t1b.sh hostile`): restricted, restore, trusted as before, now with a
file under the folder that names another toolchain and a file named like an option opened, the
app's own record of every start (`IDEIL_SPAWN_LOG`), sampling by the instance's pid, the shell's
folder. Then one gate open at a time (`IDEIL_TRUST_HOLE`), each detector required to fire:
engine (Lake's lookup and the worker), lake (the build), git, tex, image, symbols. Not opened by
the flow: the site generator and the extraction (the hostile project has no build for them to
read); they are held by type (`--plants`) and by the unit tests of `CodeSite.generate` and
`AutoBlueprint.run` in a restricted folder.

## Defaults taken, pending the owner's review

1. The weaker mark is a single dimmed tick (`✓`, codicon `check`); the stronger a double tick in
   the success colour (`✓✓`, `check-all`).
2. The engine item's idle mark is the word `idle`.
3. A restricted folder's terminal starts in the user's home folder, with a notice.
4. The user's commit, stash, add and reset from IDEiL are refused in a repository whose own
   configuration defines a filter driver; hooks run (a trusted folder only).
5. The image verdict reads "matches its manifest".

## Gate

`bash scripts/batch-gate.sh --id FX-V --targets "ideil-gui-test ideil-test ideil-engine-test ideil ideil-gui
ideil-engine ideil-product ideil-gui-product" --units <16 units> --test "spawn-check.py --plants" --test
"unittest tests/pty/test_verdict_currency.py tests/pty/test_trust_restart.py" --test "t1b.sh hostile trust"
--test "gui-regress.sh --flow golden" --frames --manual --proofs` on the merged head: every step ok except
five. Four were this batch's and are fixed and re-run singly (`open`: the renamed primitive's entry;
`gui-flows`: the detector flow had no `expect`; `docs-coverage`: a coverage line; `manual`: the runtime
chapter named the old primitives; the manual then builds, 533 pages). One came with main and is not this
batch's: `features` fails on `docs/FEATURES.md:1284`, which cites `docs/qa/round8/art/file-icons-sheet.png`,
a file the repository ignores and does not hold.

Whole suites: the stub suite and the unit suite (one shard each), the engine suite and its auto-blueprint
part, the terminal suite (`tests/pty/run_par.py`), each under a gate slot. Not run (`qa.sh --quick` stages
left to the sentinel): crashdump dmg-build fuzz fuzz-build gui-timing provenance unit-timing; the GUI smoke
suites other than `t1b.sh hostile trust` and the goldens.

Re-recorded on the merged head, each in its own commit: `tests/b5/hit-digests.txt`,
`tests/th/frame-digests.txt` and the golden `theme_designer` (the scenes' sample engine item says `idle`;
every other golden at 0 px).

Evidence: `docs/qa/round8/passes/fx-v/` (`before/`, `after/`: the reviewer's runs; `oracle-mutations.log`:
the oracle against four planted pre-fix behaviours; `hostile-flow.log`; `spawn-plants.log`).

Noticed, not this batch's: `manual/Manual/Guide/Lean.lean` on main holds the text of an unresolved merge
(conflict markers in the Comparator audit paragraph); the `features` failure above. During the build after
merging main, Lake cloned the new PILean package into the worktree once (before the note about copying it
locally was seen); the three folders were then replaced by local copies from the main checkout.
