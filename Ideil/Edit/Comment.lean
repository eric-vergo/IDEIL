/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Core.Text

/-!
# Line comments

`toggleComment` works on the lines `lo..hi`. The comment prefix is `--` in Lean and `#` in TOML,
YAML, shell and Python (`Lang.commentPrefix`).

* If each line that is not blank starts with the comment prefix after its indent, the function
  removes `-- ` (or `--`).
* If not, it inserts `-- ` at the minimum indent of the lines that are not blank. It does not change
  blank lines, unless all of the lines are blank.

The function does not change files that have no line comments (JSON, Markdown, plain text).
`Ideil.UI.RunEdit.handle` tells the user this.
-/

namespace Ideil.Edit.Comment
open Ideil.Core

open Ideil.Core.Text (leadingSpaces)

private def isBlank (l : String) : Bool := l.all (· == ' ')

/-- True if the line `l` starts with the comment prefix `pfx` (`--`, `#`: `Lang.commentPrefix`)
after its indent. -/
def isCommented (l : String) (pfx : String := "--") : Bool :=
  (l.toList.drop (leadingSpaces l)).take pfx.length == pfx.toList

/-- Toggles `pfx ` (the line comment of the file, `--` for Lean) on lines `lo..hi` (clamped). The
result is the buffer (with the cursor mapped) and the map that moves each other position (the
selection anchor) with the text. -/
def toggleComment (b : Buffer) (lo hi : Nat) (pfx : String := "--") : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let idx := (List.range (hi + 1 - lo)).map (· + lo)
  let nonBlank := idx.filter fun i => !isBlank (b.getLine i)
  let targets := if nonBlank.isEmpty then idx else nonBlank
  let strip := !nonBlank.isEmpty && nonBlank.all fun i => isCommented (b.getLine i) pfx
  let minInd := (targets.map fun i => leadingSpaces (b.getLine i)).foldl min
    (leadingSpaces (b.getLine (targets.headD lo)))
  -- per line: (column of the change, codepoints removed (true) or inserted, count)
  let change (i : Nat) : Option (Nat × Bool × Nat) :=
    if !targets.contains i then none else
    let l := b.getLine i
    if strip then
      let c := leadingSpaces l
      let n :=
        if (l.toList.drop c).take (pfx.length + 1) == pfx.toList ++ [' '] then pfx.length + 1
        else pfx.length
      some (c, true, n)
    else some (minInd, false, pfx.length + 1)
  let lines := idx.foldl (fun (ls : Array String) i =>
    match change i with
    | none => ls
    | some (c, del, n) =>
      let cs := (ls[i]!).toList
      let l := if del then String.ofList (cs.take c ++ cs.drop (c + n))
        else String.ofList (cs.take c ++ (pfx ++ " ").toList ++ cs.drop c)
      ls.set! i l) b.lines
  let mv (p : Pos) : Pos :=
    match change p.line with
    | none => p
    | some (c, del, n) =>
      if p.col < c then p
      else if del then { p with col := max c (p.col - n) }
      else { p with col := p.col + n }
  (({ b with lines }).setCursor (mv b.cur), mv)

end Ideil.Edit.Comment
