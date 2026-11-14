/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.JsonDepth
import Lean.Data.Json.Parser

/-!
# JSON read from a project

`parse`: Lean's JSON parser behind IDEiL's own nesting cap (`Ideil.Core.JsonDepth`), for every
JSON text read from a project or its build products. A text nested deeper than
`JsonDepth.maxDepth` is refused before the parser runs, with `JsonDepth.refusal` as the error.
-/

namespace Ideil.Project.JsonCap

open Lean

/-- `Json.parse text` when `text` nests at most `Core.JsonDepth.maxDepth` deep; else the error
`Core.JsonDepth.refusal`, without parsing. -/
def parse (text : String) : Except String Json :=
  if Ideil.Core.JsonDepth.textWithin text then Json.parse text
  else .error Ideil.Core.JsonDepth.refusal

/-- `parse` of the UTF-8 bytes `b`: the depth is judged on the bytes, then they are decoded; an
error when they nest too deep or are not UTF-8. -/
def parseBytes (b : ByteArray) : Except String Json :=
  if !Ideil.Core.JsonDepth.depthWithin b then .error Ideil.Core.JsonDepth.refusal else
  match String.fromUTF8? b with
  | some t => Json.parse t
  | none => .error "it is not UTF-8 text"

end Ideil.Project.JsonCap
