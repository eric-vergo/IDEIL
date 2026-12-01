/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile

/-!
# Theme names in theme files

These are properties of `Ideil.Project.ThemeFile.cleanName`, the theme name that the recipe of a
theme file keeps. A theme file is shared input. Menus show the name, and IDEiL writes it back into
`#@` lines. Thus the name never holds a control character, a line or paragraph separator, or a
bidirectional or invisible character. It is at most `maxName` characters long.

## Main statements

* `IdeilProofs.Project.ThemeFile.cleanName_no_hostile`: a cleaned name holds no `hostileChar`.
* `IdeilProofs.Project.ThemeFile.cleanName_length_le`: a cleaned name is at most `maxName`
  characters.
-/

namespace IdeilProofs.Project.ThemeFile

open Ideil.Project.ThemeFile

/-- A trimmed string is a piece of the string. -/
private theorem trim_infix (s : String) : s.trimAscii.toString.toList <:+: s.toList := by
  have h1 := String.Slice.takeWhile_append_dropWhile (pat := Char.isWhitespace) (s := s.toSlice)
  have h2 := String.Slice.dropEndWhile_append_takeEndWhile (pat := Char.isWhitespace)
    (s := s.toSlice.dropWhile Char.isWhitespace)
  refine ⟨(s.toSlice.takeWhile Char.isWhitespace).copy.toList,
    ((s.toSlice.dropWhile Char.isWhitespace).takeEndWhile Char.isWhitespace).copy.toList, ?_⟩
  have e : s.trimAscii.toString =
      ((s.toSlice.dropWhile Char.isWhitespace).dropEndWhile Char.isWhitespace).copy := rfl
  rw [e, List.append_assoc, ← String.toList_append, h2, ← String.toList_append, h1,
    String.copy_toSlice]

/-- For each input `n`, the cleaned theme name holds no `hostileChar`. -/
theorem cleanName_no_hostile (n : String) : (cleanName n).any hostileChar = false := by
  rw [String.any, String.contains_bool_eq, List.any_eq_false]
  intro c hc
  obtain ⟨a, b, hab⟩ :=
    trim_infix (String.ofList ((n.toList.filter (!hostileChar ·)).take maxName))
  have hc' :
      c ∈ (String.ofList ((n.toList.filter (!hostileChar ·)).take maxName)).toList := by
    rw [← hab]
    exact List.mem_append.2 (Or.inl (List.mem_append.2 (Or.inr hc)))
  rw [String.toList_ofList] at hc'
  have := (List.mem_filter.1 (List.mem_of_mem_take hc')).2
  simpa using this

/-- For each input `n`, the cleaned theme name is at most `maxName` characters long. -/
theorem cleanName_length_le (n : String) : (cleanName n).length ≤ maxName := by
  obtain ⟨a, b, hab⟩ :=
    trim_infix (String.ofList ((n.toList.filter (!hostileChar ·)).take maxName))
  have hl := congrArg List.length hab
  simp only [List.length_append, String.toList_ofList, List.length_take] at hl
  rw [← String.length_toList]
  simp only [cleanName]
  omega

-- The property is not vacuous: a name with a right-to-left override and a line break loses
-- both (evaluated).
#guard cleanName "  Dark\u202E\nSea " == "DarkSea"

end IdeilProofs.Project.ThemeFile
