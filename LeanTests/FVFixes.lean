/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Keys
import IdeilGui.Loop
import Ideil.UI.EngineBridge
import LeanTests.Support

/-!
# QA fixes: end-of-round verification of the third round

Regression checks for the fixes after the end-of-round verification of the third round (the rows
of `docs/qa/BUGS.md`), run from `LeanTests/Gui.lean`'s `main` on pure state and the stub backend.
The engine side (the `Try exact? here` search, the watchdog rule) is in `LeanTests/Engine.lean`
and `tests/engine/run.sh`.

## References

* `docs/decisions/WP3-FV-fixes.md`
-/

namespace FVFixes

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def keyOf (s : String) : Option InputEvent := (Input.decodeStringEv s)[0]?

/-- The regression checks of the end-of-round verification of the third round. -/
def run (check : Check) : IO Unit := do
  -- Terminal.app's Shift-F5..F12 (VT220 F13..F20 numbering, measured with `cat -v`)
  let esc := "\x1b["
  let shifted := [(25, 5), (26, 6), (28, 7), (29, 8), (31, 9), (32, 10), (33, 11), (34, 12)]
  for (code, n) in shifted do
    let e := keyOf s!"{esc}{code}~"
    check s!"QA6-519: ESC [{code}~ decodes to Shift-F{n}"
      (e == some (.key (.fn n) { shift := true }) && (Input.decodeStringEv s!"{esc}{code}~").size ==
        1)
      s!"{repr e}"
  -- with an xterm modifier on top (Ctrl-Shift-F10 from a profile that adds it): shift stays
  check "QA6-519: ESC [32;5~ is Ctrl-Shift-F10"
    (keyOf s!"{esc}32;5~" == some (.key (.fn 10) { shift := true, ctrl := true }))
      s!"{repr (keyOf s!"{esc}32;5~")}"
  -- the existing forms are unchanged
  check "QA6-519: xterm ESC [21;2~ is still Shift-F10"
    (keyOf s!"{esc}21;2~" == some (.key (.fn 10) { shift := true })) ""
  check "QA6-519: ESC [21~ is still F10" (keyOf s!"{esc}21~" == some (.key (.fn 10) {})) ""
  check "QA6-519: ESC [23~ / [24~ are still F11 / F12"
    (keyOf s!"{esc}23~" == some (.key (.fn 11) {}) && keyOf s!"{esc}24~" == some (.key (.fn 12) {}))
      ""
  check "QA6-519: ESC [15~ is still F5" (keyOf s!"{esc}15~" == some (.key (.fn 5) {})) ""
  -- and the key map sends Terminal.app's Shift-F10 to the context menu
  let some e32 := keyOf s!"{esc}32~" | check "QA6-519: decode" false ""; return
  let ed : EditorDoc :=
    { buf := (Buffer.ofString "theorem t : True := trivial\n").setCursor ⟨0, 9⟩ }
  let s0 := (State.ofDoc ed 100 30).ensureVisible
  let (s1, _) := update s0 (Event.ofInput e32)
  check "QA6-519: ESC [32~ in the editor opens the context menu"
    (match s1.overlay with | some (.contextMenu _) => true | _ => false)
      s!"{repr (s1.overlay.isSome)}"

  -- `Try exact? here` on a `sorry`
  let text := "theorem t (a b : Nat) : a + b = b + a := by sorry\n"
  let place : UICodeAction :=
    { title := CodeActions.tryExactTitle, kind? := some "quickfix", runAt? := some ⟨0, 44⟩ }
  let mk : UICodeAction :=
    { title := "Make implicit: {a b : Nat}", kind? := some "refactor",
      edits := #[{ start := ⟨0, 10⟩, stop := ⟨0, 21⟩, newText := "{a b : Nat}" }] }
  let found : UICodeAction :=
    { title := "Try this: exact Nat.add_comm a b", kind? := some "quickfix", isPreferred := true,
      edits := #[{ start := ⟨0, 44⟩, stop := ⟨0, 49⟩, newText := "exact Nat.add_comm a b" }] }
  let d0 : EditorDoc :=
    { buf := (Buffer.ofString text).setCursor ⟨0, 45⟩, doc := { path := "/t/s.lean" } }
  let d0 := { d0 with codeActions := some (0, 0, #[mk, place]) }
  let a0 := State.ofDoc d0 120 24
  let answer (s : State) (id : Nat) (cas : Array UICodeAction) : State :=
    (update (s.applyEngineUpdate { path := some "/t/s.lean", codeActions := some (id, cas) })
      (.tick (s.nowMs + 1))).1
  let (a1, _) := update a0 (.key .enter { alt := true })
  let labels (s : State) : Array String := match s.overlay with
    | some (.quickPick q) => q.items.map (·.label) | _ => #[]
  check "QA6-522: Alt-Enter on sorry lists Try exact? here"
    ((labels a1).contains CodeActions.tryExactTitle) s!"{labels a1}"
  -- choose it: a point request at the `sorry`, nothing edited yet
  let idx := (labels a1).findIdx? (· == CodeActions.tryExactTitle) |>.getD 0
  let mut aD := a1
  for _ in [0:idx] do aD := (update aD (.key .down {})).1
  let (a2, _) := update aD (.key .enter {})
  check "QA6-522: choosing it asks the engine at the sorry (point request)"
    (a2.navReq?.any (fun r => r.point && r.pos == ⟨0, 44⟩ && r.kind == .codeActions 0 && !r.auto) &&
      a2.buf.getLine 0 == text.trimAsciiEnd.toString && a2.message ==
        CodeActions.exactRunningMessage)
    s!"{repr a2.navReq?} {a2.message}"
  -- the answer: the pick opens with the suggestion first; Enter applies it
  let a3 := answer a2 a2.navReqId #[found]
  check "QA6-522: the Try this suggestion is offered" ((labels a3)[0]? == some found.title &&
    (labels a3).contains mk.title && !(labels a3).contains CodeActions.tryExactTitle)
      s!"{labels a3}"
  let (a4, _) := update a3 (.key .enter {})
  check "QA6-522: applying it inserts Nat.add_comm"
    (a4.buf.getLine 0 == "theorem t (a b : Nat) : a + b = b + a := by exact Nat.add_comm a b" &&
      a4.message == s!"Applied: {found.title}") s!"{a4.buf.getLine 0} / {a4.message}"
  -- nothing found: the status bar says so, no pick
  let nothing : UICodeAction :=
    { title := CodeActions.tryExactTitle, kind? := some "quickfix",
      unavailable? := some "exact? found nothing" }
  let a5 := answer a2 a2.navReqId #[nothing]
  check "QA6-522: exact? found nothing goes to the status bar"
    (a5.message == "exact? found nothing" &&
    a5.overlay.isNone) s!"{a5.message}"
  -- the bridge's conversion keeps `runAt?`
  let ec : Ideil.Engine.CodeAction := { title := "Try exact? here", runAt? := some ⟨3, 7⟩ }
  check "QA6-522: uiCodeActionOf keeps runAt?" ((EngineBridge.uiCodeActionOf ec).runAt? ==
    some ⟨3, 7⟩) ""
  -- GUI stub: Alt-Enter shows the title in the quick pick
  let g0 := { a0 with isGui := true }.initTheme {}
  let tr ← Stub.new 120 24
  tr.events.set (Keys.decodeEvents #[257 ||| Keys.altBit])
  let some sh ← step (Stub.backend tr) {} { st := g0 } | check "QA6-522 GUI step" false ""; return
  let some _ ← step (Stub.backend tr) {} sh | check "QA6-522 GUI step 2" false ""; return
  let log ← Stub.take tr
  check "QA6-522: GUI Alt-Enter draws Try exact? here in the Quick Fix pick"
    ((labels sh.st).contains CodeActions.tryExactTitle &&
      log.any fun l => (l.splitOn "Try exact? here").length > 1)
    s!"{labels sh.st}"

  -- F5 (tree refresh) scans the workspace again for quick open; a first save joins it
  let td : EditorDoc := { buf := Buffer.ofString "x\n", doc := { path := "/w/A.lean" } }
  let q0 : State := { docs := #[td], cols := 120, rows := 30, tree := { root := "/w", cwd := "/w" },
                      scan := some #["A.lean"] }
  let (q1, cs) := q0.refreshTree
  check "QA6-521: F5 rescans the workspace for quick open"
    (cs.contains (.io (.scanWorkspace "/w")) && q1.scanPending) s!"{repr cs}"
  let (_, cs0) := { q0 with scan := none }.refreshTree
  check "QA6-521: no scan yet, F5 does not start one" (!cs0.contains (.io (.scanWorkspace "/w"))) ""
  let q2 := q0.markSaved { path := "/w/Sub/VTmp.lean" }
  check "QA6-521: a file saved under the root joins the quick-open list"
    (q2.scan == some #["A.lean", "Sub/VTmp.lean"]) s!"{repr q2.scan}"
  check "QA6-521: saving it again adds nothing"
    ((q2.markSaved { path := "/w/Sub/VTmp.lean" }).scan == some #["A.lean", "Sub/VTmp.lean"]) ""
  check "QA6-521: a file outside the root is not added"
    ((q0.markSaved { path := "/elsewhere/B.lean" }).scan == some #["A.lean"]) ""

  -- markdown escapes in hover docstrings
  let raw :=
    "The `k`-th binary digit \\(indexed from `k = 0`\\) of \\[x\\] \\*bold\\* a\\_b; `\\(code\\)` \
    c:\\\\ d"
  let want :=
    "The `k`-th binary digit (indexed from `k = 0`) of [x] *bold* a_b; `\\(code\\)` c:\\ d"
  check "QA6-523: unescapeMd drops markdown escapes outside code spans"
    (Hover.unescapeMd raw == want) (Hover.unescapeMd raw)
  check "QA6-523: a lone backslash and letters stay" (Hover.unescapeMd "a \\n b \\" == "a \\n b \\")
    ""
  let h : UIHover := { signature := "Real.rokickiDigit : ℕ → ℕ", doc := "digit \\(that is, …\\)" }
  let (ls, _) := Hover.layoutLines h
  check "QA6-523: the hover box shows the unescaped docstring"
    (ls.contains "digit (that is, …)") s!"{ls}"

end FVFixes
