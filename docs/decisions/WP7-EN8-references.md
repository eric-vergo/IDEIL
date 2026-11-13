# WP7-EN8: Find All References waits for the checked file and reads the built modules

`docs/PLAN-7.md` §3.3 EN8, from SCALE-PNT-4: during a re-elaboration Find All References said "No references
found", and it only ever listed the current file (the other files were counted by text).

## What was there

The bridge started a references request as soon as the engine held the current text. The embedded engine's
`referencesAt` (`Ideil/Engine/Embedded/GoTo.lean`) reads the finished commands only (`finishedSnaps`): while the
file is being checked that is the finished prefix, so a position past it has no references, and the empty
answer was shown as final. The answer covered the open file; `mentionsJob` then counted the other files that
contain the identifier's text.

## The rule now

- **Waiting.** `EngineBridge.poll` starts a references request only when the engine is idle (`busy` false:
  no op in flight, no unsent edit, elaboration finished). Until then the bridge keeps the request itself
  (`Local.refsWaiting`), because automatic requests (the outline's symbols, code actions) take the single
  `State.navReq?` slot meanwhile, and the message says "Finding references when the file is checked…"
  (`refsWaitMessage`). The reducer takes the answer of the latest references request (`State.refsReqId`)
  even when another request holds the slot. A newer references request replaces the waiting one, and a
  tab switch drops it; the answer is for the text the engine holds when it is computed.
- **The other files.** After the engine's in-file answer, the bridge asks the same engine for the definition
  at the position and hands it to `Ideil.Project.IleanRefs.find`, which turns it into Lean's `.ilean`
  identifier and reads its uses from the built modules (`Ideil.Project.Ilean`). The References tab lists the
  open file's rows first (the engine's live answer, unchanged), then the other files' rows grouped by file
  (files sorted by path, each by position). A file whose source is newer than its `.ilean` is marked
  "(edited since its build)"; a package's file opens read-only. The message counts references, files, stale
  files and the workspace's modules that are not built. When no identifier is found (no built module, a
  local variable, a constant of the toolchain) the old answer stays: the open file's rows and the text count.
- **The reader** (`Ideil/Project/Ilean.lean`) is the interface for FE16 (workspace symbols) and BP3 (the
  auto-blueprint): `modules`, `moduleFile?`, `load` / `parse` (Lean's own `Lean.Server.Ilean`), `decls`,
  `declAt?`, `keyText`, `bytesContain`, `mentions`, `usesIn` / `usesOf`, `colOfUtf16` / `utf16OfCol`,
  `isStale`, `unbuilt`. Positions stay LSP positions (0-based lines, UTF-16 columns) until a caller converts
  them with the line's text.

## Alternatives

- **Wait inside the engine** (`referencesAt` blocking until the file is checked, as `goalsAt` waits up to the
  goal timeout). Rejected: it holds a request task for as long as the file takes (a minute on the large
  PrimeNumberTheoremAnd files), the goal timeout would cut it, and the supervised and embedded engines would
  both need it. The bridge already knows when the engine is idle, for every engine kind.
- **Wait only for the snapshot that covers the position** (what Lean's worker does for a hover). Rejected for
  references: uses after the position are part of the answer, so the list is complete only once the whole
  file is checked; that is also what the plan's acceptance asks ("the full list once the file is checked").
- **Return the identifier from the engine** (a new request or a richer `referencesAt` answer carrying the
  `RefIdent`). Rejected for this package: it changes `Ideil/Engine/Protocol.lean` and the worker, which FE7
  and BP3 own this round, and the definition answer already identifies the declaration: its module and the
  line its name starts on are exactly what the defining module's `.ilean` records (`decls`). For a definition
  in the open file the declaration is found by the name at the definition (its full name ends with it) on the
  same line, or the nearest such line when the file changed since its build.
- **Load every `.ilean` into memory**, as Lean's watchdog does. Measured on the PrimeNumberTheoremAnd copy:
  9,259 files, 155 MB of JSON; loading all of them with Lean's own parser took 14 s in the interpreter and
  1.4 GB resident. Rejected: a references request reads each candidate file's bytes, searches them for the
  identifier's key (Horspool) and parses only the files that contain it; the root package's module list is
  read each time, the packages' lists are kept until their build directories change.
- **Which modules.** A declaration of the workspace's own package is searched for in the workspace's modules
  only (no package imports the workspace); a package's declaration in the workspace's and every package's
  modules. The toolchain's own `.ilean` files (`Init`, `Std`, `Lean`) are not read: a core constant falls
  back to the text count. Lean's server reads them too; listing every use of `Nat.add` across Mathlib is not
  what a reader of a project wants first, and it can be added by reading `<sysroot>/lib/lean`.
- **Staleness by modification time** (source newer than `.ilean`) rather than by Lake's trace hashes: the
  trace format is Lake's internal; a time comparison is what "edited since the build" means for the reader.

## Defaults taken, pending the owner's review

1. Order of the References tab: the open file first, then the other files sorted by path (VS Code's view sorts
   all files by path). Kept the open file first so Enter on the first rows stays in the file.
2. The message: `12 references in 4 files (Enter jumps)`, plus `; 1 file edited since the build (lines may have
   moved)` and `; 130 modules not built (their uses are missing)` when they apply.
3. No cap on the rows: a package declaration used all over Mathlib lists every use (Lean's server does too).
4. Rows of files edited since their build are listed with the stored positions, marked, not dropped.
