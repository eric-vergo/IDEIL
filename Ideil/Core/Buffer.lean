/-!
# Text buffer

A buffer is an array of lines (never empty) plus a cursor. Columns count
Unicode scalar values (codepoints), not bytes. All operations are total: a
cursor out of range is clamped before use.
-/

namespace Ideil.Core

/-- A position in a buffer: 0-based line and 0-based codepoint column. -/
structure Pos where
  line : Nat
  col : Nat
deriving Repr, BEq, DecidableEq, Inhabited

instance : Ord Pos where
  compare a b := match compare a.line b.line with
    | .eq => compare a.col b.col
    | o => o

instance : LT Pos := ltOfOrd
instance : LE Pos := leOfOrd

structure Buffer where
  /-- Lines without their terminating newline. Invariant: `lines.size ≥ 1`. -/
  lines : Array String := #[""]
  cursor : Pos := ⟨0, 0⟩
  /-- Column the cursor tries to return to on vertical movement. -/
  goalCol : Nat := 0
deriving Repr, Inhabited

namespace Buffer

/-- Number of codepoints in `s`. -/
@[inline] def lineLen (s : String) : Nat := s.length

def lineCount (b : Buffer) : Nat := b.lines.size

def getLine (b : Buffer) (i : Nat) : String := b.lines.getD i ""

/-- Build a buffer from lines; an empty array becomes one empty line. -/
def ofLines (ls : Array String) : Buffer :=
  { lines := if ls.isEmpty then #[""] else ls }

/-- Split text on `\n`. `"a\nb"` gives two lines; `"a\n"` gives `["a", ""]`. -/
def ofString (s : String) : Buffer :=
  ofLines (s.splitOn "\n").toArray

/-- Join lines with `\n` (inverse of `ofString`). -/
def toString (b : Buffer) : String :=
  "\n".intercalate b.lines.toList

/-- Clamp a position into the buffer. -/
def clamp (b : Buffer) (p : Pos) : Pos :=
  let line := min p.line (b.lineCount - 1)
  ⟨line, min p.col (lineLen (b.getLine line))⟩

/-- Set the cursor (clamped) and reset the goal column. -/
def setCursor (b : Buffer) (p : Pos) : Buffer :=
  let p := b.clamp p
  { b with cursor := p, goalCol := p.col }

/-- Set the cursor line, keeping the goal column. -/
private def setLineKeepGoal (b : Buffer) (line : Nat) : Buffer :=
  let line := min line (b.lineCount - 1)
  { b with cursor := ⟨line, min b.goalCol (lineLen (b.getLine line))⟩ }

def cur (b : Buffer) : Pos := b.clamp b.cursor

/-! ## Movement -/

def moveLeft (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col > 0 then b.setCursor ⟨p.line, p.col - 1⟩
  else if p.line > 0 then b.setCursor ⟨p.line - 1, lineLen (b.getLine (p.line - 1))⟩
  else b.setCursor p

def moveRight (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col < lineLen (b.getLine p.line) then b.setCursor ⟨p.line, p.col + 1⟩
  else if p.line + 1 < b.lineCount then b.setCursor ⟨p.line + 1, 0⟩
  else b.setCursor p

def moveUp (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line - n)

def moveDown (b : Buffer) (n : Nat := 1) : Buffer :=
  b.setLineKeepGoal (b.cur.line + n)

def moveHome (b : Buffer) : Buffer := b.setCursor ⟨b.cur.line, 0⟩

def moveEnd (b : Buffer) : Buffer :=
  b.setCursor ⟨b.cur.line, lineLen (b.getLine b.cur.line)⟩

def pageUp (b : Buffer) (page : Nat) : Buffer := b.moveUp (max page 1)

def pageDown (b : Buffer) (page : Nat) : Buffer := b.moveDown (max page 1)

def moveDocStart (b : Buffer) : Buffer := b.setCursor ⟨0, 0⟩

def moveDocEnd (b : Buffer) : Buffer :=
  let l := b.lineCount - 1
  b.setCursor ⟨l, lineLen (b.getLine l)⟩

/-! ## Editing -/

private def splitAt (s : String) (col : Nat) : String × String :=
  let cs := s.toList
  (String.ofList (cs.take col), String.ofList (cs.drop col))

/-- Insert a string that contains no newline at the cursor. -/
def insertInline (b : Buffer) (t : String) : Buffer :=
  let p := b.cur
  let (l, r) := splitAt (b.getLine p.line) p.col
  let b := { b with lines := b.lines.set! p.line (l ++ t ++ r) }
  b.setCursor ⟨p.line, p.col + lineLen t⟩

def insertChar (b : Buffer) (c : Char) : Buffer :=
  b.insertInline (String.singleton c)

def insertNewline (b : Buffer) : Buffer :=
  let p := b.cur
  let (l, r) := splitAt (b.getLine p.line) p.col
  let before := b.lines.extract 0 p.line
  let after := b.lines.extract (p.line + 1) b.lines.size
  let b := { b with lines := before ++ #[l, r] ++ after }
  b.setCursor ⟨p.line + 1, 0⟩

/-- Insert arbitrary text (may contain `\n`). -/
def insertText (b : Buffer) (t : String) : Buffer :=
  match t.splitOn "\n" with
  | [] => b
  | first :: rest => rest.foldl (fun b s => (b.insertNewline).insertInline s) (b.insertInline first)

/-- Delete the character before the cursor, joining lines at column 0. -/
def backspace (b : Buffer) : Buffer :=
  let p := b.cur
  if p.col > 0 then
    let cs := (b.getLine p.line).toList
    let s := String.ofList (cs.take (p.col - 1) ++ cs.drop p.col)
    ({ b with lines := b.lines.set! p.line s }).setCursor ⟨p.line, p.col - 1⟩
  else if p.line > 0 then
    let prev := b.getLine (p.line - 1)
    let joined := prev ++ b.getLine p.line
    let before := b.lines.extract 0 (p.line - 1)
    let after := b.lines.extract (p.line + 1) b.lines.size
    ({ b with lines := before ++ #[joined] ++ after }).setCursor ⟨p.line - 1, lineLen prev⟩
  else b.setCursor p

/-- Delete the character under the cursor, joining with the next line at EOL. -/
def delete (b : Buffer) : Buffer :=
  let p := b.cur
  let line := b.getLine p.line
  if p.col < lineLen line then
    let cs := line.toList
    let s := String.ofList (cs.take p.col ++ cs.drop (p.col + 1))
    ({ b with lines := b.lines.set! p.line s }).setCursor p
  else if p.line + 1 < b.lineCount then
    let joined := line ++ b.getLine (p.line + 1)
    let before := b.lines.extract 0 p.line
    let after := b.lines.extract (p.line + 2) b.lines.size
    ({ b with lines := before ++ #[joined] ++ after }).setCursor p
  else b.setCursor p

end Buffer

end Ideil.Core
