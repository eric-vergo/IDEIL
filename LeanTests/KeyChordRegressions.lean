/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.PixelChrome
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# Fixes of the final regression

Found by the real-input check of the macOS app's key table on the bundled app
(`docs/status/WP6-R.md`; the final regression's rows of `docs/qa/BUGS.md`). Run from
`LeanTests/Gui.lean`'s `main`.

1. An unbound Cmd or Control chord on a character key (Cmd-0, Cmd-3, Control-0) types nothing;
   the plain key still types.
2. The "is not bound" message of a `Cmd-K` chord names its second key as it was pressed
   (`Cmd-K Cmd-P`, not `Cmd-K Ctrl-P`).
-/

namespace KeyChordRegressions

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- Cmd plus a key as the macOS app receives it (Cmd sets Ctrl and Cmd). -/
private def cmdK (k : Key) : Event := .key k { ctrl := true, cmd := true }

/-- The GUI state on one Lean file `x` (cursor at its end). -/
private def oneFile : State :=
  let g := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  g.modifyDoc fun d => { d with buf := (Buffer.ofString "x").setCursor ⟨0, 1⟩ }

/-! ## An unbound Cmd / Control chord types nothing -/

private def chordCharChecks (check : Check) : IO Unit := do
  let g := oneFile
  let (a, _) := update g (cmdK (.char '0'))
  let (b, _) := update g (cmdK (.char '3'))
  let (c, _) := update g (.key (.char '0') { ctrl := true })
  check "QA9-701 Cmd-0, Cmd-3 and Control-0 type nothing"
    (a.buf.lines == #["x"] && b.buf.lines == #["x"] && c.buf.lines == #["x"])
    s!"{a.buf.lines} {b.buf.lines} {c.buf.lines}"
  let (d, _) := update g (.key (.char '0'))
  check "QA9-701 the plain key still types" (d.buf.lines == #["x0"]) s!"{d.buf.lines}"
  -- a bound character chord still runs (Cmd-[ outdents) and is not typed
  let (e, _) := update g (cmdK (.char '['))
  check "QA9-701 bound character chords still run (Cmd-[ is not typed)"
    (e.buf.lines == #["x"]) s!"{e.buf.lines}"

/-! ## The chord message names the key as pressed -/

private def chordMessageChecks (check : Check) : IO Unit := do
  check "QA9-702 chordKeyName: Cmd-P with Cmd, Ctrl-P with Control, the app's letters in upper case"
    (State.chordKeyName (.ctrl 'p') { ctrl := true, cmd := true } true == "Cmd-P" &&
     State.chordKeyName (.ctrl 'p') { ctrl := true } true == "Ctrl-P" &&
     State.chordKeyName (.char 'o') {} true == "O" &&
     State.chordKeyName (.char 'o') {} == "o" &&
     State.chordKeyName (.char '0') { ctrl := true, cmd := true } true == "Cmd-0")
    (State.chordKeyName (.ctrl 'p') { ctrl := true, cmd := true })
  if KeyMap.macGui true then
    let g := { oneFile with chord? := some (.ctrl 'k') }
    let (s, _) := update g (cmdK (.ctrl 'p'))
    check "QA9-702 the macOS app says Cmd-K Cmd-P is not bound"
      (s.message == "Cmd-K Cmd-P is not bound") s.message

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  chordCharChecks check
  chordMessageChecks check

end KeyChordRegressions
