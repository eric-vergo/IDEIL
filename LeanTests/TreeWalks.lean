/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Project.Tree
import Ideil.Project.Search
import Ideil.Project.BlueprintCache
import Ideil.Project.BlueprintAnchors
import Ideil.Project.Ilean
import Ideil.Project.DefaultTarget
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.Support.Check

/-!
# Tree walks: one set of rules for every walk, the repository's `.git` never reached

Run from `LeanTests/Gui.lean`'s `main` (`ideil-gui-test`; `IDEIL_WALKS_ONLY=1` runs these alone).
Every tree is built in a fresh temporary directory (`withRtTempDir`), and every link points inside
it.

1. **The Project Stats page's inputs** (`BlueprintCache.statsInputs`, read by the blueprint's
   freshness check and the generated site's check): the walk ends on a link cycle (`a -> .`,
   `b -> .`), and lists nothing outside the workspace through a link (`out -> ../outside`) nor
   anything twice through a link to an ancestor (`self -> .`).
2. **The repository's `.git` behind a link** (`x -> .git`): the workspace scan lists no `x/` path,
   Find in Files has no hit there, and Replace in Files leaves `.git/HEAD` byte-identical, also for
   a hit that names `x/HEAD` directly.
3. **The one tree walk's rules** (`Tree.walkWith`): each link rule (`inside`, `files`, `none`) on
   one tree with a link cycle, a link out, a linked file and a linked folder; a real `.git` never
   entered whatever the rules; the caps; `underGit` and `depthFirstLt`; and every walk that goes
   through it (the site's pages for freshness and anchors, the reference index's `.ilean` and
   `.lean` walks, a glob's modules) ends on a cycle and lists nothing outside.
4. **The permanent delete while the tree changes** (`Ideil.Rt.IO.removeAll`): a folder being
   emptied is swapped for a link to a folder outside (another process renames it and puts the link
   in its place): the removal goes on in the folder it opened and the folder outside keeps every
   file; a tree nested deeper than the removal's 100 levels is refused, not followed.
-/

namespace LeanTests.TreeWalks

open LeanTests.Support (Check withRtTempDir)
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

/-- 1. The Project Stats page's input walk. -/
def stats (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let w := tmp / "ws"
  IO.FS.createDirAll (w / "Sub")
  IO.FS.createDirAll (tmp / "outside")
  IO.FS.writeFile (w / "A.lean") "def a := 1\n"
  IO.FS.writeFile (w / "Sub" / "B.lean") "def b := 1\n"
  IO.FS.writeFile (w / "README.md") "# r\n"
  IO.FS.writeFile (tmp / "outside" / "Secret.lean") "def secret := 1\n"
  sh w "ln -s ../outside out && ln -s . self"
  let got? ← within10s (Ideil.Project.BlueprintCache.statsInputs w)
  let got := got?.getD #[]
  check "statsInputs: a link out and a link to the workspace itself end the walk" got?.isSome ""
  check "statsInputs: nothing outside the workspace, nothing twice through a link to an ancestor"
    (got == #["A.lean", "README.md", "Sub/B.lean"]) s!"{got}"
  -- a folder whose only entries are two links to itself (the walk had no end)
  let c := tmp / "cycle"
  IO.FS.createDirAll c
  sh c "ln -s . a && ln -s . b"
  let cyc? ← within10s (Ideil.Project.BlueprintCache.statsInputs c)
  check "statsInputs: two links to the folder itself end the walk" (cyc? == some #[])
    s!"{cyc?}"

/-- The workspace under `tmp` with a repository's `.git` and the link `x -> .git`; every file holds
the word `main`. -/
def gitFixture (tmp : System.FilePath) : IO System.FilePath := do
  let w := tmp / "repo"
  IO.FS.createDirAll (w / ".git" / "refs" / "heads")
  IO.FS.writeFile (w / ".git" / "HEAD") "ref: refs/heads/main\n"
  IO.FS.writeFile (w / ".git" / "config") "[branch \"main\"]\n\tremote = origin\n"
  IO.FS.writeFile (w / ".git" / "refs" / "heads" / "main") "0000000000000000000000000000000000\n"
  IO.FS.writeFile (w / "Main.lean") "def main := 1\n"
  sh w "ln -s .git x"
  return w

/-- 2. The repository's `.git` reached through a link. -/
def gitLink (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let w ← gitFixture tmp
  let head0 ← IO.FS.readBinFile (w / ".git" / "HEAD")
  let cfg0 ← IO.FS.readBinFile (w / ".git" / "config")
  let (files, _) ← Ideil.Project.Tree.walkCapped w
  check "scan: a link to the repository's .git is not followed"
    (files == #["Main.lean"]) s!"{files}"
  let q : SearchQuery := { text := "main" }
  let (hits, _) ← Ideil.Project.Search.searchFiles w q
  let rels := hits.map fun h => (Ideil.Core.Path.relTo? h.path w).getD h.path.toString
  check "Find in Files: no hit in the repository's .git through a link"
    (rels == #["Main.lean"]) s!"{rels}"
  -- the hits as found, plus a forged one naming x/HEAD directly (a stale or crafted list)
  let forged : SearchHit := { path := w / "x" / "HEAD", pos := { line := 0, col := 16 }, len := 4
                              text := "ref: refs/heads/main" }
  let forgedCfg : SearchHit := { path := w / "x" / "config", pos := { line := 0, col := 9 }
                                 len := 4, text := "[branch \"main\"]" }
  discard <| Ideil.Project.Search.replaceOnDisk w (hits ++ #[forged, forgedCfg]) "other" q
  check "Replace in Files: .git/HEAD and .git/config byte-identical"
    ((← IO.FS.readBinFile (w / ".git" / "HEAD")) == head0 &&
      (← IO.FS.readBinFile (w / ".git" / "config")) == cfg0)
    (← IO.FS.readFile (w / ".git" / "HEAD"))
  check "Replace in Files: the workspace's own file is rewritten"
    ((← IO.FS.readFile (w / "Main.lean")) == "def other := 1\n") ""

/-- The tree of the rule checks: `A.lean`, `Sub/B.lean`, a real `.git/config.lean`, a linked file
inside (`L.lean -> Sub/B.lean`), a linked folder inside (`ln -> Sub`), a link out (`out -> ../o`),
a link cycle (`c1 -> c2`, `c2 -> c1`) and a link to the root (`self -> .`). -/
def rulesFixture (tmp : System.FilePath) : IO System.FilePath := do
  let w := tmp / "w"
  IO.FS.createDirAll (w / "Sub")
  IO.FS.createDirAll (w / ".git")
  IO.FS.createDirAll (tmp / "o")
  IO.FS.writeFile (w / "A.lean") "a\n"
  IO.FS.writeFile (w / "Sub" / "B.lean") "b\n"
  IO.FS.writeFile (w / ".git" / "config.lean") "g\n"
  IO.FS.writeFile (tmp / "o" / "O.lean") "o\n"
  sh w "ln -s Sub/B.lean L.lean && ln -s Sub ln && ln -s ../o out && ln -s c2 c1 && ln -s c1 c2 && \
    ln -s . self"
  return w

/-- 3. The one tree walk's rules, and the walks that go through it. -/
def rules (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let w ← rulesFixture tmp
  let open_ (l : Ideil.Project.Tree.WalkLinks) : IO (Option (Array String)) := do
    let r? ← within10s (Ideil.Project.Tree.walkWith w { links := l })
    return r?.map fun (fs, _) => fs.qsort (· < ·)
  let inside ← open_ .inside
  check "walkWith inside: a linked file and folder inside, nothing outside, no .git, cycles end"
    (inside == some #["A.lean", "L.lean", "Sub/B.lean"]) s!"{inside}"
  let files ← open_ .files
  check "walkWith files: a linked file inside is listed, no linked folder is entered"
    (files == some #["A.lean", "L.lean", "Sub/B.lean"]) s!"{files}"
  let none_ ← open_ .none
  check "walkWith none: every link left out" (none_ == some #["A.lean", "Sub/B.lean"]) s!"{none_}"
  -- a link straight to the root's .git, with rules that name nothing
  sh w "ln -s .git g && ln -s .git/config.lean gc.lean"
  let g ← open_ .inside
  check "walkWith: a link to .git or a file in it is never followed, whatever the rules"
    (g == some #["A.lean", "L.lean", "Sub/B.lean"]) s!"{g}"
  let (capped, cut) ← Ideil.Project.Tree.walkWith w { cap := 1 }
  check "walkWith: the file cap stops the walk and says so" (capped.size == 1 && cut) s!"{capped}"
  -- a folder of 300 empty folders and 300 files: the entries looked at are bounded, folders too
  IO.FS.createDirAll (tmp / "wide")
  for i in [0:300] do
    IO.FS.createDirAll (tmp / "wide" / s!"d{i}")
    IO.FS.writeFile (tmp / "wide" / s!"f{i}.lean") ""
  let (few, cutWide) ← Ideil.Project.Tree.walkWith (tmp / "wide") { entryCap := 50 }
  check "walkWith: the entry budget stops a walk of a wide folder and says so"
    (few.size ≤ 50 && cutWide) s!"{few.size} {cutWide}"
  let noFiles : Ideil.Project.Tree.WalkRules := { entryCap := 50, keepFile := fun _ => false }
  let (dirsOnly, cutDirs) ← Ideil.Project.Tree.walkWith (tmp / "wide") noFiles
  check "walkWith: entries that list no file count against the budget too"
    (dirsOnly.isEmpty && cutDirs) s!"{dirsOnly.size} {cutDirs}"
  let (all, cutAll) ← Ideil.Project.Tree.walkWith (tmp / "wide")
  check "walkWith: under the budget every file is listed" (all.size == 300 && !cutAll)
    s!"{all.size} {cutAll}"
  let (names, more) ← Ideil.Rt.IO.listDirMax (tmp / "wide") 10
  check "listDirMax: at most the names asked for, and whether there were more"
    (names.size == 10 && more) s!"{names.size} {more}"
  let (_, missing) ← Ideil.Project.Tree.walkCapped (tmp / "absent")
  check "an unreadable root cannot give complete coverage" missing ""
  let (_, short) ← Ideil.Project.Tree.walkWith (tmp / "wide") { depthCap := 0 }
  check "the depth limit reports incomplete coverage" short ""
  let (shallow, _) ← Ideil.Project.Tree.walkWith w { depthCap := 0 }
  check "walkWith: the depth cap keeps out deeper folders"
    (!shallow.contains "Sub/B.lean" && shallow.contains "A.lean") s!"{shallow}"
  let ug := Ideil.Project.Tree.underGit
  check "underGit: a component .git below the root, not the root itself, not a .github"
    (ug "/r" "/r/.git/HEAD" && ug "/r" "/r/a/.git" && !ug "/r" "/r" && !ug "/r" "/r/.github/x" &&
      !ug "/r/.git" "/r/.git/HEAD") ""
  let lt := Ideil.Project.Tree.depthFirstLt
  check "depthFirstLt: a folder's files and folders by name, component by component"
    (#["b", "a.html", "a/x.html"].qsort lt == #["a/x.html", "a.html", "b"]) ""
  -- the walks that go through walkWith end on the fixture and list nothing outside
  let ph? ← within10s (Ideil.Project.BlueprintCache.pageHashes w)
  check "pageHashes over walkWith: ends, no page" ((ph?.map (·.size)) == some 0)
    s!"{ph?.map (·.size)}"
  sh w "printf x > Sub/p.html && ln -s ../o/O.lean out.html && printf y > top.html"
  let ps? ← within10s (Ideil.Project.BlueprintAnchors.pages w)
  check "BlueprintAnchors.pages over walkWith: ends, depth-first by name, no page outside"
    (ps? == some #["Sub/p.html", "top.html"]) s!"{ps?}"
  let il? ← within10s (Ideil.Project.Ilean.walkLean w)
  let il := (il?.getD #[]).map (fun (r, _) => "/".intercalate r) |>.qsort (· < ·)
  check "Ilean.walkLean over walkWith: ends, a linked file inside, nothing outside"
    (il?.isSome && il == #["A.lean", "L.lean", "Sub/B.lean"]) s!"{il}"
  let mb? ← within10s (Ideil.Project.DefaultTarget.modulesBelow w "Sub")
  check "DefaultTarget.modulesBelow over walkWith: the modules under the folder"
    (mb? == some #["Sub.B"]) s!"{mb?}"

/-- 4. The permanent delete while another process swaps a folder for a link. -/
def removalRace (check : Check) : IO Unit := withRtTempDir fun tmp => do
  let root := tmp / "root"
  let out := tmp / "outside"
  IO.FS.createDirAll (root / "a")
  IO.FS.createDirAll out
  let names := (List.range 4000).toArray.map fun i => s!"f{1000000 + i}"
  for n in names do
    IO.FS.writeFile (root / "a" / n) "mine\n"
    IO.FS.writeFile (out / n) "keep\n"
  -- the swapper: once the removal has begun on `a` (its first file gone), `a` is renamed away
  -- and a link to the folder outside, made beforehand, is renamed into its place at once
  sh tmp "ln -s ../outside lnk"
  let first := root / "a" / names[0]!
  let swapper ← IO.asTask (prio := .dedicated) do
    for _ in [0:200000] do
      unless ← first.pathExists do break
    IO.FS.rename (root / "a") (tmp / "moved")
    IO.FS.rename (tmp / "lnk") (root / "a")
  let r ← try Ideil.Rt.IO.removeAll root; pure "" catch e => pure (toString e)
  discard <| IO.wait swapper
  let left ← names.filterM fun (n : String) => return !(← (out / n).pathExists)
  check "removeAll: a folder swapped for a link during the removal sends nothing outside"
    (left.isEmpty) s!"{left.size} files outside removed; removal: {r}"
  -- a tree deeper than the removal's bound: refused with an error, the folder outside untouched
  let deep := tmp / "deep"
  let mut d := deep
  for _ in [0:105] do d := d / "d"
  IO.FS.createDirAll d
  let r2 ← try Ideil.Rt.IO.removeAll deep; pure "" catch e => pure (toString e)
  check "removeAll: folders nested past 100 levels are refused, not removed half-way out"
    (!r2.isEmpty && (← out.pathExists)) r2
  -- removed in two parts, each within the bound: the lower 55 levels first, then the rest
  let mut half := deep
  for _ in [0:50] do half := half / "d"
  try Ideil.Rt.IO.removeAll half catch _ => pure ()
  try Ideil.Rt.IO.removeAll deep catch _ => pure ()
  check "removeAll: the deep tree removed in parts within the bound leaves nothing"
    (!(← deep.pathExists)) ""

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  stats check
  gitLink check
  rules check
  removalRace check

end LeanTests.TreeWalks
