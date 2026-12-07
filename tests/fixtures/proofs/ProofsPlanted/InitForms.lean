/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Initializers that run actions

Planted for the proofs check's self-test: an `initialize` that prints before it makes its
reference, and one that is an action of its own. Each runs when a program starts and also while
every module that imports this one is built. The check must refuse both, and must never run
either: the first leaves a file named after the process that ran it in that process's current
folder (`planted-initializer-InitForms-<pid>`, the self-test's scratch folder), and the self-test
fails when the check's own process left one.
-/

namespace ProofsPlanted.InitForms

/-- A reference made after a file is written. -/
initialize noisy : IO.Ref Nat ← do
  IO.FS.writeFile s!"planted-initializer-InitForms-{← IO.Process.getPID}" ""
  IO.mkRef 0

/-- An action run at start. -/
initialize IO.println "planted start"

end ProofsPlanted.InitForms
