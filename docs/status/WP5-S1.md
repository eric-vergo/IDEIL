# WP5-S1 status: subverso, declaration source by name

Done 2026-11-09, Opus agent, in `/Users/eric/Github/subverso` (fork `eric-vergo/subverso`).
Decision file: `docs/decisions/WP5-S1-decl-lookup.md`.

| Branch | Head | Pushed |
|---|---|---|
| `feat/declaration-source` (off `892d6dc`) | `d94447b` `feat: look up a declaration's highlighted source by name` | `origin` |
| `sbs` | `7202fb6` (merge `--no-ff` of the feature branch) | `origin` |

The clone is left on `sbs`, clean. The only untracked files are Finder `.DS_Store` files, some of which were there before.

## API (`src/SubVerso/Module/Decl.lean`, imported from `SubVerso.lean`)

```lean
namespace SubVerso.Module
structure DeclSource where
  name : Name                                  -- the name looked up
  index : Nat                                  -- index of the defining command in `Module.items`
  owner? : Option Name                         -- matched `defines` entry (name itself, or nearest prefix); none = by position
  kind : SyntaxNodeKind                        -- command kind, e.g. `Lean.Parser.Command.declaration` / `.mutual`
  range : Option (Lean.Position × Lean.Position) -- command range (Lean.Position: 1-based line, 0-based codepoint column)
  defines : Array Name                         -- every name the command defines
  code : Highlighted                           -- the command's highlighted code with hovers
def Module.findDecl? (mod : Module) (n : Name) (pos? : Option Lean.Position := none) : Option DeclSource
def Module.definingItem? (mod : Module) (n : Name) : Option Nat
def Module.itemAt? (mod : Module) (pos : Lean.Position) : Option Nat
def Module.declSourceAt (mod : Module) (name : Name) (index : Nat) (owner? : Option Name) : DeclSource
def ModuleItem.contains (item : ModuleItem) (pos : Lean.Position) : Bool
```

The lookup tries three steps in order: `defines` (private names compared by their user name), then
`pos?`, then the nearest defined prefix. The JSON format is unchanged and there is no new facet output.
For S3: pass `(← findDeclarationRanges? n).map (·.range.pos)` as `pos?`. This is the only way to find
anonymous or derived instances, and the only reliable way when the module was highlighted by a
toolchain older than 4.8. The 0-based UTF-16 columns of the S3 anchor contract must be converted from
`range`, which uses codepoint columns.

## Tests

| Check | Result |
|---|---|
| `lake build` (repo toolchain `v4.29.0-rc7`) | Build completed successfully (55 jobs). The new `InternalTests` section `DeclSources` runs at compile time. A mutation check (wrong expected owner) made the build fail as it should |
| `lake query SubVerso:orphanMods` | empty |
| no `import Lean`, copyright headers | OK (new `src/` file has the `Copyright (c) 2026 Lean FRO LLC` header, author Eric Vergo) |
| `lake exe subverso-tests` (full) | **fails at its first step on this Mac, not because of S1**: the demo projects pinned to Lean 4.3.0, 4.8.0 and 4.10.0 build `subverso-extract-mod`, and dyld on macOS 26.6 refuses those binaries ("__DATA_CONST segment missing SG_READ_ONLY flag", exit 134). subverso's own CI pins macOS runners to macOS 15 for this reason |
| harness = `subverso-tests` with only those demo sections removed, on `v4.29.0-rc7` | exit 0: alts OK, async aux names OK, **Declaration sources OK** (new end-to-end check through the real extractor and the JSON round trip, `small-tests/Small/Decls.lean`) |
| same harness on `v4.35.0` (full `lake build` + tests) | exit 0, same three OKs |
| demodulized (`demodulize.py src`) `lake build SubVerso InternalTests Tests` on `v4.8.0` | Build completed successfully |
| same on `v4.3.0` | OK, no errors, only pre-existing warnings. Before 4.8 the highlighter leaves many definition sites in namespaces and sections unmarked, so the name-only expectations are gated to Lean ≥ 4.8 in both test files. The position lookups run on every version |

CI toolchains 4.0–4.2, 4.4–4.7 and 4.9–4.34 were not run locally (not installed). Logs:
`/tmp/s1-logs/`.

## Measurements (M2 Ultra; the O1 slot was running GUI tests at the same time)

| Module | Highlight (`lake build +M:highlighted`, 3 runs) | JSON | Load (read + parse + `fromJson?`) | `findDecl?` direct | `findDecl?` via prefix |
|---|---|---|---|---|---|
| Noperthedron `Cayley.Soundness.KGapSound` (780 lines, 86 items, 63 names; `/tmp/noper5`) | 15.8 / 15.4 / 15.5 s (no-op 2.5 s) | 5.6 MB | 711 ms | 22 µs | 64 µs |
| Rokicki `RokickiConstant.PartialSums` (largest, 289 lines, 29 items; `/tmp/rok5` after R0) | 8.0 / 7.1 / 6.9 s (no-op 2.4 s) | 1.4 MB | 108 ms | 7 µs | 19 µs |

Lookups were run interpreted (`lake env lean --run`, script
`/private/tmp/claude-501/-Users-eric-Github-IDEIL/1b450261-e415-4fa5-af49-8e03106044a4/scratchpad/DeclBench.lean`).
A lookup costs microseconds, while loading the module JSON costs 0.1–0.7 s, so no `<mod>.decls.json`
index was added. Consumers should load each module once and do all of its lookups against it.

## Downstream

`/tmp/noper5`: `lake update VersoBlueprint verso subverso` (22 s, subverso now `7202fb6` @ `sbs`), then
`lake exe vbp build --output _out/site` (exit 0, 57 s, 22 entries).

## Open notes

- Copyright header of the new file: `Lean FRO LLC` as the holder (repo convention, as WP5-forks says for
  verso-blueprint) with Eric as author. Eric should confirm before the upstream PR.
- Upstream PR (S4): title `feat: look up a declaration's highlighted source by name`. The macOS-26 dyld
  problem is the reason the full suite was not run locally; CI (Linux) will run it.
