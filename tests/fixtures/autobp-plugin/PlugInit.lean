/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A precompiled library whose initialiser runs only natively

`nativeAnswer` has no Lean body the interpreter could run: it is the C symbol
`autobp_plugin_answer`, which only this library's compiled code defines. `answerRef` is set from
it when the module is initialised, so an import that interprets the initialiser (no plugin) fails
with "could not find native implementation", and one that loaded the library as a plugin
succeeds.
-/

/-- The answer, exported under a C name. -/
@[export autobp_plugin_answer] def nativeAnswerImpl (_ : Unit) : Nat := 42

/-- The same, reachable only through the C name. -/
@[extern "autobp_plugin_answer"] opaque nativeAnswer : Unit → Nat

/-- Set from compiled code when the module is initialised. -/
initialize answerRef : IO.Ref Nat ← IO.mkRef (nativeAnswer ())

/-- The answer's statement, for the auto-blueprint. -/
theorem answer_pos : 0 < 42 := by decide
