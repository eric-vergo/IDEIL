# WP6-B3: one engine client core for External and Supervised

Status: done on `wt-b3` (round 6, package B3). Brief: `docs/PLAN-6.md` "B3" and
`docs/review/ROUND6-REVIEW.md` §1.22 (the cluster), §1.12, §1.18, §1.19, §1.30, §7 "B3".

## Decision

`Ideil/Engine/Client.lean` holds everything the two out-of-process engines did twice; each engine
keeps its transport and its document model and calls the core.

| Core (`Ideil.Engine.Client`) | What it is |
|---|---|
| `lspFrame`, `readLspBody`, `lineFrame` | frames: `Content-Length` (the toolchain's bytes; the body read as bytes, as A3 made it), one JSON line |
| `Client Id Resp` (`new`, `allocId`, `nextGen`, `request`, `resolve`, `await`, `forget`, `failPending`, `inFlight`, `write`, `pushTail`, `tailText`, `endOfOutput`, `kill`) | ids, the pending table (one promise per request), await with a timeout, fail-pending, guarded writes under the write lock, spawn generations, the 20-line stderr tail, the reader's epilogue, the kill |
| `Link` (`new`, `watchExit`, `awaitExit`) | one child's generation, alive flag, exit code (one waiter task), end of stderr; both engines' `Conn` `extends` it |
| `readLoop`, `background` | the reader and stderr tasks (a fold over frames until the end) |
| `stop`, `shutdownReplyMs`, `shutdownExitMs`, `exitSuffix`, `exitReport`, `tailLines` | the orderly shutdown (protocol shutdown, detach, bounded wait for the exit, the kill last) and the exit report |

The core is generic in the id type (`RequestID` / `Nat`) and the answer type (`Json` / `Resp`);
behaviour differences are parameters, not flags: `request`'s `refuse?`, `await`'s `onTimeout`,
`kill`'s `signal`, `endOfOutput`'s deadline / `stderr` / `report`.

## Differences kept (each is behaviour, so each stays)

| | External (`lean --server`) | Supervised (worker) |
|---|---|---|
| transport | `IO.Process.Child` + `IO.FS.Stream`, LSP framing (stays on `IO.Process`, WP-09-external-io) | `Rt.IO.Child` + `Fd`, one JSON line (`Rt.IO.LineReader`) |
| ids | `RequestID.num`, from 0 | `Nat`, from 1; mutations (never awaited) take ids from the same counter |
| request to a dead child | sent into nothing, times out | refused at once (`no worker`), so a default comes back without waiting |
| timeout | sends `$/cancelRequest` | nothing (the worker has no cancellation) |
| reader | byte bodies, `fileProgress` fast path, busy progress dropped within 100 ms (the fold's state) | lines; non-message lines into the tail |
| exit report | 500 ms for the exit code; `lean --server exited (exit code N): <tail>` | 1000 ms for the exit code and the end of stderr; `worker exited (exit code N): <tail>`, or `worker exited: stack overflow (exit code N)` |
| kill | SIGKILL only if not exited yet | SIGKILL (Rt.IO skips a reaped child), then stdin closed under the write lock |
| shutdown | `shutdown` request, `exit` notification | `shutdown` request; `stopped` set first (the watchdog and a pending scratch evaluation must not respawn) |
| write error | always sets `lastError` | sets `lastError` only when none is set |
| stderr | every line into the tail | current worker only; stack overflow detection |

Process lifecycle unchanged: orderly protocol shutdown, a bounded wait (2 s for the answer, 2 s for
the exit), the kill last. The engines send no SIGTERM; the SIGTERM first pass on quit is
`EngineBridge.onQuit`'s for the blueprint server and build (`Project.Run.cancel`) and the final
`killAll` of descendants, both untouched.

## Also done (B1 §7 B3 step 2)

- `Supervised.watchLimit cfg baseline (ref := baseline)` is what `watchDecide` calls (the same
  formula was inline, computed from `ref`).
- `Ideil/Rt/Proc.lean`: `psSample` (one `ps -o rss=,time=`) and `parseCpuTime`, used by
  `Supervised.sample`, `EngineMain.rssMb?` (timeout 5 s kept) and `--watch` (the CPU column);
  `Supervised` re-exports `parseCpuTime` (the tests call it there).
- `SymbolKind.name`, `CompletionKind.name`, `TokenKind.name` in `Engine/Types`; EngineBridge's two
  copies go (its `symbolKindName` stays as a one-line wrapper: `LeanTests/LeanOutline` calls it);
  `EngineMain.completionKindName` still prints `theorem` / `constant` as `other` (the
  `tests/engine` goldens).
- `Ideil/Kernel/Types.lean`: the `Kernel.Route` / `Kernel.Verify` data types, same names,
  imported by `Engine/Types`.

Not done: `EngineMain/Format.lean` (B1: "low priority, tool"); it needs a new library stanza for a
module outside `Ideil/`, and nothing else moves with it.

## Notes

- A promise removed from the pending table on a timeout finishes with `none` (the runtime treats
  it as dropped once the table's reference goes), so a late `resolve` can never reach the caller;
  `R6B3Client` checks that a late answer is not seen.
- Line counts: the shared code is more structure than lines. External + Supervised lose 138 code
  lines; the core has 136 (plus its documentation); B1 estimated −150 to −180 for the package.
