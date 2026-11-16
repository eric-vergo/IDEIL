# RV-V: independent review of the verdict displays and the trust audit, at main `86a31729`

The reviewer's report, as it was handed back (the review changed no file; its harness refused a report file,
so the text is recorded here from the hand-back). It reviewed batch FX-QA8 (the marks that say a file was
checked, and the trust audit with the hostile project). Every finding was taken by fix batch FX-V
([`docs/status/WP8-FX-V.md`](../../status/WP8-FX-V.md), decisions in
[`docs/decisions/WP8-FX-V-verdicts-and-permits.md`](../../decisions/WP8-FX-V-verdicts-and-permits.md)); the rows
are `R8-RVV-01` to `R8-RVV-15` in [`docs/qa/BUGS.md`](../../qa/BUGS.md), and S-33 in
[`docs/research/round7/SECURITY.md`](../../research/round7/SECURITY.md). The evidence the report names under
`/tmp/r8-rvv-report/` is kept with the overseer's records outside the repository; the reproductions re-run before
the fixes are in [`docs/qa/round8/passes/fx-v/before/`](../../qa/round8/passes/fx-v/before/). The line numbers
are those of `86a31729`; the code has changed since.

## Where each finding went

| Finding | Fixed by | Row |
|---|---|---|
| 1 a rebuilt import leaves the tab checked | FX-V: the engine lists the imported `.olean` files, the bridge asks again | R8-RVV-01 |
| 2 a dead worker reads as ready and clean; 7 the respawn race | FX-V: `EngineStatus.finished` is a positive statement from a live worker | R8-RVV-02 |
| 3 "accepted by the kernel" for the inline kernel alone | FX-V: two positive marks (`✓✓` re-checked, dim `✓` elaborated only) | R8-RVV-03 |
| 4 a restored hidden tab keeps its version tag | FX-V: `EditorDoc.withText` is the one text mutation | R8-RVV-04 |
| 5 freshness unknown looks fresh | FX-V: "freshness unknown" with a `?` badge | R8-RVV-05 |
| 6 the property test shares the reducer's assumption | FX-V: `LeanTests/VerdictOracle.lean` | R8-RVV-06 |
| 8 the spawn gate passes with checks removed | FX-V: the trust gate is a type, `Ideil.Rt.Permit` | R8-RVV-08, S-33 |
| 9 detectors that could not fire | FX-V, in part (the generator and extraction are not opened by the flow) | R8-RVV-09 |
| 10 the out-of-scope notes | FX-V | R8-RVV-10 |
| 11 the user's commit with filters | FX-V: refused where a filter driver is defined | R8-RVV-11 |
| 12, 13 guide overclaims (the gate; "nothing else runs") | FX-V: the guide page rewritten | R8-RVV-12, R8-RVV-13 |
| 14 the restricted terminal starts in the folder | FX-V: it starts in the home folder | R8-RVV-14 |
| 15 three smaller overclaims | FX-V | R8-RVV-15 |

## Verdicts

- **A. Verdict currency: not sound.** The QA defect itself is fixed and the per-document bookkeeping is right, but five ways remain to see a positive mark without a current positive verdict; four I reproduced on the real engine or in the reducer.
- **B. Trust: sound with changes.** Restricted mode held against everything I threw at it. The static gate (`spawn-check.py`) is much weaker than the guide and S-31 say, and several "how shown" cells are evidence that could not have failed.
- **C. Guide page and SECURITY rows: sound with changes.** Three sentences overclaim; one risk a careful reader will ask about (a git-aware shell prompt) is only hinted at.

Evidence is under `/tmp/r8-rvv-report/` (`pty/` real-engine terminal runs with their drivers, `probes/Probe1.lean` reducer probe, `spawn-plant.txt`, `base/` baseline logs). Nothing in any repository was changed; the worktree `IDEIL-wt-rvv` is removed.

## Findings

### A. Verdict currency

**1. P1 (ran). A changed, rebuilt import leaves the tab "checked".**
- `B.lean` imports `A.lean`; B shows `✓`, gutter `✓✓`, `check: con-leche ✓ 8`.
- I changed `A.lean` on disk so B's theorem is false and rebuilt with the toolchain's `lake` (which then fails on B).
- Eight seconds later B's tab still shows `✓`, `✓✓` and `check: con-leche ✓`.
- Nothing watches the import closure: `needsRestartAfterBuild` (`Ideil/UI/EngineBridge/Poll.lean:156`) restarts only a tab that already had an import error or project warning.
- This case is absent from the author's table. Direction: when an olean in the closure changes or any build ends, mark the document `outdated` and re-check it when shown.
- Evidence: `pty/stale.log`, `pty/stale.py`.

**2. P1 (ran). A dead worker reads as "ready and clean".**
- `Ideil/Engine/Supervised.lean:439` sets `alive := false` at end of output; `lastError` is set only after `endOfOutput` waited up to 1000 ms for the exit code and the end of stderr (`Client.lean:361`).
- In that window `status` returns `busy = alive && busy = false` with no error (`Supervised.lean:804`), so the bridge sends `ready` plus the dead worker's (empty) diagnostics.
- The same poll sees "finished without error" and re-arms the automatic restart (`Poll.lean:599`), so the cycle never ends.
- Reproduction: a file whose `#eval` starts `/bin/sleep 4` with inherited stderr and then exits the worker, followed by `theorem never : False := by simp`, which is never reached.
- Result: the tab cycles `⟳ → ✓ (about 1 s) → ✗ → ⟳ → ✓ …` for the whole 25 s run; `✓` is on screen roughly a third of the time.
- Control: with a plain `IO.Process.exit 0` there is no `✓` and the restart stops after one try (`pty/crashplain.log`).
- Direction: `status` must report not-ready when `!alive`; `finished` must not re-arm unless the worker is alive.
- Evidence: `pty/crash.log`.

**3. P2 (ran). "Accepted by the kernel" is said where only the elaborator's inline kernel call was involved, and that call can be skipped.**
- Unsaved buffer: I pasted a forged `theorem false_holds : False := sneaky` (`sneaky` added under `debug.skipKernelTC`). The tab shows `K.lean* ✓` and line 7 gets a gutter `✓`, until save.
- The status bar is honest (`check: - (unsaved)`); the tab and its hover ("Checked: no errors or warnings, accepted by the kernel") are not. After save the tab goes to `K✗`. Evidence: `pty/unsaved.log`.
- With `IDEIL_CHECKER=off` the same file opened from disk shows `✓` permanently (`pty/opened_checker_off.log`). By reading, the external route (`check: n/a`) behaves the same.
- Cause: `kernelOf` (`Ideil/UI/State/TabCheck.lean:184`) sets `checked := true` for `.inline` regardless of the re-check, and an `.accepted` of an earlier generation does not qualify it.
- I do not agree with the author's default 2 as worded. Direction: `passed` only with an accepted re-check of this generation; otherwise a qualified state ("no errors; kernel inline; not re-checked in this version").
- After the rejection the gutter still shows `✓` on `false_holds : False` (P3, same log).

**4. P2 (ran in the stub reducer; reachability by reading). Hot-exit restore changes a hidden tab's text without changing `editGen`.**
- `State.restoreTab` (`Ideil/UI/RunBackup.lean:110`) uses `s.edit` on each tab and drops its commands; only the active tab's generation is bumped afterwards.
- Probe: tab 0 `passed` and hidden, then `backupsLoaded` for it. Its text becomes `theorem bad : False := sorry`, `editGen` stays 0, the tab stays `passed` with the "accepted by the kernel" hover; the other tab's generation is the one bumped.
- `sendHidden` also skips it (`Poll.lean:240`, same generation), so its engine never gets the text.
- Reachable when recovery copies load for a root while a checked tab is hidden (Open Folder with tabs open); I did not drive that in the app.
- This is the earlier round's bug class (text changes, tag does not). `replaceInBufs` was fixed for it; this path was not. Direction: bump `editGen` inside `State.edit`, `doUndo` and `doRedo` themselves, not in a hook that only sees the active tab.
- Evidence: `probes/Probe1.lean`.

**5. P2 (read). Blueprint "absence means fresh" is not true.**
- `Freshness.unknown` (no verdict yet, check failed, site missing) shows exactly what `.fresh` shows: no label, no banner (`Ideil/UI/RunBlueprintFresh.lean:111` and `:126`; `bpCheckedMsg` maps `.missing` and `.failed` to `.unknown`).
- Direction: a neutral "freshness unknown" mark.

**6. P3 (read). The property test checks the reducer against a model with the same assumption.**
- Both tag a report with the generation at receipt. The generator has two operations besides reports: `editGen + 1` and a tab switch.
- It never runs a real edit, undo, reload, recovery, close/reopen, restart or crash, so it could not find findings 2 or 4.
- `allows` treats `.inline` as acceptance at any generation, which encodes finding 3 as correct.
- It would catch a regression of the QA case, which is what it was written for.

**7. P3 (read). Respawn race.** `spawn` sets `busy := false`, `diags := #[]` before `replay` sets busy (`Supervised.lean:361` to `387`); a watchdog respawn outside an op can be read in between. Very narrow; the fix for finding 2 covers it.

### B. Trust

**8. P2 (ran). `spawn-check.py` passes with gates removed and with starts it cannot see.**

In a scratch copy, all of these passed together; the only line it reported was an incidental `@IO.Process.output` I had written (`spawn-plant.txt`):
- the `engineGate path` in front of `createUngated` removed (Lake's lookup and the first worker start ungated; the word survives in `openDoc`/`update`/`restart`);
- `st.gate` removed from `Supervised.spawn` with a local named `gate` left;
- git's `forGit` result discarded in `runJob` (the words `forGit` and `allowed` remain; this edit was not type-checked);
- `open IO in Process.spawn {…}`;
- `open Ideil.Rt.IO in spawn sa`;
- `Lean.loadDynlib` of a folder path;
- C `dlopen` and `posix_spawn` through a function pointer.

Consequences:
- "A check that is removed fails it" (guide, S-31) is true only for the one removal the self-test plants.
- The 33 sites are complete for the patterns it knows. It does not cover in-process code loading at all: `Lean.loadDynlib` at `Ideil/Engine/Embedded.lean:463`, `Lean.loadPlugin` at `EngineMain.lean:812`, `dlopen` in `c/ideil_engine_rt.c:29`. These sit behind the engine gate today, by reading.

**9. P2 (read). Several "how shown" cells could not have failed.**
- `lean-toolchain` naming another toolchain (`sub/`): no flow opens anything in `sub/`, so that toolchain is never resolved.
- "No lake/lean stub call": IDEiL runs lake by full path (`Build.lean:306`; the trusted run elaborated the lakefile although the `lake` stub exits 1), so the stubs can never be hit. Markers and the process sampler are the live detectors.
- Files named like options: never opened as engine documents or passed to a tool in the trusted run except through git status.
- Depth in defence means removing one layer changes nothing the flow sees; removing all breaks an `expect` before the detectors are read. I did not rebuild with a planted bypass. The author's pre-fix run does show the reader detectors (ilean, ignore file, manifest) are live.
- `hostile_sample` finds the app with `pgrep -f` (`tests/gui/t1b.sh:710`), against the letter of the rules; it only reads.

**10. P3 (read). Out-of-scope notes, judged.**
- **Lake between the two gates:** agree it is small. A trust withdrawal during `lake setup-file` lets that already-started child finish; the worker start is then refused. `stopRefused` does not cancel the op in flight. No sequence starts Lake before trust is given. Worth killing the lookup's process group in `stopRefused`. Not run.
- **`findWorker` falling back to `PATH`:** a folder cannot set the app's `PATH`. It matters only with a relative `PATH` entry and no worker beside the app, and only behind the engine gate. Remove the fallback in the product build.
- **Ancestor reads:** held. Ten variants (FIFO or `/dev/zero` as `lean-toolchain`, `lakefile.lean`, `lakefile.toml`, an outer `lake-manifest.json`, `.git`, `.gitignore`, nested ones): the app answered each time, no FIFO was opened, restricted banner shown (`pty/fifo.log`). The trust subject can only move to an ancestor, which already covers the folder.
- **`BlueprintCache` absolute `dir`:** reached only from a blueprint build (behind `allowed`) and the freshness check, which is asked only while a site is shown. `AppJob.blueprintCheck` has no trust check of its own; give it one.

**11. P3 (read, suspected). `git add`/`commit` with filters off.** IDEiL's own `add` and `commit` go through `guardedArgs` with the repository's filter drivers switched off; in a git-lfs repository that would store raw content. Not verified.

### C. Guide and SECURITY rows

**12. P2.** "A new place, or a check that is removed, fails it" (guide "How It Is Checked"; S-31): not true as shown in finding 8.

**13. P2.** "Trusted, the lakefile and the file run and nothing else does": true only for the flow's actions (open, Git Refresh). IDEiL's commit and stash run git with hooks. Lake's first resolve ran `post_update` and may fetch dependencies. The prompt's wording against this was not checked.

**14. P2.** Terminal in a restricted folder: the shell starts in the hostile folder. The guide's "tools they load that react to a folder" does not name the common case: a prompt that shows git status runs git there with the repository's settings. Name it, or start the restricted terminal outside the folder.

**15. P3.**
- The opening paragraph says `initialize` runs while a file is checked; the audit found the file's own `initialize` did not run.
- The image tab's "verified" is a match against a manifest shipped with the image (S-28 says so; the word on screen does not).
- "Checked at every place where IDEiL starts a program" leaves out in-process loading.

## The "no change needed" and "noted" rows

| Row | Judgement |
|---|---|
| Engine item's idle `✓` | Disagree mildly: it also showed `✓` over a dead worker (finding 2), and a success-coloured tick for "idle" beside error counts invites misreading. Use a word or a neutral glyph. |
| "Goals accomplished" | Not confirmed; I did not test it, including in the dead-worker window. |
| Blueprint badge | Disagree (finding 5). |
| Build panel, Scratchpad | Agree: facts of one run. |
| Library "included / trusted" | Agree with a change: refresh on any trust change, not only at a scan. Read only. |
| Default 1 (`?` for a hidden changed tab) | Agree. |
| Default 2 (inline kernel) | Disagree (finding 3). |
| Default 3 (gutter marks below an edit vanish) | Agree. |

## What held

- The QA case: `K✗` stays after a switch (stub tests, and `pty/unsaved.log` after save).
- Two tabs of one file in two groups cannot exist, by design (`Groups.lean:55`).
- Late pushes from an old version are dropped by sequence number (`Supervised.handleMsg`); mutations set busy locally first.
- Edit, undo, redo, Replace in Files and reload all bump the generation for the tab they touch; close/reopen starts with an empty verdict, and the switch compares text, not generations.
- Baseline:
  - build passed (448 jobs rebuilt; the cloned `.lake` was partly stale);
  - 185 stub checks passed;
  - `t1b hostile` passed (`restricted-clean, restore-clean, trusted-ran(engine lakefile post_update run_cmd)`);
  - the spawn, walk and open gates and their self-tests passed;
  - three existing pty scenarios passed.
- Restricted mode against FIFO and device control files (finding 10).
- IDEiL's own lake calls use the workspace toolchain by full path and refuse a missing one.

## Not covered

- The GUI (hover text, colours): everything ran in the terminal UI, which shares the view model.
- The lean4lean replay route and the external route, live.
- Comparator, Verify This Build, Sorries.
- A rebuilt binary with a planted bypass.
- Prepared `.lake/packages` with prebuilt oleans, manifest file URLs, extended attributes, case-colliding names, a folder changing between prompt and build.
- The trust prompt's exact wording against what runs.
- TeX macro and image manifest plants.
- The Trust / Stop Trusting race, live.

## Three things I would still worry about

1. `✓` means "this text elaborated once against whatever was imported then, kernel inline". Stale imports (1) and the unsaved or checker-off case (3) are both things an expert will try in the first ten minutes.
2. Engine liveness is inferred from flags with gaps (2, 7). Any future status path that reads "not busy, no error" becomes a green tick; `ready` should be a positive statement from a live worker about a named version, not the absence of bad news.
3. The trust story rests on a text gate that keeps passing when the checks are removed (8), and on a flow whose strongest-sounding detectors cannot fire (9). The behaviour held today; the tests would not tell you when it stops.

## Private

None: I found no weakness in Lean, Lake, elan, git or macOS during this review.