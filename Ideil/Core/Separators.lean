/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), GPT-6.3 Astra (OpenAI)
-/

/-!
# Physical line ends

Boundary `i` follows line `i`. A cut from line `i` into line `j` removes boundaries in
`[i, j)`. The boundary after the surviving suffix stays with it, even at the end of the file.
-/

namespace Ideil.Core

/-- One physical line end, including a carriage return without a line feed. -/
inductive Separator where
  | lf
  | crlf
  | cr
deriving Repr, DecidableEq, Inhabited

/-- The file text of one line end. -/
def Separator.text : Separator → String
  | .lf => "\n"
  | .crlf => "\r\n"
  | .cr => "\r"

/-- All physical line ends in file order. A uniform sequence takes constant space. -/
inductive Separators where
  | uniform (kind : Separator) (count : Nat)
  | explicit (values : Array Separator)
deriving Repr, DecidableEq, Inhabited

namespace Separators

/-- The number of line ends, including the optional final one. -/
def size : Separators → Nat
  | .uniform _ n => n
  | .explicit a => a.size

/-- The physical line ends as an array. -/
def values : Separators → Array Separator
  | .uniform e n => Array.replicate n e
  | .explicit a => a

/-- Concatenates two sequences. Empty sequences keep the representation of the other side. -/
def append (a b : Separators) : Separators :=
  if a.size = 0 then b
  else if b.size = 0 then a
  else match a, b with
    | .uniform x n, .uniform y m =>
      if x = y then .uniform x (n + m)
      else .explicit (Array.replicate n x ++ Array.replicate m y)
    | l, r => .explicit (l.values ++ r.values)

/-- The boundaries in `[start, stop)`, clipped to the sequence. -/
def slice (s : Separators) (start stop : Nat) : Separators :=
  match s with
  | .uniform e n => .uniform e (min stop n - start)
  | .explicit a => .explicit (a.extract start stop)

/-- Replaces `count` boundaries from `start` by `ins`. An inline edit shares the sequence. -/
def splice (s : Separators) (start count : Nat) (ins : Separators) : Separators :=
  if count = 0 ∧ ins.size = 0 then s
  else ((s.slice 0 start).append ins).append (s.slice (start + count) s.size)

/-- The replacement to apply at the same start, over the inserted boundaries, to undo a cut. -/
def removed (s : Separators) (start count : Nat) : Separators :=
  s.slice start (start + count)

/-- Splits a line with the insertion preference. -/
def split (s : Separators) (line : Nat) (crlf : Bool) : Separators :=
  s.splice line 0 (.uniform (if crlf then .crlf else .lf) 1)

/-- Joins a line to the next one. The caller checks that the next line exists. -/
def join (s : Separators) (line : Nat) : Separators :=
  s.splice line 1 (.uniform .lf 0)

/-- Duplicates lines `[start, stop)` after themselves. At an unterminated end of file the
new connection uses the insertion preference. -/
def duplicate (s : Separators) (start stop : Nat) (crlf : Bool) : Separators :=
  if stop ≤ s.size then s.splice stop 0 (s.slice start stop)
  else (s.split s.size crlf).append (s.slice start s.size)

end Separators

end Ideil.Core

namespace Ideil.Core

/-- State of the line scanner. A final CR waits for the next character. -/
structure LineScan where
  /-- The lines with complete boundaries. -/
  lines : Array String := #[]
  /-- One boundary for each complete line. -/
  ends : Separators := .uniform .lf 0
  /-- The part of the next line before the pending CR. -/
  tail : String := ""
  /-- Whether a CR is pending. -/
  pending : Bool := false
deriving Inhabited

/-- Completes the current line. -/
def LineScan.finish (s : LineScan) (e : Separator) : LineScan :=
  { lines := s.lines.push s.tail, ends := s.ends.append (.uniform e 1) }

/-- Reads one character. Only an adjacent LF can complete a CRLF pair. -/
def LineScan.step (s : LineScan) (c : Char) : LineScan :=
  if c = '\n' then s.finish (if s.pending then .crlf else .lf)
  else
    let t := if s.pending then s.finish .cr else s
    if c = '\r' then { t with pending := true } else { t with tail := t.tail.push c }

/-- Completes all boundaries in the text. A line without a line end stays in `tail`. -/
def LineScan.read (text : String) : LineScan :=
  let s := text.foldl LineScan.step {}
  if s.pending then s.finish .cr else s

/-- Replaces the boundaries from line `start` up to line `stop` with the literal line ends in
`text`. A trailing boundary in the replacement is part of the inserted span. -/
def Separators.replace (s : Separators) (start stop : Nat) (text : String) : Separators :=
  s.splice start (stop - start) (LineScan.read text).ends

/-- Concatenates lines and their boundaries onto `acc`. Only a final unterminated line can
lack a boundary in a valid input. -/
def Separators.render (acc : String) : List String → List Separator → String
  | [], _ => acc
  | l :: ls, e :: es => render (acc ++ l ++ e.text) ls es
  | l :: _, [] => acc ++ l

end Ideil.Core
