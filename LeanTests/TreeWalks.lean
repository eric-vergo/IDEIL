/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Tree
import Ideil.Project.Search
import Ideil.Project.BlueprintCache
import LeanTests.Support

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
  IO.FS.writeFile (w / ".git" / "refs" / "heads" / "main") "0000000000000000000000000000000000000000\n"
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

/-- Every check of this module. -/
def run (check : Check) : IO Unit := do
  stats check
  gitLink check

end LeanTests.TreeWalks
