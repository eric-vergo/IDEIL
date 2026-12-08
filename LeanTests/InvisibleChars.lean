/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Timing
import LeanTests.PixelChrome
import Ideil.UI.Panel

/-!
# Bidirectional and invisible characters are shown

Run from `LeanTests/Gui.lean`'s `main`, on the fixture `tests/fixtures/bidi.lean` (a string
holding a right-to-left override and two left-to-right isolates with their pop, and an
identifier with a zero-width space: five characters, the first on line 3, column 20):

1. **The terminal UI** (`terminal`): the editor's rows show a `⇄` for each bidirectional control
   and a `▯` for the zero-width space, in the warning colour; the frame sent to the terminal holds
   none of the five characters.
2. **The GUI** (`gui`): the GUI loop with the stub backend draws the same markers and none of the
   characters, and with pixel chrome boxes each marker cell.
3. **Problems** (`problems`): one warning row for the file, at the first character, naming it.

Parts 1 to 3 (`behaviour`) use only APIs that existed before the markers (`initialState`,
`State.prepareFrame`, `render`, `Ansi.frame`, the GUI loop's `step`, `State.problems`), so they
run unchanged against the parent commit, where they fail. Part 4 (`afterFix`) checks the
functions the change added: `Invisible.kind?`, `markerOf`, `describe`, the incremental `Scan`, the
one-cell width, `Screen.safeChar` and the VT emulator.
-/

namespace LeanTests.InvisibleChars

open LeanTests.Support (Check)
open Ideil.Core Ideil.Term Ideil.UI IdeilGui

/-- The fixture. -/
def fixture : System.FilePath := "tests/fixtures/bidi.lean"

/-- The flagged characters of the fixture. -/
def flagged : List Char := ['\u202E', '\u2066', '\u2069', '\u200B']

/-- Whether `t` holds any of the fixture's flagged characters. -/
def holdsFlagged (t : String) : Bool := t.any (flagged.contains ·)

/-- How often `c` occurs in `t`. -/
def countOf (t : String) (c : Char) : Nat := t.foldl (fun n x => if x == c then n + 1 else n) 0

/-! ## 1. The terminal UI -/

/-- The fixture in the terminal UI at 80 × 24. -/
def terminal (check : Check) : IO Unit := do
  let s ← initialState #[fixture] "" 80 24
  let s := s.prepareFrame
  let scr := render s 80 24
  let rows := (List.range 24).map scr.rowText
  let row3 := (rows.find? (·.contains "admin") |>.getD "").trimAsciiEnd.toString
  let row4 := (rows.find? (·.contains "def ok") |>.getD "").trimAsciiEnd.toString
  check "terminal: the string's bidirectional controls show as ⇄"
    (row3.endsWith "3    if user == \"admin⇄ ⇄-- check the role⇄ ⇄\" then 1 else 0") row3
  check "terminal: the zero-width space shows as ▯" (row4.endsWith "4  def ok▯ay := 1") row4
  check "terminal: no row holds a bidirectional or invisible character"
    (!rows.any holdsFlagged) (toString (repr rows))
  -- the marker's cell in the warning colour
  let y := (rows.findIdx? (·.contains "admin")).getD 0
  let cells := scr.cells[y]!
  let markerCells := cells.filter (·.ch == '⇄')
  check "terminal: the markers are in the warning colour"
    (markerCells.size == 4 && markerCells.all (·.style.fg == (s.theme.diag .warning).fg))
    s!"{markerCells.size} markers, {repr (markerCells.map (·.style.fg))}"
  let out := Ansi.frame none scr
  check "terminal: the frame sent to the terminal holds none of the characters"
    (!holdsFlagged out && countOf out '⇄' == 4 && countOf out '▯' == 1)
    s!"⇄ {countOf out '⇄'}, ▯ {countOf out '▯'}"

/-! ## 2. The GUI -/

/-- The fixture in the GUI loop (stub backend), 100 × 30 cells. -/
def gui (check : Check) : IO Unit := do
  let st0 ← initialState #[fixture] "" 100 30
  let tr ← Stub.new 100 30
  let tb := Stub.backend tr
  let some _ ← step tb {} { st := st0 } | check "gui: first step" false ""; return
  let log ← Stub.take tr
  let runs := log.filter (·.startsWith "run ")
  let text := "\n".intercalate runs.toList
  check "gui: the bidirectional controls are drawn as ⇄, the zero-width space as ▯"
    (countOf text '⇄' == 4 && countOf text '▯' == 1) s!"⇄ {countOf text '⇄'}, ▯ {countOf text '▯'}"
  check "gui: no run draws a bidirectional or invisible character" (!holdsFlagged text)
    (toString (repr (runs.filter holdsFlagged)))

/-- With pixel chrome every marker cell is boxed in the warning colour (VS Code's border): the
editor's frame carries a one-cell box decoration per marker, which the GUI strokes. -/
def guiBoxes (check : Check) : IO Unit := do
  let text ← IO.FS.readFile fixture
  let st := PixelChrome.guiDocs 1440 900 #[fixture.toString]
  let st := { st with docs := st.docs.modify 0 fun d => { d with buf := Buffer.ofString text } }
  let scr := render st.prepareFrame st.cols st.rows
  let warn := (st.theme.diag .warning).fg
  let boxes := scr.decos.filter fun
    | .box _ _ 1 1 c .. => c == warn
    | _ => false
  check "gui: with pixel chrome each of the five markers is boxed" (boxes.size == 5)
    s!"{boxes.size} of {scr.decos.size} decorations"

/-! ## 3. Problems -/

/-- One warning row for the file, at its first flagged character. -/
def problems (check : Check) : IO Unit := do
  let s ← initialState #[fixture] "" 80 24
  let s := s.prepareFrame
  let ps := s.problems.filter fun p => (p.message.splitOn "bidirectional").length > 1
  check "problems: one row for the file with bidirectional or invisible characters"
    (ps.size == 1) s!"{repr s.problems}"
  if h : 0 < ps.size then
    let p := ps[0]
    check "problems: a warning at the first character (line 3, column 20), naming it"
      (p.severity == .warning && p.pos == ⟨2, 19⟩ &&
        (p.message.splitOn "5 bidirectional or invisible").length > 1 &&
        (p.message.splitOn "U+202E RIGHT-TO-LEFT OVERRIDE").length > 1)
      s!"{repr p}"
  -- a file without any: no row
  let clean ← initialState #["tests/fixtures/wide.lean"] "" 80 24
  check "problems: a file without them has no such row"
    (!(clean.prepareFrame.problems.any fun p => (p.message.splitOn "bidirectional").length > 1))
    s!"{repr clean.problems}"

/-- Parts 1 to 3. -/
def behaviour (check : Check) : IO Unit := do
  terminal check
  gui check
  problems check

/-! ## 4. The functions the change added -/

/-- The classes, the markers, the names, the width, `safeChar` and the VT emulator. -/
def charChecks (check : Check) : IO Unit := do
  let bidi := [0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
    0x2066, 0x2067, 0x2068, 0x2069]
  let invisible := [0x200B, 0x200C, 0x200D, 0x2060, 0x2061, 0x2062, 0x2063, 0x2064, 0xFEFF,
    0x00AD, 0x034F, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180E, 0x2028, 0x2029, 0x3164, 0xFFA0,
    0xE0000, 0xE0041, 0xE007F,
    -- the variation selectors (an emoji's too), the Mongolian free variation selectors and the
    -- deprecated format characters, which draw as nothing as well
    0xFE00, 0xFE01, 0xFE0E, 0xFE0F, 0xE0100, 0xE01EF, 0x180B, 0x180C, 0x180D, 0x180F, 0x206A,
    0x206F]
  let plain := [0x20, 0x41, 0xAC, 0xAE, 0x034E, 0x0350, 0x061B, 0x061D, 0x115E, 0x1161, 0x17B3,
    0x17B6, 0x180A, 0x1810, 0x200A, 0x2010, 0x2027, 0x202F, 0x2065, 0x2070, 0x3163, 0x3165,
    0xFDFF, 0xFE10, 0xFEFE, 0xFF00, 0xFF9F, 0xFFA1, 0xDFFFF, 0xE0080, 0xE00FF, 0xE01F0, 0x2200]
  let kindOf (n : Nat) := Invisible.kind? (Char.ofNat n)
  check "Invisible: the bidirectional controls" (bidi.all (kindOf · == some .bidi))
    s!"{bidi.filter (kindOf · != some .bidi)}"
  check "Invisible: the invisible format characters"
    (invisible.all (kindOf · == some .invisible))
    s!"{invisible.filter (kindOf · != some .invisible)}"
  check "Invisible: their neighbours are not flagged" (plain.all (kindOf · == none))
    s!"{plain.filter (kindOf · != none)}"
  let all := bidi ++ invisible
  check "Invisible: each flagged character takes one cell"
    (all.all fun n => charWidth (Char.ofNat n) == 1)
    s!"{all.filter fun n => charWidth (Char.ofNat n) != 1}"
  check "Invisible: safeChar shows the marker"
    (bidi.all (fun n => Screen.safeChar (Char.ofNat n) == '⇄') &&
      invisible.all (fun n => Screen.safeChar (Char.ofNat n) == '▯') &&
      Screen.safeChar 'a' == 'a') ""
  check "invisible characters: describe names the code point and its name"
      (Invisible.describe '\u202E' == "U+202E RIGHT-TO-LEFT OVERRIDE" &&
    Invisible.describe '\uFEFF' == "U+FEFF ZERO WIDTH NO-BREAK SPACE")
    (Invisible.describe '\u202E')
  -- a name that differs from another only by a variation selector is marked, and counted
  let vs17 := Char.ofNat 0xE0100
  let line := s!"#eval \"x\u206Ay{vs17}z\u180B\""
  check "a variation selector in a name shows and is counted (a Problems row)"
    (Invisible.lineCount "def «main\uFE01» := 1" == 1 && Invisible.lineCount line == 3 &&
      Invisible.describe '\uFE01' == "U+FE01 VARIATION SELECTOR-2" &&
      Invisible.describe vs17 == "U+E0100 VARIATION SELECTOR-17")
    (toString (Invisible.lineCount line))
  let s := (Screen.blank 6 1).putStr 0 0 "a\u200Bb\u202Ec"
  check "Invisible: putStr gives each its own cell with the marker"
    (s.rowText 0 == "a▯b⇄c ") (s.rowText 0)
  -- the VT emulator drops them, as terminals that give them no width do
  let vt := (Vt.VtScreen.new 6 1).feed "a\u200Bb\u202Ec".toUTF8
  let row := String.ofList ((vt.grid.getD 0 #[]).toList.map (·.ch))
  check "Invisible: the terminal panel's emulator drops them" (row.startsWith "abc") row

/-- Edits inside one line, as typing makes them: each counted from the line it replaced
(`Invisible.lineCountAfter`, only the edited stretch read) and the scan after each the same as a
scan from nothing, for characters typed, deleted and replaced next to flagged characters, inside
a multi-byte character's neighbourhood (`α` and `β` share their first byte), and at both ends. -/
def editsInLine (check : Check) : IO Unit := do
  let alphabet : Array Char := #['a', 'α', 'β', '∀', '\u202E', '\u200B', '\uFEFF', ' ', '\u2066',
    '𝒫', Char.ofNat 0xE0100]
  let mut line := String.ofList ((List.range 400).map fun i => alphabet[(i * 7 + i / 5) % 11]!)
  let mut lines : Array String := #["plain", line, "∀ x\u200B", "plain"]
  let mut sc := Invisible.Scan.ofLines lines
  let mut bad : Array String := #[]
  let mut seed := 12345
  for step in [0:600] do
    seed := (seed * 1103515245 + 12345) % 2147483648
    let cs := line.toList
    let k := seed % (cs.length + 1)
    let c := alphabet[(seed / 7) % alphabet.size]!
    -- insert, delete, replace, by turns; at both ends now and then
    let k := if step % 50 == 0 then 0 else if step % 50 == 25 then cs.length else k
    let cs := match step % 3 with
      | 0 => cs.take k ++ [c] ++ cs.drop k
      | 1 => cs.take k ++ cs.drop (k + 1)
      | _ => cs.take k ++ [c] ++ cs.drop (k + 1)
    line := String.ofList cs
    lines := lines.set! 1 line
    sc := sc.update lines
    let fresh := Invisible.Scan.ofLines lines
    let counts := if fresh.counts.isEmpty then #[] else lines.map Invisible.lineCount
    if !(sc.found == fresh.found && sc.counts == counts) then
      bad := bad.push s!"step {step}: {repr sc.found} / {repr fresh.found}"
  check "Scan: 600 edits inside a line with flagged characters, each as a scan from nothing"
    bad.isEmpty (bad.extract 0 3).toList.toString
  let pairs : List (String × String) := [("αa", "βa"), ("a\u202Eb", "ab"), ("ab", "a\u202Eb"),
    ("\u200B", ""), ("", "\u200B"), ("x\u200By", "x\u200B\u200By"),
    ("𝒫".push (Char.ofNat 0xE0100), "𝒫"), ("\u2066\u2066", "\u2066")]
  check "Scan: a line counted from the line it replaced, at character boundaries"
    (pairs.all fun (o, w) => Invisible.lineCountAfter o w (Invisible.lineCount o) ==
      Invisible.lineCount w) ""

/-- `Scan.update` reads only the lines that changed and keeps the summary right. -/
def scanChecks (check : Check) : IO Unit := do
  let lines : Array String := #["plain", "a\u202Eb", "plain", "c\u200Bd\u200B", "plain"]
  let sc := Invisible.Scan.ofLines lines
  check "Scan: the summary of a document"
    (sc.found == some { count := 3, line := 1, col := 1, first := '\u202E' }) s!"{repr sc.found}"
  let edited := lines.set! 1 "ab"
  let sc2 := sc.update edited
  check "Scan: an edit that removes the first moves the summary on"
    (sc2.found == some { count := 2, line := 3, col := 1, first := '\u200B' }) s!"{repr sc2.found}"
  let inserted := #["\u2066x"] ++ edited
  let cleaned' := #["plain", "ab", "plain", "cd", "plain"]
  let sc3 := sc2.update inserted
  check "Scan: an inserted line before the others"
    (sc3.found == some { count := 3, line := 0, col := 0, first := '\u2066' } &&
      sc3.counts.size == inserted.size) s!"{repr sc3.found}"
  let sc4 := (sc3.update cleaned').update edited
  check "Scan: flagged characters again after a clean document"
    (sc4.found == (Invisible.Scan.ofLines edited).found && sc4.found.isSome) s!"{repr sc4.found}"
  check "Scan: the same as a scan from nothing"
    (sc3.found == (Invisible.Scan.ofLines inserted).found &&
      sc3.counts == (Invisible.Scan.ofLines inserted).counts) ""
  check "Scan: the byte check passes over notation and finds exactly the flagged characters"
    (!Invisible.mayHold "theorem t (a : ℕ) : ∀ x ∈ s, a ≤ a ⟨⟩ — “x” …" &&
      ([0x061C, 0x200B, 0x200F, 0x202A, 0x202E, 0x2060, 0x2064, 0x2066, 0x2069, 0xFEFF].all
        fun n => Invisible.lineCount s!"ab{Char.ofNat n}c" == 1) &&
      ((List.range 0x10000).all fun n =>
        Invisible.mayHold (Char.ofNat n).toString == Invisible.isFlagged (Char.ofNat n))) ""
  let cleaned := #["plain", "plain"]
  check "Scan: a clean document has no summary and keeps no counts"
    ((sc3.update cleaned).found == none && (sc3.update cleaned).counts.isEmpty) ""
  editsInLine check

/-- The cost of the scan on a 50,000-line document of Lean text with Unicode notation: ten first
scans, then 100 frames of an unchanged document (CPU milliseconds, printed, not checked: the
numbers depend on the machine's load). The frame after a keystroke is measured with the rest of
the frame by the unit suite's `highlight: 50k lines` row. -/
def scanTiming : IO Unit := do
  let lines : Array String := (Array.range 50000).map fun i =>
    s!"theorem t{i} (a b : ℕ) : a + b = b + a := by omega -- ∀ x, x ∈ s"
  let (sc, first, _) ← LeanTests.Support.timedPure fun _ =>
    (List.range 10).foldl (fun _ k => Invisible.Scan.ofLines (lines.set! k "")) {}
  -- the unit suite's 50k-line document (`highlight: 50k lines`): eight lines repeated
  let tmpl : Array String := #["theorem foo_bar (h h' : Nat) : h + h' = h' + h := by",
    "  simp [Nat.add_comm] -- done", "/-- A doc comment for the next definition. -/",
    "def value (n : Nat) : String := s!\"value {n} and {{esc}}\" ++ \"str\\n\"",
    "@[simp] lemma t₁ : (0x1F : Nat) = 31 := rfl", "",
    "example : ∀ x : Nat, x = x := fun x => rfl", "  have h : 1 + 1 = 2 := by decide"]
  let big := (Array.range 50000).map fun i => tmpl[i % tmpl.size]!
  let (_, unitDoc, _) ← LeanTests.Support.timedPure fun _ =>
    (List.range 10).foldl (fun _ k => Invisible.Scan.ofLines (big.set! k "")) {}
  let (n1, same, _) ← LeanTests.Support.timedPure fun _ =>
    (List.range 100).foldl (fun n _ => n + (sc.update lines).snap.size) 0
  LeanTests.Support.say
    note!"Invisible scan, 50k lines (CPU): ten first scans {first.msText} ms (the unit \
    suite's document: {unitDoc.msText} ms); 100 frames unchanged {same.msText} ms ({n1} lines)"

/-- Part 4. -/
def afterFix (check : Check) : IO Unit := do
  guiBoxes check
  charChecks check
  scanChecks check
  scanTiming

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  behaviour check
  afterFix check

end LeanTests.InvisibleChars
