/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# A precompiled library for the shared-runtime worker's tests

`nativeAnswer` has no Lean body the interpreter could run: it is the C symbol
`plug_native_answer`, which only this library's compiled code defines. So `#plug_mode` reports
`native 42` when the library is loaded as a plugin and its elaborator runs natively, and fails
with "could not find native implementation" when the elaborator is interpreted. `#plug_crash`
reads a string's length from a small number cast to a string, which crashes the process.
-/

open Lean Elab Command

/-- The answer, exported under a C name. -/
@[export plug_native_answer] def nativeAnswerImpl (_ : Unit) : Nat := 42

/-- The same, reachable only through the C name. -/
@[extern "plug_native_answer"] opaque nativeAnswer : Unit → Nat

/-- `#plug_mode`: `native 42` when this elaborator runs natively. -/
elab "#plug_mode" : command => logInfo m!"native {nativeAnswer ()}"

/-- `#plug_crash`: a crash of the process that runs it. -/
elab "#plug_crash" : command => do
  let s : String := unsafe unsafeCast (0 : Nat)
  logInfo m!"{s.length}"
