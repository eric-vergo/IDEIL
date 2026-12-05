/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Replace in Files: the buttons of its confirmation, through the shared loop

Replace in Files on a temporary workspace, through the shared loop of the shell
(`App.applyEvents`, its jobs and their answers), in the terminal and in the GUI. One tab is open
(`a.lean`); `b.lean`, the read-only `ro.lean` and `stale.lean` are only on disk.

1. The confirmation is the dialog `Replace in Files` with `[Replace 4] [Cancel]`.
2. **Cancel** (Right, then Enter on the Cancel button): the dialog closes, the app keeps running,
   no file on disk changes and the tab keeps its text.
3. **Replace** (Enter on the default button), after a line was put above the hit of
   `stale.lean` on disk: the app keeps running; the tab's text is replaced as one undo step and
   its file is not written; `b.lean` is replaced on disk; `ro.lean` and `stale.lean` stay as they
   were; the message says `Replaced 2 matches in 2 files` and names both files that did not
   change, with the reason.
4. The app takes the next key after the replace (F1 opens the command palette).
-/

namespace LeanTests.ReplaceInFilesDialog

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check withRtTempDir shellDrive)

/-- Key events for typing `t`. -/
def typing (t : String) : Array Event := t.toList.toArray.map fun c => .key (.char c) {}

/-- The title and the button labels of the open dialog, if any. -/
def dialogOf (s : State) : Option (String × Array String) :=
  s.dialog?.map fun d => (d.title, d.buttons.map (·.1))

/-- The steps of Replace in Files up to its confirmation: the command (Ctrl-Shift-H in the GUI,
the palette's command in the terminal), Enter on the query that the search left, then the
replacement `r` when it is not empty (else Enter on the replacement that the input holds). -/
def openConfirm (sh : Shell) (gui : Bool) (r : String) : IO Shell := do
  let start : Event := if gui then .key (.ctrl 'h') { ctrl := true, shift := true }
    else .app (.command .replaceInFiles)
  let sh ← shellDrive sh #[start, .key .enter {}]
  shellDrive sh (typing r ++ #[.key .enter {}])

/-- The checks for one front end (`gui`). -/
def checksFor (check : Check) (gui : Bool) : IO Unit := withRtTempDir fun root => do
  let tag := if gui then "gui" else "terminal"
  let (a, b, ro, st) := (root / "a.lean", root / "b.lean", root / "ro.lean", root / "stale.lean")
  IO.FS.writeFile a "def a := 1\n"
  IO.FS.writeFile b "def b := 2\n"
  IO.FS.writeFile ro "def r := 3\n"
  IO.FS.writeFile st "def s := 4\n"
  let r : IO.AccessRight := { read := true }
  IO.setAccessRights ro { user := r, group := r, other := r }
  let (d, buf) ← Document.load a
  let s : State := { docs := #[{ buf, doc := d }], cols := 120, rows := 30, isGui := gui,
                     tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "def" ++ #[.key .enter {}])
  let sh ← openConfirm sh gui "theorem_or_def"
  check s!"replace dialog ({tag}): the confirmation offers Replace 4 and Cancel"
    (dialogOf sh.st == some ("Replace in Files", #["Replace 4", "Cancel"]))
    s!"{dialogOf sh.st} {sh.st.message}"
  let disk ← [a, b, ro, st].mapM fun p => IO.FS.readFile p
  -- Cancel: the second button, by the keys
  let shC ← shellDrive sh #[.key .right {}, .key .enter {}]
  let diskC ← [a, b, ro, st].mapM fun p => IO.FS.readFile p
  check s!"replace dialog ({tag}): Cancel closes it, the app runs, no file changes"
    (shC.st.dialog?.isNone && !shC.quit && diskC == disk &&
      shC.st.docs[0]!.buf.lines == #["def a := 1"] && !shC.st.message.startsWith "Replaced")
    s!"{shC.quit} {diskC} {shC.st.message}"
  -- Replace: the replacement input holds the last one; a line goes above the hit of stale.lean
  let sh ← openConfirm shC gui ""
  let undo0 := sh.st.docs[0]!.undo.past.length
  IO.FS.writeFile st "-- a line above\ndef s := 4\n"
  let sh ← shellDrive sh #[.key .enter {}]
  let (ta, tb, tro, tst) :=
    (← IO.FS.readFile a, ← IO.FS.readFile b, ← IO.FS.readFile ro, ← IO.FS.readFile st)
  check s!"replace dialog ({tag}): Replace runs and the app keeps running"
    (sh.st.dialog?.isNone && !sh.quit) s!"{sh.quit} {dialogOf sh.st}"
  check s!"replace dialog ({tag}): the open tab is replaced as one undo step, its file not written"
    (sh.st.docs[0]!.buf.lines == #["theorem_or_def a := 1"] &&
      sh.st.docs[0]!.undo.past.length == undo0 + 1 && ta == "def a := 1\n")
    s!"{sh.st.docs[0]!.buf.lines} {ta.quote}"
  check s!"replace dialog ({tag}): the file on disk is replaced, the read-only and the changed not"
    (tb == "theorem_or_def b := 2\n" && tro == "def r := 3\n" &&
      tst == "-- a line above\ndef s := 4\n") s!"{tb.quote} {tro.quote} {tst.quote}"
  check s!"replace dialog ({tag}): the message counts the replaced and names the files not changed"
    (sh.st.message == "Replaced 2 matches in 2 files; not changed: ro.lean (read-only), \
      stale.lean (changed since the search)") sh.st.message
  let sh2 ← shellDrive sh #[.key (.fn 1) {}]
  check s!"replace dialog ({tag}): the app takes the next key (F1 opens the palette)"
    (!sh2.quit && sh2.st.overlay.isSome) s!"{sh2.quit}"

/-- The message of a replace names at most three files that it did not change, then the count of
the rest. -/
def textChecks (check : Check) : IO Unit := do
  let sk : Array (System.FilePath × String) :=
    #[("/w/a.lean", "read-only"), ("/w/s/b.lean", "changed on disk"),
      ("/w/c.lean", "not readable"), ("/w/d.lean", "read-only"), ("/w/e.lean", "read-only")]
  check "replace message: none skipped adds nothing" (State.notChangedText "/w" #[] == "") ""
  check "replace message: three files named, then the count of the rest"
    (State.notChangedText "/w" sk == "; not changed: a.lean (read-only), s/b.lean (changed on \
      disk), c.lean (not readable), and 2 more") (State.notChangedText "/w" sk)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  textChecks check
  checksFor check false
  checksFor check true

end LeanTests.ReplaceInFilesDialog
