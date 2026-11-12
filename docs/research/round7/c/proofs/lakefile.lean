-- Proof spike of agent C (round 7): theorems about IDEiL's own definitions, in a separate package
-- that requires the app (the app gains no dependency). Not product code.
import Lake
open Lake DSL

package «ideil-proofs»

require ideil from "../../../../.."

@[default_target]
lean_lib IdeilProofs where
  roots := #[`IdeilProofs]
