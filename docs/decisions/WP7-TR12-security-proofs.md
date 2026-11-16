# The security proof tranche

> Later: some reasons below no longer hold (functions that are now terminating definitions, theorems
> restated about what the product calls). `docs/decisions/WP7-FX-PF-proofs-gate.md` and the status file
> `docs/status/WP7-FX-PF.md` (its table of every theorem and its call site) have the current state.


Context: `docs/PLAN-7.md` TR12; the owner's decision 57 (the three standard axioms only);
`docs/research/round7/PROVABLE-PROPERTIES.md`; `docs/research/round7/SECURITY.md`. The tranche
proves properties of the security-relevant definitions the app runs, unchanged, in
`proofs/IdeilProofs/`, one file per IDEiL module.

## Choices

### Statements about code that runs in `IO`

| Option | For | Against |
|---|---|---|
| leave every `IO` definition unproved | statements stay about pure functions | the walk's link rule (FX5) and the own-source containment are exactly the security rules, and they live in `IO` |
| restate the `IO` code over a capability record (as `Serve.respond` takes `FS`) | the cleanest statements | changes product code; outside this package |
| **state facts about the `IO` definition itself, for whatever its system calls return** (`walkEntry r p w = .ok (some true) w' → ∃ st w₁, lstat p w = .ok st w₁ ∧ st.kind = .dir`) | about the definition the app runs; no product change | the statement names worlds; the system calls are trusted, not modelled |

Taken: the third, for `Tree.walkEntry` and `OwnSource.resolve` (both short, no loops). A private
`runIO` in each proof file states the bind, `pure`, `tryCatch` and map rules once (`IO` is
`EST`, a function on worlds, which `simp` will not rewrite directly). Loops over listings in `IO`
(`BlueprintAnchors.resolveSource`, `SharedRuntime.verify`, `Git.localFilters`) stay unproved.

### The server's file system

`respond_reads_inside` runs `respond` over `traceFS`, a model whose link resolution, kinds and
contents are arbitrary functions and whose reads are logged in the state; the theorem says every
logged read is `inside` one of the roots the site serves (`servedRoots`: its root, or each mounted
site's root since several sites can share one token). Which mount a path reads from is not
stated. A disk that changes between the check and the read (a link swapped in) is not modelled;
the docstrings say so.

### The open limit

`admit_opens_bounded` is an invariant of the record (`Bounded`: at most `openLimit` opens counted
at every time), kept by `admit` and `press` from the empty record. The history version ("no
window of the clock holds more than three allowed opens") follows only with a clock that never
goes back; the docstring says where the theorem stops instead of assuming a monotone clock.

### `Library.actions_get_only`

The theorem beside the definition (LB3) is mirrored in `IdeilProofs.UI.Library`, not moved: moving
it changes product code for no behaviour, and the mirror puts it under the axiom check and in the
chapter. The product copy can go when that module is next edited.

### Lemmas Lean makes under reserved names

Proofs that use a function's `induct` principle or a `simp` under some core definitions make Lean
add lemmas (`f.induct`, `g.congr_simp`) to the proof's module. The check counted them as written
theorems and asked for docstrings. It now leaves out every name `isReservedName` accepts; their
axioms are still checked (`docs/qa/BUGS.md` QA10-TR12-01; self-test fixture `Generated.lean`).

### Non-vacuity

Each main statement has beside it either a proved `example` (`decide`, `simp`, `rfl`) or, where
the kernel cannot reduce the definition (`String.splitOn`, `trimAscii`, `percentDecode`, string
search), a `#guard` that evaluates it, showing that its hypotheses can be met and that it does
not hold because a helper is constant. The `IO` statements rely on the tests that exercise the
same code (`LeanTests/SymlinkOperations.lean`, `LeanTests/OwnSourceLinks.lean`).

## Not proved, and why

| Property | Why not |
|---|---|
| `WebLocation.shown` / `decodePart` shows no control or direction-changing character (FX1) | its scanner is a `while` loop (`Loop.forIn` is `partial`); a structural rewrite would make it provable |
| `Url.percentDecode ∘ encodeSegment = some` | `percentDecode` is a `while` loop |
| `Rt.IO.removeAll` never follows a link (FX5's permanent delete) | `partial def` in `IO`; needs fuel or a measure on a file-system model |
| `Trust.canonical` (TR8), `BlueprintAnchors.within`, `resolveSource` | `IO` with loops over the path's ancestors or directory listings |
| every subprocess start is decided by `allowed` (TR6's chokepoint) | a property of the `IO` code that calls it, not of a definition |
| every jump and open of a web tab goes through `WebGate.admit` (TR3) | the run loop, not a definition |
| the engine worker's library check (EN9: `SharedRuntime.verify`) | `IO` with a loop and early returns; `judgeSizes` alone says nothing about hashes |
| a leanblueprint folder is never built (BP7) | detection and dispatch run in `IO` |
| the terminal's colour answers are never typed (TH16) | the input decoder's OSC arm, a large state machine; only the parser's bounds are proved |
| recovery copies owner-only and never written through a link (TR4, TR15) | `IO` (`Rt.IO.writePrivate`, `privateDir`) |
| the shared `/tmp` is never the per-user temporary folder (TR4b) | `userTempDir` is C (`confstr`) |
| the glob's cost as a number of steps | stated as the state's size per character (`globStep_length`); a step-count model of the compiled loop is not |

## Defaults taken, pending the owner's review

None product-visible: the tranche changes no product code.
