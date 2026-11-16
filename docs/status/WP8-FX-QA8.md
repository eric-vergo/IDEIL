# WP8-FX-QA8: the QA pass's defects and the trust audit

Seat O1, worktree `/Users/eric/Github/IDEIL-wt-r8-fxqa8`, branch `wt-r8-fxqa8`, from main `d8016c95`. The pass:
`docs/qa/round8/passes/PASS-QA-R8.md`.

## State

| Item | State |
|---|---|
| A1 R8-QAR8-01 verdicts per document, every positive display | done on the branch; table below |
| A2 R8-QAR8-02 project TeX macros (`\let`, own name, argument count) | done; PNT copy: 6,899 formulas, 6 rejected with the macros, 107 without |
| A3 R8-QAR8-03 smart case and lowercase letters that fold | done |
| A4 R8-QAR8-04 the guide with the status bar hidden | done |
| A5 `mac-drive.sh` explicit pid | done; selftest PASS |
| B trust audit: fixture, spawn gate, fixes, guide page | done; table below |
| Gate, merge, landing | main `1d5d3744` merged (LeAnTeX `45cae00`); `BATCH GATE PASS` (second run; the first failed on line lengths, two manual roles, ledger rows, the stage list, coverage lines and the re-recorded digests); landing |

## A1: every place that shows a positive verdict

Each row: what it reads; whether that is per document and current; what it shows when the state is missing,
stale or another document's; what changed.

| Display | Reads | Per document, current? | Missing / stale / other document | Change |
|---|---|---|---|---|
| Tab mark and hover (GUI `PxTabs`, terminal tab bar and last row) | `EditorDoc.verdict` (engine, kernel, re-check items, each with the `editGen` it was reported at), the document's diagnostics, progress line, declaration statuses | per document; current only at the reported generation | nothing reported: only the errors or warnings its diagnostics name, never a positive state; text changed since: `checking` (active) or `outdated` (`?`, `history` codicon, "Changed since its last check"); a replay pass of an earlier text: pending; a re-check rejection, refusal or failure of an earlier text: said to be of an earlier version | was: the active tab from the engine-wide items, another tab `passed` on any declaration statuses (`checked := decl?.isSome`); the QA case |
| Tab hover's item lines | `engineLabel`, `kernelLabel`, `checkShown` | active document (the poll after a switch is made due in the same tick) | `checkShown`: unsaved and partial qualifiers | the raw check label was shown |
| Status bar kernel and check items, their menu | `kernelLabel`/`kernelRun`, `checkShown` | active document; the bridge keeps labels per document (`Local.lastKernelLabel`, `lastCheckLabel`) | a re-check answer of an older op epoch (an edit, a restart or a return since it started) is not shown as the verdict ("check: -", or pending when a save asked again); a replay's or re-check's verdict label comes back on a return only with the result it names, for the same text; a save keeps "check: pending" with the document | were restored for another text; the answer was matched by path only; the menu showed the raw label |
| Status bar engine item | the engine's status | active document | `✓` means idle without an engine error, never "no problems" | unchanged |
| Gutter marks `✓` `✓✓`, the message line's "kernel verified" | declaration statuses, `EditorDoc.declFresh` | per document; a declaration counts while it ends inside the leading lines the statuses still describe | an edit, undo or redo lowers the fresh prefix; a reload clears it; a declaration below an edit has no mark until the next statuses | marks of declarations below an edit stayed |
| Infoview "Goals accomplished" | the goals answer, checked by generation in the engine | per document | the title says `(updating…)` until fresh goals; "Waiting for Lean…" before the check reached the caret | unchanged |
| Problems counts and the empty Problems tab | every open tab's diagnostics | per tab snapshot | the empty tab says how many open Lean files have no finished check of their current text (`State.uncheckedOpen`) | "No problems in the open files" was said with unchecked tabs |
| Sorries status item and empty tab | `SorryState` (`scanned`, `pending`) | workspace, refreshed on save and F5 | the empty tab says it is scanning until a scan answered and while one runs | "No sorry" was said before any scan |
| Blueprint button badge, stale label | `blueprint.freshness`, `bpAuto` | workspace, by the inputs' fingerprint on disk | no positive mark exists: fresh is shown by the absence of a badge | unchanged (no positive display) |
| Comparator headline `✓ Solution matches` | both files' audit answers (`auditCache`, keyed by each file's text hash), their errors | per file | a Challenge with errors gives no match; a save of any other file drops the kept answers (they may name what it defined) | Challenge errors were not checked; answers of a project changed since were reused |
| Verify This Build `matches` | the report's groups | one run, nothing kept | a match with a group not checked here (no `codesign`) names it ("matches in what was checked; not checked here: Signature", "matches, 1 not checked") | said plain "matches" |
| Image tab `verified` | the image's record and a `manifest.json` above it, the file's SHA-256 | per tab | opening an image whose tab is open reads it again (the verdict is of the file as it is now); the verdict is self-attested by the manifest beside the image (S-28) | was computed once at the first open |
| Library "Included with IDEiL", "In the Library: … trusted" | the catalogue, the scan of the Library folder, the trust record at the scan | Library-wide snapshot | the commit shown is the record's; "trusted" is the record at the last scan | unchanged (noted) |
| Build panel "exit 0 … 0 errors", "up to date: nothing to build", Scratchpad `✓` | the run's exit code and output; the blueprint fingerprint; the scratch answer by request id | the run | neutral facts of that run | unchanged |

Tests: `LeanTests/VerdictCurrency.lean` (the QA case through the reducer, out-of-date reports, the property over
generated engine states, the bridge's restore, the gutter), `LeanTests/TabCheckStates.lean`,
`LeanTests/StatusBarHidden.lean`, `LeanTests/BuildVerify.lean`, `LeanTests/SorryTracker.lean`,
`LeanTests/ComparatorSearchRegressions.lean`, `LeanTests/ImageSource.lean`.

## Defaults taken, pending the owner's review

1. A tab whose text changed while it was not shown says `?` / "Changed since its last check" (dim), and is
   checked when shown; VS Code has no such state (its problem decorations stay as they were).
2. With the kernel check inline (`cpp`), "accepted by the kernel" means Lean's own kernel accepted what it was
   given; a file that turns the kernel check off for some declarations (`debug.skipKernelTC`) is caught only by
   the verified re-check, which is on by default.
3. Gutter marks of declarations below an edit disappear until the next statuses arrive, rather than stay.

## B: the trust audit

The fixture `tests/gui/hostile-project.sh`; the flow `tests/gui/t1b.sh hostile` (flows `tr_hostile_restricted`,
`tr_hostile_restore`, `tr_hostile_trusted`). Detectors: markers under the fixture's `marks/`; FIFOs outside whose
waiting writers record any open; outside regular files whose access time is set to 2020 (a read moves it); logging
stubs for `git`, `lake`, `lean`, `elan` first on `PATH`; the app's descendants sampled every 50 ms; the terminal
shell's `PATH`. On the binary built before this batch's reader fixes the flow fails, naming
`outside/lib/Far.ilean`, `outside/pkg/…/Evil.ilean`, `outside/rules` and the `manifest.json` above the project as
read; on the branch it passes.

| Path | Restricted result | How shown |
|---|---|---|
| Lakefile (open, `setup-file`, `lake env`) | not elaborated | no `lakefile` marker, no lake process, no stub call; `spawn-check` (`createEngine` holds `engineGate`) |
| The engine (`#eval`, `run_cmd`, `initialize`), Restart Engine | nothing elaborated | no marker, no worker process; tab "Restricted mode" |
| `lean-toolchain` naming another toolchain (`sub/`) | never run, elan not asked | no `lean`/`lake`/`elan` stub call |
| git (status, monitor, filters, text converter, hooks), Git Refresh | git never runs | no `git` stub call, no marker |
| Lake plugins, `--plugin` / `--dynlib`, the shared-runtime worker | behind the engine gate | no worker process; `spawn-check`; a compiled plugin not exercised end to end |
| Hand build (Build Project) | refused, "Lake builds are off" | flow expect; no lake process |
| Automatic builds (blueprint rebuild on save) | need a served site, which restricted mode refuses | `spawn-check` (`onBlueprint` holds `allowed`) |
| Blueprint Build, the bundled generator, auto-blueprint extraction | refused with the prompt | flow; no process; `spawn-check` (`CodeSite.generate`, `AutoBlueprint.run` hold `permits`) |
| Create from Code | refused with the prompt | flow |
| Project TeX macros (`\input` of outside paths, links to a file and a FIFO) | not read | Markdown preview opened; FIFO not opened; outside files' access times unchanged |
| Image source reader and manifest hash; figures | the image read; its manifest link to a FIFO refused unopened; the manifest above the folder not read (fixed) | FIFO detector; access time; `ImageSource` units |
| Find in Files | links out not followed | access times of `Secret.lean`, the linked folder's file unchanged; FIFO in the linked folder not opened |
| Go to Symbol in Workspace | linked packages and library folder skipped (fixed) | access times of the `.ilean` files; `HostileFolder` |
| Quick Open's ignore rules | a linked `.gitignore` not followed (fixed) | access time of `outside/rules`; `HostileFolder` |
| Terminal panel | the user's shell starts; its `PATH` holds nothing of the folder; trusted `PATH` needs the Lake workspace trusted (hardened) | the shell hook's recorded `PATH`; `TermToolchain` |
| Session restore, crash recovery (hot exit) | the unsaved change restored from IDEiL's recovery folder; no copy in the folder; nothing runs | `tr_hostile_restore`; no `*ideil-recover*` in the project |
| Open Recent | restricted, nothing runs | `tr_hostile_restore` |
| Files named like options | nothing runs (restricted); trusted: no marker from git | flow |
| Library Get/Update | IDEiL's catalogue into its own Library folder; not reachable from the folder | `spawn-check` (`own`); not exercised end to end |
| After Trust | ran: the lakefile, Lake's `post_update` (its first resolve of the project), the file's `run_cmd` and `#eval`; not run: git's monitor, filters, text converter and hooks, the lakefile's `script`, the file's `initialize` | `tr_hostile_trusted` |

Hardening with it: the engine is asked about the document it is handed; `ps`, `pgrep`, `sysctl` by full path;
`scripts/spawn-check.py` (stage `spawn` in the batch gate and `qa.sh --quick`).

Left as they are, noted: the bounded reads of ancestors' lakefiles, manifests and `lean-toolchain` that the trust
decision itself makes; `Supervised.findWorker`'s fallback to `PATH` when no worker is beside the app; Lake runs
between `createEngine`'s gate and the worker's own gate (a trust change in that window).

## Gate

`bash scripts/batch-gate.sh --id FX-QA8 --targets "ideil-gui-test ideil-test ideil-engine-test ideil-gui ideil
ideil-engine ideil-product ideil-gui-product" --units <26 units> --test <pool, kept engines, t1b hostile and trust,
mac-drive selftest, casefold sync, goldens> --frames --manual`: **BATCH GATE PASS**. Not run (`qa.sh --quick`
stages left to the sentinel): auto-blueprint crashdump dmg-build engine-unit fuzz fuzz-build gui-<k> gui-timing
provenance pty unit unit-timing.

Re-recorded on the merged head, each in its own commit: `tests/b5/hit-digests.txt`, `tests/th/screen-digests.txt`
(the empty Problems tab's text); the goldens `v3_3_problems`, `v3_4_palette`, `v3_5_tab_menu`, `v3_6_find` (the same
text; every other golden at 0 px or within its tolerance).
