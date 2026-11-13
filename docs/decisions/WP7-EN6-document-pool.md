# WP7-EN6: a worker per open tab (the document pool)

Status: accepted (round 7, package EN6), from the owner's decisions 32 (every open tab keeps its
worker until the tab is closed) and 33 (no memory budget; the status bar shows the memory), and
the scale test's findings SCALE-PNT-2 and SCALE-PNT-9 (`docs/research/round7/SCALE-PNT.md`).

## The problem

The editor owned one engine (`Ideil/UI/EngineBridge.lean`), and the supervised engine started a
new worker for every `openDoc` after the first: an imported environment is never freed inside a
process, so a second document had to import again in a new one. Every switch to another file of
the project therefore elaborated it from scratch: a tab, the other editor group, Go to Definition
into the project and Back (24 s for the target, then 60 s again for the file on Back, in the scale
test). While a replaced worker re-elaborated, the document showed 0 errors / 0 warnings, and
nothing said the worker had died.

## What was built

1. **`Ideil/Engine/Pool.lean`**: plain data, generic in the caller's state: members (an `Engine`
   under a key, the caller's state, the level last sent), insertion that replaces, removal, the
   members no open tab holds (`unheld`), the level changes for the documents shown
   (`levelChanges`), each member's memory (`usage`, from the new `Engine.memoryMb`) and
   `shutdownAll`. Keys come from `keyFor`: one member per document (`Sharing.perDocument`, IDEiL's
   supervised engine), or one per project (`Sharing.perProject`, for an engine that keeps a worker
   per open file itself: Lean's server, lean-beam).
2. **The bridge** keeps the pool in `Shared.pool`, with a `DocMember` per engine (kind, workspace,
   project, the text the engine holds, the path the tab shows, and the document's view state
   `Local` when the tab was left):
   - `openOp` adds a new supervised engine under its document's canonical path (`docKey`:
     absolute, symbolic links resolved, so a tab opened as `/tmp/p/A.lean` and one reached by Go
     to Definition as `/private/tmp/p/A.lean` share one worker).
   - `switchOp` leaves the active pooled engine in the pool with its project, and makes the new
     document's own engine the active one when it has one. Nothing is elaborated: only a text that
     changed since the tab was left is sent. Otherwise it creates the engine, as before, through
     `openOp` and `createEngine` (workspace trust and EN5b's Lake record apply unchanged).
   - `onDocSwitched` stores the document's `Local` beside its engine; poll step 0 restores it
     (`restoreDoc`: versions, diagnostics, labels, project and check bookkeeping) and reads the
     engine afresh, so the diagnostics, tokens and declaration statuses of the checked file
     arrive on the next tick.
   - `poolUpkeep` (every 250 ms, never while an op is in flight) shuts down the engine of a
     document that no tab holds any more (closing a tab stops its worker), and sends each kept
     engine its level: active while its document is shown in an editor group, parked otherwise
     (FE7's `Engine.setParked`). A switch makes the new tab's engine active at once.
   - `onQuit` shuts every kept engine down side by side.
3. **A worker that stops** (`staleUntilIdle`): when a supervised engine reports an error with an
   automatic restart pending, or the watchdog's note says it replaced the worker, the document
   keeps the diagnostics it showed and the label says ` stale` until the replacement is idle; the
   restart puts `workerRestartedMessage` on the message line. The restart is the engine's own
   (`Engine.restart`), so it concerns that document only and replays the current text (the
   unsaved edit).
4. **Memory**: `Engine.memoryMb` reads the supervised engine's last watchdog sample (`ps`, every
   3 s); the bridge reads the pool every 2 s and sends `EngineUpdate.workers` when it changed. The
   engine label's tail becomes ` (pid N, K workers) rss=TM` with several workers (`poolDetail`; one
   worker keeps ` (pid N) rss=NM`, so the status bar's fitting rules, which drop the
   ` (pid …) rss=…` tail first, apply unchanged). The GUI's hover on the engine item lists each
   worker (`EngineWorkers.hoverText`, a tooltip of several lines), and the command
   *Lean: Show Engine Workers* puts the list on the message line in both shells.

## Alternatives not taken

- **Several documents in one worker.** Lean frees no imported environment, so a worker that
  switched documents would grow by an import per switch; and two documents with different imports
  cannot share one environment. One process per document is also what Lean's server does.
- **Keying supervised workers by project.** The same import problem; one per document is the
  unit of elaboration.
- **An eviction policy (least recently used, a memory budget).** Decision 33 rules it out: nothing
  stops a worker to save memory. Parking (lower priority) is the only thing a hidden tab's worker
  loses.
- **Re-elaborating on return but faster (keeping snapshots on disk).** Lean has no supported way
  to persist a document's snapshots; keeping the process is the reference behaviour (VS Code).
- **Clearing diagnostics on a worker's death** (the old behaviour) or **keeping them until the
  first push of the new worker**: the first push comes after the header and holds only the
  commands checked so far, so the list would shrink and grow again; keeping them until the new
  worker is idle shows one consistent list.

## Defaults taken, pending the owner's review

1. A tab's worker starts the first time the tab is shown (active in a group), not when a session
   restores a tab in the background; VS Code's Lean extension opens a document with the server
   when its editor is first shown too.
2. "Shown" means the active tab of each editor group: with a split both groups' files have active
   workers; every other kept worker is parked.
3. The engine label shows the total as ` (pid N, K workers) rss=TM` in MB, like the single worker's
   `rss=NM`; the per-worker list is the hover (GUI) and *Lean: Show Engine Workers* (both shells,
   on the message line). The command is in the palette only (no menu entry), like VS Code's
   developer commands.
4. A stopped worker's diagnostics stay until the new worker is idle; the label tag is ` stale`,
   and the message reads "Engine worker stopped and was restarted: the diagnostics shown are from
   before, until the file is checked again".
5. The embedded engine (one per process: the search path is process-global) and the external
   engine (re-pointed at each file of its workspace) stay outside the pool, as before.

## Known limits

- A kept worker that dies while its tab is hidden is noticed, and restarted, when the tab is shown
  again (the bridge polls the active engine only).
- After a build, only the active document's engine is restarted when it showed an import error;
  a kept worker with the same error is not restarted until its tab is shown and Restart is used.
- On a return, the kernel results merged into the declaration statuses (lean4lean route, the
  verified re-check) are bound to the op epoch they ran at, so they are not shown again until the
  next check of that document; with the lean4lean route on, a return replays it.

## Measurements

`docs/qa/round8/doc-pool/README.md`.
