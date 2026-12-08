/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Loop
import Ideil.Project.Document
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import LeanTests.Support.TempDir

/-!
# One end-of-line sequence per document

A document has one end-of-line sequence, LF or CRLF, as in VS Code (`Ideil.Core.Document`,
`Ideil.UI.RunEol`). The checks:

1. **Files on disk** (`Document.load`, `Document.save`): a file whose line ends are mostly CRLF but
   whose first line ends in LF loads with no `\r` in its lines, as a CRLF document, and an unchanged
   save writes CRLF for every line; an LF file, a CRLF file and a file without a final newline are
   saved byte for byte; a load leaves the file, its bytes and its time, as it was.
2. **The status item and the command**: the bar shows `CRLF` for a CRLF tab; a press on it opens the
   pick of the two sequences with the tab's marked `current` and selected; LF chosen makes the tab
   dirty and the bar show `LF`; CRLF chosen again makes it clean; the palette lists Change End of
   Line Sequence; a read-only tab refuses the change.
3. **Edits in a CRLF tab**: a typed character, a line break, Undo and Redo keep the sequence, and
   Undo back to the saved text makes the tab clean; a file with mixed line ends opens clean.
-/

namespace LineEndings

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs keys cmd)
open LeanTests.Support.Mouse (press release)

/-- The GUI state with the VS Code chrome on one tab of `raw` (as a load of that file makes it). -/
def gui (raw : String) (cols := 140) (rows := 40) : State :=
  let (buf, finalNewline, crlf) := Document.decode raw
  let p : System.FilePath := "/tmp/ideil-line-endings/sample.lean"
  let d : EditorDoc :=
    ({ buf, doc := { path := p, displayName := "sample.lean", finalNewline, existed := true, crlf,
                     savedCrlf := crlf } } : EditorDoc).withLang
  let s : State := { State.ofDoc d cols rows with isGui := true, engineLabel := "engine: -",
                                                  checkLabel := "check: -" }
  ((s.initTheme {}).withBar none |>.withChrome (some "on")).ensureVisible

/-- The open quick pick of `s`, if there is one. -/
def pick? (s : State) : Option QuickPickState :=
  match s.overlay with | some (.quickPick q) => some q | _ => none

/-- True if the status text of `s` shows `item`. -/
def shows (s : State) (item : String) : Bool := ((statusText s).splitOn item).length > 1

/-- 1. Files on disk. -/
def files (check : Check) : IO Unit := LeanTests.Support.withRtTempDir fun dir => do
  let saveBack (name raw : String) : IO (Document × Buffer × String) := do
    let p := dir / name
    IO.FS.writeFile p raw
    let (d, b) ← Document.load p
    match ← d.save b with
    | .saved _ => return (d, b, ← IO.FS.readFile p)
    | .changedOnDisk _ => return (d, b, "<conflict>")
  let (d, b, after) ← saveBack "mostly-crlf.lean" "a\nb\r\nc\r\n"
  check "files: mostly CRLF, the first line LF: CRLF, no CR in the lines, saved CRLF for every line"
    (d.crlf && d.savedCrlf && b.lines == #["a", "b", "c"] && after == "a\r\nb\r\nc\r\n")
    s!"{d.crlf} {b.lines} {repr after}"
  let mut same := #[]
  for (name, raw) in [("lf.lean", "a\nb\n"), ("crlf.lean", "a\r\nb\r\n"), ("nofinal.lean", "a\r\nb"),
      ("empty.lean", ""), ("one.lean", "x")] do
    let (_, _, after) ← saveBack name raw
    if after != raw then same := same.push s!"{name}: {repr after}"
  check "files: LF, CRLF, no final newline, empty and one line are saved byte for byte"
    same.isEmpty s!"{same}"
  -- a load writes nothing: the bytes and the modification time stay
  let p := dir / "mixed.lean"
  IO.FS.writeFile p "a\r\nb\nc\r\n"
  let t0 ← Ideil.Rt.IO.mtime? p
  let (d, b) ← Document.load p
  let t1 ← Ideil.Rt.IO.mtime? p
  check "files: opening a file with mixed line ends changes nothing on disk"
    (t0 == t1 && (← IO.FS.readFile p) == "a\r\nb\nc\r\n" && d.crlf && b.lines.size == 3)
    s!"{t0} {t1}"

/-- 2. The status item and the command. -/
def statusItem (check : Check) : IO Unit := do
  let g0 := gui "def a := 1\r\ndef b := 2\r\n"
  check "status: a CRLF tab shows CRLF" (shows g0 "CRLF  {} ") (statusText g0)
  let some (c, w) := RunChrome.eolItemCols g0
    | check "status: the end-of-line item's cells" false (statusText g0)
  let row := (layout g0).status.y
  check "status: the item under its cells is the end-of-line item"
    (RunChrome.statusHit g0 (c + w / 2) == some .eol) s!"{c} {w}"
  let (g1, _) := evs g0 [press (c + w / 2) row, release (c + w / 2) row]
  let labels := (pick? g1).map fun q => q.items.map (·.label)
  let current := (pick? g1).bind fun q =>
    (q.filtered[q.sel]?).bind fun (i, _) => q.items[i]?.map (·.label)
  check "status: a press on it opens the pick of LF and CRLF, CRLF current and selected"
    (labels == some #["LF", "CRLF"] && current == some "CRLF" &&
      ((pick? g1).any fun q => q.items.any fun it => it.label == "CRLF" && it.detail == "current"))
    s!"{labels} {current}"
  let (g2, _) := cmd g1 (.setEol false)
  check "status: LF chosen: the tab is LF, dirty, and the bar shows LF"
    (!g2.doc.crlf && g2.doc.dirty && shows g2 "  LF  {} " && g2.buf.lines == g0.buf.lines)
    (statusText g2)
  let (g3, _) := cmd g2 (.setEol true)
  check "status: CRLF chosen again: clean, the bar shows CRLF" (g3.doc.crlf && !g3.doc.dirty)
    (statusText g3)
  check "command: the palette lists Change End of Line Sequence, not its rows"
    (Command.all.contains .changeEol && Command.changeEol.title == "Change End of Line Sequence" &&
      (Command.setEol true).hidden) ""
  let ro := g0.modifyDoc fun d => { d with readOnly := true }
  let (r1, _) := cmd ro (.setEol false)
  check "command: a read-only tab keeps its sequence" (r1.doc.crlf && !r1.doc.dirty) r1.message

/-- 3. Edits in a CRLF tab. -/
def edits (check : Check) : IO Unit := do
  let g0 := gui "def a := 1\r\ndef b := 2\r\n"
  let g0 := g0.setBuf (g0.buf.setCursor ⟨0, 3⟩)
  let (g1, _) := keys g0 [.char 'x', .enter]
  check "edits: a typed character and a line break: dirty, still CRLF, no CR in the lines"
    (g1.doc.dirty && g1.doc.crlf && g1.buf.lines.size == 3 &&
      g1.buf.lines.all fun l => !l.contains '\r') s!"{g1.buf.lines}"
  check "edits: the cursor column counts no CR (after the line break: line 2, column 1)"
    (g1.buf.cur == ⟨1, 0⟩) s!"{repr g1.buf.cur}"
  let (g2, _) := cmd (cmd g1 .undo).1 .undo
  check "edits: Undo back to the saved text: clean, CRLF"
    (!g2.doc.dirty && g2.doc.crlf && sameLines g2.buf.lines g0.buf.lines) s!"{g2.buf.lines}"
  let (g3, _) := cmd g2 .redo
  check "edits: Redo: dirty again, CRLF" (g3.doc.dirty && g3.doc.crlf) s!"{g3.buf.lines}"
  check "edits: the text a save writes has CRLF for every line"
    (Document.encode g3.buf g3.doc.finalNewline g3.doc.crlf ==
      String.intercalate "\r\n" g3.buf.lines.toList ++ "\r\n") ""
  let m := gui "a\r\nb\nc\r\n"
  check "edits: a file with mixed line ends opens clean, as CRLF" (!m.doc.dirty && m.doc.crlf) ""

/-- The checks of this module. -/
def run (check : Check) : IO Unit := do
  files check
  statusItem check
  edits check

end LineEndings
