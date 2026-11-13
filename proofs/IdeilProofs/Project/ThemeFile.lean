/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.ThemeFile

/-!
# Theme names in theme files

Properties of `Ideil.Project.ThemeFile.cleanName`, the theme name a theme file's recipe keeps: a
theme file is shared input, and the name is shown in menus and written back into `#@` lines, so it
never holds a control character, a line or paragraph separator, or a bidirectional or invisible
character, and it is at most `maxName` characters long.

## Main statements

* `IdeilProofs.Project.ThemeFile.cleanName_no_hostile`: a cleaned name holds no `hostileChar`.
* `IdeilProofs.Project.ThemeFile.cleanName_length`: a cleaned name is at most `maxName`
  characters.
-/

namespace IdeilProofs.Project.ThemeFile

open Ideil.Project.ThemeFile

/-- A cleaned theme name holds no `hostileChar`, whatever the file said. -/
theorem cleanName_no_hostile (n : String) : (cleanName n).any hostileChar = false := by
  sorry

/-- A cleaned theme name is at most `maxName` characters long. -/
theorem cleanName_length (n : String) : (cleanName n).length ≤ maxName := by
  sorry

end IdeilProofs.Project.ThemeFile
