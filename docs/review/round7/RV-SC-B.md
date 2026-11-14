# RV-SC, reviewer B: Scale track (EN5, EN5b, EN6, EN7, EN8, FE15, FE16, BP7, TX9)

Reviewed: the main branch at `2afb5fbd`, read from a snapshot of that commit. Lens: evidence and
structure. Ran: windowless test executables and scratch `lake env lean --run` files in the built
copy `/Users/eric/Github/IDEIL-wt-qa` at `1e100b1b` (84 commits behind `2afb5fbd`; in this
track's files the only difference is FX-TR2c's trust branch in the bridge's restart step and
`engineGate`). Scratch homes came from `scripts/home-isolate.sh`, the toolchain was called by full
path, nothing was downloaded, and no process was left running.

## Verdict

**Sound with changes.** The streamed search, the workspace-symbol index, the `.ilean` reader, the
blueprint classification, the attribute lexer and the parity script do what their status files
say. The document pool (EN6) is careful on the paths its tests exercise, but it keys members by a
path that changes when an open file is deleted from a folder reached through a symbolic link. When
that happens, a tab shows `✓` while its edits go to a stopped worker (B1). It also keeps a
member alive after its tab has switched to another engine kind (B2). EN5b's restart after a late
Lake answer leaves the previous engine's check label in place (B3). The rest is minor.

No theorems in `proofs/` belong to this track.

## Findings, most serious first

### B1 (P1, EN6): a deleted or moved file under a linked folder leaves its tab on a stopped worker, still showing `✓`

- **Where:** `Ideil/UI/EngineBridge/Ops.lean:79-80` (`docKey`, which is `realOr (absolutize p)`);
  `Ideil/UI/EngineBridge/Poll.lean:188-201` (`openEngineDocs` recomputes each tab's key every
  250 ms) and `:214` (`unheld`, then `closeMember`); `Ops.lean:211-215` (`closeMember` detaches
  the active engine only when `docKey` of `engineDoc` equals the member key);
  `Ideil/Engine/Supervised.lean:365-371, 725-732, 794` (`respawn` does not check `stopped`).
- **What is wrong:** a member's key is the file's real path at the moment the engine was created.
  `realOr` falls back to the unresolved path when `realPath` fails, and it fails for a file that
  no longer exists. For a file reached through a symbolic link (on macOS `/tmp`, `/var/folders`,
  or any linked project folder), the key a tab computes therefore changes when the file is
  deleted, moved or renamed outside IDEiL. This happens with `git checkout`, `git stash`, Finder
  or a tool that deletes and rewrites the file.
- **Scenario:** a tab is open on `/tmp/p/A.lean`, so the member key is `/private/tmp/p/A.lean`.
  The file is deleted while the tab stays open; `RunDisk.decide` keeps a missing file's tab. The
  next upkeep computes the held key `/tmp/p/A.lean`, finds the member unheld, and shuts the worker
  down. `closeMember` compares the same unstable key, so it does not detach: `Shared.engine` keeps
  the stopped engine. A stopped supervised engine reports `busy = false` and no error, so the
  label stays `supervised ✓` with the old diagnostics. Each later edit goes to `update`, which
  finds no connection and returns silently, so nothing is checked. This lasts until the user
  switches tabs away and back, and it continues if the file is restored. A header edit or
  Restart Engine then calls `respawn` on the stopped engine. That starts a worker outside the
  pool: no watchdog, not counted in the memory total, never parked, and not stopped when its tab
  closes (only the kill-all at quit reaches it). On the external route the same mismatch makes
  the upkeep send `didClose` for a tab that is still open.
- **How known:** ran. The scratch program `/tmp/rev-rv-sc-pool/Key.lean` calls the product's
  `docKey` and `Pool.unheld` and printed:
  `key while the file exists: /private/tmp/rev-rv-sc-pool/proj/A.lean`,
  `key after it is deleted: /tmp/rev-rv-sc-pool/proj/A.lean`,
  `unheld with the tab still open: #[/private/tmp/…/A.lean]`, `detach would run: false`.
  The consequences after that are read from the code. The pool test cannot see this case:
  `LeanTests/DocumentPool.lean:192` and `LeanTests/LakeReuse.lean` resolve their temporary folder
  with `IO.FS.realPath` first, and no test deletes or renames an open file.
- **Consequence:** a wrong result shown as right. The status bar says the file is checked while
  edits are not checked at all. A worker can also escape every lifecycle rule.
- **Direction:**
  1. Give each tab a key that stays stable: compute it once per tab (keep it with the tab or
     the member), or resolve the parent folder and append the file name.
  2. Make `closeMember` detach by identity: keep the active member's key from the time it became
     active, and do not recompute `docKey`.
  3. Make `Supervised.respawn` refuse once `stopped` is set.
  4. Add a variant of `DocumentPool.bridge` on an unresolved `/tmp/…` path that deletes `A.lean`,
     polls past `upkeepMs`, edits, and expects `⟳` and a live worker.

### B2 (P2, EN6): a tab whose engine kind changes keeps its old worker alive, and active while shown

- **Where:** `Ideil/UI/EngineBridge/Ops.lean:166-187` (`switchOp` looks only under the new
  kind's key) and `Poll.lean:214, 222-225` (members are held, and made active, by key only).
- **What is wrong:** the tab's kind is decided again on every switch (`kindFor`/`guardEngine`).
  When it changes, the new engine is created under the new kind's key, but the member of the old
  kind stays under its own key. That member stays held because the tab is still open, and active
  because the tab is shown.
- **Scenario:** five tabs of a project run supervised workers. The project's toolchain is bumped
  (`lake update` moves `lean-toolchain` to 4.36; `Workspace.find?` re-reads it on every switch),
  so each tab moves to the external engine on its next switch. All five supervised workers (1–4
  GB each in the EN6 runs) stay alive next to Lean's server until each tab is closed. The shown
  tab's old worker is not even parked. The same happens when a supervised file grows past
  `IDEIL_EMBEDDED_MAX_LINES` (the guard applies to the supervised kind too, `Config.lean:137`), and
  with `IDEIL_EVAL_GUARD=external` after a `#eval` is typed. Restart Engine only reaches the new
  engine.
- **How known:** read.
- **Consequence:** gigabytes held by workers that serve nothing, counted in the worker list. Only
  closing the tab or quitting frees them.
- **Direction:** when `switchOp` creates an engine for a document that has a member of another
  kind, close that member. Alternatively, compute `held` per (key, kind the tab uses now).

### B3 (P2, EN5b): the restart after a late Lake answer keeps the previous engine's check result

- **Where:** `Ideil/UI/EngineBridge/Poll.lean:380-391` (step 1b, `.restart`).
- **What is wrong:** the restart builds a new engine with the file's own setup and resets the
  versions and the switch epoch. It leaves `openCheckDone`, `checkWanted` and `lastCheckLabel`
  untouched, and sends no new check label. `onDocSwitched` resets all of these.
- **Scenario:** a later file of a project starts from the project record, so it gets the first
  file's options and roots. Its elaboration and the automatic con-leche check finish before
  `checkFile` (`setup-file` at utility class) answers, which is likely on a loaded machine. The
  answer then differs in options, roots or libraries (another `lean_lib` with other
  `leanOptions`, or an `extern_lib`), so the engine restarts. The status bar keeps
  `check: ✓` from the discarded elaboration. The new elaboration's automatic check never runs
  because `openCheckDone` is still true. A check still running when the restart happens is
  handled (`checkLost`); a finished one is not.
- **How known:** read. The restart test (`LeanTests/LakeReuse.lean:303`) runs with
  `checker := .off`, so it cannot fail on this.
- **Consequence:** a check result shown for an elaboration with other options, which the current
  one may not share.
- **Direction:** on the restart, reset the check bookkeeping as `onDocSwitched` does
  (`openCheckDone`, `checkWanted`, `lastCheckLabel`, the check label), and run the restart test
  with the checker on.

### B4 (P3, EN6): the memory total adds up RSS of workers that share mapped `.olean` pages; the "= ps" evidence holds by construction

- **Where:** `Ideil/Engine/Pool.lean:156-159` (`totalMb`), `Poll.lean:164-172` (the label's
  `rss=TM`), `docs/qa/round8/doc-pool/README.md` ("status bar = ps, 0 %").
- **What is wrong:** each member's figure is `ps` RSS. Workers of one project map the same
  `.olean` files, and those clean shared pages are counted once per worker. The README compares
  the watchdog's `ps` RSS with `ps` RSS taken by the runner, so "0 %" is true by construction
  and says nothing about what the workers actually use together.
- **How known:** suspect.
- **Consequence:** with 20 tabs the label read 29,690 MB. The physical footprint is probably well
  below that, and the figure points the user toward closing tabs.
- **Direction:** compare with `footprint` or `vmmap -summary` for two workers of one project. If
  the gap is large, show the footprint or say in the hover that the figure is a sum of RSS.

### B5 (P3, EN6): the stale rule for a watchdog restart depends on a one-shot note that the outline request can consume

- **Where:** `Ideil/UI/EngineBridge/Requests.lean:199` (the symbols request calls `eng.status`
  on its background task) and `Poll.lean:410-413` (EN6 sets `staleUntilIdle` when `poll` sees the
  `worker restarted` note).
- **What is wrong:** `Supervised.status` hands out `note?` once (`Supervised.lean:756`).
  `EngineBridge/Kernel.lean:35` already avoids `eng.status` for exactly this reason. If an
  outline request lands between the watchdog's `note.set` and the next poll, the note is lost:
  the replacement's partial diagnostics are shown instead of the kept ones (the shrinking list EN6
  set out to remove), and no message appears. The line predates this round, but EN6 made the note
  load-bearing.
- **How known:** read.
- **Direction:** read `busy` without consuming the note (a status variant without `note?`), or
  have the bridge note the restart through another channel.

### B6 (P3, EN6 docstring made wrong by EN2): the hover's contract says the external engine keeps no workers

- **Where:** `Ideil/UI/EngineWorkers.lean:50-51` ("`none` without workers (the embedded and
  external engines keep none)"); EN6's decision record (default 5 and the known limits) says the
  same.
- **What is wrong:** since `9318729c` (EN2) the external engine is a pool member
  (`Ops.lean:66-69`). `poolMemory` runs for every kind, so the external server's memory
  (`External.sampleRss`: the server and its file workers) is sent as one worker, named after the
  first file it opened. The hover shows "1 engine worker …" under that file name.
- **How known:** read.
- **Direction:** fix the docstring and the record, or leave per-project members out of `workers`
  and show the server's memory as such.

### B7 (P3, EN8, FE16, BP7, EN7): new pure code uses `while` and unchecked indexing

- **Where:** `Ideil/Project/Ilean.lean:214-229` (`bytesContain`);
  `Ideil/Project/WorkspaceSymbols.lean:75-132` (`stringAt?`, `natAt?`, `declsOfBytes?`);
  `Ideil/Project/DefaultTarget.lean:156-194` (`parseLean`);
  `Ideil/Engine/Embedded/Plugins.lean:54-60` (`cStringAt`).
- **What is wrong:** `docs/STYLE.md` ("Pure code") asks new pure code for `for` loops,
  structural or well-founded recursion, and no `while`. These are new functions over untrusted
  bytes (`.ilean` files, lakefiles, Mach-O headers) that use `while` and `[i]!`. They terminate on
  reading (each step advances), but no proof can be stated about them.
- **How known:** read.
- **Direction:** fuel or `for` over the byte range, `[i]?` instead of `[i]!`.

### B8 (P3, FE16): the workspace-symbol picker prepares the query once per row on the main thread

- **Where:** `Ideil/UI/FuzzyScore.lean:235-249` (`symbolScore?` calls `query q`, which runs
  `normalize` and `splitOn`, for each row) and `Ideil/UI/QuickPick.lean:233-236` (`wsRank` over up
  to 1,000 rows on every keystroke).
- **What is wrong:** the picker's paste keeps every character except newlines and tabs
  (`Update.lean:139-141`), and `score?` also turns the whole query into a list before taking 128
  characters. Ranking therefore costs time in proportion to the query length times the rows.
- **How known:** read. Not timed (it needs a build).
- **Consequence:** a pasted paragraph or page in `#` freezes the UI for each keystroke while the
  rows are re-ranked.
- **Direction:** prepare the query once in `wsRank`, and cut it to `maxLen` before preparing.

## The lead from the test-hygiene package (scenario 95, OUTLINE short of symbols)

Not explained. What I established:

- The four failing screens in `/tmp/fx11/series-outline95/` really hold three symbols. The
  section is sized `min (1 + n) (h / 2)` (`Chrome.lean:163-167`), so the two-line banner on those
  screens does not hide a row.
- Runs 5 and 9 fail at the *first* `expect ƒ after` (line 20, while the server is busy). Run 1
  fails at line 25.
- Lean 4.34.1's `handleDocumentSymbol` ignores the error half of `cmdSnaps.waitAll`. A version
  whose parse is cancelled (`nextCmdSnap? := none` on `parseCancelTk`) therefore yields a list cut
  at the running command, which here is `#eval IO.sleep 6000`. A re-send of identical text
  (`External.resend`) reuses the old snapshots and cancels nothing.
- `Outline.mergeLean` adds every scanner declaration that the engine did not list. A missing
  `after` therefore also needs the scanner rows used in the merge to lack it, and I could not
  explain that.

What would settle it: in a failing run, log the raw `documentSymbol` answer and the document
version it was asked for, and dump `s.cur.symbols`, `symbolsSyn` and `symbolsAsk` when the
expectation times out.

## The status files' claims

Confirmed by running (qa copy `1e100b1b`):

- EN6: `ideil-engine-test --document-pool` gave 27 passed, 0 failed, with no worker process left.
- EN7: `ideil-engine-test --lake-setup` gave 38 passed, 0 failed.
- EN8, FE16, FE15, TX9: `ideil-gui-test` with
  `IDEIL_TEST_UNITS=FindReferences.run,WorkspaceSymbols.run,SearchScaleTests.run,AttrMath.run`
  gave 175 passed, 0 failed.
- BP7: `parseLean` and `parseToml` give `none`, not a wrong answer, for a lakefile with a bracket
  inside a string, so the import warning falls back to `lake build <M>`
  (`/tmp/rev-rv-sc-dt/Dt.lean`).

Confirmed by reading:

- EN6:
  - one supervised member per document, stopped when its tab closes;
  - a switch reattaches without elaborating, and sends `update` only for changed text;
  - answers from the previous document are dropped by epoch, path and id;
  - a worker killed while shown keeps its diagnostics, marked ` stale`, and replays the unsaved
    text;
  - the quit shuts kept engines down side by side, then kills descendants; workers exit on stdin
    EOF, so none outlives the app;
  - `poolMemory` starts no process.
- EN5b:
  - a differing late answer restarts once (the restarted engine finds the file's cached answer and
    starts no second check);
  - every Lake run, and with it the lakefile's options, comes after the trust gate;
  - the gate covers `openDoc`, `update` and `restart` on every pool path, and `recheck` asks it
    before running Lake.
- EN7:
  - Lake's options reach the supervised worker (`--options`) and the embedded engine;
  - the external server reads them itself;
  - plugins are handed only to a process on the shared runtime.
- EN5 and EN7, `scripts/elab-parity.sh`:
  - the baseline is `lean` with `-Dinternal.cmdlineSnapshots=false -DElab.inServer=true` and the
    project's options;
  - command-line `lean` also defaults `Elab.async` to on (`Frontend.lean:292`), so the comparison
    is fair;
  - `/usr/bin/time -l` reports the waited worker's peak, a maximum, not a sum;
  - diagnostics are compared by start position and severity.
- FE15:
  - batches arrive before the final answer (`drainJobs` reads the finished jobs first);
  - an older search stops at its next file (`latest`);
  - the cap of 20,000 sets the cut flag.
- FE16:
  - queries and loads run on a background task, one at a time, newest next;
  - the reader checks the format version's tail, so a truncated or half-written `.ilean` file is
    skipped and counted.
- EN8 and FX-TR2b: both `.ilean` walks (`Ilean.walk`, `walkLean`) and
  `DefaultTarget.modulesBelow` are on `Tree.walkWith` with caps (200,000 files and 64 levels;
  20,000).
- TX9: the third field of `State.blockComment` returns the line to the attribute after a comment;
  empty spans are dropped.

Not confirmed (each needs a GUI run, the timing lock, a large project or a parent build):

- EN6: switch 150–220 ms, the 20-tab run, the new worker after a kill in 1.25 s, parked
  priorities on screen.
- EN5 and EN7: the elab-parity campaigns and the large-file ratios.
- EN5b: start times of 20–43 ms.
- FE15: first hit in 26 ms, Go to File 100 of 100, the hit counts on PrimeNumberTheoremAnd.
- FE16: load and query times, 361,860 declarations, the unbuilt row.
- EN8: 38/167/59 rows with 0 missing; 74–127 ms. Never measured for a declaration of a package
  (Mathlib's).
- TX9: 1,600 docstrings.
- Every "fails on the parent" claim.
- The `qa.sh --quick` and light-gate results.

## Not covered

- EN5's other async-elaboration changes (`Embedded/CodeActions.lean`).
- EN7's Mach-O reader beyond bounds checking.
- FE15's replace-in-files path and the picker modes other than files and symbols.
- FE16's external `workspace/symbol` client (`External/Nav.lean`).
- BP7's Blueprint menu messages (`RunCodeSite.lean`, `State/Blueprint.lean`) and the trust prompt
  text.
- EN8's reducer and panel changes (`RunNav`, `Panel`, `PxPanelList`).
- TX9's interplay with `MathScan` and the lexer cache beyond reading the diff.
- GUI and pty runs of any kind.
- The root cause of the scenario 95 lead.
