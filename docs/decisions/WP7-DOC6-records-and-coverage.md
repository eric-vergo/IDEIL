# The round's records in the repository, and the feature matrix's engine modules

Context: the documentation pass at the end of round 7 (DOC6) brought the reviews' reports and the QA passes'
files into the repository and added the feature rows of the round's fix packages, many of whose tests are
modules that `ideil-engine-test` runs.

## Choices

### What of a QA pass's evidence folder goes into the repository

| Option | For | Against |
|---|---|---|
| **the small text files only (logs, tables, notes, settings files; at most 100 kB each)** | the measurements and logs a reader needs to follow a defect; 1.7 MB in all | the screenshots stay out (the pass files describe what they showed) |
| text and the screenshots up to 200 kB | the pictures too | 10.7 MB more, for pictures of states the fixes have since changed |
| everything | complete | archives, scripts and large logs; the scripts would each need a ledger row and a header |

Taken: the small text files. Scripts (`.py`, `.sh`, `.lean`) and a stray Lake project were left out: they are
the passes' tools, not their evidence, and in the repository they would be code without a ledger row, a header
or a `lean-toolchain`.

### Feature rows whose tests the engine suite runs

`scripts/feature-coverage.py` accepts in the unit column only the modules `ideil-test` and
`ideil-engine-test` run, by a list. Six modules of the engine suite that the new rows cite were not on it.

| Option | For | Against |
|---|---|---|
| **add the six to the list** | each row says which suite runs its test | the list stays hand-kept |
| cite them in the stub column, as some older rows do for `AutoBlueprint` | no script change | the column would name the wrong suite |

Taken: the six were added (`ProjectToolchain`, `WorkerStop`, `ToolchainSources`, `KeptEngines`, `ExternalProbe`,
`GoalsSlowTail`). The older rows that cite engine-suite modules in the stub column were left as they are.

## Defaults taken, pending the owner's review

1. The QA evidence in the repository is text only (above).
2. `IDEIL_GENERATOR_SOURCES` is described in Getting Started, where the app's build is, and in
   `docs/MAC-APP.md`, not in the Environment chapter: the app does not read it, `scripts/generator-build.sh`
   does.
