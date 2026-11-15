/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Core.LineDiff

/-!
# Bidirectional and invisible characters

The characters that make source text read differently from what the compiler reads ("Trojan
Source"): the bidirectional controls, which reorder the text around them, and the invisible
format characters, which take no room. IDEiL draws each of them as a visible one-cell marker
(`marker`, in the editor's warning colour) and lists every open file holding any in the Problems
panel, as VS Code's `editor.unicodeHighlight` and `editor.renderControlCharacters` do.

* `kind?`: the class of a character. Bidirectional (`Kind.bidi`): Unicode's `Bidi_Control` set,
  U+061C, U+200E, U+200F, U+202A–U+202E, U+2066–U+2069. Invisible (`Kind.invisible`): characters
  that show as nothing (or as a blank) in a name or a line of text, so that the text reads as
  another: the format characters U+200B–U+200D, U+2060–U+2064, U+FEFF; the soft hyphen U+00AD; the
  combining grapheme joiner U+034F; the Hangul fillers U+115F, U+1160, U+3164, U+FFA0; the Khmer
  inherent vowels U+17B4, U+17B5; the Mongolian free variation selectors and vowel separator
  U+180B–U+180F; the line and paragraph separators U+2028, U+2029; the deprecated format
  characters U+206A–U+206F; the variation selectors U+FE00–U+FE0F and U+E0100–U+E01EF (an emoji's
  presentation selector included: a character can differ by one alone); the tag characters
  U+E0000–U+E007F.
* `marker`, `markerOf`: the glyph a cell shows instead (`⇄` bidirectional, `▯` invisible); one
  cell wide everywhere (`Ideil.Term.charWidth` gives every such character one cell).
* `controlShown`: the glyph for a C0 control character or DEL, as VS Code's
  `editor.renderControlCharacters` draws them: the character's picture from Unicode's Control
  Pictures block (`␇` for BEL, `␛` for ESC, `␡` for DEL), a tab as a blank. This set, with the C1
  controls and the flagged characters, is what every name and every line of text shows marked
  (`Ideil.Term.Screen.safeChar`, the editor's painter).
* `isOtherSpace`, `spaceMarker`: the spaces other than U+0020 that VS Code's invisible-character
  highlight boxes (U+00A0, U+2000–U+200A, U+202F, U+205F, U+3000). A cell shows each as a blank
  of one cell (two for U+3000), which reads as a gap; a text drawn in a proportional font (the GUI's
  pixel chrome, which draws every file name outside the editor: tabs, the Explorer, the title,
  dialogs, search results) shows each as `␣` (`Ideil.Term.Screen.safeText`), since there a hair or
  thin space is a point wide and a name would read as another.
* `describe`: `U+202E RIGHT-TO-LEFT OVERRIDE`, for messages.
* `Scan`: the per-line counts of a document, brought up to date by reading only the lines that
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
  if n < 0xAD then none
  else if n == 0x61C || n == 0x200E || n == 0x200F || (0x202A ≤ n && n ≤ 0x202E) ||
      (0x2066 ≤ n && n ≤ 0x2069) then some .bidi
  else if (0x200B ≤ n && n ≤ 0x200D) || (0x2060 ≤ n && n ≤ 0x2064) || n == 0xFEFF ||
      n == 0xAD || n == 0x34F || n == 0x115F || n == 0x1160 || n == 0x17B4 || n == 0x17B5 ||
      (0x180B ≤ n && n ≤ 0x180F) || n == 0x2028 || n == 0x2029 || (0x206A ≤ n && n ≤ 0x206F) ||
      n == 0x3164 || (0xFE00 ≤ n && n ≤ 0xFE0F) || n == 0xFFA0 ||
      (0xE0000 ≤ n && n ≤ 0xE007F) || (0xE0100 ≤ n && n ≤ 0xE01EF) then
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

/-- The glyph shown for a C0 control character or DEL `c` (and `c` itself for any other): a tab
as a blank (it is layout, as in VS Code), DEL as `␡` (U+2421), any other as its picture in
Unicode's Control Pictures block, U+2400 plus its code (`␀` … `␟`: `␇` for BEL, `␛` for ESC), as
VS Code's `editor.renderControlCharacters` draws them. -/
def controlShown (c : Char) : Char :=
  let n := c.toNat
  if c == '\t' then ' '
  else if n == 0x7f then '\u2421'
  else if n < 0x20 then Char.ofNat (0x2400 + n)
  else c

/-- `c` is a space other than U+0020 that VS Code's invisible-character highlight boxes (its
`InvisibleCharacters` table): the no-break space U+00A0, the spaces U+2000–U+200A (en quad to hair
space), the narrow no-break space U+202F, the medium mathematical space U+205F and the ideographic
space U+3000. -/
def isOtherSpace (c : Char) : Bool :=
  let n := c.toNat
  n == 0xA0 || (0x2000 ≤ n && n ≤ 0x200A) || n == 0x202F || n == 0x205F || n == 0x3000

/-- The glyph a text drawn in a proportional font shows for a space of `isOtherSpace`: `␣`
(U+2423 OPEN BOX, the visible space). -/
def spaceMarker : Char := '\u2423'

/-- The Unicode name of a flagged character (`""` for any other). -/
def name (c : Char) : String :=
  match c.toNat with
  | 0x00AD => "SOFT HYPHEN"
  | 0x034F => "COMBINING GRAPHEME JOINER"
  | 0x061C => "ARABIC LETTER MARK"
  | 0x115F => "HANGUL CHOSEONG FILLER"
  | 0x1160 => "HANGUL JUNGSEONG FILLER"
  | 0x17B4 => "KHMER VOWEL INHERENT AQ"
  | 0x17B5 => "KHMER VOWEL INHERENT AA"
  | 0x180B => "MONGOLIAN FREE VARIATION SELECTOR ONE"
  | 0x180C => "MONGOLIAN FREE VARIATION SELECTOR TWO"
  | 0x180D => "MONGOLIAN FREE VARIATION SELECTOR THREE"
  | 0x180E => "MONGOLIAN VOWEL SEPARATOR"
  | 0x180F => "MONGOLIAN FREE VARIATION SELECTOR FOUR"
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
  | 0x2028 => "LINE SEPARATOR"
  | 0x2029 => "PARAGRAPH SEPARATOR"
  | 0x3164 => "HANGUL FILLER"
  | 0xFEFF => "ZERO WIDTH NO-BREAK SPACE"
  | 0xFFA0 => "HALFWIDTH HANGUL FILLER"
  | n =>
    if 0xE0000 ≤ n && n ≤ 0xE007F then "TAG CHARACTER"
    else if 0x206A ≤ n && n ≤ 0x206F then "DEPRECATED FORMAT CHARACTER"
    else if 0xFE00 ≤ n && n ≤ 0xFE0F then s!"VARIATION SELECTOR-{n - 0xFE00 + 1}"
    else if 0xE0100 ≤ n && n ≤ 0xE01EF then s!"VARIATION SELECTOR-{n - 0xE0100 + 17}"
    else ""

/-- `U+XXXX` (at least four upper-case digits) and the name: `U+202E RIGHT-TO-LEFT OVERRIDE`. -/
def describe (c : Char) : String :=
  let n := c.toNat
  -- a plane past the first: its digits without a leading zero (`U+E0100`, not `U+0E0100`)
  let plane := Hex.hexByteUpper (n / 0x10000)
  let hex := (if n ≥ 0x10000 then (if plane.startsWith "0" then (plane.drop 1).toString else plane)
      else "") ++
    Hex.hexByteUpper (n / 0x100) ++ Hex.hexByteUpper n
  let nm := name c
  if nm.isEmpty then s!"U+{hex}" else s!"U+{hex} {nm}"

/-- The UTF-8 byte at `i` of `s` (0 past the end). -/
@[inline] private def byteAt (s : String) (i : Nat) : UInt8 :=
  if h : (⟨i⟩ : String.Pos.Raw) < s.rawEndPos then s.getUTF8Byte ⟨i⟩ h else 0

/-- Whether byte `b` can start a flagged character's encoding (`C2`, `CD`, `D8`, `E1`, `E2`, `E3`,
`EF`, `F3`); every other byte (ASCII, continuation bytes, other lead bytes) is passed over with one
read. -/
@[inline] private def leadOf (b : UInt8) : Bool :=
  b == 0xC2 || b == 0xCD || b == 0xD8 || b == 0xE1 || b == 0xE2 || b == 0xE3 || b == 0xEF ||
    b == 0xF3

/-- Whether a flagged character's encoding starts at byte `i` of `s`. -/
@[inline] private def startsAt (s : String) (i : Nat) : Bool :=
  let b := byteAt s i
  let c := byteAt s (i + 1)
  let d := byteAt s (i + 2)
  (b == 0xC2 && c == 0xAD) || (b == 0xCD && c == 0x8F) || (b == 0xD8 && c == 0x9C) ||
    (b == 0xE1 && ((c == 0x85 && (d == 0x9F || d == 0xA0)) || (c == 0x9E && (d == 0xB4 ||
      d == 0xB5)) || (c == 0xA0 && 0x8B ≤ d && d ≤ 0x8F))) ||
    (b == 0xE2 && c == 0x80 && ((0x8B ≤ d && d ≤ 0x8F) || (0xA8 ≤ d && d ≤ 0xAE))) ||
    (b == 0xE2 && c == 0x81 && ((0xA0 ≤ d && d ≤ 0xA4) || (0xA6 ≤ d && d ≤ 0xAF))) ||
    (b == 0xE3 && c == 0x85 && d == 0xA4) ||
    (b == 0xEF && ((c == 0xBB && d == 0xBF) || (c == 0xBE && d == 0xA0) ||
      (c == 0xB8 && 0x80 ≤ d && d ≤ 0x8F))) ||
    (b == 0xF3 && c == 0xA0 && (d == 0x80 || d == 0x81 || (0x84 ≤ d && d ≤ 0x87)))

/-- Whether a flagged character starts at a byte of `s` from `i` on. A byte that cannot start one
(`leadOf`) is passed over with one read. -/
private def holdsFrom (s : String) (i : Nat) : Bool :=
  if h : i < s.utf8ByteSize then
    if !leadOf (s.getUTF8Byte ⟨i⟩ h) then holdsFrom s (i + 1)
    else startsAt s i || holdsFrom s (i + 1)
  else false
termination_by s.utf8ByteSize - i

/-- Whether `line` holds a flagged character, read from its UTF-8 bytes (`C2 AD` U+00AD; `CD 8F`
U+034F; `D8 9C` U+061C; `E1 85 9F`, `E1 85 A0`, `E1 9E B4`, `E1 9E B5`, `E1 A0 8B`–`8F`;
`E2 80 8B`–`8F`, `E2 80 A8`–`AE`, `E2 81 A0`–`A4`, `E2 81 A6`–`AF`; `E3 85 A4` U+3164; `EF BB BF`
U+FEFF, `EF BE A0` U+FFA0, `EF B8 80`–`8F` the variation selectors; `F3 A0 80`, `F3 A0 81` the
tags, `F3 A0 84`–`87` the supplementary variation selectors): a loop over the bytes with no
allocation, so a line
without any (nearly every line, Unicode notation included) costs one pass over its bytes. Every
flagged character is outside ASCII, so an ASCII line (its codepoint count, a stored number, equals
its byte count) holds none and is not read at all. -/
def mayHold (line : String) : Bool := line.length != line.utf8ByteSize && holdsFrom line 0

/-- How many flagged characters `line` holds. -/
def lineCount (line : String) : Nat :=
  if !mayHold line then 0 else line.foldl (fun n c => if isFlagged c then n + 1 else n) 0

/-- The column (in codepoints) and the character of the first flagged character of `line`. -/
def firstIn? (line : String) : Option (Nat × Char) := Id.run do
  let mut i := 0
  for c in line.toList do
    if isFlagged c then return some (i, c)
    i := i + 1
  return none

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

/-- The flagged characters of each line of a document, kept up to date by `update`. -/
structure Scan where
  /-- The lines `counts` describes. -/
  snap : Array String := #[]
  /-- How many flagged characters each line of `snap` holds; empty when none does. -/
  counts : Array Nat := #[]
  /-- The summary: `none` when no line holds a flagged character. -/
  found : Option Found := none
  /-- The caller's version number of `snap` (the highlight cache's, `State.refreshInvisible`), so
  that it can hand the next `update` the change since then; `none` when unknown. -/
  tag : Option Nat := none
deriving Inhabited

namespace Scan

/-- The summary of `counts` over `lines` (the first line with a hit is read again for its
column). -/
def summarize (lines : Array String) (counts : Array Nat) : Option Found := Id.run do
  let mut total := 0
  let mut firstLine : Option Nat := none
  for h : i in [0:counts.size] do
    let n := counts[i]
    if n == 0 then continue
    total := total + n
    if firstLine.isNone then firstLine := some i
  let some l := firstLine | return none
  let some (col, first) := firstIn? (lines.getD l "") | return none
  return some { count := total, line := l, col, first }

/-- `c` brought up to `lines`: the lines before the first changed one and after the last changed
one are not read again (equal strings compare by pointer first, so an unchanged document costs
one comparison per line); the lines between are. A document without any flagged character (nearly
every one) keeps no per-line counts, so an edit costs the comparisons and the changed lines. With
some, the counts of the changed lines are replaced and the summary updated from them, unless the
first flagged character was among them or after them. `diff?`, when given, is the change from
`c.snap` to `lines` (`LineDiff`), and then no line is compared at all. The scan always ends with
`lines` itself as its `snap`, also when the text did not change (the same lines as other strings, a
file reloaded with the same text), so that the caller can tell with one pointer comparison that
the scan is up to date (`State.refreshInvisible`). -/
def update (c : Scan) (lines : Array String) (diff? : Option LineDiff := none) : Scan := Id.run do
  let old := c.snap
  let on := old.size
  let nn := lines.size
  if diff?.isNone && sameLines old lines then return { c with snap := lines }
  let ⟨a, k⟩ := diff?.getD (LineDiff.of old lines)
  if a == on && a == nn then return { c with snap := lines }
  let mid := (lines.extract a (nn - k)).map lineCount
  let midTotal := mid.foldl (· + ·) 0
  let some f := c.found
    | if midTotal == 0 then return { snap := lines }
      -- the first flagged characters: count every line (the changed ones are all of them when
      -- nothing was kept)
      let counts := if a == 0 && k == 0 then mid else lines.map lineCount
      return { snap := lines, counts, found := summarize lines counts }
  let total := (f.count + midTotal) - (c.counts.extract a (on - k)).foldl (· + ·) 0
  let counts := if on == nn then Id.run do
      -- the same number of lines: the changed ones written in place
      let mut cs := c.counts
      for h : j in [0:mid.size] do cs := cs.set! (a + j) mid[j]
      return cs
    else c.counts.extract 0 a ++ mid ++ c.counts.extract (on - k) on
  if total == 0 then return { snap := lines }
  -- the first one is before the changed lines: it stays where it is
  let found := if f.line < a then some { f with count := total } else summarize lines counts
  return { snap := lines, counts, found }

/-- The scan of `lines` from nothing. -/
def ofLines (lines : Array String) : Scan := ({} : Scan).update lines

end Scan

end Ideil.Core.Invisible
