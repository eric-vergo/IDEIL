/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.TrustPrompt
import LeanTests.Support.Check
import LeanTests.Support.Events

/-!
# The quit key while a dialog is open

Run from `LeanTests/Gui.lean`'s `main`. VS Code quits on Cmd-Q while one of its dialogs is open
(observed on the pinned copy with its native dialogs, macOS's default: the copy exits and keeps
the unsaved buffer's backup; `docs/design/frame-pacing.md`). IDEiL's dialogs are its
own, so the reducer decides (`State.keyEvent`): the quit key (Ctrl-Q; Cmd-Q, which the menu bar
hands on as that key) closes a dialog that has no answer for it, unanswered, and runs the quit
command.

1. **Copies kept** (`backupsOn`): from the trust prompt and from a tab-close question, the quit key
   quits at once, keeping the copies, and nothing of the dialog's answers runs.
2. **No copies, a clean window**: it quits.
3. **No copies, an unsaved buffer**: the quit question replaces the dialog. The quit key on the
   quit question does nothing (a quit request never answers a quit question, as VS Code's modal
   dialog takes no quit shortcut): only its buttons answer it, and its Discard quits without
   saving.
-/

namespace QuitFromDialog

open LeanTests.Support (Check evs hasJob keys)
open LeanTests.TrustPrompt (base answered)
open Ideil.Term Ideil.UI

/-- Cmd-Q as the GUI's menu bar hands it on (`IdeilGui.Menu.eventOf`): Ctrl-Q with Cmd held. -/
def cmdQ : Event := .key (.ctrl 'q') { ctrl := true, cmd := true }

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  -- 1. copies kept: the trust prompt
  let (s, _) := answered base
  let s := { s with backupsOn := true }
  check "quit from a dialog: the trust prompt is up (the case under test)"
    ((s.dialog?.map (·.title)) == some TrustPrompt.title) ""
  let (s1, c1) := evs s [cmdQ]
  check "quit from a dialog: Cmd-Q on the trust prompt quits, keeping the copies, no answer"
    (c1.contains .quit && s1.quitKeeps && s1.dialog?.isNone &&
      !hasJob c1 (· matches .grantTrust ..)) s!"{repr c1}"
  -- a tab-close question (an unsaved tab closed), with copies kept
  let (d, _) := evs (base false) [.key (.char 'x') {}]
  let d := { d with backupsOn := true }
  let (d, _) := keys d [.ctrl 'w']
  check "quit from a dialog: the tab-close question is up (the case under test)"
    (d.dialog?.isSome && d.mode matches .confirmClose _) s!"{repr d.mode}"
  let (d1, c2) := evs d [cmdQ]
  check "quit from a dialog: Cmd-Q on the tab-close question quits, keeping the copies"
    (c2.contains .quit && d1.quitKeeps && d1.dialog?.isNone && !c2.contains .save) s!"{repr c2}"
  -- 2. no copies, a clean window
  let (s2, c3) := evs { s with backupsOn := false } [.key (.ctrl 'q') { ctrl := true }]
  check "quit from a dialog: Ctrl-Q on the trust prompt without copies, nothing unsaved: quits"
    (c3.contains .quit && s2.dialog?.isNone) s!"{repr c3}"
  -- 3. no copies, an unsaved buffer: the quit question, then its own answer
  let (u, _) := evs (base false) [.key (.char 'x') {}]
  let u := { u with backupsOn := false }
  let (u, _) := keys u [.ctrl 'w']
  let (u1, c4) := evs u [cmdQ]
  check "quit from a dialog: without copies, an unsaved buffer: the quit question replaces it"
    (!c4.contains .quit && u1.mode == .confirmQuit && u1.dialog?.isSome) s!"{repr u1.mode}"
  let (u5, c5) := evs u1 [cmdQ, cmdQ]
  check "quit from a dialog: Cmd-Q on the quit question does nothing; the question stays"
    (!c5.contains .quit && !c5.contains .saveAll && u5.dialog?.isSome && u5.mode == .confirmQuit)
    s!"{repr c5}"
  let (_, c5b) := evs u1 [.key .tab {}, .key .enter {}]
  check "quit from a dialog: its Discard quits without saving"
    (c5b.contains .quit && !c5b.contains .saveAll) s!"{repr c5b}"
  let (_, c6) := evs u1 [.key .enter {}]
  check "quit from a dialog: Save All on the quit question saves, then quits when each succeeded"
    (c6 == #[.saveAll, .quitIfSaved]) s!"{repr c6}"

end QuitFromDialog
