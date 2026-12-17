/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel
import Ideil.UI.PxDialog
import Ideil.Project.Search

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
    (sh.st.message == "Replaced 2 matches in 2 files; not replaced: ro.lean (read-only), \
      stale.lean (changed since the search)") sh.st.message
  let sh2 ← shellDrive sh #[.key (.fn 1) {}]
  check s!"replace dialog ({tag}): the app takes the next key (F1 opens the palette)"
    (!sh2.quit && sh2.st.overlay.isSome) s!"{sh2.quit}"

/-- The message of a replace names at most three files that it did not change, then the count of
the rest. -/
def textChecks (check : Check) : IO Unit := do
  let e (p why : String) : NotReplaced := { path := p, missed := 1, planned := 1, why }
  let sk : Array NotReplaced :=
    #[e "/w/a.lean" "read-only", e "/w/s/b.lean" "changed on disk", e "/w/c.lean" "not readable",
      e "/w/d.lean" "read-only", { e "/w/e.lean" "read-only" with missed := 2, planned := 2 }]
  check "replace message: none skipped adds nothing" (State.notChangedText "/w" #[] == "") ""
  check "replace message: three files named, then the count of the rest and of their matches"
    (State.notChangedText "/w" sk == "; not replaced: a.lean (read-only), c.lean (not readable), \
      d.lean (read-only), and 2 more (3 matches)") (State.notChangedText "/w" sk)

/-- The matches that the message of a replace accounts for: the count after `Replaced`, and for
each file that it names, the matches that IDEiL did not replace (`(k of n matches: …)`,
`(k matches: …)`, otherwise one), and the matches of `and N more (K matches)`. -/
def accounted (msg : String) : Nat := Id.run do
  let num (t : String) : Nat := (t.takeWhile Char.isDigit).copy.toNat!
  let replaced := num ((msg.drop "Replaced ".length).copy)
  let some rest := (msg.splitOn "; not replaced: ")[1]? | return replaced
  let (named, more) := match rest.splitOn ", and " with
    | [n, m] => (n, some m)
    | _ => (rest, none)
  let mut n := replaced
  for item in named.splitOn "), " do
    let inner := (item.splitOn " (").getLast!
    n := n + (if inner.front.isDigit then num inner else 1)
  if let some m := more then
    n := n + num ((m.splitOn "(")[1]!)
  return n

/-- A file deleted between the search and the replace is named `no longer there`, and the replace
does not create it again. -/
def goneChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  IO.FS.writeFile (root / "a.lean") "needle a\n"
  IO.FS.writeFile (root / "gone.lean") "needle gone\n"
  let q : SearchQuery := { text := "needle" }
  let (hits, _) ← Ideil.Project.Search.searchFiles root q
  IO.FS.removeFile (root / "gone.lean")
  let (files, n, sk) ← Ideil.Project.Search.replaceOnDiskReport root hits "pin" q
  check "replace on disk: a file deleted after the search is named no longer there"
    (files == 1 && n == 1 && sk.map (·.why) == #["no longer there"] &&
      State.notChangedText root sk == "; not replaced: gone.lean (no longer there)")
    s!"{files} {n} {repr sk}"
  check "replace on disk: a file deleted after the search is not created again"
    (!(← (root / "gone.lean").pathExists) &&
      (← IO.FS.readFile (root / "a.lean")) == "pin a\n") ""
  -- the write itself: a file deleted after its load is not created by a write that must not create
  IO.FS.writeFile (root / "late.lean") "needle late\n"
  let (d, b) ← Document.load (root / "late.lean")
  IO.FS.removeFile (root / "late.lean")
  let r ← Document.save d b (create := false)
  let absent := match r with | .changedOnDisk .absent => true | _ => false
  check "replace on disk: the write does not create a file deleted after its load"
    (absent && !(← (root / "late.lean").pathExists)) ""
  -- deleted after the writer's own first look (between `observe` and the replace): no longer
  -- there, not an error of the write
  IO.FS.writeFile (root / "racy.lean") "needle racy\n"
  let (rh, _) ← Ideil.Project.Search.searchFiles root q
  let rh := rh.filter (·.path == root / "racy.lean")
  Ideil.Rt.TestHooks.saveStandIn.set (some fun step p => do
    if step == "found" then IO.FS.removeFile p)
  let (rf, rn, rsk) ← try Ideil.Project.Search.replaceOnDiskReport root rh "pin" q
    finally Ideil.Rt.TestHooks.saveStandIn.set none
  check "replace on disk: a file deleted after the writer's first look is named no longer there"
    (rf == 0 && rn == 0 && rsk.map (·.why) == #["no longer there"] &&
      !(← (root / "racy.lean").pathExists)) s!"{rf} {rn} {repr rsk}"
  -- a symbolic link to nothing inside the workspace, put in after the search: a link to nothing
  IO.FS.writeFile (root / "dangle.lean") "needle dangle\n"
  let (dh, _) ← Ideil.Project.Search.searchFiles root q
  let dh := dh.filter (·.path == root / "dangle.lean")
  IO.FS.removeFile (root / "dangle.lean")
  discard <| Ideil.Rt.IO.runUngated
    { cmd := "ln",
      args := #["-s", (root / "nothing.lean").toString, (root / "dangle.lean").toString] }
  let (df, _, dsk) ← Ideil.Project.Search.replaceOnDiskReport root dh "pin" q
  check "replace on disk: a link to nothing inside the workspace is named so"
    (df == 0 && dsk.map (·.why) == #["a link to nothing"] &&
      !(← (root / "nothing.lean").pathExists)) s!"{df} {repr dsk}"

/-- The case of a review: a search finds 13 matches in 9 files (two in the open tab, one of them
only in its buffer). Then, on disk, a line goes above the hit of `allstale.lean`, the first of the
two hits of `partstale.lean` changes, and `becomes.lean` becomes a link to a file outside the
workspace; `ro.lean` is read-only. The replace changes 9 matches in 6 files. Its message names the
partly replaced file first, with its count, and the replaced matches and the matches of the named
files add up to the 13 of the dialog. -/
def partStaleChecks (check : Check) : IO Unit := withRtTempDir fun base => do
  let root := base / "proj"
  IO.FS.createDirAll root
  IO.FS.createDirAll (base / "outside")
  IO.FS.writeFile (base / "outside" / "target.lean") "needle becomes\n"
  let w (n t : String) := IO.FS.writeFile (root / n) t
  w "a.lean" "def needle := 1\n"
  w "allstale.lean" "needle one\n"
  w "partstale.lean" "needle top\nkeep\nneedle bottom\n"
  w "ro.lean" "needle ro\n"
  w "crlf.txt" "needle\r\nneedle two\r\n"
  w "nofinal.txt" "last needle"
  w "twice.lean" "needle needle\n"
  w "becomes.lean" "needle becomes\n"
  w "long.txt" (String.ofList (List.replicate 2000 'x') ++ " needle tail\n")
  let r : IO.AccessRight := { read := true }
  IO.setAccessRights (root / "ro.lean") { user := r, group := r, other := r }
  let (d, buf) ← Document.load (root / "a.lean")
  let buf := { buf with lines := #["def needle := 1", "needle added"] }
  let s : State := { docs := #[{ buf, doc := d }], cols := 200, rows := 30,
                     tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "needle" ++ #[.key .enter {}])
  w "allstale.lean" "inserted\nneedle one\n"
  w "partstale.lean" "needle TOP CHANGED\nkeep\nneedle bottom\n"
  IO.FS.removeFile (root / "becomes.lean")
  discard <| IO.Process.output
    { cmd := "/bin/ln",
      args := #["-s", "../outside/target.lean", (root / "becomes.lean").toString] }
  let sh ← openConfirm sh false "pin"
  check "replace arithmetic: the dialog counts 13 matches in 9 files"
    (dialogOf sh.st == some ("Replace in Files", #["Replace 13", "Cancel"])) s!"{dialogOf sh.st}"
  let sh ← shellDrive sh #[.key .enter {}]
  let msg := sh.st.message
  check "replace arithmetic: the message names the partly replaced file first, with its count"
    (msg == "Replaced 9 matches in 6 files; not replaced: partstale.lean (1 of 2 matches: lines \
      changed since the search), allstale.lean (changed since the search), becomes.lean (outside \
      the workspace), and 1 more (1 match)") msg
  check "replace arithmetic: replaced and named matches add up to the dialog's 13"
    (accounted msg == 13) s!"{accounted msg} {msg}"
  check "replace arithmetic: the partly stale file has its current hit replaced, the changed not"
    ((← IO.FS.readFile (root / "partstale.lean")) == "needle TOP CHANGED\nkeep\npin bottom\n" &&
      (← IO.FS.readFile (base / "outside" / "target.lean")) == "needle becomes\n") ""

/-- A tab open read-only (here a definition target) is in the dialog's count, which says how many
of its matches IDEiL does not replace; the button and the message count only what is replaced, and
the message names the tab's file `open read-only`. -/
def readOnlyTabChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let (a, ro, b) := (root / "a.lean", root / "rotab.lean", root / "b.lean")
  IO.FS.writeFile a "def a := 1\n"
  IO.FS.writeFile ro "def r := 1\n"
  IO.FS.writeFile b "def b := 2\n"
  let (da, ba) ← Document.load a
  let (dr, br) ← Document.load ro
  let docs : Array EditorDoc :=
    #[{ buf := ba, doc := da }, { buf := br, doc := dr, readOnly := true }]
  let s : State := { docs, cols := 160, rows := 30, tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "def" ++ #[.key .enter {}])
  let sh ← openConfirm sh false "theorem_or_def"
  let body := (sh.st.dialog?.map (·.body)).getD #[]
  check "replace read-only tab: the dialog counts every match and names the read-only part"
    (body == #["Replace \"def\" → \"theorem_or_def\": 3 matches in 3 files?",
      "Not replaced (open read-only): 1 match in rotab.lean"]) s!"{body}"
  check "replace read-only tab: the button counts what is replaced"
    (dialogOf sh.st == some ("Replace in Files", #["Replace 2", "Cancel"])) s!"{dialogOf sh.st}"
  let sh ← shellDrive sh #[.key .enter {}]
  check "replace read-only tab: the message names the read-only file, the counts add up"
    (sh.st.message == "Replaced 2 matches in 2 files; not replaced: rotab.lean (open read-only)" &&
      accounted sh.st.message == 3) sh.st.message
  check "replace read-only tab: the tab and its file keep their text"
    (sh.st.docs[1]!.buf.lines == #["def r := 1"] && (← IO.FS.readFile ro) == "def r := 1\n" &&
      (← IO.FS.readFile b) == "theorem_or_def b := 2\n") s!"{sh.st.docs[1]!.buf.lines}"

/-- A file name in the message: at most `State.nameMax` characters (the middle cut with `…`), and
no control character, in the text that both front ends draw (the message, and the lines of the
toast of the GUI). -/
def nameChecks (check : Check) : IO Unit := do
  let long := String.ofList (List.replicate 300 'n') ++ ".lean"
  let e (p why : String) : NotReplaced := { path := p, missed := 1, planned := 1, why }
  let sk := #[e "/w/ev\x1b[31mil.lean" "read-only", e "/w/bell\x07x.lean" "read-only",
    e "/w/nl\nname.lean" "read-only", e s!"/w/{long}" "read-only"]
  let t1 := State.notChangedText "/w" sk
  let t2 := State.notChangedText "/w" (sk.extract 3 4)
  let ctl (c : Char) := c.toNat < 0x20 || c.toNat == 0x7f
  check "replace message: ESC, BEL and newline in a name show as their pictures"
    (!t1.any ctl && (t1.splitOn "ev␛[31mil.lean").length == 2 &&
      (t1.splitOn "bell␇x.lean").length == 2 && (t1.splitOn "nl␊name.lean").length == 2) t1
  let shown := ((t2.drop "; not replaced: ".length).copy.splitOn " (")[0]!
  check s!"replace message: a 300-character name shows as {State.nameMax} characters with …"
    (shown.length == State.nameMax && shown.startsWith "nnn" && shown.endsWith "n.lean" &&
      (shown.splitOn "…").length == 2) shown
  let s : State := { isGui := true, cols := 120, rows := 30 }
  let msg := "Replaced 1 match in 1 file" ++ t1
  let ls := PxDialog.toastLines s msg 600 6
  check "replace message: the toast lines of the GUI hold no control character"
    (!ls.any (·.any ctl) && ls.any (fun l => (l.splitOn "␛").length > 1)) s!"{ls}"

/-- The query and the replacement in the prompt and the dialog of Replace in Files: at most
`State.queryMax` characters each (the middle cut with `…`), and no control character, as file names
are shown (`State.shownQuery`). The query holds ESC, a line break and a right-to-left override and
is 300 characters long; the replacement holds BEL. -/
def queryChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let root ← IO.FS.realPath root
  let q := "ev\x1b[31mil\nx\u202E" ++ String.ofList (List.replicate 300 'q') ++ "end"
  let line := "def a := 1 -- " ++ q
  IO.FS.writeFile (root / "a.lean") (line ++ "\n")
  let s : State := { cols := 160, rows := 30, tree := FileTree.ofRoot root.toString "/" }
  let ctl (c : Char) := c.toNat < 0x20 || c.toNat == 0x7f || c == '\u202E'
  let shown := State.shownQuery q
  check s!"replace prompt: a 300-character query shows as {State.queryMax} characters with …"
    (shown.length == State.queryMax && !shown.any ctl && shown.startsWith "ev␛[31mil␊x" &&
      shown.endsWith "qend" && (shown.splitOn "…").length == 2) shown
  -- the replacement step after the query was accepted: its prompt names the query
  let st := { s.setSearch ({ · with query := q, phase := .askQuery true }) with
    pickAccepted? := some q }
  let (st, _) := st.replaceInFilesCmd
  let title := match st.overlay with
    | some (.quickPick p) => match p.mode with | .input t _ => t | _ => ""
    | _ => ""
  check "replace prompt: the replacement step names the query bounded and visible-safe"
    (title == s!"Replace {shown} in files with (Enter continues, Esc cancels)" && !title.any ctl)
    title
  -- the confirmation of a plan with the query's one hit and the replacement `r␇r`
  let hit : SearchHit := { path := root / "a.lean", pos := ⟨0, 14⟩, len := q.length, text := line }
  let st := s.setSearch
    ({ · with query := q, replacement := "r\x07r", hits := #[hit], root := root,
              buffers := s.searchBuffers root, summary? := some { count := 1 } })
  let body := match st.replaceConfirmText with
    | .ok (b, _) => b
    | .error e => #[e]
  check "replace dialog: the query and the replacement bounded and visible-safe"
    (body.size ≥ 1 && !body.any (·.any ctl) &&
      body[0]!.startsWith s!"Replace \"{shown}\" → \"r␇r\": ") s!"{body}"
  let empty := st.setSearch ({ · with hits := #[], summary? := some { count := 0 } })
  let none := match empty.replaceConfirmText with
    | .error e => e
    | .ok _ => ""
  check "replace message: no matches names the query bounded and visible-safe"
    (none.startsWith s!"No matches for {shown} to replace" && !none.any ctl) none

/-- A file open, and writable, in both editor groups is one file with its matches one time: the
dialog's count, the button and the message say so, and both tabs get the replaced text. -/
def bothGroupsChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let (a, b) := (root / "a.lean", root / "b.lean")
  IO.FS.writeFile a "def a := 1\ndef a2 := 2\n"
  IO.FS.writeFile b "def b := 3\n"
  let (da, ba) ← Document.load a
  let tab : EditorDoc := { buf := ba, doc := da }
  let s : State := { docs := #[tab], other? := some { docs := #[tab] }, cols := 160, rows := 30,
                     tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "def" ++ #[.key .enter {}])
  let sh ← openConfirm sh false "theorem_or_def"
  let body := (sh.st.dialog?.map (·.body)).getD #[]
  check "replace in both groups: the dialog counts the file and its matches one time"
    (body == #["Replace \"def\" → \"theorem_or_def\": 3 matches in 2 files?"]) s!"{body}"
  check "replace in both groups: the button counts 3"
    (dialogOf sh.st == some ("Replace in Files", #["Replace 3", "Cancel"])) s!"{dialogOf sh.st}"
  let sh ← shellDrive sh #[.key .enter {}]
  let msg := sh.st.message
  check "replace in both groups: the message counts 3 matches in 2 files"
    (msg == "Replaced 3 matches in 2 files" && accounted msg == 3) msg
  let other := (sh.st.other?.map (·.docs.map (·.buf.lines))).getD #[]
  check "replace in both groups: both tabs show the replaced text"
    (sh.st.docs[0]!.buf.lines == #["theorem_or_def a := 1", "theorem_or_def a2 := 2"] &&
      other == #[#["theorem_or_def a := 1", "theorem_or_def a2 := 2"]] &&
      (← IO.FS.readFile b) == "theorem_or_def b := 3\n") s!"{sh.st.docs[0]!.buf.lines} {other}"

/-- The shell names both conflicting versions and replaces only the separate disk file. -/
def conflictChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let a := root / "conflict.lean"
  let b := root / "other.lean"
  IO.FS.writeFile a "disk needle"
  IO.FS.writeFile b "needle"
  let left : EditorDoc :=
    { uid := 1, doc := { path := a, dirty := true }, buf := Buffer.ofString "needle" }
  let right := { left with uid := 2, buf := Buffer.ofString "no match" }
  let s : State :=
    { docs := #[left], other? := some { docs := #[right] }, cols := 160, rows := 30,
      tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "needle" ++ #[.key .enter {}])
  let sh ← openConfirm sh false "pin"
  let body := (sh.st.dialog?.map (·.body)).getD #[]
  check "replace dialog identifies a conflicting version with zero hits"
    (dialogOf sh.st == some ("Replace in Files", #["Replace 1", "Cancel"]) &&
      body.any (fun l =>
        l.contains "Left conflict.lean (1)" && l.contains "Right conflict.lean (0)"))
    s!"{body}"
  let sh ← shellDrive sh #[.key .enter {}]
  check "confirm changes the eligible file and preserves both buffers and the masked file"
    (sh.st.buf.getLine 0 == "needle" && sh.st.swapped.buf.getLine 0 == "no match" &&
      (← IO.FS.readFile a) == "disk needle" && (← IO.FS.readFile b) == "pin") sh.st.message

/-- A disk match opens the real file without replacing an untitled tab of the same name. -/
def untitledChecks (check : Check) : IO Unit := withRtTempDir fun root => do
  let path := root / "untitled-1.lean"
  IO.FS.writeFile path "disk needle"
  let temp : EditorDoc :=
    { uid := 42, untitled := true, doc := { path, dirty := true }, buf := Buffer.ofString "mine" }
  let s : State :=
    { docs := #[temp], cols := 120, rows := 30, tree := FileTree.ofRoot root.toString "/" }
  let sh ← shellDrive { st := s } #[.app (.command .findInFiles)]
  let sh ← shellDrive sh (typing "needle" ++ #[.key .enter {}])
  let sh ← shellDrive sh #[.key .enter {}]
  check "Enter on a disk hit preserves an untitled tab with that name"
    (!sh.st.cur.isUntitled && sh.st.buf.getLine 0 == "disk needle" && sh.st.buf.cur.col == 5 &&
      sh.st.docs.any fun d => d.uid == 42 && d.isUntitled && d.buf.getLine 0 == "mine")
    sh.st.message

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  textChecks check
  nameChecks check
  queryChecks check
  goneChecks check
  partStaleChecks check
  readOnlyTabChecks check
  untitledChecks check
  conflictChecks check
  bothGroupsChecks check
  checksFor check false
  checksFor check true

end LeanTests.ReplaceInFilesDialog
