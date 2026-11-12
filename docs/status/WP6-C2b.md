# WP6-C2b status: style pass over the engine and project layers

Branch `wt-c2b` (worktree `/Users/eric/Github/IDEIL-wt-c2b`), cut from main `3aa0503`, main `8e8174f`
(B5b) merged before the first edit. Opus, with one Sonnet helper for `Ideil/Project/` (every line it
wrote reviewed). Scope: `Ideil/Engine/`, `Ideil/Engine.lean`, `Ideil/Project/`, `EngineMain.lean`,
`Main.lean`, `Ideil.lean` (41 files). Formatting, headers, comments and docstrings only: no code token,
name, visibility, order or string literal changed.

## Outcome

All 41 files have the header, a module docstring with a title, a docstring on every public
declaration, field and constructor (`ideil-doc-check`: 0 undocumented in all 41), and no ticket ids.
Eight lines stay over 100 columns because each is a string literal that cannot be shortened without
editing it (below). The 37 files without such a line are appended to `scripts/style-enforced.txt`
as explicit files; `style-check --enforce` and `ideil-doc-check --enforce` PASS.

## Gate counts, before → after (these 41 files)

| Rule | Before | After |
|---|---:|---:|
| header | 39 | 0 |
| module-doc | 4 | 0 |
| line-length | 147 | 8 |
| ticket | 333 | 0 |
| doc (undocumented public) | 470 | 0 |
| trailing-ws, tab, final-newline, crlf, blank-lines, syntax | 0 | 0 |

## Lines left over 100 columns (string literals)

* `Ideil/Engine/Types.lean`: `scratchRssRestartedMsg`'s `s!"…"` and `embeddedEvalRefusedMsg`'s literal.
* `EngineMain.lean`: two lines of the `usage` literal (between string gaps) and the `--watch`
  output line's `s!"t=…"`.
* `Ideil/Project/BlueprintCache.lean`: the `trace s!"check …"` line and `statusReport`'s
  `s!"record …"` line.
* `Ideil/Project/Setup.lean`: the `s!"dependencies not downloaded …"` line.

These four files are therefore not in the enforced list; their docstrings are complete. A string gap
or a newline inside an `s!` hole would fix each without changing the value (a later package's call).

## Proof that nothing changed

* Token-level reduction (comments and docstrings stripped, whitespace dropped outside strings, string
  literals verbatim) of all 41 files taken before the first edit: identical after every batch and at
  the end (41 of 41).
* Test names (`IDEIL_TEST_NAMES=1`, stdout only, sorted `PASS:` lines, digits normalised), baseline on
  the merged tree before the first edit, again after each batch: ideil-test 1076 passed, ideil-gui-test
  2980, ideil-engine-test 349; name lists identical.
* `lake build --wfail` PASS; `bash scripts/docs-build.sh` PASS, no warnings (57 pages); the rendered
  `Ideil.Project.Serve` API page read once.

## Docstrings corrected because they were wrong

* `Ideil.Engine.Types` module docstring named two engines: now three, with which fields each
  implements. Fields marked "Embedded only" (`hoverAt`, `definitionAt`, `completionsAt`,
  `semanticTokens`, `referencesAt`, `renameAt`, `goalsStructuredAt`, `declStatus`, `auditDecls`) are
  "Embedded and supervised"; `symbols` is "all three engines" (the external engine asks the server's
  `textDocument/documentSymbol`).
* `Ideil.Engine.Protocol`: the field checklist named `Worker.handle`, which does not exist (it is
  `Worker.query`, or `Worker.serve` for a mutation). `Req.restart`'s docstring says the supervised
  engine never sends it (its restart replaces the worker).
* `Ideil.Engine.Embedded.Requests`: the module docstring listed itself among the request modules;
  now the seven modules that import it.
* `Ideil.Engine.Embedded` / `setupImports`: cited `docs/decisions/WP-02-embedded-imports.md`, which does
  not exist; the reference is `WP-02-embedded-setup.md`.
* `EngineMain` module docstring: the usage block listed `--engine embedded|external` for most queries
  and called them "embedded-only"; the supervised engine answers all of them. `--hover-goal` and
  `--scenario` were undocumented.
* `Ideil.Project.Serve`: a backslash in the path is refused too (module docstring and `resolvePath`).
* `Ideil.Project.Setup.searchPath`: cached per (root, file), not per root.
* `Ideil.Project.ThemeFile.choose`: `none` is each shell's own default, not "the built-in Dark+".
* `Ideil.Project.Build.vbpArgs`: the whole `lake` argument array, not "the subcommand".
* `Ideil.Project.BlueprintAnchors.sourceRelOk`: "not starting with `~`" (the code checks the prefix).

## Low-confidence docstrings (worth a second read)

* `Setup.SetupResult.dynlibs` ("the project's `precompileModules` libraries").
* `Build.ResidentDone.mode` (`full`, `chapters`, `unchanged`, `prepare`) and `.chapters`.
* `BlueprintCache.Fingerprint.chapters` / `Record.chapters`.
* `Engine.Types.CompletionKind.tactic` ("a keyword item that carries documentation", read off
  `completionKindOf`).

## Noticed for a fix package (not touched)

* `Supervised.State.diagRev` is written on every diagnostics push and never read; the worker's
  `hello` pid is ignored by the parent (`.hello _`).
* `Worker` handles `Req.restart`, which the supervised engine never sends.
* `Embedded/CodeActions`: `handleUnknownIdentifierCodeAction` needs the watchdog's
  `$/lean/queryModule`, which the embedded engine lacks, so the call always answers `#[]` (dead path).
* `EngineMain.usage` omits `--watch`, `--then`, `--export` and `--serve`.
* `BlueprintAnchors.findNode` ignores its first argument (`_root`); `BlueprintCache.statusReport`
  computes the fingerprint twice (`compute`, then `check`).
* The duplicated `if v == some "force" then return true` in `Viewer.available` that an earlier review
  listed is not in the tree any more (one occurrence).

## Acceptance

`bash scripts/accept.sh` on `10bcfa4` (main `8e8174f` merged; main unchanged since):

| check | result | seconds | dumps |
|---|---|---:|---:|
| build | PASS | 4 | 0 |
| qa | PASS (full, 206 s, every stage ok incl. `style`, `doc-check`) | 205 | 0 |
| pty | PASS (225 tests) | 153 | 0 |
| engine | PASS (301 passed, 0 failed) | 207 | 0 |
| docs-bundle | PASS (57 pages) | 17 | 0 |
| gui-smoke | PASS | 185 | 0 |
| gui-regress | PASS (golden PASS) | 127 | 0 |
| mac-free | PASS | 78 | 0 |
| bundle-test | PASS | 36 | 0 |
| menu-check | PASS | 15 | 0 |
| mac-locked | PASS | 36 | 0 |
| idle-cpu | PASS (0 %) | 25 | 0 |
| crashdump | PASS (0 new) | 5 | 0 |

```
accept: wall 340 s; GUI lock held 114 s, waited 0 s for it; IDEIL_TEST_JOBS=8
ACCEPT PASS (13 checks)
```
