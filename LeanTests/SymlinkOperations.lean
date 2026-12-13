/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree
import Ideil.Project.Search
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Fixtures

/-!
# Symbolic links in recursive file operations

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; `IDEIL_SYMLINK_CHECKS_ONLY=1` runs these
alone).
Every tree here is built in a fresh temporary directory (`withTempDir`, under `$TMPDIR`), and every
destructive call is pointed only inside it.

1. **Removal** (`Ideil.Rt.IO.removeAll`, `remove`): a link inside the removed folder is unlinked
   and nothing behind it is touched, for a link to a directory outside the folder, to a file, a
   dangling link and a link cycle; a removed path that is itself a link loses only the link.
2. **A property over generated trees with links**: after `removeAll root`, everything outside
   `root` is byte-identical and `root` is gone.
3. **Read-only walks**: the workspace scan (`Tree.walkCapped`, which Go to File and Find in Files
   use) ends on a link cycle, and lists no file outside the workspace through a link; Find in
   Files (`Search.searchFiles`) ends too and finds nothing outside.
4. **The Trash fallback**: a delete confirmed for the Trash never deletes for good
   (`Tree.trashWith` throws and keeps the item, also with no Trash at all); when the Trash fails,
   VS Code's question with Cancel selected, whose Enter and Esc delete nothing and whose
   **Delete Permanently** asks the shell for the permanent delete. The shell's side of both runs
   in the terminal scenarios `tests/scenarios/delete_link*.txt`.
-/

namespace LeanTests.SymlinkOperations

open LeanTests.Support (Check withTempDir keys guiDoc hasJob)
open Ideil.UI

/-- Run `sh -c script` in `cwd` (links are made with `ln -s`: the toolchain has no call for it). -/
def sh (cwd : System.FilePath) (script : String) : IO Unit := do
  let o ← IO.Process.output { cmd := "/bin/sh", args := #["-c", script], cwd := some cwd }
  if o.exitCode != 0 then throw (IO.userError s!"sh: {script}: {o.stderr}")

/-- Whether anything (a link included, dangling or not) is at `p`. -/
def present (p : System.FilePath) : IO Bool := do
  try discard <| p.symlinkMetadata; return true catch _ => return false

/-- Everything under `dir`, links not followed, as sorted `(relative path, what)` rows: `d` a
directory, `l` a link, else `f` and the file's bytes as text; `skip` (relative) left out. -/
partial def snapshot (dir : System.FilePath) (skip : String := "") :
    IO (Array (String × String)) := do
  let out ← IO.mkRef (#[] : Array (String × String))
  let rec go (rel : String) : IO Unit := do
    let p := if rel.isEmpty then dir else dir / rel
    for e in ← p.readDir do
      let r := if rel.isEmpty then e.fileName else rel ++ "/" ++ e.fileName
      if r == skip then continue
      match (← e.path.symlinkMetadata).type with
      | .symlink => out.modify (·.push (r, "l"))
      | .dir => out.modify (·.push (r, "d")); go r
      | _ => out.modify (·.push (r, "f:" ++ toString (← IO.FS.readBinFile e.path).toList))
  go ""
  return (← out.get).qsort (·.1 < ·.1)

/-- The outside folder of the removal checks: two files and a nested one. -/
def plantOutside (o : System.FilePath) : IO Unit := do
  IO.FS.createDirAll (o / "nested")
  IO.FS.writeFile (o / "precious.txt") "keep\n"
  IO.FS.writeFile (o / "nested" / "deep.txt") "keep too\n"

/-- 1. `removeAll` and `remove` on links. -/
def removal (check : Check) : IO Unit := withTempDir fun tmp => do
  let out := tmp / "outside"
  plantOutside out
  let before ← snapshot out
  -- a link to a directory outside the deleted folder, one level down
  IO.FS.createDirAll (tmp / "root" / "sub")
  IO.FS.writeFile (tmp / "root" / "sub" / "own.txt") "mine\n"
  sh tmp s!"ln -s '{out}' root/sub/ln && ln -s '{out / "precious.txt"}' root/f && \
    ln -s nowhere root/dangling && ln -s /no-such-path-at-all root/dangling-abs"
  let r1 ← try Ideil.Rt.IO.removeAll (tmp / "root"); pure "" catch e => pure (toString e)
  check "removeAll: a link to a folder outside survives with its contents, as do linked files"
    (r1.isEmpty && !(← present (tmp / "root")) && (← snapshot out) == before)
    s!"error {r1}; outside now {← snapshot out}"
  -- a link cycle: a link to the folder itself, to its parent and to the removed root
  IO.FS.createDirAll (tmp / "cyc" / "a")
  IO.FS.writeFile (tmp / "cyc" / "a" / "x.txt") "x\n"
  sh tmp "ln -s . cyc/a/self && ln -s .. cyc/a/up && ln -s ../.. cyc/a/top && ln -s a cyc/again"
  let t ← IO.asTask (prio := .dedicated) (Ideil.Rt.IO.removeAll (tmp / "cyc"))
  let mut ended := false
  for _ in [0:200] do
    if ← IO.hasFinished t then ended := true; break
    IO.sleep 25
  let r2 := if ended then (match t.get with | .ok _ => "" | .error e => toString e) else "hung"
  check "removeAll: a link cycle ends, the folder is gone, the folder above it is kept"
    (r2.isEmpty && !(← present (tmp / "cyc")) && (← present (tmp / "outside" / "precious.txt")))
    r2
  -- the removed path is itself a link: only the link goes
  sh tmp s!"ln -s '{out}' top-link && ln -s '{out / "precious.txt"}' file-link"
  let r3 ← try
      Ideil.Rt.IO.removeAll (tmp / "top-link")
      Ideil.Rt.IO.removeAll (tmp / "file-link"); pure ""
    catch e => pure (toString e)
  check "removeAll of a link: the link goes, what it names stays"
    (r3.isEmpty && !(← present (tmp / "top-link")) && !(← present (tmp / "file-link")) &&
      (← snapshot out) == before) s!"error {r3}"
  -- `remove` (one entry) of a link to a directory: unlinked, not `rmdir`'d through
  sh tmp s!"ln -s '{out}' one-link"
  let r4 ← try Ideil.Rt.IO.remove (tmp / "one-link"); pure "" catch e => pure (toString e)
  check "remove of a link to a folder: the link goes, the folder stays"
    (r4.isEmpty && !(← present (tmp / "one-link")) && (← snapshot out) == before) s!"error {r4}"

/-- A small deterministic generator (a linear congruential one) for the property checks. -/
structure Gen where
  /-- The state. -/
  s : Nat

/-- The next number below `n` and the generator after it. -/
def Gen.below (g : Gen) (n : Nat) : Nat × Gen :=
  let s := (g.s * 6364136223846793005 + 1442695040888963407) % 2 ^ 64
  ((s / 65536) % max n 1, ⟨s⟩)

/-- The link targets a generated tree draws from, relative to the entry's folder or absolute:
the outside folder and a file in it, the folder beside the root, the root itself, its parent, the
entry's own folder and its parent (cycles), a sibling inside the root, and dangling names. -/
def targets (base : System.FilePath) : Array String :=
  #[(base / "out").toString, (base / "out" / "o0.txt").toString, (base / "beside").toString,
    (base / "root").toString, base.toString, ".", "..", "d0", "f0.txt", "nowhere",
    "/no-such-path-at-all", (base / "out" / "l-in-out").toString]

/-- Generate the tree of seed `seed` under `base`: `out` (files, a folder, a link of its own),
`beside` (a file) and `root`, three levels of folders, files and links (`targets`). -/
partial def genTree (base : System.FilePath) (seed : Nat) : IO Unit := do
  IO.FS.createDirAll (base / "out" / "od")
  IO.FS.createDirAll (base / "beside")
  IO.FS.writeFile (base / "out" / "o0.txt") s!"outside {seed}\n"
  IO.FS.writeFile (base / "out" / "od" / "o1.txt") "deep outside\n"
  IO.FS.writeFile (base / "beside" / "b.txt") "beside\n"
  let links ← IO.mkRef (#[] : Array String)
  let g ← IO.mkRef (⟨seed + 1⟩ : Gen)
  let pick (n : Nat) : IO Nat := do
    let (k, g') := (← g.get).below n
    g.set g'
    return k
  let rec fill (dir : System.FilePath) (depth : Nat) : IO Unit := do
    IO.FS.createDirAll dir
    let n ← pick 5
    for i in [0:n + 1] do
      match ← pick (if depth < 3 then 3 else 2) with
      | 0 => IO.FS.writeFile (dir / s!"f{i}.txt") s!"file {i} at depth {depth}\n"
      | 1 =>
        let t := (targets base)[← pick (targets base).size]!
        links.modify (·.push s!"ln -s '{t}' '{dir / s!"l{i}"}'")
      | _ => fill (dir / s!"d{i}") (depth + 1)
  fill (base / "root") 0
  sh base s!"ln -s '{base / "out" / "od"}' out/l-in-out && true"
  let ls ← links.get
  unless ls.isEmpty do sh base (" && ".intercalate ls.toList)

/-- 2. The property: after `removeAll root` everything outside `root` is byte-identical and
`root` is gone, over generated trees with links. -/
def property (check : Check) : IO Unit := withTempDir fun tmp => do
  let mut bad : Array String := #[]
  let mut links := 0
  for seed in [0:40] do
    let base := tmp / s!"t{seed}"
    genTree base seed
    links := links + ((← snapshot (base / "root")).filter (·.2 == "l")).size
    let before ← snapshot base (skip := "root")
    let r ← try Ideil.Rt.IO.removeAll (base / "root"); pure "" catch e => pure (toString e)
    let after ← snapshot base
    if !r.isEmpty || (← present (base / "root")) || after != before then
      bad := bad.push s!"seed {seed}: {r} {after.size} rows, {before.size} before"
  check "property: removeAll root leaves everything outside root byte-identical, root gone"
    (bad.isEmpty && links > 40) s!"{links} links; {bad}"

/-- A workspace for the walks: a link cycle with no file in it (six links to its own folder), a
link to a folder outside, a link to a file outside, a link to a file inside. -/
def walkFixture (tmp : System.FilePath) : IO System.FilePath := do
  let w := tmp / "ws"
  IO.FS.createDirAll (w / "loop")
  IO.FS.createDirAll (tmp / "elsewhere")
  IO.FS.writeFile (w / "Real.lean") "def needle := 1\n"
  IO.FS.writeFile (tmp / "elsewhere" / "Secret.lean") "def needle := 2\n"
  sh w s!"for n in a b c d e f; do ln -s . loop/$n; done && \
    ln -s '{tmp / "elsewhere"}' ext && ln -s '{tmp / "elsewhere" / "Secret.lean"}' Out.lean && \
    ln -s Real.lean In.lean"
  return w

/-- Run `act` on a dedicated thread for at most 10 s: its result, `none` when it did not end. -/
def within10s {α} (act : IO α) : IO (Option α) := do
  let t ← IO.asTask (prio := .dedicated) act
  for _ in [0:400] do
    if ← IO.hasFinished t then
      return match t.get with | .ok a => some a | .error _ => none
    IO.sleep 25
  return none

/-- 3. The workspace scan and Find in Files on a link cycle and links out of the workspace. -/
def walks (check : Check) : IO Unit := withTempDir fun tmp => do
  let w ← walkFixture tmp
  let scan? ← within10s (Ideil.Project.Tree.walkCapped w)
  check "scan: a link cycle in the workspace ends the scan (Go to File's index)"
    scan?.isSome ""
  let files := ((scan?.map (·.1)).getD #[]).qsort (· < ·)
  check "scan: no file outside the workspace is listed through a link; a link inside is"
    (files == #["In.lean", "Real.lean"]) s!"{files.extract 0 8} ({files.size})"
  let q : Ideil.UI.SearchQuery := { text := "needle" }
  let hits? ← within10s (Ideil.Project.Search.searchFiles w q)
  check "Find in Files: a link cycle ends the search" hits?.isSome ""
  let hitFiles := ((hits?.map (·.1)).getD #[]).map (·.path.fileName.getD "")
  check "Find in Files: no hit in a file outside the workspace"
    (hitFiles.qsort (· < ·) == #["In.lean", "Real.lean"]) s!"{hitFiles}"

/-- 4. The Trash fallback: the dialogs, and a move to the Trash that never deletes for good. -/
def fallback (check : Check) : IO Unit := do
  let s := guiDoc "/w/a.lean" "def a := 1\n"
  let act (s : State) : Option (Array DialogAction) := s.dialog?.map (·.buttons.map (·.2))
  let noDelete (cs : Array Cmd) : Bool := !hasJob cs (· matches .deletePath ..)
  check "Delete dialogs: Move to Trash asks for the Trash, the no-Trash Delete for good"
    (act ({ s with trashOn := true }.treeDeleteDialog "/w/d" true) ==
        some #[.deletePath "/w/d" true, .cancel] &&
      act ({ s with trashOn := false }.treeDeleteDialog "/w/d" true) ==
        some #[.deletePath "/w/d" false, .cancel]) ""
  let (f, c) := LeanTests.Support.evs { s with trashOn := true }
    [.app (.pathTrashFailed "/w/d" "trash: it failed")]
  check "Trash failed: VS Code's question, Delete Permanently or Cancel, Cancel selected"
    (noDelete c && (f.dialog?.map fun d => (d.body, d.buttons.map (·.1), d.sel)) ==
      some (#["Failed to delete using the Trash. Do you want to permanently delete instead?",
        "This action is irreversible!"], #["Delete Permanently", "Cancel"], 1) &&
      f.message == "Could not move d to the Trash: trash: it failed")
    s!"{repr c} {repr (f.dialog?.map fun d => (d.body, d.sel))}"
  let (fe, ce) := keys f [.enter]
  let (fx, cx) := keys f [.esc]
  check "Trash failed: Enter (Cancel selected) and Esc delete nothing"
    (noDelete ce && noDelete cx && fe.dialog?.isNone && fx.dialog?.isNone) s!"{repr ce}"
  let (fy, cy) := keys f [.left, .enter]
  check "Trash failed: Delete Permanently asks for the permanent delete"
    (cy == #[.io (.deletePath "/w/d" false)] && fy.dialog?.isNone) s!"{repr cy}"
  withTempDir fun tmp => do
    IO.FS.createDirAll (tmp / "d")
    IO.FS.writeFile (tmp / "d" / "x.txt") "x\n"
    let missing := (tmp / "no-trash").toString
    let r1 ← try Ideil.Project.Tree.trashWith (some missing) (tmp / "d"); pure ""
      catch e => pure (toString e)
    let r2 ← try Ideil.Project.Tree.trashWith (some "off") (tmp / "d"); pure ""
      catch e => pure (toString e)
    check "trashWith: a failed move and no Trash both throw and keep the item"
      (!r1.isEmpty && !r2.isEmpty && (← (tmp / "d" / "x.txt").pathExists)) s!"{r1} / {r2}"

/-- 5. What a removal leaves when it cannot finish: an unreadable folder and a folder whose
entries cannot be unlinked stop `removeAll` with an error that names the removed path, the
entries it could not remove stay, and nothing behind a link in the tree is touched. -/
def unreadable (check : Check) : IO Unit := withTempDir fun tmp => do
  let out := tmp / "outside"
  plantOutside out
  let before ← snapshot out
  let rx : IO.AccessRight := { read := true, execution := true }
  let rwx : IO.AccessRight := { read := true, write := true, execution := true }
  IO.FS.createDirAll (tmp / "locked" / "sealed" / "in")
  IO.FS.writeFile (tmp / "locked" / "sealed" / "in" / "f.txt") "x\n"
  IO.FS.createDirAll (tmp / "fixed" / "ro")
  IO.FS.writeFile (tmp / "fixed" / "ro" / "kept.txt") "x\n"
  sh tmp s!"ln -s '{out}' locked/ln && ln -s '{out}' fixed/ro/ln"
  IO.setAccessRights (tmp / "locked" / "sealed") {}
  IO.setAccessRights (tmp / "fixed" / "ro") { user := rx }
  let r1 ← try Ideil.Rt.IO.removeAll (tmp / "locked"); pure "" catch e => pure (toString e)
  let r2 ← try Ideil.Rt.IO.removeAll (tmp / "fixed"); pure "" catch e => pure (toString e)
  let sealedLeft ← present (tmp / "locked" / "sealed")
  let roLeft ← present (tmp / "fixed" / "ro" / "kept.txt")
  IO.setAccessRights (tmp / "locked" / "sealed") { user := rwx }
  IO.setAccessRights (tmp / "fixed" / "ro") { user := rwx }
  check "removeAll: an unreadable folder in the tree stops the removal with an error naming the \
      removed path; that folder stays, nothing outside is touched"
    ((r1.splitOn (tmp / "locked").toString).length > 1 && sealedLeft &&
      (← snapshot out) == before) s!"error {r1}; outside now {← snapshot out}"
  check "removeAll: entries of a folder that cannot be changed stop the removal with an error; \
      they stay, nothing behind the link among them is touched"
    (!r2.isEmpty && roLeft && (← snapshot out) == before) s!"error {r2}"

/-- 7. The removed path's spelling: a trailing `/` (one or more) names the entry itself, so a link
spelled `ln/` or `ln//` loses only the link and a real folder spelled `dir/` is removed; a path
whose last component is `.` or `..`, and an empty path, are refused with nothing removed. -/
def spelling (check : Check) : IO Unit := withTempDir fun tmp => do
  let out := tmp / "outside"
  plantOutside out
  let before ← snapshot out
  sh tmp s!"ln -s '{out}' ln1 && ln -s '{out}' ln2 && ln -s '{out}' ln3 && mkdir -p plain/sub"
  -- the outside folder as it is now; empty when it is gone
  let snap : IO (Array (String × String)) := do try snapshot out catch _ => pure #[]
  let attempt (p : String) : IO String := do
    try Ideil.Rt.IO.removeAll p; pure "" catch e => pure (toString e)
  let r1 ← attempt s!"{tmp}/ln1/"
  check "removeAll: a link spelled with a trailing slash loses only the link"
    (r1.isEmpty && !(← present (tmp / "ln1")) && (← snap) == before)
    s!"error {r1}; outside now {← snapshot out}"
  let r2 ← attempt s!"{tmp}/ln2//"
  check "removeAll: a link spelled with two trailing slashes loses only the link"
    (r2.isEmpty && !(← present (tmp / "ln2")) && (← snap) == before)
    s!"error {r2}; outside now {← snapshot out}"
  let r3 ← attempt s!"{tmp}/ln3/."
  check "removeAll: a path ending in `/.` is refused; the link and what it names stay"
    (!r3.isEmpty && (← present (tmp / "ln3")) && (← snap) == before)
    s!"error {r3}; outside now {← snapshot out}"
  let r4 ← attempt s!"{tmp}/plain/sub/.."
  check "removeAll: a path ending in `/..` is refused; nothing is removed"
    (!r4.isEmpty && (← present (tmp / "plain" / "sub"))) s!"error {r4}"
  let r5 ← attempt ""
  check "removeAll: an empty path is refused" (!r5.isEmpty) ""
  let r6 ← attempt s!"{tmp}/plain/"
  check "removeAll: a real folder spelled with a trailing slash is removed"
    (r6.isEmpty && !(← present (tmp / "plain"))) s!"error {r6}"

/-- 6. The test support's folder at a fixed path (`withDirAt`): a link that another process
planted at that path before the run is removed itself, and what it names is never touched; the
folder the body gets is a new real folder. -/
def fixedPath (check : Check) : IO Unit := withTempDir fun tmp => do
  let out := tmp / "outside"
  plantOutside out
  let before ← snapshot out
  sh tmp s!"ln -s '{out}' fixed"
  let r ← try
      LeanTests.Support.withDirAt (tmp / "fixed") fun d => do
        let real := (← d.symlinkMetadata).type == .dir
        IO.FS.writeFile (d / "mine.txt") "mine\n"
        return if real then "" else "the body's folder is not a real folder"
    catch e => pure (toString e)
  check "withDirAt: a link planted at the fixed path goes, the folder it names keeps its files"
    (r.isEmpty && (← snapshot out) == before && !(← present (tmp / "fixed")))
    s!"{r}; outside now {← snapshot out}"

/-- 8. The timing lock's release (`LeanTests.Support.releaseLockAt`) at a scratch lock path: a
real lock folder with its `owner` file is removed; a link that another process put at the path
stays a link at the path, and the folder it names keeps its `owner` file. -/
def lockRelease (check : Check) : IO Unit := withTempDir fun tmp => do
  IO.FS.createDirAll (tmp / "lock")
  IO.FS.writeFile (tmp / "lock" / "owner") "me\n"
  LeanTests.Support.releaseLockAt (tmp / "lock")
  check "releaseLockAt: a real lock folder is removed" (!(← present (tmp / "lock"))) ""
  IO.FS.createDirAll (tmp / "outside")
  IO.FS.writeFile (tmp / "outside" / "owner") "someone else\n"
  sh tmp s!"ln -s '{tmp / "outside"}' lock"
  LeanTests.Support.releaseLockAt (tmp / "lock")
  let isLink ← try pure ((← (tmp / "lock").symlinkMetadata).type == .symlink) catch _ => pure false
  let left := (← (tmp / "outside").readDir).map (·.fileName)
  check "releaseLockAt: a link planted at the lock path stays, the folder it names keeps its owner"
    (isLink && (← (tmp / "outside" / "owner").pathExists) && left.size == 1) s!"{left}"

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  removal check
  property check
  walks check
  fallback check
  unreadable check
  spelling check
  lockRelease check
  fixedPath check

end LeanTests.SymlinkOperations
