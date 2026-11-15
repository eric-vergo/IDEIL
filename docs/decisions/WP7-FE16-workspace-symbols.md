# WP7-FE16: Go to Symbol in Workspace

`docs/PLAN-7.md` §3.1 FE16, from SCALE-PNT-10: IDEiL had Go to Symbol in File only. VS Code's Cmd-T
(`workbench.action.showAllSymbols`, quick open with `#`) searches the declarations of the whole workspace,
which Lean's language server answers from every `.ilean` file on its search path.

## What VS Code does, and where it was checked

Checked in the source of Lean 4.35's server (the toolchain's `src/lean/Lean/Server/Watchdog.lean`,
`handleWorkspaceSymbol`, and `References.lean`) and in the bundle of the pinned VS Code 1.145.3
(`/tmp/ideil-vscode`, `workbench.desktop.main.js`: the symbols quick access, `getWorkspaceSymbols`,
`fuzzyScore`, `prepareQuery`):

- **The server.** Every `.ilean` on its search path: the workspace's built modules, its packages', the
  toolchain's (`Init`, `Std`, `Lean`, `Lake`), with the open files' own information in place of their
  `.ilean` once their worker has it. The empty query answers nothing. A name matches when Lean's fuzzy matcher
  scores it above 0.1 (`fuzzyMatchScoreWithThreshold?`; a private name as the user wrote it); the best score
  first, a shorter name first among equal scores, at most 1,000.
- **VS Code.** The provider is asked for the query (the first word of a query of several), 200 ms after the
  last key. The answers are grouped and sorted by name, file and position (`getWorkspaceSymbols`), then each
  name is scored with VS Code's own `fuzzyScore` (`firstMatchCanBeWeak`, `boostFullMatch`) against the whole
  query, or, for several words, the first word against the name and the others against the row's file; a row
  that does not match is dropped. The rows are sorted by that score, then by name in lower case
  (`localeCompare`), then by kind. Each row shows the name and, on the right, the file relative to the
  workspace. Enter opens the file with the selection collapsed to the start of the symbol's range (its name);
  Esc closes. With no result: "No matching workspace symbols".
- **Not checked by hand:** driving the pinned VS Code with the Lean extension on the PrimeNumberTheoremAnd copy
  (real input under the GUI lock, and the extension's server reading 11,805 `.ilean` files) was not done. The
  behaviour above is from the code; the scorer was compared value for value (below).

## The rule now

- **Where.** `#` in Go to File and the command *Go to Symbol in Workspace…* (Go menu, palette; Cmd-T in the
  macOS app, as VS Code for Mac). The terminal keeps Ctrl-T for Go to Symbol in File (it cannot send
  Ctrl-Shift-O), so there the search is the palette, the menu and `#`.
- **The index** (`Ideil.Project.WorkspaceSymbols`): the same module set as Lean's server (the workspace's, its
  packages', the toolchain's), read on background tasks the first time the picker opens, kept per process,
  and looked at again (modification times; only changed files read) on each opening. Only each file's `decls`
  object is read, from the bytes: Lean writes compact JSON with sorted keys, so the declarations come first
  and the format version last; a file of another version is skipped (counted), never misread; a file in
  another key order goes through Lean's parser. A query scores every name with Lean's own matcher, as the
  server does, best 1,000.
- **The other toolchains.** On the external engine (lean-beam for 4.36 and newer, plain `lean --server` for
  older ones) the server's own `workspace/symbol` answers (`Engine.workspaceSymbols`, new; the external client
  in `Ideil/Engine/External/Nav.lean`). A server that lacks it ("method not found") switches the feature off
  once with a note, as every other request of that client (`Limits.serverLacks`): "Go to Symbol in Workspace
  is not available on Lean v…: its server does not answer workspace/symbol", shown in the picker.
- **The wait.** The query is asked 200 ms after the last key that changed it (VS Code's delay;
  `QuickPickState.wsPending`, `QuickPick.wsDelayMs`, `State.wsSync` on keys and ticks); the empty
  query that starts the index's reading is asked at once. This replaced asking on every key (the
  owner's decision 108); the key-to-row figures of `docs/status/WP7-FX-FE1b.md` were measured
  before it and do not include the wait.
- **Off the main thread.** The bridge runs one search at a time on a dedicated task; keys typed meanwhile are
  answered once, for the newest query. The main thread only re-ranks the rows it has (VS Code's scorer over at
  most 1,000 rows, under 16 ms: the timing unit `WorkspaceSymbols.timing`).
- **Open files.** An open Lean file's outline (namespaces joined into full names) replaces its built module's
  declarations, so a declaration added since the build is found and an edited file's lines are current.
- **Enter** goes to the declaration's name as Go to Definition does (Go Back returns); a package's or the
  toolchain's file opens read-only. The `.ilean` and server columns are UTF-16 code units: converted with the
  line's text (the open tab's, else the file's through `AppJob.symbolAt`).
- **The missing modules.** A row above the results: `104 modules not built: their symbols are missing`
  (`Ilean.unbuilt`: the workspace's own source modules without an `.ilean`). On the PrimeNumberTheoremAnd
  copy it equals `docs/research/round7/s1/unbuilt-modules.txt` once the 26 buildable modules outside the
  default target are built (130 before: README of `docs/qa/round8/workspace-symbols/`).

## Alternatives

- **IDEiL's own fuzzy matcher (Go to File's) for the order**, as the plan's line says ("fuzzy match as Go to
  File's"). Rejected for the order, kept as the principle: VS Code orders workspace symbols with a different
  scorer from its Go to File, and the two disagree on real queries (for `weierstrassFactor` VS Code puts
  `WeierstrassCurve.localEulerFactor` first, score 78, then `Complex.weierstrassFactor`, 26). The scorer is
  ported from Code-OSS (`Ideil/UI/FuzzyScore.lean`, MIT, credited) and compared with the bundle's own
  `fuzzyScore` run in node on 22,558 pattern and name pairs from the project, Mathlib and generated
  subsequences: equal on every pair (2,434 of them matches); twenty of the values are pinned in the stub test.
- **Lean's `Ilean.load` for every file** (EN8's parser). Measured by EN8: 155 MB of JSON in 14 s and 1.4 GB in
  the interpreter for references; the decls alone are a small prefix of each file, read here in 1.4-5.4 s for
  11,805 files with no parse of the references.
- **Only the workspace's own modules** (the plan's "every declaration of the project"). Rejected: Lean's
  server, and so VS Code, lists the packages' and the toolchain's declarations too (`riemannZeta` is
  Mathlib's); the load and query times stay within the targets with them.
- **The index in the UI state.** Rejected: 362,000 entries in the state shared with the GUI's threads would be
  copied on writes (the large-file rules); it lives in the Project layer, per process, behind the bridge.
- **The index through `AppJob` and the server through the bridge** (two paths). Rejected: one request, one
  answer path; the bridge has the engine and decides the source.

## Defaults taken, pending the owner's review

1. The terminal keeps Ctrl-T for Go to Symbol in File (VS Code on Linux binds Ctrl-T to the workspace search
   and Ctrl-Shift-O to the file's, which the terminal cannot send); the workspace search is `#`, the palette
   and the Go menu there.
2. The toolchain's declarations are included, as Lean's server includes them.
3. No 200 ms typing delay before asking (VS Code waits 200 ms after the last key): the search runs at once,
   one at a time, the newest query next.
4. The missing-modules row sits above the results (with a thousand results a row under them is out of sight);
   the selection starts on the first result. VS Code has no such row.
5. The empty query shows VS Code's "No matching workspace symbols"; while a search runs, "Searching the
   workspace's declarations…" (VS Code shows a progress bar).
6. Name ties are broken by `<` on the lower-cased names, not ICU's `localeCompare` (punctuation and accents
   may order differently in rare ties).
7. The menu entry is under *Go to Symbol…* in the Go menu (VS Code puts it above Go to Symbol in Editor).
