/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App.Terminal
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Mouse
import LeanTests.QuitRule
import LeanTests.PixelChrome

/-!
# The multi-line paste warning of the terminal panel

Run from the stub suite. A paste into the terminal panel's shell, the way a user pastes it
(`Key.paste` through `update`), follows the rule of VS Code's `shouldPasteTerminalText`
(`terminal.integrated.enableMultiLinePasteWarning`, IDEiL's setting `enableMultiLinePasteWarning`):

1. **The rule** (`rule`): a text of one line goes to the shell at once. With `auto`, the default,
   a text of more lines goes at once when the shell turned bracketed paste on; without it, a text
   of two lines whose second line is blank sends its first line alone (no line end, so nothing
   runs), and any other text of more lines asks first and sends nothing. `always` asks also under
   bracketed paste and for a blank second line; `never` never asks. The file's `true` and `on`
   read as `auto`, `false` and `off` as `never` (VS Code's old values), and an unknown value as
   `auto`. A carriage return alone also starts a line, since without bracketed paste it is
   Enter. Without bracketed paste, a text that holds a control character other than a tab (a C0
   control or DEL; Ctrl-O runs the line in zsh and bash) also asks, on one line too and with a
   blank second line, with `auto` and `always`; under bracketed paste, where it goes as its
   picture, it goes at once; `never` sends it at once.
2. **The question** (`question`): VS Code's message with the count of lines, `Preview:` with the
   first three lines, each cut at 30 characters with `…`, and `…` when more follow; the buttons
   Paste, Paste as one line and Cancel, Paste selected; a check box *Do not ask me again* under
   the text. Paste sends the text, and leaves the setting as it was when the box is not ticked;
   Paste as one line sends it without its line breaks; Cancel and Esc send nothing. A control
   character of the text shows in the preview as its picture. For a text with a control
   character, the question names that reason on a line of its own, and a text of one line offers
   Paste and Cancel only; Paste sends the control as typed.
3. **Do not ask me again** (`dontAsk`): the box, ticked by keys (Tab to it, Space) or by a click
   (on its cell, or in the GUI's pixel chrome on its drawn box), shows `[x]`; with it ticked,
   Paste and Paste as one line set the setting to `never`, which the config file then holds and
   which the next paste follows. Cancel leaves the setting as it was.
-/

namespace LeanTests.TerminalPasteWarning

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs)

/-- The bytes that the reducer sends to the shell of terminal 1 in `cs`, as text. -/
private def sent (cs : Array Cmd) : Array String :=
  cs.filterMap fun | .io (.ptyInput 1 b) => some (String.fromUTF8! b.data) | _ => none

/-- A state with the terminal panel open on a live shell (terminal 1) that printed `out`, in the
GUI or the terminal UI, and the config file `config` read at start. -/
private def withShell (out : String) (gui := true) (config := "") : State :=
  let s0 : State := { State.ofDoc { buf := Buffer.ofString "def a := 1" } 80 24 with isGui := gui }
  let s0 := s0.withConfig (some (some (UIConfig.ofText config)))
  (evs s0 [.key (.char '`') { alt := true }, .app (.ptySpawned 1 true ""),
    .app (.ptyOutput 1 ⟨out.toUTF8⟩)]).1

/-- What the shell's own escape turns bracketed paste on with. -/
private def bracketedOn : String := "\x1b[?2004h"

/-- A paste of `text` into `s`: the state, the texts sent to the shell, and the body of the
question that opened (empty without one). -/
private def pasteInto (s : State) (text : String) : State × Array String × Array String :=
  let (s', cs) := update s (.key (.paste text))
  (s', sent cs, (s'.dialog?.map (·.body)).getD #[])

/-- VS Code's question for `n` lines. -/
private def askText (n : Nat) : String :=
  s!"Are you sure you want to paste {n} lines of text into the terminal?"

/-- The question for a text of `n` lines that holds a control character. -/
private def ctrlAskText (n : Nat) : String :=
  if n == 1 then "Are you sure you want to paste text with control characters into the terminal?"
  else s!"Are you sure you want to paste {n} lines of text with control characters into the \
    terminal?"

/-- The line under the question for a text that holds a control character. -/
private def ctrlNote : String :=
  "Without bracketed paste, the shell reads each control character as a key, which can run a \
    command."

/-- The setting as the config file would hold it. -/
private def savedSetting (s : State) : Option String :=
  s.uiConfig.toLines.findSome? fun l =>
    if l.startsWith "enableMultiLinePasteWarning = " then
      some (l.drop "enableMultiLinePasteWarning = ".length).toString
    else none

/-- The checks of item 1 of the module docstring. -/
def rule (check : Check) : IO Unit := do
  let plain := withShell "$ "
  let br := withShell s!"{bracketedOn}$ "
  let (_, one, q1) := pasteInto plain "echo one"
  check "rule: a text of one line goes to the shell at once"
    (one == #["echo one"] && q1.isEmpty) s!"{one} {q1}"
  let (_, two, q2) := pasteInto plain "echo one\ntouch x\n"
  check "rule: without bracketed paste a text of more lines asks first and sends nothing"
    (two.isEmpty && q2[0]? == some (askText 3)) s!"{two} {q2}"
  let (_, cr, qcr) := pasteInto plain "echo one\rtouch x"
  check "rule: a carriage return alone starts a line"
    (cr.isEmpty && qcr[0]? == some (askText 2)) s!"{cr} {qcr}"
  let (_, crlf, qcrlf) := pasteInto plain "a\r\nb"
  check "rule: CR LF is one line break" (crlf.isEmpty && qcrlf[0]? == some (askText 2))
    s!"{qcrlf}"
  let trailing := ["ls\n", "ls\r\n", "ls\r", "ls\n \t"].map fun t => (pasteInto plain t).2.1
  check "rule: two lines whose second is blank send the first alone, without a line end"
    (trailing.all (· == #["ls"])) s!"{trailing}"
  let (_, bs, bq) := pasteInto br "echo one\ntouch x\n"
  check "rule: under bracketed paste a text of more lines goes at once"
    (bs == #["\x1b[200~echo one\ntouch x\n\x1b[201~"] && bq.isEmpty) s!"{bs} {bq}"
  let always := withShell s!"{bracketedOn}$ " (config := "enableMultiLinePasteWarning = always")
  let (_, as, aq) := pasteInto always "echo one\ntouch x\n"
  let (_, at2, aq2) := pasteInto always "ls\n"
  let (_, a1, aq1) := pasteInto always "ls"
  check "rule: always asks also under bracketed paste and for a blank second line, not for one"
    (as.isEmpty && aq[0]? == some (askText 3) && at2.isEmpty && aq2[0]? == some (askText 2) &&
      a1 == #["\x1b[200~ls\x1b[201~"] && aq1.isEmpty) s!"{as} {aq} {at2} {aq2} {a1}"
  let never := withShell "$ " (config := "enableMultiLinePasteWarning = never")
  let (_, ns, nq) := pasteInto never "echo one\ntouch x\n"
  check "rule: never sends at once" (ns == #["echo one\rtouch x\r"] && nq.isEmpty) s!"{ns} {nq}"
  let olds := [("true", false), ("on", false), ("false", true), ("off", true), ("sometimes", false)]
  let bad := olds.filter fun (v, atOnce) =>
    let (_, ss, _) := pasteInto (withShell "$ " (config := s!"enableMultiLinePasteWarning = {v}"))
      "a\nb"
    (ss.size == 1) != atOnce
  check "rule: true and on read as auto, false and off as never, an unknown value as auto"
    bad.isEmpty s!"{bad}"
  -- a control character without bracketed paste: Ctrl-O runs the line in zsh and bash
  let ctrls := ["touch x\x0f", "touch x\x0f\n", "a\x7fb", "a\x1bb", "a\x03b"]
  let asked := ctrls.map fun t => let (_, ss, qq) := pasteInto plain t; (ss, qq[0]?)
  check "rule: without bracketed paste a control character but a tab asks first, also on one line \
      and with a blank second line, and sends nothing"
    (asked == [(#[], some (ctrlAskText 1)), (#[], some (ctrlAskText 2)),
      (#[], some (ctrlAskText 1)), (#[], some (ctrlAskText 1)), (#[], some (ctrlAskText 1))])
    s!"{asked}"
  let (_, tabS, tabQ) := pasteInto plain "a\tb"
  let (_, bctl, bctlQ) := pasteInto br "touch x\x0f"
  let (_, actl, actlQ) := pasteInto always "touch x\x0f"
  let (_, nctl, nctlQ) := pasteInto never "touch x\x0f"
  check "rule: a tab goes at once; under bracketed paste a control goes at once as its picture, \
      with always too; never sends at once"
    (tabS == #["a\tb"] && tabQ.isEmpty && bctl == #["\x1b[200~touch x␏\x1b[201~"] &&
      bctlQ.isEmpty && actl == #["\x1b[200~touch x␏\x1b[201~"] && actlQ.isEmpty &&
      nctl == #["touch x\x0f"] && nctlQ.isEmpty) s!"{tabS} {bctl} {actl} {nctl}"

/-- The checks of item 2 of the module docstring. -/
def question (check : Check) : IO Unit := do
  let plain := withShell "$ "
  let text := "echo one\ntouch x\n"
  let (q, _, body) := pasteInto plain text
  let labels := (q.dialog?.map fun d => d.buttons.map (·.1)).getD #[]
  check "question: VS Code's message, the preview, the three buttons with Paste selected"
    (body == #[askText 3, "Preview:", "echo one", "touch x", ""] &&
      labels == #["Paste", "Paste as one line", "Cancel"] && (q.dialog?.map (·.sel)) == some 0)
    s!"{body} {labels}"
  let (cq, _, cb) := pasteInto plain "touch x\x0f"
  let cl := (cq.dialog?.map fun d => d.buttons.map (·.1)).getD #[]
  let (mq, _, mb) := pasteInto plain "echo one\x0f\ntouch x"
  let ml := (mq.dialog?.map fun d => d.buttons.map (·.1)).getD #[]
  check "question: a control character is the reason the question names; the preview shows it as \
      its picture; one line offers Paste and Cancel, more lines also Paste as one line"
    (cb == #[ctrlAskText 1, ctrlNote, "Preview:", "touch x␏"] && cl == #["Paste", "Cancel"] &&
      mb == #[ctrlAskText 2, ctrlNote, "Preview:", "echo one␏", "touch x"] &&
      ml == #["Paste", "Paste as one line", "Cancel"]) s!"{cb} {cl} {mb} {ml}"
  let (_, cs) := update cq (.key .enter)
  check "question: Paste sends a control character as typed" (sent cs == #["touch x\x0f"])
    s!"{sent cs}"
  let long := "0123456789012345678901234567890123456789\nb\nc\nd\ne"
  let (_, _, lb) := pasteInto plain long
  check "question: three lines in the preview, each cut at 30 characters, and … when more follow"
    (lb == #[askText 5, "Preview:", "012345678901234567890123456789…", "b", "c", "…"]) s!"{lb}"
  let (_, _, cb) := pasteInto plain "a\x1b[2Jb\nc"
  check "question: a control character of the text shows in the preview as its picture"
    (cb[2]? == some "a␛[2Jb") s!"{cb}"
  let (se, ce) := update q (.key .enter)
  check "question: Paste sends the text; without the tick the setting stays"
    (sent ce == #["echo one\rtouch x\r"] && savedSetting se == none) s!"{sent ce}"
  let (_, c1) := evs q [.key .tab, .key .enter]
  check "question: Paste as one line sends it without its line breaks"
    (sent c1 == #["echo onetouch x"]) s!"{sent c1}"
  let (qe, cesc) := update q (.key .esc)
  let (qc, ccan) := evs q [.key .tab, .key .tab, .key .enter]
  check "question: Esc and Cancel send nothing and close it"
    ((sent cesc).isEmpty && (sent ccan).isEmpty && qe.overlay.isNone && qc.overlay.isNone)
    s!"{sent cesc} {sent ccan}"
  let tq := (update (withShell "$ " (gui := false)) (.key (.paste text))).1
  let rows := LeanTests.QuitRuleChecks.screenRows tq
  check "question: the terminal UI draws the message and an unticked box"
    (rows.any (·.contains (askText 3)) && rows.any (·.contains "[ ] Do not ask me again"))
    s!"{rows}"

/-- The checks of item 3 of the module docstring. -/
def dontAsk (check : Check) : IO Unit := do
  let text := "echo one\ntouch x\n"
  for gui in [true, false] do
    let ui := if gui then "GUI" else "terminal UI"
    let (q, _, _) := pasteInto (withShell "$ " (gui := gui)) text
    -- Tab past the three buttons to the box, Space ticks it, Tab wraps to Paste
    let (qk, _) := evs q [.key .tab, .key .tab, .key .tab, .key (.char ' ')]
    let rows := LeanTests.QuitRuleChecks.screenRows qk
    let (sk, ck) := evs qk [.key .tab, .key .enter]
    let (_, again, aq) := pasteInto sk text
    check s!"do not ask: {ui}: ticked by keys, Paste sends and sets never, the next paste \
        follows it"
      (rows.any (·.contains "[x] Do not ask me again") && sent ck == #["echo one\rtouch x\r"] &&
        savedSetting sk == some "never" && again == #["echo one\rtouch x\r"] && aq.isEmpty)
      s!"{sent ck} {savedSetting sk} {again} {aq}"
    let rc := ((q.dialog?.map fun d => d.rect q.cols q.rows)).getD ⟨0, 0, 0, 0⟩
    let (qm, _) := evs q (LeanTests.Support.Mouse.click (rc.x + 3) (rc.y + rc.h - 3))
    let (sm, cm) := evs qm [.key .tab, .key .enter]
    check s!"do not ask: {ui}: ticked by a click, Paste as one line also sets never"
      (sent cm == #["echo onetouch x"] && savedSetting sm == some "never") s!"{savedSetting sm}"
    let (sc, cc) := evs qk [.key .esc]
    check s!"do not ask: {ui}: ticked, then Cancel: the setting stays"
      ((sent cc).isEmpty && savedSetting sc == none && (pasteInto sc text).2.1.isEmpty)
      s!"{savedSetting sc}"
  -- the GUI with pixel chrome: the point of the drawn box stands for its cell; a press ticks it
  let px := PixelChrome.guiDocs 1280 800 #["/w/a.lean"]
  let pq := px.openDialog (PasteWarning.dialog (PasteWarning.lines text))
  let ticked : Option State := do
    let G ← PxDialog.geo? pq
    let r ← G.check?
    let (c, row) ← PxDialog.cellAt? pq (r.x + 4) (r.y + r.h / 2)
    return (evs pq [.mouse { kind := .press, button := .left, col := c, row }]).1
  let label := (PxDialog.dialogOps pq).any fun op =>
    match op with
    | .text _ _ t _ _ _ => t == "Do not ask me again"
    | _ => false
  check "do not ask: GUI pixels: the box is drawn with its label, and a press on it ticks it"
    (label && (ticked.bind (·.dialog?)).any (·.checked)) ""

end LeanTests.TerminalPasteWarning
