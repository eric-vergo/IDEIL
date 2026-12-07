/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Core.LineDiff

/-!
# Bidirectional and invisible characters

Some characters make source text read differently from what the compiler reads ("Trojan Source").
These are the bidirectional controls, which change the order of the text around them, and the
invisible format characters, which take no space. IDEiL draws each of them as a visible marker of
one cell (`marker`, in the warning color of the editor). It lists each open file that holds such
characters in the Problems panel, as `editor.unicodeHighlight` and `editor.renderControlCharacters`
of VS Code do.

* `kind?`: the class of a character.
  * Bidirectional (`Kind.bidi`): the `Bidi_Control` set of Unicode, that is U+061C, U+200E, U+200F,
    U+202A–U+202E and U+2066–U+2069.
  * Invisible (`Kind.invisible`): characters that show as nothing (or as a blank) in a name or a
    line of text. Thus, the text reads as a different text. These are the format characters
    U+200B–U+200D, U+2060–U+2064 and U+FEFF, the soft hyphen U+00AD, and the combining grapheme
    joiner U+034F. Also the Hangul fillers U+115F, U+1160, U+3164 and U+FFA0, and the Khmer inherent
    vowels U+17B4 and U+17B5. Also the Mongolian free variation selectors and vowel separator
    U+180B–U+180F, and the line and paragraph separators U+2028 and U+2029. Also the deprecated
    format characters U+206A–U+206F, the variation selectors U+FE00–U+FE0F and U+E0100–U+E01EF, and
    the tag characters U+E0000–U+E007F. The variation selectors include the presentation selector of
    an emoji, because two characters can be different by one selector alone.
* `marker`, `markerOf`: the glyph that a cell shows in place of the character (`⇄` for
  bidirectional, `▯` for invisible). It is one cell wide in all places (`Ideil.Term.charWidth` gives
  one cell to each such character).
* `controlShown`: the glyph for a C0 control character or DEL, as `editor.renderControlCharacters`
  of VS Code draws them. It is the picture of the character from the Control Pictures block of
  Unicode (`␇` for BEL, `␛` for ESC, `␡` for DEL). A tab is a blank. Each name and each line of text
  marks this set, the C1 controls and the flagged characters. (See `Ideil.Term.Screen.safeChar`, the
  painter of the editor.)
* `isOtherSpace`, `spaceMarker`: the spaces other than U+0020 that VS Code puts in a box when it
  highlights invisible characters. These are U+00A0, U+2000–U+200A, U+202F, U+205F and U+3000.
  * A cell shows each of them as a blank of one cell (two for U+3000), which reads as a gap.
  * A text drawn in a proportional font shows each of them as `␣` (`Ideil.Term.Screen.safeText`).
    This is the pixel chrome of the GUI, which draws each file name outside the editor: tabs, the
    Explorer, the title, dialogs and search results. In such a font, a hair space or a thin space is
    one point wide, and a name can read as a different name.
* `describe`: `U+202E RIGHT-TO-LEFT OVERRIDE`, for messages; `code`: `U+202E` alone.
* `visibleName`: a name with each character that shows as nothing or changes the direction or the
  spacing of the text (`unseen`: the default-ignorable code points of Unicode, `defaultIgnorable`;
  the flagged ones; the other spaces; the controls) written as `⟨U+200B⟩`, except a presentation
  selector or a joiner inside a well-formed sequence (`inSequence`: an emoji sequence, a keycap, the
  joiners between the letters of a script that uses them), which stays as it is. The quit dialog
  and the message line name unsaved tabs and recovery copies in this form
  (`Ideil.UI.QuitRule.labels`). The form is one to one, so two different names give different
  labels; letters that look alike and the composed and decomposed forms of a letter show as they
  are.
* `Scan`: the counts for each line of a document, and the summary that the Problems row uses
  (`Scan.found`). The scan brings the counts up to date and reads only the lines that changed. It
  keeps the common prefix and suffix of the old and the new line arrays.

## References

* `docs/SECURITY.md`, finding S-10.
* N. Boucher and R. Anderson, *Trojan Source: Invisible Vulnerabilities* (2021).
* `docs/design/editor-buffer.md`: the marker, the set and the Problems row.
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

/-- True if `c` is a bidirectional control or an invisible format character. -/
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

/-- The glyph shown for a C0 control character or DEL `c` (and `c` itself for all other characters).
These are the rules, as `editor.renderControlCharacters` of VS Code draws them:

* a tab is a blank (it is layout, as in VS Code);
* DEL is `␡` (U+2421);
* each other character is its picture in the Control Pictures block of Unicode, that is U+2400 plus
  its code. These pictures are `␀` … `␟`, for example `␇` for BEL and `␛` for ESC. -/
def controlShown (c : Char) : Char :=
  let n := c.toNat
  if c == '\t' then ' '
  else if n == 0x7f then '\u2421'
  else if n < 0x20 then Char.ofNat (0x2400 + n)
  else c

/-- True if `c` is a space other than U+0020 that the highlight of invisible characters in VS Code
puts in a box (its `InvisibleCharacters` table). These spaces are:

* the no-break space U+00A0;
* the spaces U+2000–U+200A (en quad to hair space);
* the narrow no-break space U+202F;
* the medium mathematical space U+205F;
* the ideographic space U+3000. -/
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

/-- `U+XXXX`: the code point of `c`, at least four upper-case digits (`U+200B`, `U+E0100`). -/
def code (c : Char) : String :=
  let n := c.toNat
  -- a plane past the first: its digits without a leading zero (`U+E0100`, not `U+0E0100`)
  let plane := Hex.hexByteUpper (n / 0x10000)
  let hex := (if n ≥ 0x10000 then (if plane.startsWith "0" then (plane.drop 1).toString else plane)
      else "") ++
    Hex.hexByteUpper (n / 0x100) ++ Hex.hexByteUpper n
  s!"U+{hex}"

/-- `U+XXXX` (`code`) and the name: `U+202E RIGHT-TO-LEFT OVERRIDE`. -/
def describe (c : Char) : String :=
  let nm := name c
  if nm.isEmpty then code c else s!"{code c} {nm}"

/-- True if `c` is a default-ignorable code point of Unicode 15.0 (the
`Default_Ignorable_Code_Point` property: U+00AD, U+034F, U+061C, U+115F–U+1160, U+17B4–U+17B5,
U+180B–U+180F, U+200B–U+200F, U+202A–U+202E, U+2060–U+206F, U+3164, U+FE00–U+FE0F, U+FEFF,
U+FFA0, U+FFF0–U+FFF8, U+1BCA0–U+1BCA3, U+1D173–U+1D17A and U+E0000–U+E0FFF): a character that
shows as nothing. -/
def defaultIgnorable (c : Char) : Bool :=
  let n := c.toNat
  n == 0xAD || n == 0x34F || n == 0x61C || n == 0x115F || n == 0x1160 || n == 0x17B4 ||
    n == 0x17B5 || (0x180B ≤ n && n ≤ 0x180F) || (0x200B ≤ n && n ≤ 0x200F) ||
    (0x202A ≤ n && n ≤ 0x202E) || (0x2060 ≤ n && n ≤ 0x206F) || n == 0x3164 ||
    (0xFE00 ≤ n && n ≤ 0xFE0F) || n == 0xFEFF || n == 0xFFA0 || (0xFFF0 ≤ n && n ≤ 0xFFF8) ||
    (0x1BCA0 ≤ n && n ≤ 0x1BCA3) || (0x1D173 ≤ n && n ≤ 0x1D17A) || (0xE0000 ≤ n && n ≤ 0xE0FFF)

/-- True if a name can show `c` as nothing, or as what another character shows: a default-ignorable
code point (`defaultIgnorable`), a character of `kind?` (also the line and paragraph separators),
a space other than U+0020 (`isOtherSpace`), a C0 or C1 control or DEL. -/
def unseen (c : Char) : Bool :=
  let n := c.toNat
  defaultIgnorable c || (kind? c).isSome || isOtherSpace c || n < 0x20 || n == 0x7F ||
    (0x80 ≤ n && n < 0xA0)

/-- True if `c` is an emoji that a ZERO WIDTH JOINER sequence joins or an emoji presentation
selector changes: the pictographic blocks U+1F000–U+1FAFF (with the skin tone modifiers), the
symbols and dingbats U+2600–U+27BF (`♀`, `♂`, `❤`), the arrows and shapes U+2190–U+21FF,
U+2300–U+23FF, U+24C2, U+25A0–U+25FF, U+2900–U+297F and U+2B00–U+2BFF, and the signs `©`, `®`,
`‼`, `⁉`, `™`, `ℹ`, U+3030, U+303D, U+3297 and U+3299. -/
def emojiChar (c : Char) : Bool :=
  let n := c.toNat
  (0x1F000 ≤ n && n ≤ 0x1FAFF) || (0x2600 ≤ n && n ≤ 0x27BF) || (0x2190 ≤ n && n ≤ 0x21FF) ||
    (0x2300 ≤ n && n ≤ 0x23FF) || n == 0x24C2 || (0x25A0 ≤ n && n ≤ 0x25FF) ||
    (0x2900 ≤ n && n ≤ 0x297F) || (0x2B00 ≤ n && n ≤ 0x2BFF) || n == 0xA9 || n == 0xAE ||
    n == 0x203C || n == 0x2049 || n == 0x2122 || n == 0x2139 || n == 0x3030 || n == 0x303D ||
    n == 0x3297 || n == 0x3299

/-- True if `c` is a letter or a mark of a script that writes U+200C ZERO WIDTH NON-JOINER and
U+200D ZERO WIDTH JOINER between its letters to choose their joined or separate forms: Arabic
(U+0606–U+06FF, U+0750–U+077F, U+08A0–U+08FF, U+FB50–U+FDFF, U+FE70–U+FEFC; Persian and Urdu
too), Syriac (U+0700–U+074F), N'Ko (U+07C0–U+07FF), the scripts of India and its neighbours
(U+0900–U+0DFF, Devanagari to Sinhala), Myanmar (U+1000–U+109F), Khmer (U+1780–U+17DD) and
Mongolian (U+1820–U+18AF). The characters of these blocks that `unseen` holds (U+061C, U+17B4,
U+17B5) and the number signs U+06DD and U+08E2 are not letters. -/
def joinerScript (c : Char) : Bool :=
  let n := c.toNat
  ((0x0606 ≤ n && n ≤ 0x06FF && n != 0x061C && n != 0x06DD) || (0x0700 ≤ n && n ≤ 0x074F) ||
    (0x0750 ≤ n && n ≤ 0x077F) || (0x07C0 ≤ n && n ≤ 0x07FF) ||
    (0x08A0 ≤ n && n ≤ 0x08FF && n != 0x08E2) || (0x0900 ≤ n && n ≤ 0x0DFF) ||
    (0x1000 ≤ n && n ≤ 0x109F) || (0x1780 ≤ n && n ≤ 0x17DD && n != 0x17B4 && n != 0x17B5) ||
    (0x1820 ≤ n && n ≤ 0x18AF) || (0xFB50 ≤ n && n ≤ 0xFDFF) || (0xFE70 ≤ n && n ≤ 0xFEFC))

/-- True if the character `c` sits inside a well-formed sequence and is kept as it is by
`visibleName`. `prev` is the character before it, as `visibleName` shows it (`none`: `c` is the
first character, or the one before it is written as its code), and `next` the character after it
(`none`: the end of the name). The places:

* U+FE0E or U+FE0F (the text and the emoji presentation selector) right after an emoji
  (`emojiChar`), or U+FE0F between a keycap base (`#`, `*`, `0`–`9`) and U+20E3 COMBINING
  ENCLOSING KEYCAP;
* U+200D ZERO WIDTH JOINER between two emoji (`emojiChar`; before it also a U+FE0F kept after
  one), as in a family or a profession sequence;
* U+200C ZERO WIDTH NON-JOINER or U+200D between two letters of a script that uses them
  (`joinerScript`).

No other place keeps such a character: not at the start or the end of the name, not twice in a
row, not next to a space or another character that `unseen` holds. -/
def inSequence (prev : Option Char) (c : Char) (next : Option Char) : Bool :=
  let n := c.toNat
  match prev with
  | none => false
  | some p =>
    if n == 0xFE0E || n == 0xFE0F then
      emojiChar p || (n == 0xFE0F && (p == '#' || p == '*' || p.isDigit) &&
        next == some '⃣')
    else match next with
      | none => false
      | some q =>
        (n == 0x200D && (emojiChar p || p.toNat == 0xFE0F) && emojiChar q) ||
          ((n == 0x200C || n == 0x200D) && joinerScript p && joinerScript q)

/-- `t` with each character that `unseen` holds, and each `⟨`, written as `⟨U+XXXX⟩` (`code`),
except a presentation selector or a joiner that sits inside a well-formed sequence
(`inSequence`: an emoji sequence, a keycap, a joined or separated letter of a script that uses
them), which stays as it is. A name without such characters is unchanged.

Thus a character that is invisible, or that changes the direction or the spacing of the text,
shows its code where it can make a name read as another one, and the form is one to one: each `⟨`
in it starts a code, so the name can be read back from it, and two different names never give
the same form. Two names that differ only by a kept selector or joiner show the difference only as
the font and the script draw it. Letters that look alike (`a` and `а`) and the composed and the
decomposed forms of a letter (`é`) are shown as they are. -/
def visibleName (t : String) : String :=
  if !t.any fun c => unseen c || c == '⟨' then t else Id.run do
  let cs := t.toList.toArray
  let mut out := ""
  -- the character before, as the result shows it (`none`: written as its code, or the start)
  let mut prev : Option Char := none
  for h : i in [0:cs.size] do
    let c := cs[i]
    if c == '⟨' || (unseen c && !inSequence prev c cs[i + 1]?) then
      out := out ++ s!"⟨{code c}⟩"
      prev := none
    else
      out := out.push c
      prev := some c
  return out

/-- The UTF-8 byte at `i` of `s` (0 past the end). -/
@[inline] private def byteAt (s : String) (i : Nat) : UInt8 :=
  if h : (⟨i⟩ : String.Pos.Raw) < s.rawEndPos then s.getUTF8Byte ⟨i⟩ h else 0

/-- True if byte `b` can start the encoding of a flagged character. Such bytes are `C2`, `CD`, `D8`,
`E1`, `E2`, `E3`, `EF` and `F3`. The scan skips each other byte (ASCII, continuation bytes, other
lead bytes) with one read. -/
@[inline] private def leadOf (b : UInt8) : Bool :=
  b == 0xC2 || b == 0xCD || b == 0xD8 || b == 0xE1 || b == 0xE2 || b == 0xE3 || b == 0xEF ||
    b == 0xF3

/-- True if the encoding of a flagged character starts at byte `i` of `s`. -/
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

/-- True if a flagged character starts at a byte of `s` from `i` on, before byte `stop`. The
function skips a byte that cannot start one (`leadOf`) with one read. -/
private def holdsIn (s : String) (i stop : Nat) : Bool :=
  if h : i < s.utf8ByteSize ∧ i < stop then
    if !leadOf (s.getUTF8Byte ⟨i⟩ h.1) then holdsIn s (i + 1) stop
    else startsAt s i || holdsIn s (i + 1) stop
  else false
termination_by s.utf8ByteSize - i

/-- True if `line` holds a flagged character. The function reads the UTF-8 bytes of the line and
looks for these encodings:

* `C2 AD` U+00AD, `CD 8F` U+034F, `D8 9C` U+061C;
* `E1 85 9F`, `E1 85 A0`, `E1 9E B4`, `E1 9E B5`, `E1 A0 8B`–`8F`;
* `E2 80 8B`–`8F`, `E2 80 A8`–`AE`, `E2 81 A0`–`A4`, `E2 81 A6`–`AF`;
* `E3 85 A4` U+3164;
* `EF BB BF` U+FEFF, `EF BE A0` U+FFA0, `EF B8 80`–`8F` (the variation selectors);
* `F3 A0 80`, `F3 A0 81` (the tags), `F3 A0 84`–`87` (the supplementary variation selectors).

The function is a loop over the bytes with no allocation. Thus, a line without such a character
costs one pass over its bytes. Almost all lines have none, also lines with Unicode notation. Each
flagged character is outside ASCII. Thus, an ASCII line holds none, and the function does not read
it at all. (A line is ASCII when its codepoint count, a stored number, is equal to its byte count.)
-/
def mayHold (line : String) : Bool :=
  line.length != line.utf8ByteSize && holdsIn line 0 line.utf8ByteSize

/-- How many flagged characters `line` holds. -/
def lineCount (line : String) : Nat :=
  if !mayHold line then 0 else line.foldl (fun n c => if isFlagged c then n + 1 else n) 0

/-- The number of flagged characters in the bytes `[lo, hi)` of `s`. `lo` and `hi` must be at
character boundaries. If one of them is not, the function counts all of `s`. It reads the bytes
first as `mayHold` reads them, and it reads the characters only when one of them can be there. -/
def countIn (s : String) (lo hi : Nat) : Nat :=
  if !holdsIn s lo hi then 0 else
  match s.pos? ⟨lo⟩, s.pos? ⟨hi⟩ with
  | some p, some q => match s.slice? p q with
    | some sl => sl.foldl (fun n c => if isFlagged c then n + 1 else n) 0
    | none => lineCount s
  | _, _ => lineCount s

/-- The bytes `[i, i + n)` of `a` are equal to the bytes `[j, j + n)` of `b` (one `memcmp`). The
result is false when one of the strings is too short. -/
@[inline] private def sameBytes (a : String) (i : Nat) (b : String) (j n : Nat) : Bool :=
  if h : i + n ≤ a.utf8ByteSize ∧ j + n ≤ b.utf8ByteSize then
    String.Slice.Pattern.Internal.memcmpStr a b ⟨i⟩ ⟨j⟩ ⟨n⟩
      (by simp [String.Pos.Raw.le_iff, String.Pos.Raw.offsetBy]; omega)
      (by simp [String.Pos.Raw.le_iff, String.Pos.Raw.offsetBy]; omega)
  else false

/-- True if byte `i` of `s` continues a character (it is a UTF-8 continuation byte). Thus, `i` is
not a character boundary. -/
@[inline] private def contAt (s : String) (i : Nat) : Bool := byteAt s i &&& 0xC0 == 0x80

/-- The longest `k ≤ m` such that `same i k` holds for blocks `[i, i + k)`. The function reads
blocks that double in size, then blocks that halve in size. (`same p n` means that the `n` bytes
after the first `p` agree.) The result is the length of a common prefix or suffix. The function
finds it with `O(log k)` comparisons of at most `2k` bytes in total. -/
private def gallop (m : Nat) (same : Nat → Nat → Bool) : Nat := Id.run do
  let mut k := 0
  let mut step := 64
  while k + step ≤ m && same k step do
    k := k + step
    step := 2 * step
  while step > 1 do
    step := step / 2
    if k + step ≤ m && same k step then k := k + step
  return k

/-- The bytes that line `o` and line `w` share at their start and at their end. The result cuts each
line into three parts at character boundaries. The result is `(p, q)`. `o` and `w` agree on their
first `p` bytes and on their last `q` bytes, and `p + q` is at most the size of each line. After an
edit in a line, these two parts hold all of the line except the edited part. -/
def sharedEnds (o w : String) : Nat × Nat := Id.run do
  let m := min o.utf8ByteSize w.utf8ByteSize
  let mut p := gallop m fun i n => sameBytes o i w i n
  while p > 0 && (contAt o p || contAt w p) do p := p - 1
  let (no, nw) := (o.utf8ByteSize, w.utf8ByteSize)
  let mut q := gallop (m - p) fun i n => sameBytes o (no - i - n) w (nw - i - n) n
  while q > 0 && contAt o (no - q) do q := q - 1
  return (p, q)

/-- The number of flagged characters in line `w`, calculated from `co`, the number in line `o`. The
characters in the shared start and end of the two lines (`sharedEnds`) count the same in both lines.
Thus, the function reads only the part between them in each line (in `o` only when `co` is not 0).
An edit of a long line then costs a comparison of its bytes at memory speed and a read of the edited
part. It does not cost a read of each character. -/
def lineCountAfter (o w : String) (co : Nat) : Nat :=
  if w.length == w.utf8ByteSize then 0 else
  let (p, q) := sharedEnds o w
  let gone := if co == 0 then 0 else countIn o p (o.utf8ByteSize - q)
  co - gone + countIn w p (w.utf8ByteSize - q)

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
  /-- The number of flagged characters in each line of `snap`. The array is empty when no line has
  one. -/
  counts : Array Nat := #[]
  /-- The summary: `none` when no line holds a flagged character. -/
  found : Option Found := none
  /-- The version number of `snap` that the caller uses (the version of the highlight cache,
  `State.refreshInvisible`). With it, the caller can give the next `update` the change after that
  version. It is `none` when it is not known. -/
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

/-- `c` brought up to date with `lines`.

* The function does not read again the lines before the first changed line and after the last
  changed line. Equal strings compare by pointer first, so a document that did not change costs one
  comparison for each line.
* The function reads the lines between them. If the number of lines did not change, it counts each
  line from the line that it replaced (`lineCountAfter`). Thus, an edit in a very long line reads
  the edited part and compares the remaining bytes at memory speed.
* A document without flagged characters (almost all documents) keeps no counts for each line. Thus,
  an edit costs the comparisons and the changed lines.
* If the document has flagged characters, the function replaces the counts of the changed lines and
  updates the summary from them. It does not do this if the first flagged character was in or after
  the changed lines.

`diff?`, when it is given, is the change from `c.snap` to `lines` (`LineDiff`). Then the function
compares no line at all.

The scan always ends with `lines` itself as its `snap`. This is also true when the text did not
change (the same lines as different strings, or a file loaded again with the same text). Thus, the
caller can tell with one pointer comparison that the scan is up to date (`State.refreshInvisible`).
-/
def update (c : Scan) (lines : Array String) (diff? : Option LineDiff := none) : Scan := Id.run do
  let old := c.snap
  let on := old.size
  let nn := lines.size
  if diff?.isNone && sameLines old lines then return { c with snap := lines }
  let ⟨a, k⟩ := diff?.getD (LineDiff.of old lines)
  if a == on && a == nn then return { c with snap := lines }
  -- the same number of lines: each changed line counted from the line it replaced
  -- (`lineCountAfter`: only the edited stretch of a long line is read)
  let mid := if on == nn then
      (Array.range (nn - k - a)).map fun j =>
        lineCountAfter (old.getD (a + j) "") (lines.getD (a + j) "") (c.counts.getD (a + j) 0)
    else (lines.extract a (nn - k)).map lineCount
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
