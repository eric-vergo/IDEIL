import Ideil.Core.Buffer

/-!
# Line comments (WP2-P2b)

`toggleComment`: over lines `lo..hi`, if every non-blank line starts with `--` after its
indent, strip `-- ` (or `--`); otherwise insert `-- ` at the minimum indent of the non-blank
lines (blank lines are left alone, unless every line is blank).
-/

namespace Ideil.Edit.Comment
open Ideil.Core

private def indentOf (l : String) : Nat := (l.toList.takeWhile (· == ' ')).length

private def isBlank (l : String) : Bool := l.all (· == ' ')

/-- The line starts with `--` after its indent. -/
def isCommented (l : String) : Bool := (l.toList.drop (indentOf l)).take 2 == ['-', '-']

/-- Toggle `-- ` on lines `lo..hi` (clamped). Returns the buffer (cursor mapped) and the map
that moves any other position (the selection anchor) along with the text. -/
def toggleComment (b : Buffer) (lo hi : Nat) : Buffer × (Pos → Pos) :=
  let hi := min hi (b.lineCount - 1)
  let lo := min lo hi
  let idx := (List.range (hi + 1 - lo)).map (· + lo)
  let nonBlank := idx.filter fun i => !isBlank (b.getLine i)
  let targets := if nonBlank.isEmpty then idx else nonBlank
  let strip := !nonBlank.isEmpty && nonBlank.all fun i => isCommented (b.getLine i)
  let minInd := (targets.map fun i => indentOf (b.getLine i)).foldl min
    (indentOf (b.getLine (targets.headD lo)))
  -- per line: (column of the change, codepoints removed (true) or inserted, count)
  let change (i : Nat) : Option (Nat × Bool × Nat) :=
    if !targets.contains i then none else
    let l := b.getLine i
    if strip then
      let c := indentOf l
      let n := if (l.toList.drop c).take 3 == ['-', '-', ' '] then 3 else 2
      some (c, true, n)
    else some (minInd, false, 3)
  let lines := idx.foldl (fun (ls : Array String) i =>
    match change i with
    | none => ls
    | some (c, del, n) =>
      let cs := (ls[i]!).toList
      let l := if del then String.ofList (cs.take c ++ cs.drop (c + n))
        else String.ofList (cs.take c ++ "-- ".toList ++ cs.drop c)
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
