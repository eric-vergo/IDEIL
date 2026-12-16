/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import LeanTests.PixelChrome
import LeanTests.TrustPrompt
import Ideil.UI.Run

/-!
# The pixel dialogs' bodies: wrapped, never cut

Every dialog the app opens (`dialogs`: the quit and close questions, the save conflict, Delete in
its five forms, the trust prompt and Manage Trust, Replace in Files, the Library's Get, Update and
Remove, Verify This Build running and its reports), each at the smallest window (640 × 420 points,
`SetWindowMinSize`) and at 1440 × 900, laid out by `Ideil.UI.PxDialog`:

* nothing of a body is lost: its characters but blanks are those of the lines as laid out
  (`PxDialog.bodyLines`), in order, so no line is cut or ellipsized;
* every piece fits its room (a piece wider than its line is a single character);
* the box lies inside the window, and the drawn texts of the body are the lines shown;
* a body taller than the box scrolls with the wheel or page keys to its last line.

Then the cases of the bundled app at 1280 × 800: the Library's Update says the copy goes to the
Trash, Verify's report keeps the identity's inputs hash, and its group table lines up (each column
at one offset in points). Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`).
-/

namespace LeanTests.DialogLayout

open LeanTests.Support (Check evs)
open Ideil.Core Ideil.Term Ideil.UI

/-- A long path, for the bodies that name one. -/
def longPath : String :=
  "/Users/someone/Library/Caches/ideil/library/mathematics_in_lean/MIL/C02_Basics/\
    S01_Calculating.lean"

/-- A report as a real bundle's check gives one: a long identity, two groups that differ (one
with a long path), a matching table. -/
def report (differs : Bool) : VerifyBuild.Report :=
  let g (n d : String) : VerifyBuild.Group := { name := n, verdict := .matches, detail := d }
  let other := if differs then
      (g "Other files" "2,000 files").add s!"Contents/Resources{longPath}: changed" else
      g "Other files" "2,000 files"
  let term := if differs then
      (g "Terminal editor" "").add "ideil (beside the app): its identity is not this build's \
        (it says \"0.0.9-FORGED\")" else
      g "Terminal editor" "ideil beside the app, its signature valid"
  { app := "/Applications/IDEiL.app",
    identity := "0.0.1 (commit 91db8396d5ef, source 42bbadc34835, inputs e9b2834a391a, \
      Lean 4.36.0, 2026-11-14)",
    groups := #[g "Source" "1,234 files, source 42bbadc34835",
      g "Build record"
        "inputs e9b2834a391a, the test build of 91db8396d5ef, with uncommitted changes",
      g "Programs" "6 files", other, g "Manual" "935 files", term,
      { name := "Signature", verdict := .notChecked, detail := "codesign is not on this system" }] }

/-- Every dialog of the app, opened on `s`, by name. -/
def dialogs (s : State) : IO (Array (String × State)) := do
  let (items, _) := Catalogue.parse (← IO.FS.readFile "mac/library/catalogue.txt")
  let mil := (items.find? (·.id == "mil")).getD default
  let subj := LeanTests.TrustPrompt.lakeSubject "/Users/someone/projects/a-rather-long-project-name"
  let dirtyDoc : EditorDoc :=
    { buf := Buffer.ofString "x\n", doc := { path := "/w/a.lean", dirty := true, existed := true } }
  let sd := { s with docs := s.docs.push dirtyDoc }
  let p : System.FilePath := "/w/a-folder-with-a-long-name/and-a-file-with-a-longer-name.lean"
  let prog : VerifyBuild.Progress :=
    { done := 1234, total := 2000, bytesDone := 512000000, bytesTotal := 784000000 }
  let replace : Dialog :=
    { title := "Replace in Files",
      body := #["Replace 12 occurrences of 'theorem foo_bar_baz' with 'lemma foo_bar_baz' in 7 \
        files across the workspace? This cannot be undone."],
      buttons := #[("Replace 12", .replaceAll 1), ("Cancel", .cancel)] }
  return #[
    ("quit", s.openDialog (s.quitDialog)),
    ("quit, no recovery copy", (s.uncopiedQuit
      #[{ item := .tab "a.lean", name := "a.lean", copy := .failed,
          why := "the settings folder is read-only" },
        { item := .tab "b.lean", name := "b.lean", copy := .failed, why := "x" },
        { item := .tab "c.lean", name := "c.lean", copy := .failed, why := "y" }])),
    ("close", s.openDialog (State.closeDialogFor "and-a-file-with-a-longer-name.lean")),
    ("overwrite", s.openDialog (State.overwriteDialog "and-a-file-with-a-longer-name.lean")),
    ("delete, Trash", { s with trashOn := true }.treeDeleteDialog p false),
    ("delete, no Trash", { s with trashOn := false }.treeDeleteDialog p true),
    ("delete, unsaved", sd.treeDeleteDialog "/w" true),
    ("delete, Trash failed", s.treeTrashFailedDialog p "the operation couldn't be completed"),
    ("delete failed", s.treeDeleteFailedDialog p
      "permission denied (error code: 13, file: /w/a-folder-with-a-long-name/and-a-file.lean)"),
    ("trust", s.openDialog (TrustPrompt.trustDialog #[subj] #["Mathematics in Lean is in the \
      Library now."])),
    ("manage trust", s.openDialog (TrustPrompt.manageDialog #[{ subj with level := .trusted }])),
    ("replace", s.openDialog replace),
    ("Library Get", s.openDialog (Library.getDialog mil
      "/Users/someone/Library/Caches/ideil/library")),
    ("Library Update, Trash", s.openDialog (Library.updateDialog mil "v4.36.0" true
      #["S01_Calculating.lean", "S02_Proving_Identities_in_Algebraic_Structures.lean"])),
    ("Library Update, no Trash", s.openDialog (Library.updateDialog mil "v4.36.0" false)),
    ("Library Remove, Trash", s.openDialog (Library.removeDialog mil true)),
    ("Library Remove, no Trash", s.openDialog (Library.removeDialog mil false)),
    ("terminal paste", s.openDialog (PasteWarning.dialog (PasteWarning.lines
      "echo one\nprintf '%s' a-rather-long-argument-past-thirty-characters\nls\nexit\n"))),
    ("Verify running", s.openDialog (s.verifyRunningDialog prog)),
    ("Verify matches", s.openDialog (s.verifyResultDialog (report false))),
    ("Verify differs", s.openDialog (s.verifyResultDialog (report true)))]

/-- `t` without its blanks. -/
def ink (t : String) : String := String.ofList (t.toList.filter (!·.isWhitespace))

/-- The drawn texts of the open dialog's body (the `.text` ops below the title and above the
buttons). -/
def bodyTexts (s : State) (G : PxDialog.Geo) : Array String :=
  let top := G.box.y + 20 + 18
  let bottom := top + G.shown * PxDialog.lineH
  (PxDialog.dialogOps s).filterMap fun
    | .text _ y t _ _ _ => if top ≤ y && y < bottom then some t else none
    | _ => none

/-- The checks of one dialog `name` in state `s` (`size` names the window). -/
def one (check : Check) (size name : String) (s : State) : IO Unit := do
  let some G := PxDialog.geo? s | check s!"Dialog {name} ({size}): has a pixel box" false ""; return
  let m := s.uiMetrics
  let tw := G.box.w - min G.box.w (20 + 32 + 12 + 20)
  let laid := G.lines.foldl (fun a l => l.foldl (fun a (_, t) => a ++ t) a) ""
  let body := G.d.body.foldl (· ++ ·) ""
  -- a piece wider than its room is one character, or the last cell of a column narrower than
  -- `minCol` (laid out `minCol` wide)
  let fits := G.lines.all fun l => l.all fun (x, t) =>
    x + m.widthPt PxDialog.font 400 t ≤ tw || t.length ≤ 1 || x + PxDialog.minCol > tw
  let shown := (G.lines.extract G.top (G.top + G.shown)).foldl
    (fun a l => a ++ l.map (·.2)) #[]
  let H := (s.pxGeom.map (·.winH)).getD 0
  let ok := ink laid == ink body && fits && bodyTexts s G == shown &&
    G.box.y + G.box.h ≤ H && (G.lines.size ≤ G.shown || PxDialog.scrollMax s > 0)
  check s!"Dialog {name} ({size}): the body wrapped whole, every piece in its room, in the window"
    ok s!"{G.lines.size} lines, {G.shown} shown, box {repr G.box}; {G.lines}"

/-- Scroll the open dialog of `s` down by `n` wheel events. -/
def wheel (s : State) (n : Nat) : State :=
  (evs s ((List.replicate n ()).map fun _ =>
    .mouse { kind := .wheelDown, col := s.cols / 2, row := s.rows / 2, amount := 100 })).1

/-- Page through a prompt with a selected button, then with focus on the check box. -/
private def paging (check : Check) : IO Unit := do
  let s := PixelChrome.guiDocs 640 420 #["/w/a.lean"]
  -- The quit list keeps both ways to scroll in view, even at the smallest window size.
  let many := PixelChrome.guiDocs 640 420 ((Array.range 30).map fun i => s!"/w/file{i}.lean")
  let docs := many.docs.map fun doc => { doc with doc := { doc.doc with dirty := true } }
  let quit := (Command.quit.run { many with docs }).1.fitListHint
  let paged := (LeanTests.Support.keys quit [.pageDown]).1
  check "Dialog paging moves the quit list" (paged.dialog?.any (·.scroll > 0)) ""
  let hint := "Scroll with Page Down or the wheel."
  for state in [quit, paged] do
    check "Dialog paging shows the full keyboard and wheel hint above the buttons"
      ((PxDialog.geo? state).any fun g => g.d.hint == hint && (PxDialog.dialogOps state).any fun
        | .text x y t font _ weight =>
          t == hint && y == g.box.y + 20 + 18 + g.shown * PxDialog.lineH &&
            x + state.uiMetrics.widthPt font weight t ≤ g.box.x + g.box.w - 20
        | _ => false) s!"{state.dialog?.map (·.hint)}"
  let d : Dialog :=
    { title := "Replace in Files", buttons := #[("Cancel", .cancel), ("Replace", .replaceAll 1)],
      sel := 1, check? := some ("Confirm", false), hint := "Review the files.",
      body := (Array.range 100).map fun i => s!"File {i}" }
  let some g := PxDialog.geo? (s.openDialog d) | check "Dialog paging has geometry" false ""; return
  let page := g.shown
  check "Dialog paging covers multiple pages" (page > 1 && 2 * page < g.lines.size) ""
  -- A larger window can leave the stored offset past the last page.
  let resized := s.openDialog { d with scroll := d.body.size - 1 }
  let (up, _) := LeanTests.Support.keys resized [.pageUp]
  check "Dialog paging starts at the first visible line after the window grows"
    (up.dialog? == some { d with scroll := g.lines.size - 2 * page }) ""
  for (rows, focus, steps) in
      [(page, 1, [(.pageDown, 0), (.pageUp, 0)]),
       (page + 1, 1, [(.pageDown, 1), (.pageDown, 1), (.pageUp, 0), (.pageUp, 0)]),
       (3 * page + 1, 2, [(.pageDown, page), (.pageDown, 2 * page), (.pageDown, 2 * page + 1),
         (.pageUp, page + 1), (.pageUp, 1), (.pageUp, 0)])] do
    let prompt := { d with body := d.body.extract 0 rows, sel := focus }
    let start := s.openDialog { prompt with sel := focus - 1 }
    let mut current := (LeanTests.Support.keys start [.tab]).1
    for (key, top) in steps do
      let (next, cmds) := LeanTests.Support.keys current [key]
      check s!"Dialog paging {rows} lines with {repr key} shows line {top} and keeps focus"
        (next.dialog? == some { prompt with scroll := top } && cmds.isEmpty &&
          (PxDialog.geo? next).map (·.top) == some top)
        s!"scroll {next.dialog?.map (·.scroll)}, commands {cmds.size}"
      current := next

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  paging check
  for (size, w, h) in [("640 × 420", 640, 420), ("1440 × 900", 1440, 900)] do
    let s := PixelChrome.guiDocs w h #["/w/a.lean"]
    for (name, sd) in ← dialogs s do one check size name sd
  -- a body taller than the smallest window's box: the wheel reaches its last line and stops
  let s := PixelChrome.guiDocs 640 420 #["/w/a.lean"]
  let sv := s.openDialog (s.verifyResultDialog (report true))
  let mx := PxDialog.scrollMax sv
  let (paged, _) := LeanTests.Support.keys sv [.pageDown]
  check "Dialog scroll: Page Down counts the wrapped lines of the report"
    ((PxDialog.geo? sv).any fun g => g.lines.size > g.d.body.size &&
      paged.dialog? == some { g.d with scroll := min mx g.shown }) s!"{mx}"
  let down := wheel sv 200
  let back := (evs down [.mouse { kind := .wheelUp, col := 1, row := 1, amount := 100 }]).1
  check "Dialog scroll: a body taller than the box scrolls to its last line, and no further"
    (mx > 0 && (down.dialog?.map (·.scroll)) == some mx &&
      ((PxDialog.geo? down).map fun G => G.top + G.shown == G.lines.size) == some true &&
      ((back.dialog?.map (·.scroll)).getD mx) < mx) s!"{mx}"
  let big := PixelChrome.guiDocs 1440 900 #["/w/a.lean"]
  check "Dialog scroll: a body that fits does not scroll"
    (PxDialog.scrollMax (big.openDialog (big.verifyResultDialog (report false))) == 0 &&
      ((wheel (big.openDialog (big.verifyResultDialog (report false))) 5).dialog?.map
        (·.scroll)) == some 0) ""
  -- the bundled app's cases at 1280 × 800
  let s := PixelChrome.guiDocs 1280 800 #["/w/a.lean"]
  let ds ← dialogs s
  let texts (n : String) : String :=
    match ds.find? (·.1 == n) with
    | some (_, sd) => match PxDialog.geo? sd with
      | some G => " ".intercalate (bodyTexts sd G).toList
      | none => ""
    | none => ""
  check "Dialog Library Update: the copy goes to the Trash, said in full"
    (((ink (texts "Library Update, Trash")).splitOn
      (ink "goes to the Trash; you can restore it")).length == 2) (texts "Library Update, Trash")
  check "Dialog Verify: the identity keeps its inputs hash and Lean version"
    (((ink (texts "Verify matches")).splitOn (ink "inputs e9b2834a391a, Lean 4.36.0")).length
      == 2) (texts "Verify matches")
  match ds.find? (·.1 == "Verify matches") with
  | some (_, sd) =>
    let some G := PxDialog.geo? sd | check "Dialog Verify: a box" false ""; return
    let rows := G.lines.filter (·.size == 3)
    let cols := (List.range 3).map fun i => (rows.map fun r => r[i]!.1).toList.eraseDups
    check "Dialog Verify: the group table lines up (each column at one offset)"
      (rows.size == 7 && cols.all (·.length == 1)) s!"{rows}"
  | none => check "Dialog Verify: opened" false ""

end LeanTests.DialogLayout
