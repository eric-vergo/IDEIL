# RV-A: independent review of the IDE's round-8 changes

Reviewed main `b93ca9dc` (round 8 from `e6564ca2`), in the scratch worktree `IDEIL-wt-r8-rva` (since removed).
Reproductions in this folder: `RvaDiff.lean` (differential editor test, plus the tab, FIFO and Create from Code
probes), `RvaDiffF.lean` (the same test with a planted fault), `fifo_probe.sh`, `diff-long.log`.

## Verdicts per area

1. Trust boundary: sound. Nothing found that runs folder code or puts a folder-chosen directory on `PATH` before trust.
2. Editor core: sound for text and undo. The differential test found no corruption. Frame skipping: **sound with changes** (F2).
3. Live-resize layer: sound with changes (P3 notes only).
4. Chrome: **sound with changes**. The hidden status bar hides checker and kernel failures (F3).
5. Owner's-list behaviours: sound. Case folding and Replace in Files: no rewrite of unmatched text found.
6. Create from Code: sound. Only P3 notes.
7. Image source line: **not sound** as shipped. Opening a FIFO named like an image hangs the window (F1). The cause is older than this round, on the code path this round extended.
8. Tooling and gates: sound with changes (P3 notes).

## Findings

### F1 (P1, confirmed by running): an image tab on a FIFO hangs the editor
`Ideil/UI/App/Files.lean` `probeImage`: `Ideil.Rt.IO.stat` follows links, then `Fd.openRead` makes a blocking
`open(2)`. Both run on the main loop when an image tab opens (`App/Commands.lean:124`, and at launch in
`App.lean:121` for the session or the arguments).
- A FIFO named `x.png` in a folder blocks the open forever. Run `fifo_probe.sh`: it prints `probeImage still blocked after 2 s`.
- Trust is not involved: an image tab opens in a restricted folder too.
- This round added `imageVerdict` behind the same probe, and that part uses `readControl` correctly.
- The same synchronous path also reads up to 64 MiB and computes SHA-256 when a manifest is near. That is a stall, not a hang, but the work belongs in a job.
- Direction: open with `Fd.openNoFollow` (non-blocking, no link), check `lstat` for a regular file, and move the probe and the verdict into an `AppJob`.

### F2 (P2, from reading): a formula mask filled in the background may never be drawn
`IdeilGui/Loop.lean` `present`: `same := sameShown plan0 && sameScreen prev scr`. `sameShown` ignores
`needFrame`, and `fillMasks` (`IdeilGui/Render.lean`) stores a finished background mask only in the next drawn frame.
- When the background fill ends more than `bgQuietMs` after the last input, the frame that `later = true` asked for has a screen equal to the last one. It is skipped.
- `needFrame` then becomes false, and the formula stays half drawn until something else changes.
- A scripted run cannot show this: there `frameWanted` is true, so no frame is ever skipped. This is why the suites miss it.
- Direction: exempt frames with a pending mask task (or any `needFrame` from `later`) from `sameShown`. Add a stub test: a large formula, no input for 400 ms, then expect the mask to be stored.

### F3 (P2, confirmed by running): with the status bar hidden, a rejected check or a skipped kernel shows a green check
`Ideil/UI/State/TabCheck.lean` `tabCheck?` reads only the engine label text and the diagnostics.
- A verified re-check that rejected the file (`check: rejected: …`, merged only into the declarations' kernel state) gives the tab `passed`.
- So does `--kernel skip` (`kernel: NONE`).
- The tab and its hover then say "Checked: no errors or warnings". `tabProbe` in `RvaDiff.lean` prints `some (TabCheck.passed)` for a document whose declaration's kernel state is `failed` and whose labels are `check: rejected` and `kernel: NONE`.
- In both cases a result is shown as right that is not. With the bar shown, the bar says it.
- Also: a lean4lean replay still running (`kernel: lean4lean ⟳`) shows `✓`.
- Direction: let `TabCheck` read the kernel and check states. Add a state (or the error colour) for rejected, failed or unchecked by the kernel, and "kernel check running" before `✓`.

### P3 notes
- `TabCheck` is stringly typed: it reads `✗`, ` stopped`, `⟳`, `✓` and `engine: - (restricted` out of the label text. Today the label's folder-chosen part (the toolchain tag) is ASCII-only, so it cannot forge `✓`. Pass the state instead.
- `Ideil/Edit/Indent.lean` `backspace`, `insertNewline` and `newlineIndent` still build `toList` of the whole line on every key. The long-line speed-up measured only typing; Backspace and Enter on a 2,000,000-character line still cost a list of the line.
- `Ideil/UI/RunSearch.lean`: `doReplace` repeats `replaceInBufs` line for line, and computes `replaceHits` twice per buffer.
- `Ideil/UI/RunTree.lean:252`: `nb.lines == s.buf.lines` (the rules say `sameLines`/`LineDiff`).
- `c/ideil_gui_livelayer.m` `ideil_gui_livelayer_swapped`: the 50 ms block calls `glDelete*` with no check that the context is still current. This can matter if the window or context is torn down within 50 ms of a swap (quit right after a resize). Suspected from reading.
- `c/ideil_procinfo.c`: the `static mach_timebase_info` first use is a benign race. A pid that is gone falls back to a `ps` spawn on every sample.
- `Ideil/Project/Scaffold.lean`:
  - Adjacent spans become `` $`a``b` `` and `` `c``d` `` (a run of two backticks), which Verso may read as one code span or reject. Seen in the probe output; the Verso parse was not checked.
  - `rename tmp dir` after the `fileExists` check replaces an empty directory or a dangling link created in between.
  - `findDelim` and `paragraphOf` are `partial` where a terminating definition is easy.
  - No quadratic case was found.
- `Ideil/Project/Build.lean` `stopResident`: SIGTERM goes to the session's pid only, not its group (older code). A replaced session's children may run on until they finish.
- `scripts/mac-drive.sh edgedrag` without `IDEIL_PID` picks the newest non-background IDEiL, which can be the owner's installed app if it is frontmost. Make `edgedrag` refuse without an explicit `IDEIL_PID` (`flicker_run.sh` sets it).
- `scripts/gate-slot.py` has `N = 5` places; `docs/AGENT-RULES.md` says at most two.
- `batch-gate.sh --manual` gives up the slot after 40 waits and builds without it.
- Stale binary: nothing compares a binary's age with its sources. `gui-drive.sh` builds `ideil-gui` unless `GUI_DRIVE_NOBUILD` or `GUI_DRIVE_BIN` is set, and bundle-based flows run whatever bundle is there. So a stale binary is still possible on those paths.
- The proofs `splitAtCol_eq` and the like are about the Lean models of `String.Pos.Raw.extract`, `nextn` and slicing, which the runtime replaces with C. The differential test is the check on the real path.

## Differential editor test
- Method: `RvaDiff.lean` drives a `.txt` tab through `update`, the same events the shells send:
  - typing (ASCII and non-ASCII, including combining marks, a joiner, a byte-order mark, a direction override, astral characters and `İ`);
  - pastes with `\n`, `\r\n` and `\r`, some of 12,000 characters;
  - Backspace, Delete and Enter;
  - shifted and plain moves (selections);
  - Undo, Redo, and Duplicate/Move Line, Indent/Outdent and Toggle Comment.
- Oracle: after every step the buffer is compared with a list-of-characters model.
  - With 2 s between events (no grouping), every undo and redo must give exactly the previous or next version, then undo-all and redo-all must give the first and last.
  - With 10 ms between events (grouping), every undo and redo must give some earlier or later version.
- Starting texts: empty, small, mixed, and lines of 9,999, 10,001 and 20,000 ASCII characters, 10,000 `α`, and 5,000 + `é` + 5,000 (the cut on both sides of `2·col ≤ n`).
- Results: 80 runs of 200 steps, then 480 runs of 500 steps (240,000 steps), found 0 failures (`diff-long.log`). A first, longer run lost its output when its time limit stopped it. With the planted fault (`RvaDiffF.lean`: one edit the history does not know about before each undo), all 20 runs fail. So the test can fail, and it shows what an unrecorded edit would do to the change history.
- Not covered: multi-cursor (IDEiL has none), IME composition, CRLF/BOM load paths, Replace All through the panel, recovery restore, external reload. I read those paths: they go through `State.edit` or drop the history.

## Status-item walk (bar hidden)
| Item | New home | Finding |
|---|---|---|
| engine stopped | Lean tab mark | Real, but only on Lean tabs. |
| restricted | banner | Real. |
| kernel and verified check | tab hover only | F3: a failure shows `✓`. |
| build failed | error toast and Build tab | Real. |
| stale site | banner on the shown site; Blueprint menu | Missable when the site is not shown. |
| recovery restore | the tab's restore notice | Real. |
| external toolchain note | tab hover only | Missable (P3). |
| long background work | Build and Search tabs | No signal unless the panel is open (P3). |

The other rows of the table hold.

## Suites (run in the worktree)
- Build clean.
- Stub suite: 6172 passed, 1 failed. The shards ran one after another, so the first took all units. `workspace symbols: a query typed during a search starts in the tick after it finished` passes alone; a load flake.
- Stub timing: TH18 p95 fails twice at load 11–12 (budget 4 ms, 4.96 ms). It is not marked "not comparable" below the core count.
- Unit suite: 1085/0. Unit timing: 7/0.
- Engine suite: 682/1. `EN9 launch failure` (worker exit 70) passes alone.
- Fuzz: PASS. `proofs-check`: 175 theorems, 0 faults. pty: 334 OK (5 skipped). `gen-registry --check` and `--selftest`: PASS.
