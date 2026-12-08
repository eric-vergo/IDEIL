/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# Running the initializers of imported modules

A test that imports Lean modules with their environment extensions loaded (the instance
attribute's state is one of them) must first allow their initializers to run, which only unsafe
code can do. This module holds that one unsafe call, so the suites that need it hold no unsafe
code of their own: the clock rule refuses unsafe code in a file that names a measured time
(`scripts/retry_rule.py`, `scripts/native-allow.txt`).
-/

namespace LeanTests

/-- `enableInitializersExecution`, which importing with the extensions loaded needs (the
instance attribute's state is one of them); unsafe because an initializer can run anything. -/
unsafe def enableInitsUnsafe : IO Unit := Lean.enableInitializersExecution

@[implemented_by enableInitsUnsafe, inherit_doc enableInitsUnsafe]
opaque enableInits : IO Unit

end LeanTests
