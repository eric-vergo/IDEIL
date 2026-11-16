/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# The message and the caret, each drawn once

With pixel chrome a UI input's caret is a chrome op and the message is a toast; neither may also
be drawn in the cell grid, whose cells the tiles have moved (a caret at the raw canvas cell lands
over the side bar) or which the editor's tile shows (a wrapped message under its toast). In the
terminal a long message wraps over the editor's last rows: never over the caret's row, and any key
or Esc takes it away.
-/

namespace LeanTests.MessageCaret

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check)

/-- The rows of `scr` whose text contains `t`. -/
private def rowsWith (scr : Screen) (t : String) : Array Nat :=
  (Array.range scr.rows).filter fun r => ((scr.rowText r).splitOn t).length > 1

/-- A message long enough to wrap over three rows of an 80-column terminal. -/
private def longMsg : String :=
  "QXZ start of a long message " ++ String.join (List.replicate 40 "word ") ++ "QXZEND"

/-- A terminal state of 80 × 24 on a 60-line file, the caret on `line`. -/
private def term (line : Nat) : State :=
  let text := "\n".intercalate ((List.range 60).map (s!"line {·}"))
  let d : EditorDoc :=
    { buf := (Buffer.ofString text).setCursor ⟨line, 0⟩, doc := { path := "/w/a.lean" } }
  ({ docs := #[d], cols := 80, rows := 24, tree := { root := "/w", cwd := "/w" } } : State)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  -- the caret: the find widget's input has it, as a chrome op
  let s := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  let sc0 := PxFrame.screen s (render s s.cols s.rows)
  check "caret: the editor's caret has its point and its cell"
    (sc0.cursorPt.isSome && sc0.cursor.isSome) s!"{sc0.cursorPt} {sc0.cursor}"
  let (s1, _) := update s (.app (.command .find))
  let sc1 := PxFrame.screen s1 (render s1 s1.cols s1.rows)
  check "caret: with the find widget open, no cell cursor is left for the renderer to draw"
    (sc1.cursorPt.isNone && sc1.cursor.isNone) s!"{sc1.cursorPt} {sc1.cursor}"
  -- the message: a toast, not also the cell rows under it
  let sm := { s with message := longMsg }
  let scr := render sm sm.cols sm.rows
  check "toast: a long message is not drawn in the cell rows under its toast"
    (rowsWith scr "QXZ").isEmpty s!"{rowsWith scr "QXZ"}"
  check "toast: the message is the toast's"
    ((PxDialog.toast? sm).any fun (_, ls) => ls.any (·.startsWith "QXZ")) ""
  let dg : Diag := { start := ⟨0, 0⟩, stop := ⟨0, 3⟩, severity := .error, message := longMsg }
  let sd := s.setDiagnostics #[dg]
  let scrD := render sd sd.cols sd.rows
  -- (its error lens is on the caret's own row)
  check "toast: a long diagnostic at the caret is not drawn over the editor's other rows"
    ((rowsWith scrD "QXZ").all fun r => scrD.cursor.any (·.1 == r)) s!"{rowsWith scrD "QXZ"}"
  -- the terminal: the message wraps upwards over the editor's last rows, never over the caret's
  for line in [5, 19, 20] do
    let t := { term line with message := longMsg }
    let l := layout t
    let scrT := render t t.cols t.rows
    let rs := rowsWith scrT "QXZ"
    let curRow := l.text.y + (t.buf.cur.line - t.scrollLine)
    check s!"terminal: a long message with the caret on row {curRow} wraps upwards from the \
        message line, never over the caret's row"
      (!rs.isEmpty && rs.all (· ≤ l.message.y) && rs.all (· > curRow) &&
        ((scrT.rowText curRow).splitOn s!"line {line}").length > 1)
      s!"rows {rs}, message {l.message.y}, caret {curRow}"
  let t := { term 5 with message := longMsg }
  let l := layout t
  check "terminal: the long message covers the editor's last rows"
    ((rowsWith (render t t.cols t.rows) "QXZ").any (· < l.message.y)) ""
  -- any key and Esc take it away, and the editor's last rows are drawn again
  for (name, k) in [("Esc", Key.esc), ("a cursor key", Key.up)] do
    let (t2, _) := update t (.key k {})
    let scr2 := render t2 t2.cols t2.rows
    check s!"terminal: {name} takes the long message away and shows the editor's last rows"
      (t2.message.isEmpty && (rowsWith scr2 "QXZ").isEmpty &&
        (rowsWith scr2 s!"line {t2.scrollLine + l.text.h - 1}").size == 1)
      s!"{t2.message.length} {rowsWith scr2 "QXZ"}"

end LeanTests.MessageCaret
