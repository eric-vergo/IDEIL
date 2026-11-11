# WP6-S5: incremental blueprint build (profile and choice)

2026-11-11, S5. Fork `eric-vergo/verso-blueprint`, branch `feat/incremental-build` off `sbs`
`9971dcf8`; IDEiL side in `wt-s5`. Measured on APFS clones `/tmp/s5-rok`, `/tmp/s5-noper` of
`/tmp/rok5`, `/tmp/noper5` with verso bumped to `sbs` `bcdd9406` (S6), M2 Ultra, while agent A3
ran GUI suites in another worktree (±20 %). Method as round 5 (`WP5-B9-freshness.md`): wall time
of `lake exe vbp build --output _out/site --reproducible --verbose`, here with every output line
timestamped (`tsrun.py`), plus Lean's profiler and macOS `sample` on the slow part.

## Profile of today's build

Rokicki, one chapter's prose edited (`blueprint/RokickiBlueprint/PartialSums.lean`, one word in the
introduction), 28.3 s:

| Phase | s | What it is |
|---|---|---|
| `lake exe vbp` up to date, workspace load, Lake's check of the generator's imports | 2.9 | two Lake runs (the `exe` and vbp's own `evalLeanFile`) |
| `Built RokickiBlueprint.PartialSums` | 11.0 | the chapter module: import 2.0 s, then its directives |
| `Built RokickiBlueprint` | 4.4 | the document root: re-elaborated because an import changed; mostly import |
| generator start (`lean --run BlueprintMain.lean`) | 4.4 | import of everything + elaborating the generator file (incl. `blueprint_render_model%`) |
| traversal, preview entries, xrefs | 0.3 | |
| loading highlighted source of 7 Lean modules | 4.3 | one `lake build +M:highlighted …` + JSON decoding |
| emit 26 pages, manifest, runtime modules, hover docs | 1.1 | |

No-op `vbp build`: Rokicki 15.6 s, Noperthedron 10.0 s (round 5: 14.7 / 10.6).

**Where the chapter's 11 s go.** `lean -Dprofiler=true` on the chapter: import 2.0 s, and
"interpretation" of the `theorem` / `lemma_` / `definition` directive elaborators 0.25–4.6 s each
(25.9 s cumulative). VersoBlueprint is `precompileModules := true`, so this is native code, not
the interpreter: a compiled test executable that imports the chapter's header once and elaborates
its body three times in-process took 6.4–6.9 s per run. `sample` on it: almost all time in
`Lean.Expr.FoldConsts` and `HashMap` inserts under
`Informal.Data.inspectSorryDependencies` ← `analyzeDeclaration` ← `externalRefSnapshot`: for every
`(lean := …)` declaration, the sorry analysis walks the declaration's whole transitive dependency
graph down into Mathlib, three times (whole, statement, proof), with a cache that lives for one
declaration only.

So a prose edit pays, per changed chapter, a full Mathlib-deep walk per referenced declaration, and
then three process start-ups (chapter, root, generator) that each import the project's whole
environment, plus a Lake run for highlighting. No single knob reaches 5 s: even with every
elaborator free, three imports + two Lake runs + highlighting are > 10 s.

## Options considered (PLAN-6 §S5)

- (a) **per-chapter re-emit** (`vbp build --only-chapters`): emission is 0.4–0.7 s of the 20–50 s.
  Not worth an interface; rejected.
- (c) **prose-only detection skipping Lean work**: the prose *is* the Lean module (Verso documents
  are elaborated); a changed chapter must be elaborated again. What can be skipped is the work that
  does not depend on the edit: the dependency walk of imported declarations, the root module, the
  generator start-up and the highlighting. That is (b).
- (b) **resident generator**: one process keeps the imported environment, the evaluated document
  and the highlighted sources, and on request elaborates only the changed chapter in-process.

## Choice

1. **Shared inspection cache** (generic, helps every build): the inspected view of an *imported*
   declaration cannot change while its environment lives, so `inspectSorryDependencies` shares
   views across all analyses of one imported environment (an `EnvExtension` holding an `IO.Ref`,
   created per import, so environments never share it; locals are never cached; one snapshot read
   and one batched merge per inspection — a per-node `IO.Ref` update copied the map under parallel
   elaboration and made the chapter *slower*, 29 s). Same graph, same certificate, same results.
   Measured: the chapter module 11.0 s → 6.3 s in a normal Lake build.
2. **`vbp-resident`** (new executable, `lake exe vbp build --resident` starts it): a build session
   over stdin. Full build first (Lake builds the generator's imports, the session imports them,
   elaborates the generator file and runs its `main` in-process). Then per `build` request it
   hashes the workspace sources of the generator's import closure and:
   - only *included chapters* changed (modules that the document root includes with `{include}`,
     whose only importer is the root, with an unchanged header): each is elaborated in-process on
     its own imports (imported once per chapter and kept), its new `Part` replaces the old one in
     the document, the Blueprint extension state is rebuilt with the chapter's new entries
     (`addImportedFn` over the per-module entries) and the render model captured from it, and the
     generator's `main` runs again with that document and model (a hook in
     `blueprintMain` / `blueprintMainWithPreviewData`; nothing else of the generator changes);
   - anything else (a Lean module, the root, the generator, a header): Lake builds, the session
     re-imports (the "as fast as Lake allows" path, minus one process start-up and with the
     highlight cache kept for unchanged modules);
   - lakefile / manifest / toolchain changes end the session (`restart` in its reply), since the
     workspace itself changed.
   The chapter's `.olean` on disk is not rewritten: the next Lake build (first non-chapter change,
   or any plain `vbp build`) rebuilds it as usual, and until then the session keeps substituting it.
3. IDEiL drives the session (feature-detected: the project's VersoBlueprint has `vbp-resident`);
   the old one-shot `lake exe vbp build` stays the fallback and the path for projects on an
   unmodified generator. IDEiL's fingerprint, record and verdict stay the single source of truth for
   *whether* to build; the session only decides *how much* to rebuild.


## Outcome

Fork `eric-vergo/verso-blueprint`: `feat/incremental-build` `59b136bf` (4 commits: `e8b0919f` shared
inspection cache, `796a41c3` render model / state reconstruction, `6e4bbc92` resident sessions,
`59b136bf` prepare no-op for kept chapters), merged `--no-ff` into `sbs` = `9624b32a`, both pushed to
`origin` only. Generic: nothing names IDEiL; `doc/MANUAL.md` "Resident builds"; tests
`tests/VersoBlueprintTests/ResidentBuild.lean`.

Implementation notes that the design above did not anticipate:

- **In-process elaboration must use Lean's own pipeline.** A first version ran
  `IO.processCommands` on an imported header: the pages were identical but three data files
  (`blueprint-manifest.json`, `blueprint-html-cache.json`, `find/index.html`) differed in hover
  binding ids (`var-_uniq.1135`): fresh names are numbered differently. The session now elaborates
  with `Lean.Language.Lean.process` and the setup Lake gives the module (as `lean --setup` does) and
  passes the previous snapshot, so an unchanged header reuses the imported environment
  (`cmdlineSnapshots` off: with it on, reuse loses the per-command state). Output: `diff -r` of the
  session's site against a full `vbp build` of the same sources is empty on both projects.
- **Native code.** `vbp` already links most of VersoBlueprint statically; loading the precompiled
  dylibs Lake lists for the generator would load second copies of those modules (separate global
  state). The session loads only plugins / dynlibs outside the toolchain and VersoBlueprint's
  dependency closure.
- **`enableInitializersExecution` is reset by every import** in 4.35 (`withImporting`); it is set
  before each one.
- **Cross-environment seeding** of the inspection cache (warm views from one chapter's environment
  given to the next) was tried and removed: the first edit of a second chapter was not faster
  (7.6 s vs 6.7 s): the cold cost is the import and per-environment caches beyond the sorry analysis.
- **First edit of a chapter**: importing its environment costs ~6 s, once per session and chapter
  (two environments are kept: ~2 GB each on Mathlib projects; the session measured 6.5 GB physical
  footprint with one). Remedy: `prepare <chapter>`; IDEiL sends it when a `.lean` file of the served
  blueprint becomes the active document and again after each build (the session skips chapters it
  keeps), so a chapter opened in IDEiL before its first save rebuilds in the warm time.

Measured (method above; one-shot = `lake exe vbp build --output _out/site --reproducible --verbose`,
resident = `build` request to `done` line; 3 runs; Rokicki prose = `PartialSums` chapter, Lean = a
parenthesised statement in `RokickiConstant/PartialSums.lean`; Noperthedron prose = `Chapters/Prelims`,
Lean = `cayleyDenom_pos` in `Noperthedron/Cayley/Soundness/CayleyMatrix.lean`):

| Case | Rokicki before (`sbs` `9971dcf8`) | after, one-shot | after, resident | Noperthedron before | after, one-shot | after, resident |
|---|---|---|---|---|---|---|
| no-op | 15.2 / 15.0 / 15.1 | 15.6 / 15.0 / 14.8 | **0.67 / 0.67 / 0.66** | 10.4 / 10.3 / 10.3 | 10.2 / 10.2 / 10.0 | **1.41 / 1.41 / 1.40** |
| prose, one chapter | 27.0 / 27.0 / 34.3 | 23.7 / 23.5 / 23.7 | 8.33 (first) / **2.18 / 2.40** | 18.5 / 18.7 / 18.6 | 16.1 / 16.0 / 16.0 | 8.35 (first) / **2.29 / 2.44** |
| Lean statement | 45.1 / 39.9 / 48.7 | 32.7 / 32.7 / 33.6 | 33.9 / 34.4 / 35.8 | 21.9 / 21.3 / 20.6 | 20.1 / 19.9 / 20.8 | 26.3 / 20.1 / 20.4 |
| session start (full build) | | | 14.6 | | | 10.7 |
| unchanged open (IDEiL, no `vbp`) | fresh, 0 ms | | fresh, 0 ms | fresh, 1 ms | | fresh, 1 ms |

Target ≤ 5 s for a one-chapter prose edit: **met from the second edit of a chapter in a session
(2.2–2.4 s), and for the first edit when the chapter was prepared**; not met for an unprepared
first edit (8.3 s: the chapter's environment is imported then). A Lean edit is Lake's rebuild plus
reloading the environment: as fast as the one-shot build after this change (the shared cache saves
7–15 s on Rokicki), not faster: the resident path saves the generator start-up but pays the
in-process re-import.

Not done / limits: chapters in the module system, a changed chapter header and any non-chapter
module take the Lake path; a chapter imported by another chapter is not a chapter; the session does
not watch files (it rescans the closure's sources per request, a few ms); a session holds several GB.
