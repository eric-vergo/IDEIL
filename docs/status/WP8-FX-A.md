# WP8-FX-A: the independent review's findings in the IDE

Seat O2, worktree `/Users/eric/Github/IDEIL-wt-r8-fxa`, branch `wt-r8-fxa`. The review:
`docs/review/round8/REVIEW-RV-A.md`. Land order: F1 alone, then F3 and F2, then the rest.

## State

| Item | State |
|---|---|
| F1 image tab on a FIFO; the file-open class | landed (first landing) |
| F3 tab check from structured state | to do |
| F2 frames asked for by pending work never skipped | to do |
| Status-item gaps (toasts, Blueprint badge) | to do |
| P3 notes (doReplace, RunTree `==`, procinfo, scaffold, stopResident, mac-drive guard, gate-slot, batch-gate --manual, stale binaries, Proved Properties wording, differential test) | to do |
| livelayer.m GL context check | to do (verify first) |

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
