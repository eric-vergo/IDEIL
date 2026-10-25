# WP2-E2: where navigation lives, and how `symbols` avoids `toDocumentSymbols`

Status: accepted (WP-E2)

## Problems

1. engine.md §2.6 says to call `FileWorker.handleDocumentSymbol.toDocumentSymbols` on the
   finished prefix. In 4.35.0 that `where`-function is not exported from the module
   (`#check @Lean.Server.FileWorker.handleDocumentSymbol.toDocumentSymbols` is an unknown
   constant); only `handleDocumentSymbol` itself is, and it waits on `cmdSnaps.waitAll`.
2. engine.md §2 puts symbols/refs/rename in `Embedded/Requests.lean`, which WP-E3 also edits
   (tokens, completion).
3. engine.md §2.3 says `SetupResult.srcPath` is fetched "next to `printenvPath`". That call only
   runs when `setup-file` fails, so the source path would be missing for every built project.

## Chosen

1. `symbols` runs `handleDocumentSymbol` under `withReader` with
   `doc.cmdSnaps := .ofList snaps`, where `snaps` are the finished commands. Its `waitAll` then
   returns at once, so the result is the same as calling the worker on the finished prefix, with no
   copied code.
2. `definitionAt`, `referencesAt`, `renameAt` and `symbols` all live in `Embedded/GoTo.lean`
   ("navigation"). `Requests.lean` only gains the `State.srcRoots` field. This keeps E3's merge
   conflict-free.
3. `computeSearchPath` always runs `lake env printenv LEAN_SRC_PATH` after the `.olean` lookup,
   and caches it with the rest (same stamp). Cost: one extra Lake subprocess per workspace file,
   the first time it is opened.

## Also

- "Finished snapshots" (`finishedSnaps`): once the current version is fully reported, all
  commands (`waitAll`, whose tasks are done by then). Otherwise the finished prefix
  (`getFinishedPrefix`), as §2.6/§2.7 say. The prefix alone cannot be used after idle: a fresh
  `EditableDocument`'s lazily bound `cmdSnaps` tasks may not be marked finished yet when the
  request is made.
- `SrcPath.resolve?` tries each root on its own. `findModuleWithExt` over the whole list would
  stop at the first root that has a directory named like the package, even when the file is
  missing there.
- `ideil-engine --def` substitutes both spellings of each directory: the one given and its
  `realPath`. Lake prints `/private/tmp/...` for a `/tmp/...` workspace on macOS.
