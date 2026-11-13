/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunBlueprintFresh

/-!
# The script string escaper

Properties of `Ideil.UI.RunBlueprintFresh.jsStr`, which writes a JavaScript string literal for the
scripts IDEiL runs in a blueprint page (the freshness banner): whatever the text, the literal
holds no line break and no `<` (so it can close neither the line nor a `<script>` element), it
ends exactly at its last character (so the text cannot end the string early and continue as
code), and JavaScript reads its value back as the text.

`jsLit` is the reading of a literal's body by ECMAScript's rules, for the escapes `jsStr` writes
(`\"`, `\\`, `\n`, `\r`, `<`); it refuses any other escape and an unescaped line break.

## Main statements

* `IdeilProofs.UI.RunBlueprintFresh.jsStr_reads_back`: the literal's body is read as the text,
  ending at the literal's last character.
* `IdeilProofs.UI.RunBlueprintFresh.jsStr_no_break`: the literal holds no CR, LF or `<`.
-/

namespace IdeilProofs.UI.RunBlueprintFresh

open Ideil.UI.RunBlueprintFresh

/-- The body of a JavaScript string literal after its opening `"`, read as JavaScript reads it:
the value up to the closing unescaped `"` and what follows that quote; `none` for an unescaped
line break, an escape other than `\"`, `\\`, `\n`, `\r` and `<`, or no closing quote. -/
def jsLit : List Char → Option (List Char × List Char)
  | [] => none
  | '"' :: r => some ([], r)
  | '\\' :: '"' :: r => (jsLit r).map fun (v, t) => ('"' :: v, t)
  | '\\' :: '\\' :: r => (jsLit r).map fun (v, t) => ('\\' :: v, t)
  | '\\' :: 'n' :: r => (jsLit r).map fun (v, t) => ('\n' :: v, t)
  | '\\' :: 'r' :: r => (jsLit r).map fun (v, t) => ('\r' :: v, t)
  | '\\' :: 'u' :: '0' :: '0' :: '3' :: 'c' :: r => (jsLit r).map fun (v, t) => ('<' :: v, t)
  | '\\' :: _ => none
  | '\n' :: _ => none
  | '\r' :: _ => none
  | c :: r => (jsLit r).map fun (v, t) => (c :: v, t)

/-- `jsStr s` is `"` followed by a body that JavaScript reads as exactly `s`, closed by the
literal's last character: nothing of `s` can end the string early. -/
theorem jsStr_reads_back (s : String) :
    ∃ body, (jsStr s).toList = '"' :: body ∧ jsLit body = some (s.toList, []) := by
  sorry

/-- `jsStr s` holds no carriage return, no line feed and no `<`. -/
theorem jsStr_no_break (s : String) :
    '\r' ∉ (jsStr s).toList ∧ '\n' ∉ (jsStr s).toList ∧ '<' ∉ (jsStr s).toList := by
  sorry

end IdeilProofs.UI.RunBlueprintFresh
