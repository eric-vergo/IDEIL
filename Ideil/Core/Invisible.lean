/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex

/-!
# Bidirectional and invisible characters

The characters that make source text read differently from what the compiler reads ("Trojan
Source"): the bidirectional controls, which reorder the text around them, and the invisible
format characters, which take no room. IDEiL draws each of them as a visible one-cell marker
(`marker`, in the editor's warning colour) and lists every open file holding any in the Problems
panel, as VS Code's `editor.unicodeHighlight` and `editor.renderControlCharacters` do.

* `kind?`: the class of a character. Bidirectional (`Kind.bidi`): Unicode's `Bidi_Control` set,
  U+061C, U+200E, U+200F, U+202A–U+202E, U+2066–U+2069. Invisible (`Kind.invisible`): U+200B–U+200D,
  U+2060–U+2064, U+FEFF.
* `marker`, `markerOf`: the glyph a cell shows instead (`⇄` bidirectional, `▯` invisible); one
  cell wide everywhere (`Ideil.Term.charWidth` gives every such character one cell).
* `describe`: `U+202E RIGHT-TO-LEFT OVERRIDE`, for messages.
* `Scan`: the per-line hits of a document, brought up to date by rescanning only the lines that
  changed (the common prefix and suffix of the old and new line arrays are kept), and the summary
  the Problems row is made of (`Scan.found`).

## References

* `docs/research/round7/SECURITY.md`, finding S-10.
* N. Boucher and R. Anderson, *Trojan Source: Invisible Vulnerabilities* (2021).
* `docs/decisions/WP7-TR14-markers.md`: the marker, the set and the Problems row.
-/

namespace Ideil.Core.Invisible

/-- What a flagged character does. -/
inductive Kind where
  /-- A bidirectional control: it reorders the text that follows it. -/
  | bidi
  /-- An invisible format character: it takes no room. -/
  | invisible
deriving BEq, Repr, Inhabited

/-- The class of `c`, `none` for every other character. -/
def kind? (c : Char) : Option Kind :=
  let n := c.toNat
  if n < 0x61C then none
  else if n == 0x61C || n == 0x200E || n == 0x200F || (0x202A ≤ n && n ≤ 0x202E) ||
      (0x2066 ≤ n && n ≤ 0x2069) then some .bidi
  else if (0x200B ≤ n && n ≤ 0x200D) || (0x2060 ≤ n && n ≤ 0x2064) || n == 0xFEFF then
    some .invisible
  else none

/-- `c` is a bidirectional control or an invisible format character. -/
@[inline] def isFlagged (c : Char) : Bool := (kind? c).isSome

/-- The glyph shown for a character of kind `k`. -/
def marker : Kind → Char
  | .bidi => '⇄'
  | .invisible => '▯'

/-- The glyph a cell shows for `c`: its marker when it is flagged, else `c` itself. -/
def markerOf (c : Char) : Char :=
  match kind? c with
  | some k => marker k
  | none => c

/-- The Unicode name of a flagged character (`""` for any other). -/
def name (c : Char) : String :=
  match c.toNat with
  | 0x061C => "ARABIC LETTER MARK"
  | 0x200B => "ZERO WIDTH SPACE"
  | 0x200C => "ZERO WIDTH NON-JOINER"
  | 0x200D => "ZERO WIDTH JOINER"
  | 0x200E => "LEFT-TO-RIGHT MARK"
  | 0x200F => "RIGHT-TO-LEFT MARK"
  | 0x202A => "LEFT-TO-RIGHT EMBEDDING"
  | 0x202B => "RIGHT-TO-LEFT EMBEDDING"
  | 0x202C => "POP DIRECTIONAL FORMATTING"
  | 0x202D => "LEFT-TO-RIGHT OVERRIDE"
  | 0x202E => "RIGHT-TO-LEFT OVERRIDE"
  | 0x2060 => "WORD JOINER"
  | 0x2061 => "FUNCTION APPLICATION"
  | 0x2062 => "INVISIBLE TIMES"
  | 0x2063 => "INVISIBLE SEPARATOR"
  | 0x2064 => "INVISIBLE PLUS"
  | 0x2066 => "LEFT-TO-RIGHT ISOLATE"
  | 0x2067 => "RIGHT-TO-LEFT ISOLATE"
  | 0x2068 => "FIRST STRONG ISOLATE"
  | 0x2069 => "POP DIRECTIONAL ISOLATE"
  | 0xFEFF => "ZERO WIDTH NO-BREAK SPACE"
  | _ => ""

/-- `U+XXXX` (at least four upper-case digits) and the name: `U+202E RIGHT-TO-LEFT OVERRIDE`. -/
def describe (c : Char) : String :=
  let n := c.toNat
  let hex := (if n ≥ 0x10000 then Hex.hexByteUpper (n / 0x10000) else "") ++
    Hex.hexByteUpper (n / 0x100) ++ Hex.hexByteUpper n
  let nm := name c
  if nm.isEmpty then s!"U+{hex}" else s!"U+{hex} {nm}"

/-- The flagged characters of one line: how many, and the first one's column (in codepoints)
and character. -/
structure LineHits where
  /-- Flagged characters on the line. -/
  count : Nat := 0
  /-- The first one's column. -/
  col : Nat := 0
  /-- The first one. -/
  first : Char := ' '
deriving BEq, Repr, Inhabited

/-- The hits of `line`. -/
def lineHits (line : String) : LineHits :=
  (line.foldl (init := (({} : LineHits), 0)) fun (h, i) c =>
    if !isFlagged c then (h, i + 1)
    else if h.count == 0 then ({ count := 1, col := i, first := c }, i + 1)
    else ({ h with count := h.count + 1 }, i + 1)).1

/-- A document's flagged characters: the total, and the first one's line, column and character. -/
structure Found where
  /-- Flagged characters in the document. -/
  count : Nat
  /-- The first one's line (0-based). -/
  line : Nat
  /-- The first one's column (0-based, codepoints). -/
  col : Nat
  /-- The first one. -/
  first : Char
deriving BEq, Repr, Inhabited

/-- The per-line hits of a document's lines, kept up to date by `update`. -/
structure Scan where
  /-- The lines `hits` describes. -/
  snap : Array String := #[]
  /-- The hits of each line of `snap`. -/
  hits : Array LineHits := #[]
  /-- The summary of `hits`: `none` when no line has a flagged character. -/
  found : Option Found := none
deriving Inhabited

namespace Scan

/-- The summary of per-line hits. -/
def summarize (hits : Array LineHits) : Option Found := Id.run do
  let mut total := 0
  let mut first : Option Found := none
  for h : i in [0:hits.size] do
    let x := hits[i]
    if x.count == 0 then continue
    total := total + x.count
    if first.isNone then first := some { count := 0, line := i, col := x.col, first := x.first }
  return first.map fun f => { f with count := total }

/-- `c` brought up to `lines`: the lines before the first changed one and after the last changed
one keep their hits (equal strings compare by pointer first, so an unchanged document costs one
comparison per line); the lines between are scanned again. -/
def update (c : Scan) (lines : Array String) : Scan := Id.run do
  let old := c.snap
  let on := old.size
  let nn := lines.size
  let m := min on nn
  let mut a := 0
  while a < m && old[a]! == lines[a]! do a := a + 1
  if a == on && a == nn then return c
  let mut k := 0
  while a + k < m && old[on - 1 - k]! == lines[nn - 1 - k]! do k := k + 1
  let mid := (lines.extract a (nn - k)).map lineHits
  let hits := c.hits.extract 0 a ++ mid ++ c.hits.extract (on - k) on
  return { snap := lines, hits, found := summarize hits }

/-- The scan of `lines` from nothing. -/
def ofLines (lines : Array String) : Scan := ({} : Scan).update lines

end Scan

end Ideil.Core.Invisible
