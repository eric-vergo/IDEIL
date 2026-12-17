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
  /-- A line feed. -/
  | lf
  /-- A carriage return followed by a line feed. -/
  | crlf
  /-- A lone carriage return. -/
  | cr
deriving Repr, DecidableEq, Inhabited

/-- The file text of one line end. -/
def Separator.text : Separator → String
  | .lf => "\n"
  | .crlf => "\r\n"
  | .cr => "\r"

/-- All physical line ends in file order. A uniform sequence takes constant space. -/
inductive Separators where
  /-- A run of identical boundaries. -/
  | uniform (kind : Separator) (count : Nat)
  /-- One tag per boundary, in file order. -/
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

/-- Replaces `count` boundaries from `start` by `ins`. Cuts clip to the sequence.
Use the layout operations to check visible line coordinates. -/
def splice (s : Separators) (start count : Nat) (ins : Separators) : Separators :=
  if count = 0 ∧ ins.size = 0 then s
  else ((s.slice 0 start).append ins).append (s.slice (start + count) s.size)

/-- The replacement to apply at the same start, over the inserted boundaries, to undo a cut. -/
def removed (s : Separators) (start count : Nat) : Separators :=
  s.slice start (start + count)

end Separators

/-- Physical file state, independent of line contents and of the saved baseline. -/
structure Endings where
  /-- The boundaries in file order. -/
  tags : Separators
  /-- Whether the last boundary terminates the last visible line. -/
  finalNewline : Bool
  /-- Whether Enter inserts CRLF. -/
  crlf : Bool
deriving Repr

/-- The physical half of one text edit. The coordinates refer to the input of this edit. -/
structure EndChange where
  /-- Index of the first boundary to replace. -/
  start : Nat
  /-- Number of boundaries to remove. -/
  count : Nat
  /-- The replacement boundaries. -/
  ins : Separators
  /-- The resulting final newline flag. -/
  finalNewline : Bool
  /-- The resulting insertion preference. -/
  crlf : Bool
deriving Repr

/-- Applies one cut and returns its inverse. Both states must have a boundary for a
hidden final newline. The removed span must fit in the input. -/
def Endings.step (x : Endings) (c : EndChange) : Option (Endings × EndChange) :=
  if x.finalNewline.toNat ≤ x.tags.size ∧ c.start + c.count ≤ x.tags.size ∧
      c.finalNewline.toNat ≤ x.tags.size - c.count + c.ins.size then
    let y : Endings := ⟨x.tags.splice c.start c.count c.ins, c.finalNewline, c.crlf⟩
    let undo : EndChange :=
      ⟨c.start, c.ins.size, x.tags.removed c.start c.count, x.finalNewline, x.crlf⟩
    some (y, undo)
  else none

/-- Applies each change in order. The returned changes undo them in reverse order.
A cut outside the current boundaries or a missing final boundary rejects the transaction.
The caller checks the visible line count against the paired text edit. -/
def Endings.run (x : Endings) (changes : List EndChange) :
    Option (Endings × List EndChange) :=
  if x.finalNewline.toNat ≤ x.tags.size then
    changes.foldlM (fun (y, back) c =>
      (y.step c).map fun (z, undo) => (z, undo :: back)) (x, [])
  else none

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

/-- Concatenates lines and their boundaries onto `acc`. Only a final unterminated line can
lack a boundary in a valid input. -/
def Separators.render (acc : String) : List String → List Separator → String
  | [], _ => acc
  | l :: ls, e :: es => render (acc ++ l ++ e.text) ls es
  | l :: _, [] => acc ++ l

end Ideil.Core
