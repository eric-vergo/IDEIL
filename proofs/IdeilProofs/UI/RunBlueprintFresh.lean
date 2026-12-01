/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunBlueprintFresh

/-!
# The script string escaper

These are properties of `Ideil.UI.RunBlueprintFresh.jsStr`. This function writes a JavaScript
string literal for the scripts that IDEiL runs in a blueprint page (the freshness banner). For each
text, the literal has these properties:

* It holds no line break and no `<`. Thus it cannot close the line or a `<script>` element.
* It stops exactly at its last character. Thus the text cannot stop the string early and continue
  as code.
* JavaScript reads its value back as the text.

`jsLit` reads the body of a literal by the rules of ECMAScript, for the escapes that `jsStr` writes
(`\"`, `\\`, `\n`, `\r`, `<`). It refuses all other escapes and an unescaped line break.

## Main statements

* `IdeilProofs.UI.RunBlueprintFresh.jsStr_reads_back`: the body of the literal is read as the
  text, and the read stops at the last character of the literal.
* `IdeilProofs.UI.RunBlueprintFresh.jsStr_no_break`: the literal holds no CR, LF or `<`.
-/

namespace IdeilProofs.UI.RunBlueprintFresh

open Ideil.UI.RunBlueprintFresh

/-- The body of a JavaScript string literal after its opening `"`, read as JavaScript reads it. The
result is the value up to the closing unescaped `"` and what follows that quote. It is `none` for an
unescaped line break, an escape other than `\"`, `\\`, `\n`, `\r` and `<`, or no closing quote. -/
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

/-- What `jsStr` writes for one character. -/
private def esc (c : Char) : List Char :=
  match c with
  | '"' => ['\\', '"'] | '\\' => ['\\', '\\'] | '\n' => ['\\', 'n'] | '\r' => ['\\', 'r']
  | '<' => ['\\', 'u', '0', '0', '3', 'c']
  | c => [c]

/-- One step of `jsStr`'s loop. -/
private def step (r : String) (c : Char) : String :=
  match c with
  | '"' => r ++ "\\\"" | '\\' => r ++ "\\\\" | '\n' => r ++ "\\n" | '\r' => r ++ "\\r"
  | '<' => r ++ "\\u003c"
  | c => r.push c

/-- `jsStr` is a fold of `step`. -/
private theorem jsStr_eq (s : String) : jsStr s = s.toList.foldl step "\"" ++ "\"" := by
  unfold jsStr
  simp only [List.forIn_pure_yield_eq_foldl, bind_pure_comp, map_pure, Id.run_pure,
    String.append_left_inj]
  rfl

/-- The fold writes `esc` of every character. -/
private theorem foldl_step (l : List Char) (acc : String) :
    (l.foldl step acc).toList = acc.toList ++ l.flatMap esc := by
  induction l generalizing acc with
  | nil => simp
  | cons c l ih =>
    rw [List.foldl_cons, ih]
    simp only [List.flatMap_cons, ← List.append_assoc]
    congr 1
    unfold step esc
    split <;> simp

/-- Reading an escaped character gives the character. -/
private theorem jsLit_esc (c : Char) (r : List Char) :
    jsLit (esc c ++ r) = (jsLit r).map fun (v, t) => (c :: v, t) := by
  unfold esc
  split
  · rfl
  · rfl
  · rfl
  · rfl
  · rfl
  · rename_i h1 h2 h3 h4 h5
    simp only [List.singleton_append]
    rw [jsLit.eq_def]
    split <;> simp_all

/-- Reading the escaped text and the closing quote gives the text. -/
private theorem jsLit_body (l : List Char) : jsLit (l.flatMap esc ++ ['"']) = some (l, []) := by
  induction l with
  | nil => rfl
  | cons c l ih => simp [List.append_assoc, jsLit_esc, ih]

/-- No character is written as a line break or `<`. -/
private theorem esc_safe (c : Char) : '\r' ∉ esc c ∧ '\n' ∉ esc c ∧ '<' ∉ esc c := by
  unfold esc
  split <;> simp_all [eq_comm]

/-- `jsStr s` is `"` followed by a body that JavaScript reads as exactly `s`. The last character
of the literal closes it. Thus no part of `s` can stop the string early. -/
theorem jsStr_reads_back (s : String) :
    ∃ body, (jsStr s).toList = '"' :: body ∧ jsLit body = some (s.toList, []) := by
  refine ⟨s.toList.flatMap esc ++ ['"'], ?_, jsLit_body _⟩
  rw [jsStr_eq, String.toList_append, foldl_step]
  simp

/-- `jsStr s` holds no carriage return, no line feed and no `<`. -/
theorem jsStr_no_break (s : String) :
    '\r' ∉ (jsStr s).toList ∧ '\n' ∉ (jsStr s).toList ∧ '<' ∉ (jsStr s).toList := by
  rw [jsStr_eq, String.toList_append, foldl_step]
  simp only [List.mem_append, List.mem_flatMap, not_or, not_exists, not_and]
  refine ⟨⟨⟨by decide, fun c _ => (esc_safe c).1⟩, by decide⟩,
    ⟨⟨by decide, fun c _ => (esc_safe c).2.1⟩, by decide⟩,
    ⟨⟨by decide, fun c _ => (esc_safe c).2.2⟩, by decide⟩⟩

-- A text that would close the string and the script element is written escaped (evaluated).
#guard jsStr "a\"</script>\n" == "\"a\\\"\\u003c/script>\\n\""

end IdeilProofs.UI.RunBlueprintFresh
