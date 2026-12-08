/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake

/-!
# Build of the proofs

The Lake package of the theorems about IDEiL's own code. It requires IDEiL by path and proves
properties of the definitions the app runs, imported unchanged; nothing in IDEiL imports it, so
the app's build gains no dependency from it. `bash scripts/proofs-check.sh` builds it and checks
it (the `proofs` stage of `scripts/qa.sh`).

The package reads its dependencies (LeAnTeX, PILean) from the root's `.lake/packages`
(`packagesDir`), the folders the app is built from, so the check reads the same dependency
sources and build outputs that the app links.

## Targets

* `IdeilProofs` (library, the default target): every module under `IdeilProofs/`, found by a glob,
  so a new file of theorems is built without being listed anywhere.
* `ideil-proofs-check`: the axiom and docstring check over those modules, and the generator of
  the manual's chapter "Proved properties" (`ProofsCheck.lean`, with its digests and closed lists
  in `ProofsCheck/`, the library `ProofsCheckParts`). It imports only Lean's own modules, so its
  build runs no code of IDEiL's modules.
* `ProofsPlanted` (library, built by the self-test only): the planted faults under
  `tests/fixtures/proofs/` that the check must refuse.
-/

open Lake DSL

package «ideil-proofs» where
  packagesDir := "../.lake/packages"
  leanOptions := #[⟨`autoImplicit, false⟩, ⟨`relaxedAutoImplicit, false⟩]

require ideil from ".."

/-- The theorems: every module under `IdeilProofs/`. -/
@[default_target]
lean_lib IdeilProofs where
  roots := #[]
  globs := #[.submodules `IdeilProofs]
  leanOptions := #[⟨`linter.missingDocs, true⟩]

/-- The check's own modules (`ProofsCheck/`): the digests and the closed lists. -/
lean_lib ProofsCheckParts where
  roots := #[]
  globs := #[.submodules `ProofsCheck]

/-- The check and the chapter's generator. -/
lean_exe «ideil-proofs-check» where
  root := `ProofsCheck
  supportInterpreter := true

/-- The self-test's planted faults (a `sorry`, an axiom, `native_decide`, a missing docstring). -/
lean_lib ProofsPlanted where
  srcDir := "../tests/fixtures/proofs"
  roots := #[]
  globs := #[.submodules `ProofsPlanted]
