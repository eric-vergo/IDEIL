# WP7-BP3: the auto-blueprint extractor

Status: accepted (round 7, package BP3), from `docs/PLAN-7.md` §3.4 BP3 and
`docs/research/round7/AUTO-BLUEPRINT.md` §2 (route A: read the build; nothing written into the
project). Evidence: `docs/qa/round8/autobp/README.md`.

## What was built

- `Ideil/Project/AutoBlueprintCore.lean`: the extractor. It imports only `Lean`, so the same text
  runs in IDEiL's worker and, as a script, under another toolchain's `lean --run`.
- `Ideil/Project/AutoBlueprint.lean`: the request (`run`): workspace trust, the project's modules,
  the cache, the route, the `.ilean` uses, the index. `Ideil/Project/AutoBlueprintCache.lean`: the
  cache directory (apart, so the test mains switch it off without linking Lean's elaborator).
- The worker request `Req.autoBlueprint` / `Resp.autoBlueprint` (`Ideil/Engine/Protocol.lean`),
  answered through a handler `EngineMain` passes to `Worker.serve`.
- `ideil-engine --auto-blueprint DIR [--force] [--compat] [--dump FILE]`, and the command
  **Blueprint: Extract from Code** (`AppJob.autoBlueprint`, `AppMsg.autoBlueprintDone`,
  `Ideil/UI/RunAutoBlueprint.lean`).

## Choices

1. **A worker started for the request, not the active document's worker.** EN6's pool keys members
   by document; a document's worker holds that document's environment, and importing the whole
   project beside it would double its memory for the rest of the tab's life (an imported
   environment is never freed in a process). The extraction therefore starts its own
   `ideil-engine --serve` (the supervised engine's executable, found by `Supervised.findWorker`,
   spawned by `Ideil.Rt.IO.spawn` with the worker's own arguments, so it keeps the worker's
   scheduling class and crash-port reset), sends the one request, and shuts the worker down. It
   does not go through `Supervised.create`: that returns an `Engine`, whose fields are the editor's
   requests; adding a field would touch every engine (External, Embedded, the test stand-ins) for a
   request only one of them answers. The RSS watchdog does not watch this worker; its life is one
   request, bounded by `IDEIL_AUTOBP_TIMEOUT_MS` (default ten minutes), after which it is killed.
2. **The worker answers through a handler, not a `Worker.query` case.** The extractor sits in the
   Project layer (`scripts/layers.txt`), which the worker's Engine layer may not import; `EngineMain`
   (the App layer) passes `autoBlueprintHandler` to `Worker.serve` (`extra`). `Worker.lean` gained
   one parameter and one `getD`.
3. **One source for both routes.** The script for another toolchain is the extractor's own file,
   compiled into IDEiL as text (`include_str`, `AutoBlueprint.coreSource`) with a `main` appended,
   so the two routes cannot drift and the app needs no shipped source tree. The file therefore
   uses only `Lean` and the toolchain's file IO (a row of the purity allow list). It runs under the
   project's toolchain's `bin/lean --run` with `LEAN_PATH` the project's `.olean` folders, at
   utility class (FE7). Tested on 4.34.1 and 4.36.0-rc2: the same declarations and statuses as
   4.35.
4. **What a declaration is.** A constant of an own module that is not an internal detail once a
   private prefix is removed, has a source range of its own, and is not a companion Lean generates
   for an inductive type (constructor, recursor, `casesOn`, `noConfusion`, structure projection)
   or a matcher. Private declarations count (the research left them out); companions and fields
   stand for their type. The research's counts are reproduced exactly by `--compat`, and every
   difference has a stated cause (`docs/qa/round8/autobp/`).
5. **Edges walk through helpers.** An auxiliary constant of an own module (`_proof_`, `match_`,
   equation lemmas, companions) is walked through, memoised, to the declarations and external
   constants it mentions. Statement edges come from the type, proof edges from the value (a use in
   both is a statement edge); self edges are dropped.
6. **Status and axioms.** `axiom` / `opaque` by kind; `unverified` when a theorem's or
   definition's value is missing from the imported data or `collectAxioms` fails; `sorry-here` when
   `sorryAx` is in the declaration or its own helpers; `depends-on-sorry` when only its axioms
   contain it; `proved` otherwise. Axioms are classified by name exactly as the verso-blueprint
   fork's `Informal.Data.AxiomClass.ofName` (BP8): `sorry`, `standard`, `compiler-trusted`,
   `other`, in the fork's display order, so a generated site and the stats page agree.
7. **Which modules.** The built modules of the root package and of its path packages (the
   manifest's `type: path` entries: Noperthedron's library is one). A module that imports a
   `Verso*` module, directly or through another such module, is a document and is left out (the
   blueprint chapters). Of two modules that declare the same name (they cannot be imported
   together: Rokicki's `Comparator.Solution` / `Challenge` pattern) the later in order is skipped,
   with the modules that import it, and the reason is reported. Source modules without build output
   are listed (`Ilean.unbuilt`, which lists every source module of the packages' top-level folders
   that has no `.ilean`: on a partly built project this is more than the modules a failed build
   named, so the message says "not built", never "failed").
8. **Cache key.** Per module the `.hash` files Lake writes beside its `.olean`, `.olean.server`,
   `.olean.private` and `.ilean` (with the module system a proof body lives in `.olean.private`, so
   the `.olean` alone would miss a `sorry` replaced by a proof), plus the toolchain and the format
   tag; size and modification time when Lake wrote no hash. A module's data depends on its imports
   only through the axiom tables Lean 4.35 stores in each `.olean`, which change with them.
9. **Trust.** The extraction runs the project's `initialize` code, so it is a `blueprint` effect:
   `AutoBlueprint.run` checks `Trust.forWorkspace` itself (any caller), the shell's chokepoint
   checks `AppJob.autoBlueprint` before the task starts, and the command opens the trust prompt in a
   restricted folder and runs after **Trust** (`SiteState.extractAfterTrust`, resumed in
   `State.trustGrantedMsg`).

## The data (what BP4, BP5 and BP6 read)

Under the cache directory (`AutoBlueprintCache.dir`: `IDEIL_AUTOBP`, else `IDEIL_HOME/autobp`,
else next to `IDEIL_CONFIG`, else `~/Library/Caches/ideil/autobp`), one folder per project named
by `projectDir` (16 hex digits of the hash of the root's real path):

`index.json` (`format: "ideil-autobp-index-1"`):

```
{ "format", "root" (real path), "toolchain",
  "modules": [{ "module", "package" ("" = root package), "source" (relative to the root, "" when
                not found), "file" ("modules/<Module>.json"), "declarations" }],
  "documents": [module], "skipped": [{ "module", "reason" }], "unbuilt": [module],
  "declarations", "statementEdges", "proofEdges", "sorryHere", "dependsOnSorry" }
```

`modules/<Module>.json` (`format: "ideil-autobp-module-1"`), the `AutoBlueprint.Entry`:

```
{ "format", "key", "module", "package", "source",
  "data": { "module", "nodes": [Node, … by source position], "hovers": [Hover], "compat"? },
  "refs": [{ "name", "range", "parent"? }, … by position] }
Node = { "name" (the constant, a private one with its `_private` prefix), "display" (as written),
         "kind" (theorem | def | instance | structure | class | inductive | axiom | opaque),
         "isPrivate", "range"?, "selection"?, "signature" (pretty-printed at width 100),
         "doc"?, "status" (proved | sorry-here | depends-on-sorry | axiom | opaque | unverified),
         "axioms": [{ "name", "class" }] (display order), "attrs" (simp, instance, reducible,
         irreducible, noncomputable, deprecated, implemented_by, extern),
         "uses": [{ "name", "kind" (statement | proof) }] (sorted by name: edges to declarations
         of any module of the project), "external": [name] (constants of other packages, sorted),
         "occurrences": [{ "range", "name", "isDef" }] (every constant, of any package, the
         declaration's source mentions, by position, from the module's `.ilean`; `isDef`: the
         constant's own declaration) }
Hover = { "name", "signature" (as for nodes), "doc"? (at most 4,000 characters, cut at a
          paragraph) } (each constant the module's nodes mention, once)
```

Ranges are LSP ranges as in the `.ilean` files (`{"start": {"line", "character"}, "end": …}`, 0-based
lines, UTF-16 columns). `refs` are the uses of the project's declarations the module's `.ilean`
records (`parent`: the declaration the use is in). The extractor's result carries the format tag
`ideil-autobp-2` (`AutoBlueprintCore.formatTag`), which is part of every module's cache key, so
data cached by an older extractor is read again. Readers check `format` and refuse another. In
process, `AutoBlueprint.run root` returns the same `Entry` array with a `Summary`.

## Defaults taken, pending the owner's review

- **The command's name and place**: *Blueprint: Extract from Code*, in the palette only (on the
  menu exemption list), the result on the message line. BP4's *Blueprint: Open* on a project
  without a blueprint is meant to become the usual entry point.
- **Which modules are the project's code**: the root package and its path packages; Verso documents
  left out; of two modules declaring one name the later skipped.
- **What a declaration is**: private declarations included; companions of inductive types and
  structure fields folded into their type (so the counts differ from the research's, with every
  difference explained).
- **Where the data lives**: `~/Library/Caches/ideil/autobp/<hash>/`, beside the blueprint
  freshness records, never in the project.
