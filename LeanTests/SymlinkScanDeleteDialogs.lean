/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree
import Ideil.Project.Search
import Ideil.UI.WebPolicy
import IdeilGui.Stub
import IdeilGui.Loop
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import Ideil.UI.Panel

/-!
# Symbolic links in the workspace scan, invisible characters in shown names, delete dialogs

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; `IDEIL_FX8_ONLY=1` runs these alone).
Every tree is built in a fresh temporary directory (`withRtTempDir`, removed without following a
link), and every link points inside it.

**The workspace scan** (`Tree.walkCapped`, behind Go to File, Find and Replace in Files and the
sorry scan) follows a symbolic link when its target, fully resolved, stays inside the workspace:
a linked folder is searched, a linked file is listed once, each real folder is walked once. A link
out, a dangling link, a link cycle, a chain of links leading out and a link to an ancestor are
skipped, and the scan ends. Replace in Files (`Search.replaceOnDisk`) writes through a link inside
and refuses a file whose link was swapped to point outside after the search.

**Names drawn by the pixel chrome** (`Screen.safeText` in the GUI's text op, its measurement
and the window title): a file whose name holds U+202E shows the marker `⇄` in the tab, the
Explorer, the Problems panel, the breadcrumbs and the title, and the character itself is never
drawn; a name without such characters is drawn as it is.

**The Explorer's delete dialogs** speak VS Code's words (the permanent delete's "Are you sure you
want to permanently delete 'x'?" / "This action is irreversible!", its folder form), a failed
permanent delete offers VS Code's Retry, and every one of them starts on Cancel. The shell's side
runs in the terminal scenario `tests/scenarios/FX8_delete_retry.txt`.

**A web tab's shown location** (`WebLocation.shown`) stays raw when its decoded text would hold
an invisible formatting character, as it does for control and bidirectional characters.
-/

namespace LeanTests.SymlinkScanDeleteDialogs

open LeanTests.Support (Check withRtTempDir guiDoc keys hasJob)
open Ideil.UI

/-- Run `sh -c script` in `cwd` (links are made with `ln -s`: the toolchain has no call for it). -/
def sh (cwd : System.FilePath) (script : String) : IO Unit := do
  let o ← IO.Process.output { cmd := "/bin/sh", args := #["-c", script], cwd := some cwd }
  if o.exitCode != 0 then throw (IO.userError s!"sh: {script}: {o.stderr}")

/-- Run `act` on a dedicated thread for at most 10 s: its result, `none` when it did not end. -/
def within10s {α} (act : IO α) : IO (Option α) := do
  let t ← IO.asTask (prio := .dedicated) act
  for _ in [0:400] do
    if ← IO.hasFinished t then
      return match t.get with | .ok a => some a | .error _ => none
    IO.sleep 25
  return none

/-- The workspace `ws` under `tmp` and the folder `out` beside it, each file holding `needle`:

* `pkg → .lake/pkg` a link to a folder inside that only the link reaches (`.lake` is skipped by
  name), holding `P.lean`;
* `alias → sub` a link to a folder that is walked for real (`sub/A.lean`);
* `In.lean → Real.lean` a link to a file inside;
* `ext → ../out`, `Out.lean → ../out/O.lean` links out;
* `c1 → c2 → c3 → .lake/deep` a chain of links ending inside; `x1 → x2 → ../out` one ending out;
* `sub/up → ..` (the workspace itself), `sub/upup → ../..` (above it): links to ancestors;
* `loop/self → .`, `cyc1 → cyc2 → cyc1`: link cycles;
* `gone → nowhere`: a dangling link. -/
def fixture (tmp : System.FilePath) : IO System.FilePath := do
  let w := tmp / "ws"
  for d in [w / "sub", w / "loop", w / ".lake" / "pkg", w / ".lake" / "deep", tmp / "out"] do
    IO.FS.createDirAll d
  for (f, t) in [(w / "Real.lean", "def needle := 0\n"), (w / "sub" / "A.lean", "-- needle a\n"),
      (w / ".lake" / "pkg" / "P.lean", "-- needle p\n"),
      (w / ".lake" / "deep" / "D.lean", "-- needle d\n"), (tmp / "out" / "O.lean", "-- needle o\n")]
  do IO.FS.writeFile f t
  sh w "ln -s .lake/pkg pkg && ln -s sub alias && ln -s Real.lean In.lean && \
    ln -s ../out ext && ln -s ../out/O.lean Out.lean && \
    ln -s .lake/deep c3 && ln -s c3 c2 && ln -s c2 c1 && ln -s ../out x2 && ln -s x2 x1 && \
    ln -s .. sub/up && ln -s ../.. sub/upup && ln -s . loop/self && \
    ln -s cyc2 cyc1 && ln -s cyc1 cyc2 && ln -s nowhere gone"
  return w

/-- The files the walk is expected to list in `fixture`: the real ones, the linked file, the
folder only a link reaches and the end of the inside chain (under the first link to it). -/
def expected : Array String :=
  #["In.lean", "Real.lean", "c1/D.lean", "pkg/P.lean", "sub/A.lean"]

/-- The scan and Find in Files over `fixture`. -/
def walks (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let w ← fixture tmp
  let scan? ← within10s (Ideil.Project.Tree.walkCapped w)
  check "FX8 scan: links out, dangling, cycles and ancestors end the scan" scan?.isSome ""
  let files := ((scan?.map (·.1)).getD #[]).qsort (· < ·)
  check "FX8 scan: a linked folder inside is walked, a linked file listed, nothing outside"
    (files == expected) s!"{files}"
  check "FX8 scan: each real folder once (alias → sub, c2 and c3 not listed again)"
    (!files.any fun f => f.startsWith "alias/" || f.startsWith "c2/" || f.startsWith "c3/")
    s!"{files}"
  let rules ← Ideil.Project.Tree.quickOpenRules w
  let (qo, _) ← Ideil.Project.Tree.walkCapped w (rules := rules)
  check "FX8 Go to File: a package folder linked into the workspace is listed under the link"
    (qo.contains "pkg/P.lean" && !qo.any (·.startsWith ".lake/")) s!"{qo}"
  let q : SearchQuery := { text := "needle" }
  let hits? ← within10s (Ideil.Project.Search.searchFiles w q)
  check "FX8 Find in Files: ends on the fixture" hits?.isSome ""
  let rels := (((hits?.map (·.1)).getD #[]).map fun h =>
    (Ideil.Core.Path.relTo? h.path w).getD h.path.toString).qsort (· < ·)
  check "FX8 Find in Files: hits through inside links, none in the folder outside"
    (rels == expected) s!"{rels}"

/-- Replace in Files writes through a link inside and never outside, also when a link is swapped
in after the search. -/
def replace (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let w ← fixture tmp
  let q : SearchQuery := { text := "needle" }
  let (hits, _) ← Ideil.Project.Search.searchFiles w q
  -- after the search, `In.lean` (a link inside) is pointed at the file outside
  sh w "rm In.lean && ln -s ../out/O.lean In.lean"
  let (files, n) ← Ideil.Project.Search.replaceOnDisk w hits "pin" q
  let o ← IO.FS.readFile (tmp / "out" / "O.lean")
  check "FX8 Replace in Files: a link swapped to point outside after the search is not written"
    (o == "-- needle o\n") s!"{o}"
  let p ← IO.FS.readFile (w / ".lake" / "pkg" / "P.lean")
  let d ← IO.FS.readFile (w / ".lake" / "deep" / "D.lean")
  let r ← IO.FS.readFile (w / "Real.lean")
  check "FX8 Replace in Files: writes the real files behind inside links, and the real ones"
    (p == "-- pin p\n" && d == "-- pin d\n" && r == "def pin := 0\n" && files == 4 && n == 4)
    s!"{files} files, {n} hits; {p} {d} {r}"
  -- a hit naming a path outside the workspace (as a stale or forged list could) is refused
  let outPath := tmp / "out" / "O.lean"
  let outHit : SearchHit := { path := outPath, pos := { line := 0, col := 3 }, len := 6
                              text := "-- needle o" }
  let (f2, _) ← Ideil.Project.Search.replaceOnDisk w #[outHit] "pin" q
  check "FX8 Replace in Files: a file outside the workspace is never written"
    (f2 == 0 && (← IO.FS.readFile (tmp / "out" / "O.lean")) == "-- needle o\n") ""

/-- The pure check every link decision goes through. -/
def inside (check : Check) : IO Unit := do
  let i := Ideil.Project.Tree.insideReal
  check "FX8 insideReal: the root and below it, not a sibling with the same prefix"
    (i "/w" "/w" && i "/w" "/w/a" && !i "/w" "/wx/a" && !i "/w" "/" && i "/" "/a") ""

/-- The site path of a web tab falls back to its raw form for every invisible formatting
character, and still decodes ordinary text. -/
def webShown (check : Check) : IO Unit := do
  let base := "http://127.0.0.1:5/k/"
  let raws := #["a%E2%80%8Bb", "a%E2%80%8Cb", "a%E2%80%8Db", "a%E2%81%A0b", "a%E2%81%A1b",
    "a%E2%81%A4b", "a%EF%BB%BFb", "a%C2%ADb", "x/#a%E2%80%8Bb"]
  let bad := raws.filter fun r => WebLocation.shown (base ++ r) [base] != "/" ++ r
  check "FX8 web location: an invisible formatting character keeps the path raw" bad.isEmpty
    s!"{bad.map fun r => WebLocation.shown (base ++ r) [base]}"
  check "FX8 web location: ordinary escapes still decode"
    (WebLocation.shown (base ++ "It%27s%20%C3%BC/") [base] == "/It's ü/") ""

/-- The texts one frame of the stub GUI shell with pixel chrome draws (`ui text` lines, their
text as Lean wrote it) and the window titles it set, for `st`. -/
def drawn (st : State) : IO (Array String × Array String) := do
  let r ← IdeilGui.Stub.new 120 33
  r.pixRef.set (1440, 1200)
  r.dpiRef.set 200
  r.fontRef.set 12
  let pb := { IdeilGui.Stub.backend r with pixelChrome := true }
  let some _ ← IdeilGui.step pb {} { st := { st with pxGeom := none } } | return (#[], #[])
  let log ← IdeilGui.Stub.take r
  return (log.filter (·.startsWith "ui text"), log.filter (·.startsWith "title "))

/-- The name `ab‮cd.lean` (U+202E after `ab`) open in a tab, listed in the Explorer, with a
Problems row (its text holds U+202E too) and the breadcrumbs. -/
def bidiState (name : String) : State :=
  let s := guiDoc ("/w/" ++ name : String) "def a := 1 -- \u202E\n" 120 33
  let s := { s with tree := (s.tree.setChildren "/w" #[(name, false)] 20).1,
                    panel := { s.panel with tab := .problems } }
  s.prepareFrame

/-- A file name holding U+202E is drawn with its marker on every pixel-chrome surface. -/
def shownNames (check : Check) : IO Unit := do
  let name := "ab\u202Ecd.lean"
  let (texts, titles) ← drawn (bidiState name)
  let marked := "ab⇄cd.lean"
  let rawIn (l : String) : Bool := l.contains '\u202E' || (l.splitOn "\\u202e").length > 1 ||
    (l.splitOn "\\u{202e}").length > 1
  check "FX8 shown names: U+202E is never drawn by the pixel chrome"
    (!texts.isEmpty && !texts.any rawIn) s!"{texts}"
  let withName := texts.filter fun l => (l.splitOn marked).length > 1
  check "FX8 shown names: the tab, the Explorer, Problems and the breadcrumbs show the marker"
    (withName.size ≥ 4) s!"{withName.size}: {texts}"
  check "FX8 shown names: the window title shows the marker"
    (titles.any (fun l => (l.splitOn marked).length > 1) && !titles.any rawIn) s!"{titles}"
  -- a plain name draws exactly as before: the same lines with the plain name's own text
  let (plain, _) ← drawn (bidiState "abcd.lean")
  check "FX8 shown names: a plain name is drawn as it is"
    ((plain.filter fun l => (l.splitOn "abcd.lean").length > 1).size ≥ 4) s!"{plain}"
  -- the shared function and the measurement agree with the cells
  let m : UiMetrics := {}
  check "FX8 safeText: markers as in the cells; measured as drawn"
    (Ideil.Term.Screen.safeText "a\u202Eb\u200Bc" == "a⇄b▯c" &&
      Ideil.Term.Screen.safeText "plain é ⊢" == "plain é ⊢" &&
      m.width 13 400 "a\u202Eb" == m.width 13 400 "a⇄b") ""

/-- The delete dialogs: wording, buttons, Cancel selected, Retry. -/
def dialogs (check : Check) : IO Unit := do
  let s := guiDoc "/w/a.lean" "def a := 1\n"
  let shape (s : State) := s.dialog?.map fun d => (d.body, d.buttons.map (·.1), d.sel)
  let noTrash := { s with trashOn := false }
  check "FX8 Delete without a Trash: VS Code's words for a file, [Delete] [Cancel], Cancel selected"
    (shape (noTrash.treeDeleteDialog "/w/f.lean" false) ==
      some (#["Are you sure you want to permanently delete 'f.lean'?",
        "This action is irreversible!"], #["Delete", "Cancel"], 1)) ""
  check "FX8 Delete without a Trash: the folder form"
    (shape (noTrash.treeDeleteDialog "/w/d" true) ==
      some (#["Are you sure you want to permanently delete 'd' and its contents?",
        "This action is irreversible!"], #["Delete", "Cancel"], 1)) ""
  check "FX8 Delete to the Trash: Cancel selected too"
    ((shape ({ s with trashOn := true }.treeDeleteDialog "/w/d" true)).map (·.2.2) == some 1) ""
  let (f, c) := LeanTests.Support.evs noTrash [.app (.pathDeleted "/w/d" false "permission denied")]
  check "FX8 a failed permanent delete: the error and [Retry] [Cancel], Cancel selected"
    (!hasJob c (· matches .deletePath ..) && shape f ==
      some (#["Could not delete 'd': permission denied"], #["Retry", "Cancel"], 1) &&
      f.message == "Could not delete d: permission denied") s!"{repr (shape f)}"
  let (fe, ce) := keys f [.enter]
  let (fx, cx) := keys f [.esc]
  check "FX8 a failed permanent delete: Enter (Cancel selected) and Esc delete nothing"
    (!hasJob ce (· matches .deletePath ..) && !hasJob cx (· matches .deletePath ..) &&
      fe.dialog?.isNone && fx.dialog?.isNone) s!"{repr ce}"
  let (fr, cr) := keys f [.left, .enter]
  check "FX8 a failed permanent delete: Retry runs the permanent delete again"
    (cr == #[.io (.deletePath "/w/d" false)] && fr.dialog?.isNone) s!"{repr cr}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  dialogs check
  shownNames check
  webShown check
  inside check
  walks check
  replace check

end LeanTests.SymlinkScanDeleteDialogs
