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
| T5 | `?` / history | dim | the engine item is `unconfirmed why` | "Not confirmed any more: WHY (it is checked again when its tab is shown)"; WHY is one of "P.A was rebuilt since this file was checked", "the project was built since this file was checked", "its engine has not reported a finished check", "no engine is kept for it while its tab is hidden" |
| T6 | `⟳` / sync | dim | the engine item is `busy`; or `ready` with a progress line still set; or `ready` for another generation **on the active tab** | "Checking… (line N)" or "Checking…" |
| T7 | `?` / history | dim | `ready` for another generation on a tab that is **not** active (its text changed while hidden: Replace in Files, a reload) | "Changed since its last check: not checked yet (it is checked when its tab is shown)" |
| T8 | `⊗N` / the count, name in the error colour | error | `ready` for this generation and N > 0 errors | "N errors, M warnings" |
| T9 | `K✗` / error | error | `ready` for this generation, no errors, and a kernel rejected it: the lean4lean replay rejected declarations of this generation, or the re-check rejected the file (also one of an earlier generation, said so), or a declaration's kernel verdict is `failed` | "Rejected by the kernel: lean4lean rejected N declarations" / "… the verified re-check: REASON" (+ " (of an earlier version; it runs again on save)") / "… N declarations failed" |
| T10 | `⚠N` / the count | warning | `ready`, no errors, no rejection, N > 0 warnings (a `sorry` is a warning) | "No errors, N warnings" |
| T11 | `K⟳` / clock | dim | `ready`, clean, and a replay or re-check of this text is still to come (a replay verdict of another generation counts as still to come) | "No errors or warnings; the kernel's check is still running" |
| T12 | `K-` / unverified | warning | `ready`, clean, and the kernel check is switched off (`IDEIL_KERNEL=skip`), or the re-check declined or ended without a verdict | "No errors or warnings, but not checked by the kernel: the kernel check is switched off" / "… the verified re-check declined: REASON" / "… ended without a verdict: REASON" |
| T13 | `✓✓` / check-all | **success** | `ready` for this generation, no errors, no warnings, nothing pending or declined, the buffer **saved**, and either the re-check's verdict for **this generation** is `accepted`, or the lean4lean replay's verdict for this generation passed (`kernelOf`: `accepted?`) | "No errors or warnings; this saved version was re-checked by a second checker (the re-check on save), which accepted it" (or "(the lean4lean replay)") |
| T14 | `✓` / check | **dim, never the success colour** | as T13 but without that acceptance, with the kernel route `inline` (`cpp`, also the external engine's) or a passed replay: unsaved, re-check off, no checker on this route, not run yet, the text changed since | "No errors or warnings; accepted by Lean's kernel while it was elaborated, not re-checked by a second checker: WHY"; WHY is "it has unsaved changes (the re-check runs on save)", "the re-check is switched off", "no second checker on this route (TOOLCHAIN)", "not re-checked yet (the re-check runs on save)", "the text changed since the re-check (it runs again on save)" |
| T15 | (none) | | `ready`, clean, but the kernel item was never reported (`KernelRun.unknown`): nothing is known, so nothing is shown | |

The hover also lists the engine, kernel and check items and the engine's workers with their memory
(`manual/Manual/Guide/Window.lean`, the status bar section). A press on the tab's mark shows the same
sentence as a notification.

Tests: `LeanTests/TabCheckStates.lean` (each state and its words), `LeanTests/VerdictCurrency.lean` (reports of
another generation, another document, the bridge's restore), `LeanTests/VerdictOracle.lean` (the property
below, against ground truth), `LeanTests/StatusBarHidden.lean`, `LeanTests/CheckedWords.lean`,
`tests/pty/test_verdict_currency.py` (four end-to-end cases in the terminal UI).

**The property the tests aim at** (`LeanTests/VerdictOracle.lean` module docstring): a positive mark on a tab
implies that a running engine finished exactly the text the tab holds, against the inputs that are current,
and found it clean; the double tick implies also that the independent check accepted exactly that text and
those inputs, and that the buffer is saved. The oracle runs the real application loop and the real bridge,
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
| `✓✓` / check-all | success | Lean's silent "goals accomplished" message inside it **and** a second checker accepted it in this epoch (its command replayed, or the re-check accepted the file and it has constants) | "goals accomplished, accepted by a second checker" |
| `✓` / check | **dim** | "goals accomplished", no second checker's acceptance | "goals accomplished" |
| `✓` / check | success | no message at all (a definition, typically) and a second checker accepted it | "ok, accepted by a second checker" |
| (none) | | no message and no second checker | |

Further rules: a declaration whose lines no longer match the lines the statuses were computed for has no mark
(`declAt`); a declaration reaching below the first edited line has no mark until the next statuses
(`EditorDoc.declFresh`). On the external engine there are no gutter marks (the manual's engine table,
`manual/Manual/Guide/Lean.lean` "Engines and Toolchains").

**Two marks share a shape in the GUI gutter.** The dim `✓` (elaborated only) and the success-coloured `✓` (a
definition accepted by a second checker) are the same codicon `check`; so is a `✓✓` declaration when the line
number column is too narrow for the double tick (`PxGutter.lean`: `if g == "✓✓" && numW ≥ … then "check-all"
else "check"`). Only the colour tells them apart there.

## Status bar items (when the bar is shown)

| Item | Texts | Condition | Code |
|---|---|---|---|
| Engine | `supervised idle`, `embedded idle`, `external idle` (+ ` [TOOLCHAIN · Lean server]` or ` [TOOLCHAIN · lean-beam]` on the external engine, `Limits.routeTag`) | `ready` as above; **a word, not a tick**: it says what the engine does, not that the file has no problems | `Poll.lean` `idleMark`, the label line |
| | `⟳`, `⟳ L42` | busy, with the 1-based progress line | `progressTagOf` |
| | `✗`, ` stopped`, ` stale` | an engine error or stopped; ` stale` while a replaced worker's old diagnostics are shown | |
| | `○ (…)` | the engine is still being created or its worker never answered (the reason in brackets) | `supervisedStalled`, `lookupWaitNote`, `Supervised.noAnswerNote` |
| Kernel | `kernel: cpp`, `kernel: NONE`, `kernel: lean4lean ⟳`, `kernel: lean4lean ✓ N`, `kernel: lean4lean ✗ N`, `kernel: cpp (v4.34.1)` (external) | the route and, for lean4lean, its last verdict | `Ops.lean` `initialKernelLabel`; `Ideil/Engine/External/Limits.lean` `kernelLabel` |
| Check | `check: -`, `check: off`, `check: pending`, `check: con-leche ✓ N (T ms)`, `check: skipped: the file uses sorry`, `check: declined: …`, `check: rejected: …`, `check: error`, `check: timeout`, `check: n/a (…)` | the re-check's last answer for this document, of the current epoch | `Ideil/Kernel/Verify.lean` `Verdict.label`, `sorryLabel` |
| | `check: - (unsaved)`; `✓` replaced by `partial` | shown instead of a `✓` label while the buffer has unsaved changes; while the file has errors | `Ideil/UI/View/StatusBar.lean` `checkShown` |

The bar's check item is the label text; the tab reads the same facts as data with their generation. They
can differ: the bar's `check: … ✓` label stays while the buffer is not dirty, also when the text's generation
moved (an undo back to the saved text, for example), where the tab shows the dim `✓` "the text changed since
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

## What is not detected

Stated as plainly as the positives. Each is either a decision (on purpose) or a limit; none is hidden in the
product's own documents, but some are only in code comments or decision files, as marked.

1. **The dim tick claims more than IDEiL knows (open, see below O-1).** A buffer with a theorem whose proof
   uses a constant added with the kernel switched off (`set_option debug.skipKernelTC true` with
   `Lean.addDecl`, the text `FORGED` of `tests/pty/test_verdict_currency.py`) shows the dim `✓` while unsaved,
   and the dim `✓` saved when the re-check is switched off (`IDEIL_CHECKER=off`), and always on the external
   engine (no second checker there). The gutter shows the dim `✓` beside the false theorem. Saved with the
   re-check on, the tab shows `K✗` and no line keeps a tick (`test_unsaved_forgery_gets_the_weaker_mark`,
   `test_checker_off_never_gets_the_stronger_mark`; the reviewer's logs `docs/qa/round8/passes/fx-v/after/`).
2. **An imported source edited but not rebuilt** changes no mark: Lean itself would still import the old
   `.olean`, so the mark keeps saying what Lean would say; it changes once the import is built (on purpose:
   `docs/decisions/WP8-FX-V-verdicts-and-permits.md` §1; the module docstring of `TabCheck.lean`).
3. **Imports are identified by modification time and size** of the `.olean` files Lean loaded, not by
   contents. A rebuilt import whose file keeps both is not noticed. The shown tab's engine is asked every
   2 s (`Config.inputsPollMs`), one hidden tab's kept engine per round in turn, every engine when a build IDEiL
   ran ends; until the next answer the mark is the one from before. A file written while or after the
   import ran counts as changed.
4. **The toolchain's own library** (Lean's `.olean` files, Mathlib is *not* part of it) is assumed not to
   change under a running IDEiL; it is not listed.
5. **Builds outside IDEiL on the external route.** A project on another toolchain (plain `lean --server`,
   lean-beam) does not list its imports; its documents are checked again when a build IDEiL started ends,
   and a build made in a terminal is not noticed there. On that route the strongest mark is the dim `✓`.
6. **The re-check is of the saved file and of what the file uses.** Imported declarations the file does not
   use are not checked; the export is made in the engine's process, which runs the project's metaprograms
   (`VOCABULARY.md` §3).
7. **Lean's kernel route is a route, not a per-declaration verdict.** `kernel: cpp` is shown for a file that
   switches the kernel off for one declaration; only the re-check notices (item 1).
8. **The Sorry Tracker is a text search**; the Comparator audit compares **printed** types and no definition
   bodies; "matches its manifest" is the image shipper's own manifest.
9. **The oracle uses stand-in engines** (above): the property is tested end to end only for the four pty
   cases and the reducer tests.

## Open: a display that contradicts the documents

**O-1. The dim tick's hover says "accepted by Lean's kernel while it was elaborated".** The decision that
defines the state says the opposite: "Lean's inline kernel is what `set_option debug.skipKernelTC` in a file
turns off, so `elaborated` claims no kernel verdict" (`docs/decisions/WP8-FX-V-verdicts-and-permits.md`, "The
two positive marks"; the same sentence in the module docstring of `Ideil/UI/State/TabCheck.lean`). The hover
text (`TabCheck.describe`, `.elaborated`) and the manual's marks page ("`✓` (dim) on a tab … and Lean's kernel
accepted it while it was elaborated", `manual/Manual/Guide/Marks.lean`) state a kernel verdict. For the forged
buffer of item 1 the statement is false for the forged constant, which no kernel saw (shot
`shots/p2-03-forgery-unsaved-hover.png`). Found while preparing this packet; not fixed (this packet changes no
product code); `HISTORY.md` lists it as open (J).

**O-2. With the kernel switched off the manual says nothing checks the declarations; the re-check still does.**
The manual's marks page: "`kernel: NONE` — the kernel is switched off (`--kernel skip`): nothing checks the
declarations, and the tab says *not checked by a kernel*" (`manual/Manual/Guide/Marks.lean`). In the product
with `IDEIL_KERNEL=skip` the re-check on save still runs and accepts (`check: con-leche ✓ 1281`), the gutter shows
green double ticks "accepted by a second checker", and the tab shows `K-` "not checked by the kernel: the kernel
check is switched off" (`TabCheck.lean` `checkOf` puts `kernelNone` before `passed`; shot
`shots/p2-11-kernel-skip-hover.png`). The tab and the manual understate, the gutter is right; the two displays
disagree with each other and the manual is wrong about the product. Open (`HISTORY.md` J2).
