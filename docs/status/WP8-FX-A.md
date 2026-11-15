# WP8-FX-A: the independent review's findings in the IDE

Seat O2, worktree `/Users/eric/Github/IDEIL-wt-r8-fxa`, branch `wt-r8-fxa`. The review:
`docs/review/round8/REVIEW-RV-A.md`. Land order: F1 alone, then F3 and F2, then the rest.

## State

| Item | State |
|---|---|
| F1 image tab on a FIFO; the file-open class | landed (first landing, `464c1244`) |
| F3 tab check from structured state | done on the branch (second landing) |
| F2 frames asked for by pending work never skipped | done on the branch; reproduced first by `LeanTests/PendingFrames.lean` |
| Status-item gaps | search end message and Blueprint badge built; the rest listed below |
| P3 notes | done on the branch, except the three left to other seats (below) |
| livelayer.m GL context check | it can happen (quit within 50 ms of a swap after a resize); context check added; `live_present_check.sh` hidden PASS |

## F3 and F2

- `Ideil/UI/EngineReport.lean`: `EngineRun`, `KernelRun`, `CheckRun`, sent by the bridge with each label
  (`EngineUpdate.engineRun`, `kernelRun`, `checkRun`; producers in `EngineBridge/Poll.lean`, `Ops.lean`,
  `Kernel.lean`, `Types.lean`). `TabCheck` reads them, the diagnostics and the declarations' kernel verdicts,
  never label text; new states `kernelRejected`, `kernelPending`, `kernelNone`. The bar's item colours
  (`statusItemSlot?`) read the same data. Tests: `LeanTests/TabCheckStates.lean` (3240 combinations, the
  reviewer's case, the principle, colours at 3:1 in eight presets), `LeanTests/StatusBarHidden.lean`.
- F2: `Shell.framePending` / `TickIn.pending`: a frame asked for by a background mask fill is never skipped.
  Producers of later frames audited (all `needFrame := true` sites in `Ideil/UI/App/*.lean` and
  `IdeilGui/Loop.lean`): each changes the state the screen is built from, or clears `Shell.prev` (resize, zoom,
  native dialog, web view change), or is exempt in `sameShown` already (due toasts and the tooltip, the
  backend's `frameWanted`, fades and smooth scrolls, an engine answer's frame); the only frame whose effect is
  outside the screen comparison is the mask fill's `later`, now `pending`. No cursor blink exists. The theme
  designer's marks and image textures change the screen. The idle test still passes.

## Status-item walk: what was built, what is a default

- Built: a search in files that ends while its results are not shown says so on the message line (a toast
  with the bar hidden); the Blueprint activity button carries a badge while the site is stale (count, `!` for
  every chapter, error colour after a failed rebuild) and its hover says the freshness. Builds already say
  when they start and end on the message line.
- Left as they are (defaults for the owner): the other-toolchain note stays in the tab's hover (VS Code has
  no equivalent outside its status bar); a background blueprint rebuild says so on the message line already.

## Left to other seats (as the brief says)

`Indent.backspace`, `insertNewline`, `newlineIndent` (R8-I6); TH18 and `SymbolTiming` (R8-I6); the real-display
`flicker_check.sh` after R8-I6's own change (the live layer's drop block changed here).

## F1: what was done

- `Ideil.Rt.IO.readUser`: the one reader of files the user opens (links followed, opened without blocking:
  `open(2)` kind 5 in `c/ideil_sys.c`, a regular file only on the opened descriptor, a size cap,
  `userFileMax` 256 MiB). `readBytes` and `readFile` are built on it, so every caller of them is bounded.
- `Document.load` reads through it: a FIFO, a device, a socket, a directory, a link loop or a file over the
  limit loads with its reason as the load error, at once.
- Image tabs: `Cmd.openFile` of an image and the command line open a tab that waits (`ImageInfo.checking`,
  "a.png checking…"); the loop's `syncImageProbes` (in `afterTick`) starts a task per waiting tab
  (`probeImage`: header, size cap, manifest lookup and hash, all in the task), tells a closed tab's task to
  stop, and `State.imageProbedMsg` takes the answer (stale answers dropped). The C texture load reads the
  file itself without blocking, a regular file of at most 64 MiB (`load_regular`).
- `Recovery.readHead`, `ThemeImport.readCapped`, `BuildVerify.entryOf`, `Plugins.linksSharedLean` moved
  off the blocking open.
- `scripts/open-check.py` (stage `open` in `qa.sh` and `batch-gate.sh`): names the 32 remaining open sites
  with their reason; fails on a new one. Self-test plants a blocking open and a `LoadImage` of a tab's path.
- Test: `LeanTests/UserFileOpen.lean` (stub unit `UserFileOpen.run`): FIFO, `/dev/zero`, link loop,
  directory named `x.png`, 1 GiB sparse file through `readUser`, `readBytes`, `Document.load`,
  `probeImage` and the shell's open path; stale answers; the stop flag. It would catch the hang (the probe
  blocks and the check reports "blocked").

## Audit of file opens (from the listing)

About 76 Lean sites read a file by path. The main-loop ones that could block or read without a bound:
`Document.load` (open, session, arguments, reload, Revert), `probeImage`, `Launch.unreadable`,
`EngineBridge.Config.guardEngine`, `Recovery.loadFor`, the `readRecovery` job, the blueprint build start
(`Workspace.versoMarker?`, `latexBlueprintAt?`, `BlueprintCache`), and the C texture load. All now go
through `readUser` (directly, or through `readBytes`/`readFile`). Opens left with their reason are listed in
`scripts/open-check.py`. The Markdown preview's image references read no file. There is no PDF viewer.

## Defaults taken, pending the owner's review

- Files the user opens follow symbolic links (as VS Code does); the protection is the non-blocking open and
  the regular-file check on the opened descriptor. A link that leads nowhere is refused with its reason.
- Text files over 256 MiB are not opened (load error with the size); images over 64 MiB are not shown.
- A refused image's tab opens and then closes with the reason on the message line.

## F1 landing: what ran

`batch-gate.sh --id FX-A` (targets ideil, ideil-gui, ideil-test, ideil-gui-test, ideil-engine-test, ideil-fuzz,
ideil-product, ideil-gui-product; units UserFileOpen, ImageSource, C3Image, W2Session, SettingsFiles; the pty
scenario F1b; the hidden flows v7_image and image_source; the manual): every step passed except style and the
manual, both one line in the Testing chapter, fixed and re-run alone (style PASS, docs-build PASS, 525 pages).
Beside it, because every whole-file read changed: the whole unit suite (1085/0), the engine unit modes (683/0)
and the whole terminal suite (OK, 5 skipped). Not run: the whole stub suite (before the F2/F3 landing), fuzz.

## Second landing: what ran

- `batch-gate.sh --id FX-A` with targets ideil, ideil-gui, ideil-test, ideil-gui-test, ideil-engine-test,
  ideil-fuzz, ideil-product, ideil-gui-product, ideil-engine; units TabCheckStates, StatusBarHidden,
  PendingFrames, IdleFrames, FramePace, MathCost, HiddenBarSignals, ProcSample, EditDiff, Scaffold, SmartCase,
  UserFileOpen, C3Image, R6F6Fixes, UnsavedWork; the whole unit suite; `tests/gui/live_present_check.sh`
  hidden; `mac-drive.sh selftest`; the hidden flow v7_image; `tests/build/scaffold_build.sh` (the real Verso
  build); `--frames --proofs --manual`: every step passed but style, trust-suites and doc-check (three static
  findings), fixed; the gate again (static steps, EditDiff, TabCheckStates, frames, the manual): BATCH GATE PASS.
- Before it, on the branch with F2 and F3: the whole stub suite (6229 passed; the one failure was a module
  added while it ran) and the whole terminal suite (334 tests OK, 5 skipped); a long differential run
  (160 runs of 300 steps, 0 failures).
- Not run: the fuzz stage, provenance, the disk image, the GUI smoke and t1b suites as a whole (one flow ran
  hidden), the real-display `flicker_check.sh` (it needs the display and the lock; R8-I6 re-runs it after its
  own change), the timing units.
