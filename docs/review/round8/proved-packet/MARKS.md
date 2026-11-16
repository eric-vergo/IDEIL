# Every mark and wording in the editor

What each display in the editor says, the exact state condition behind it (in words), and where the code
decides it. "Tab" is the tab of a Lean file; "the bar" is the status bar, which is **hidden by default**
(`statusBarVisible`, `manual/Manual/Guide/Window.lean`); while it is hidden each Lean tab carries the
file's check state after its name (`Ideil/UI/State/TabCheck.lean` `State.tabChecksShown`). Shots of each state
are in `shots/` (`MATRIX.md` lists them; the terminal UI has the same marks as text).

Words used below:

- **generation**: a counter on each open tab's text, moved by every change of its lines in the one function
  that changes them (`Ideil/UI/State/Doc.lean` `EditorDoc.withText`: an edit, undo, redo, a reload from disk, a
  restored recovery copy, Replace in Files). Every report from the engine is kept with the generation of the
  text it was about (`Ideil/UI/EngineReport.lean` `DocVerdict`, `DocVerdict.record`) and counts only while the
  tab's text is still at that generation.
- **stated finished**: the engine's own statement that it finished the version it holds
  (`Ideil/Engine/Types.lean` `EngineStatus.finished`). Producers: the supervised engine keeps what its *live*
  worker pushed for the version it was last given and clears it on every edit sent, start, kill and end of
  the worker (`Ideil/Engine/Supervised.lean` `handleMsg`, `mutate`, `kill`, the reader's end, `status`); the
  embedded engine sets it when the reporter of the current generation finished without failure
  (`Ideil/Engine/Embedded.lean`, `status`); the external engine derives it from the server's progress or
  its answer for the current version (`Ideil/Engine/External.lean`, `status`).
- **inputs confirmed**: the engine was asked, at the current operation epoch, whether the `.olean` files its
  header imported (outside the toolchain's own library) still have the modification time and size they had
  when they were loaded, and said yes (`Engine.inputs`; the bridge: `Ideil/UI/EngineBridge/Poll.lean`
  `askInputs`, `takeInputs`, `Config.inputsPollMs` = 2000 ms). The external engine does not list its inputs
  (`untracked`) and counts as confirmed except right after a build IDEiL ran.

## The engine's verdict for a document

The bridge reports the engine item as data (`EngineRun`, `Ideil/UI/EngineReport.lean`) with the generation it
handed the engine (`EngineUpdate.gen`). `Ideil/UI/EngineBridge/Poll.lean` (the status step of `poll`):

- `ready` ⇔ the engine **stated finished**, no engine error, not busy (no operation in flight, nothing waiting
  to be sent, the engine not busy), not stopped, the **inputs confirmed** at this epoch, not stalled, and
  not showing the diagnostics of a replaced worker (`staleUntilIdle`). An engine that is merely silent (a
  worker whose output ended and whose exit is not reported yet, a worker just started) is busy, never ready.
- `stopped` ⇔ an engine error, or the engine says stopped. A dead worker is restarted once automatically;
  the restart is armed again only after a stated finish, so a worker that dies every time is restarted once
  and then stays stopped (`loc.armed`).
- **The setup is the file's own** is part of `ready`: an engine that started from the project record runs
  with another file's options until Lake's own answer for this file arrives (`ProjectInfo.check?`). Until then
  nothing is `ready`: the engine item keeps the busy mark (`⟳ [awaiting Lake]`), and once the engine itself
  has finished, the report is `noProject` with the reason `awaitingLakeWhy`, so the tab, the gutter and the
  status items show what `noProject` shows (below).
- `noProject why` ⇔ the conditions of `ready` hold, and Lake gave no answer for the file
  (`ProjectInfo.warning?`: an import not built, `lake setup-file` failed, took longer than its 30 s limit, was
  stopped because trust was taken back, printed bad output, a dependency missing). The engine then elaborated
  without the options the project sets, so its finished check is never reported as `ready` (read before the
  report in the same poll: no poll states `ready` first). A late answer that is a warning arrives while the
  file awaits it, so no `ready` comes before it.
- `unconfirmed why` (a hidden tab only) ⇔ its kept engine answered that an import changed, or (after a build)
  that it cannot say, or no engine is kept for it any more (`unconfirmedWhy`, `takeInputs`).
- For the shown tab a changed import restarts its engine at once with the message "Checking again: P.A was
  rebuilt since this file was checked" (`inputsChangedMessage`).

## Tab marks

Decided by `State.tabCheck?` (`Ideil/UI/State/TabCheck.lean`), first matching row wins. Terminal mark
(`TabCheck.mark`), GUI codicon (`Ideil/UI/PxTabs.lean` `checkIcon?`), colour (`checkColor?`, `TabCheck.style?`),
hover text (`TabCheck.describe`).

| # | Mark (terminal / GUI) | Colour | Exact condition | Hover |
|---|---|---|---|---|
| T1 | `RO` / lock | dim | the file is read-only (a toolchain or package source, IDEiL's own source) | "Read-only" or "Read-only: IDEiL source" |
| T2 | (count only) / (count only) | error / warning | **nothing has been reported for this document yet**: its diagnostics name errors (`⊗N`) or warnings (`⚠N`); otherwise no mark at all | as T8, T10 |
| T3 | `⊘` / shield | warning | the engine item is `restricted`: the folder is not trusted | "Restricted mode: not checked until the folder is trusted" |
| T4 | `✗` / circle-slash | error | the engine item is `stopped` | "Not checked: its engine stopped (Lean: Restart Engine)" |
| T5 | `?` / question | dim | the engine item is `unconfirmed why` | "Not confirmed any more: WHY (it is checked again when its tab is shown)"; WHY is one of "P.A was rebuilt since this file was checked", "the project was built since this file was checked", "its engine has not reported a finished check", "no engine is kept for it while its tab is hidden" |
| T5b | `L?` / question | dim | the engine item is `noProject why` for this generation and the diagnostics name no error (with errors: T8, the errors found are shown; with another generation or a progress line: T6, T7) | "Not checked with the project's settings: WHY (Lean: Restart Engine asks Lake again)"; WHY is Lake's message ("imports not built: P.A; run build (F7)", "Lake's lookup of this file (lake setup-file) took longer than its 30 s limit", "… was stopped before it answered: REFUSAL", "lake setup-file failed (N): …"), or, while Lake's own answer is still to come, "Lake has not answered for this file yet; its engine started with the settings of another file of the project" |
| T6 | `⟳` / sync | dim | the engine item is `busy`; or `ready` with a progress line still set; or `ready` for another generation **on the active tab** | "Checking… (line N)" or "Checking…" |
| T7 | `Δ` / diff-modified | dim | `ready` for another generation on a tab that is **not** active (its text changed while hidden: Replace in Files, a reload) | "Changed since its last check: not checked yet (it is checked when its tab is shown)" |
| T8 | `⊗N` / the count, name in the error colour | error | `ready` for this generation and N > 0 errors | "N errors, M warnings" |
| T9 | `K✗` / error | error | `ready` for this generation, no errors, and a kernel rejected it: the lean4lean replay rejected declarations of this generation, or the re-check rejected the file (also one of an earlier generation, said so), or a declaration's kernel verdict is `failed` | "Rejected by the kernel: lean4lean rejected N declarations" / "… the verified re-check: REASON" (+ " (of an earlier version; it runs again on save)") / "… N declarations failed" |
| T10 | `⚠N` / the count | warning | `ready`, no errors, no rejection, N > 0 warnings (a `sorry` is a warning) | "No errors, N warnings" |
| T11 | `K⟳` / clock | dim | `ready`, clean, and a replay or re-check of this text is still to come (a replay verdict of another generation counts as still to come) | "No errors or warnings; the second check is still running" |
| T12 | `K-` / unverified | warning | `ready`, clean, and either Lean's own kernel is switched off (`IDEIL_KERNEL=skip`) **and the re-check has not accepted this saved text**, or the re-check declined or ended without a verdict | "No errors or warnings from Lean's elaborator, but not checked by any kernel: Lean's own kernel is switched off (kernel: NONE), and no second checker has checked this text: WHY" / "… the verified re-check declined: REASON" / "… ended without a verdict: REASON" |
| T13 | `✓✓` / check-all (**the only tick**) | **success** | `ready` for this generation, no errors, no warnings, nothing pending or declined, the buffer **saved**, and the re-check's verdict for **this generation** is `accepted` (`kernelOf`: `accepted?`; a passed lean4lean replay alone is T13b). Also with Lean's own kernel switched off: the mark follows what was checked | "No errors or warnings; this saved version was re-checked by a second checker (the re-check on save), which accepted it"; with the kernel off it goes on "; Lean's own kernel was switched off while it was elaborated (kernel: NONE)" |
| T13b | `K+` / circle-large (**a ring, not a tick**) | **dim, never the success colour** | as T13 without the re-check's acceptance, and the lean4lean replay of this generation passed (saved or not: the replay is of the engine's text). The replay covers the declarations of the open file; a constant taken from an imported module is taken as given, so a theorem proved from a forged constant of an import is replayed without complaint | "No errors or warnings; lean4lean replayed this file's own declarations and accepted them (N). Constants taken from imported modules were not replayed: they are taken as given. Not re-checked with everything it uses: WHY" |
| T14 | `–` / dash (**a dash, not a tick**) | **dim, never the success colour** | as T13 but without that acceptance, on a route where Lean's own kernel runs inline (`cpp`, also the external engine's) or after a passed replay: unsaved, re-check off, no checker on this route, not run yet, the text changed since | "Lean's elaborator reported no errors or warnings for this text; not checked by a second checker: WHY"; WHY is "it has unsaved changes (the re-check runs on save)", "the re-check is switched off", "no second checker on this route (TOOLCHAIN)", "not re-checked yet (the re-check runs on save)", "the text changed since the re-check (it runs again on save)". No word of it says kernel, accepted, verified or proved |
| T15 | (none) | | `ready`, clean, but the kernel item was never reported (`KernelRun.unknown`): nothing is known, so nothing is shown | |

The hover also lists the engine, kernel and check items and the engine's workers with their memory
(`manual/Manual/Guide/Window.lean`, the status bar section). A press on the tab's mark shows the same
sentence as a notification.

Tests: `LeanTests/TabCheckStates.lean` (each state and its words; the table of 4,536 combinations with the
seven engine items), `tests/pty/test_project_settings.py` (the real terminal UI: an import edited and not
rebuilt in a project with `autoImplicit = false`, a slow lookup in a trusted folder on both engines, a folder
trusted while the editor runs, trust taken back during the lookup), `tests/engine/run.sh` lane `lookup` (the
engine program on the command line), `LeanTests/VerdictCurrency.lean` (reports of
another generation, another document, the bridge's restore), `LeanTests/VerdictOracle.lean` (the property
below, against ground truth), `LeanTests/StatusBarHidden.lean`, `LeanTests/CheckedWords.lean`,
`tests/pty/test_verdict_currency.py` (ten end-to-end cases in the terminal UI: a changed import, a dead
worker, a worker that stops again, an unsaved forgery, the re-check off, the kernel off, and a file changed
on disk while hidden, while shown, deleted or replaced, and by a `git checkout` of several open files).

**The property the tests aim at** (`LeanTests/VerdictOracle.lean` module docstring): the dash and the double tick
on a tab, and the double tick in the gutter of the shown tab, each imply that a running engine finished exactly
the text the tab holds, against the inputs that are current and with the settings its project gives the file
(the stand-in's `noSetup`, the operation `nosetup`, the case `noSettings`), and found it clean; the double tick implies also that the independent check accepted exactly that text
and those inputs, that the buffer is saved, and (once the loop had its two seconds to look) that the file on
disk holds exactly that text. The oracle runs the real application loop and the real bridge,
with **stand-in engines** that keep the ground truth; it does not exercise the real engines' production of
"finished" (the end-to-end pty tests do, for the supervised engine).

## Gutter marks (one per declaration)

`Ideil/UI/Chrome.lean` `declGlyph` and `declMark`; drawn by `Ideil/UI/PxGutter.lean`; the message on a press
by `Ideil/UI/RunMouse.lean` `declStatusText`. The declaration's state comes from the engine
(`Ideil/Engine/Embedded/Status.lean` `classify`), its kernel verdict from the bridge's merge of the replay and
the re-check **of the current operation epoch only** (`Ideil/UI/EngineBridge/Kernel.lean` `kernelFacts`,
`mergeKernel`).

| Mark | Colour | Condition (first match) | Message ("KIND NAME: …") |
|---|---|---|---|
| `✗` / error | error | an error inside the declaration, or a kernel rejected one of its constants | "error" / ", kernel check failed" |
| `?` / question | warning | it uses `sorry` (the warning, or `sorryAx` among its axioms) | "contains sorry" |
| `!` / warning | warning | a warning inside it | "warning" |
| `⟳` / sync | dim | not elaborated yet | "elaborating" |
| (none) | | the re-check rejected the file without naming one of this declaration's constants: no positive mark on any declaration of that file | "…, not accepted: the re-check rejected this file" |
| `○` / circle-large | **dim** | lean4lean replayed its command in this epoch and accepted it, and the re-check has not accepted the file (`UIKernelState.replayed`): imported constants taken as given | "…, replayed by lean4lean (constants from imported modules taken as given)" |
| `✓✓` / check-all, or check where the column is narrow | success | the re-check accepted the file in this epoch and it has constants (`UIKernelState.verified`): a theorem with Lean's silent "goals accomplished" message, or a definition without any message | "no errors reported by Lean's elaborator, accepted by a second checker" / "no errors reported, accepted by a second checker" |
| `–` / dash | **dim** | "goals accomplished", no second checker's acceptance | "no errors reported by Lean's elaborator; not checked by a second checker" |
| (none) | | no message and no second checker | |

Further rules: **the tick is shown only while the document's engine item is `ready` for the text's current
generation** (`declMark`): not while the engine checks again after a restart (an import built again restarts
it), is stopped or no longer confirmed; and for a file whose engine item is `noProject` neither the tick nor
the dash is shown (errors, `sorry` and warnings stay). A declaration whose lines no longer match the lines the statuses were computed for has no mark
(`declAt`); a declaration reaching below the first edited line has no mark until the next statuses
(`EditorDoc.declFresh`). On the external engine there are no gutter marks (the manual's engine table,
`manual/Manual/Guide/Lean.lean` "Engines and Toolchains").

**Shapes in the GUI gutter.** A tick, single (`check`) where the line-number column is narrow and double
(`check-all`) where it has room (`PxGutter.lean`), always means "accepted by a second checker" and is always in
the success colour; the state without a second checker is the codicon `dash`. The two states differ by shape at
every width.

## Status bar items (when the bar is shown)

| Item | Texts | Condition | Code |
|---|---|---|---|
| Engine | `supervised idle`, `embedded idle`, `external idle` (+ ` [TOOLCHAIN · Lean server]` or ` [TOOLCHAIN · lean-beam]` on the external engine, `Limits.routeTag`) | `ready` as above; **a word, not a tick**: it says what the engine does, not that the file has no problems | `Poll.lean` `idleMark`, the label line |
| | `⟳`, `⟳ L42` | busy, with the 1-based progress line | `progressTagOf` |
| | `✗`, ` stopped`, ` stale` | an engine error or stopped; ` stale` while a replaced worker's old diagnostics are shown | |
| | `○ (…)` | the engine is still being created or its worker never answered (the reason in brackets) | `supervisedStalled`, `lookupWaitNote`, `Supervised.noAnswerNote` |
| | `idle [no project settings]`, the item in the warning slot | the engine item is `noProject` (above): Lake gave no answer | `Poll.lean` `noProjectTag`; `StatusBar.lean` `statusItemSlot?` |
| | `⟳ [awaiting Lake]` | the engine finished and Lake's own answer for the file is still to come: the engine item is `noProject` with `awaitingLakeWhy` | `Poll.lean` `awaitingLakeTag` |
| Kernel | `kernel: cpp`, `kernel: NONE`, `kernel: lean4lean ⟳`, `kernel: lean4lean replayed N (imports as given)` (the label `kernel: lean4lean ✓ N` of `ideil-engine --kernel-check`, worded without a tick by `StatusBar.lean` `replayWords`), `kernel: lean4lean ✗ N`, `kernel: cpp (v4.34.1)` (external) | the route and, for lean4lean, its last verdict | `Ops.lean` `initialKernelLabel`; `Ideil/Engine/External/Limits.lean` `kernelLabel` |
| Check | `check: -`, `check: off`, `check: pending`, `check: con-leche ✓ N (T ms)`, `check: skipped: the file uses sorry`, `check: declined: …`, `check: rejected: …`, `check: error`, `check: timeout`, `check: n/a (…)` | the re-check's last answer for this document, of the current epoch | `Ideil/Kernel/Verify.lean` `Verdict.label`, `sorryLabel` |
| | `kernel: - (no project settings)`, `check: - (no project settings)` | shown instead of a label with a `✓` while the engine item is `noProject` | `StatusBar.lean` `withoutTick`, `kernelShown`, `checkShown` |
| | `check: - (unsaved)`; `✓` replaced by `partial` | shown instead of a `✓` label while the buffer has unsaved changes; while the file has errors | `Ideil/UI/View/StatusBar.lean` `checkShown` |

The bar's check item is the label text; the tab reads the same facts as data with their generation. They
can differ: the bar's `check: … ✓` label stays while the buffer is not dirty, also when the text's generation
moved (an undo back to the saved text, for example), where the tab shows the dash `–` "the text changed since
the re-check". Not seen to mislead in this packet's runs; listed as a question (`QUESTIONS.md` Q5).

## Other displays

| Display | Text | Condition | Code / test |
|---|---|---|---|
| Infoview | "Goals accomplished ✓" | Lean's own phrase: no goals at the caret, as the elaborator sees it at that point; the title says `(updating…)` until fresh goals; "Waiting for Lean…" before the check reached the caret | the manual, `manual/Manual/Guide/Lean.lean`; `LeanTests/VerdictCurrency.lean` |
| Problems tab, empty | "No problems in the open files or the last build" / "No problems found in the open files or the last build; N open Lean files are not checked" | the second form whenever some open Lean file has no finished check of its current text (`State.uncheckedOpen`) | `TabCheck.lean` `problemsEmptyText` |
| Sorry Tracker, empty | "Scanning the project for sorry…" until a scan answered; then "No sorry in the project's .lean files (Refresh or F5 scans again)" | a **text search** of the project's files, refreshed on save and F5; not an axiom check | `Ideil/UI/RunSorries.lean` `scanningMsg`, `Ideil/UI/Panel.lean`; `LeanTests/B5Sorries.lean` |
| Comparator audit | "✓ Printed statements match: N declarations, 0 sorry, axioms of T: …" / "✗ Solution differs: …"; rows "missing in Solution", "type differs: …", "uses sorry", "extra axioms: …", "helper", "axiom (not in Challenge)" | names equal, **printed** types equal, no `sorry`, no axiom outside the standard three, Challenge without errors, answers of both files' current text | `Ideil/UI/Diff.lean` `compare`; `manual/Manual/Guide/Lean.lean` "The Comparator Audit" |
| Help ▸ Verify This Build | "This build matches its build manifests."; per group "matches", "matches in what was checked; not checked here: Signature" | hashes of this copy of IDEiL's own files against its manifests; nothing about a Lean project | `Ideil/UI/VerifyBuild.lean`; `LeanTests/BuildVerify.lean` |
| Image tab (a PILean picture) | "Generated by NAME — FILE:LINE · fingerprint … · matches its manifest" (or "stale", "not in manifest", "no manifest") | the file's SHA-256 equals the one a `manifest.json` beside it lists; the manifest ships with the image, so this is self-attested | `Ideil/UI/ImageSource.lean` (`.verified => "matches its manifest"`); SECURITY S-28; `LeanTests/ImageSource.lean` |
| Blueprint freshness | no badge (fresh), a count or `!` (stale), "freshness unknown" with a `?` badge and the banner "Whether this page is up to date is not known: no check of its sources has answered" | the inputs' fingerprint on disk; unknown before any check answered or after a failed one | `Ideil/UI/RunBlueprintFresh.lean` `unknownLabel`, `unknownBanner` |
| Trust prompt | "Trust this folder? …", the subjects (Lake project, Git repository, Lean file), "Trust it only if you trust the authors.", "After Trust, IDEiL runs its lakefile and Lean files; / Lake may run its update hooks and fetch dependencies; / your commits and stashes run its git hooks.", "Trusting a folder also trusts every folder inside it.", "Restricted mode: you can read, search and edit; …" | a permission, not a check | `Ideil/UI/TrustPrompt.lean` `body`, `afterTrust` |
| Restricted folder's terminal | first line "IDEiL: DIR is in restricted mode, so this shell starts in your home folder (a prompt there could run the folder's git settings). To go there: cd DIR" | the shell's folder or its Lake workspace or its git repository is not trusted | `Ideil/UI/App/Terminal.lean` `restrictedShellNotice`, `termStart` |
| Git commit, stash, add, reset from IDEiL in a repository with filter drivers | refused: "This repository's configuration defines git filter drivers (…), which IDEiL does not run: use git in a terminal for this repository" | the repository's own configuration (scope local or worktree) defines a filter driver | `Ideil/Project/Git.lean` `filtersRefusal` |
| Build panel | "exit 0 in 0.9 s, 0 errors", "up to date: nothing to build" | Lake's exit code and output | `manual/Manual/Guide/Lean.lean` "Building the Project" |
| Command line | `ideil-engine --check`: "con-leche: accepted 26 declarations (… ms, export … bytes in … ms)" | the checker's own words | `Ideil/Kernel/Verify.lean` `Verdict.line` |

## The file behind a tab

Every open tab, shown or not, is compared with its file every two seconds (`Ideil/UI/RunDisk.lean` `decide`,
`pollMs`; `Ideil/UI/App/Loop.lean` `afterTick`), and at once when the window comes to the front, the active
tab changes, on Refresh and before a diff or an audit.

| The file | The tab | Its mark |
|---|---|---|
| changed, the tab has no unsaved changes, **hidden** | reloaded (a new generation) | `Δ` until it is shown, then checked (T7) |
| changed, no unsaved changes, **shown** | reloaded, sent to the engine | `⟳`, then what the check finds; the dash `–` when clean (the re-check runs on a save from IDEiL, not on a reload) |
| changed, the tab has unsaved changes | keeps its text; notice "NAME: file changed on disk (Revert File to reload)" once | whatever an unsaved text has: never `✓✓` |
| deleted or moved away | keeps its text **as unsaved changes**; notice "NAME: file deleted on disk (Save writes it again)" | the dash (or its problems): never `✓✓` |
| replaced by another file (a rename over it), a `git checkout` of several open files | as "changed", each tab by itself | as above |

## What is not detected

Stated as plainly as the positives. Each is either a decision (on purpose) or a limit; none is hidden in the
product's own documents, but some are only in code comments or decision files, as marked.

1. **A forged declaration is not detected until the file is saved.** A buffer with a theorem whose proof uses a
   constant added with the kernel switched off (`set_option debug.skipKernelTC true` with `Lean.addDecl`, the
   text `FORGED` of `tests/pty/test_verdict_currency.py`) shows the dash while unsaved, the dash when saved with
   the re-check switched off (`IDEIL_CHECKER=off`), and always the dash on the external engine (no second
   checker there). The gutter shows the dash beside the false theorem. The dash claims only that the elaborator
   reported no errors or warnings, which is true of that buffer. Saved with the re-check on, the tab shows `K✗`
   and no line keeps a mark (`test_unsaved_forgery_gets_the_weaker_mark`,
   `test_checker_off_never_gets_the_stronger_mark`).
2. **An imported source edited but not rebuilt** changes no mark of a tab that is already checked: Lean
   itself would still import the old `.olean`, so the mark keeps saying what Lean would say; it changes once
   the import is built (on purpose: `docs/decisions/WP8-FX-V-verdicts-and-permits.md` §1; the module docstring
   of `TabCheck.lean`). A file whose engine starts in that state (opened then, or Restart Engine) asks Lake,
   gets no answer ("imports not built") and is in the state `noProject` above: no dash and no tick
   (`docs/decisions/FX-ACC8-permits-and-project-settings.md`).
3. **Imports are identified by modification time and size** of the `.olean` files Lean loaded, not by
   contents. A rebuilt import whose file keeps both is not noticed. The shown tab's engine is asked every
   2 s (`Config.inputsPollMs`), one hidden tab's kept engine per round in turn, every engine when a build IDEiL
   ran ends; until the next answer the mark is the one from before. A file written while or after the
   import ran counts as changed.
4. **The toolchain's own library** (Lean's `.olean` files, Mathlib is *not* part of it) is assumed not to
   change under a running IDEiL; it is not listed.
5. **Builds outside IDEiL on the external route.** A project on another toolchain (plain `lean --server`,
   lean-beam) does not list its imports; its documents are checked again when a build IDEiL started ends,
   and a build made in a terminal is not noticed there. On that route the strongest mark is the dash `–`.
6. **The re-check is of the saved file and of what the file uses.** Imported declarations the file does not
   use are not checked; the export is made in the engine's process, which runs the project's metaprograms
   (`VOCABULARY.md` §3).
7. **Lean's kernel route is a route, not a per-declaration verdict.** `kernel: cpp` is shown for a file that
   switches the kernel off for one declaration; only the re-check notices (item 1). No mark or hover words the
   route as a verdict.
8. **The Sorry Tracker is a text search**; the Comparator audit compares **printed** types and no definition
   bodies; "matches its manifest" is the image shipper's own manifest.
9. **The oracle uses stand-in engines** (above): the property is tested end to end only for the pty cases and
   the reducer tests.
10. **A file is identified by its modification time** (seconds and nanoseconds). One replaced by another file
   that carries the same time to the nanosecond is not noticed; for up to two seconds after a change on disk
   a tab shows the mark from before.
11. **A reloaded file is not re-checked by the second checker**: the re-check runs on a save from IDEiL, so a
   file changed outside and reloaded ends at the dash until it is saved here.

## Closed since the first version of this packet

The first version listed two displays that contradicted the documents. Both are fixed and described above as
they are now; `HISTORY.md` sections J and J2 say what was wrong and how each is tested.

- **O-1** (the dim tick's hover said "accepted by Lean's kernel while it was elaborated"): the state claims no
  kernel verdict in any of its words, and is a dash, not a tick (T14).
- **O-2** (with the kernel switched off the tab, the gutter and the manual disagreed): the mark follows what was
  checked (T12, T13), and the manual's row for `kernel: NONE` says what was skipped, what still runs and what
  the mark is.
