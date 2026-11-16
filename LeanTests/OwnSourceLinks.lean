/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.Project.OwnSource
import Ideil.Core.Version
import LeanTests.Support.Check
import LeanTests.Support.TempDir
import LeanTests.Support.Events
import LeanTests.WebTabLinks
import Ideil.UI.Panel

/-!
# Links into IDEiL's own source, and the build identity

Run from `LeanTests/Gui.lean`'s `main`:

1. an `ideil:source/<path>:<line>:<col>` link of the manual (`RunWebJump.parse?`) asks for the
   file in IDEiL's own source (`AppJob.findOwnSource`), and the answer opens it read-only at the
   line, the status bar saying it is IDEiL's source; no source tree, or a path that is not a
   file of it, says so and opens nothing;
2. what such a link may open (`Project.OwnSource.relOk`, `resolve`): a `.lean`, `.c`, `.m` or
   `.h` file inside the source tree, symbolic links resolved; never a `..` path, an absolute path,
   `~`, a backslash or NUL, another file type, or a file a link inside the tree points to
   elsewhere;
3. an unstamped build's identity (`Ideil.identity?` is `none`; `versionLine` says so).
-/

namespace OwnSourceLinks

open Ideil.Core Ideil.Term Ideil.UI
open LeanTests.Support (Check evs hasJob withRtTempDir)

private def state : State :=
  let s : State :=
      { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString "a\n" }], cols :=
          140, rows := 40, isGui := true }
  { s with tree := FileTree.ofRoot "/w" "/" }.initTheme {}

private def jumpChecks (check : Check) : IO Unit := do
  check "D4 parse?: ideil:source/<path>:<line>:<col>, percent-decoded"
    (RunWebJump.parse? "ideil:source/Ideil/Core/Buffer.lean:23:1" ==
        some (.ownSource "Ideil/Core/Buffer.lean" 23 1) &&
     RunWebJump.parse? "ideil:source/c/ideil_sys.c:7:1" == some (.ownSource "c/ideil_sys.c" 7 1) &&
     RunWebJump.parse? "ideil:source/%2Fetc%2Fhosts:1:1" == some (.ownSource "/etc/hosts" 1 1) &&
     RunWebJump.parse? "ideil:source/no-line" == none &&
     RunWebJump.parse? "lean:source/A/B.lean:3:0" == some (.source "A/B.lean" 3 0)) ""
  -- the link from a web tab (the manual, served by the documentation server) asks for the file
  let docs := { state with site := { state.site with docsUrl? := some "http://127.0.0.1:9/" } }
  let (s1, _) := docs.openWebTab "http://127.0.0.1:9/API-Reference/" "IDEiL Documentation"
  let id := (s1.curWeb?.map (·.id)).getD 0
  let (_, c2) := evs s1 [.app (.webEvent "focus" id "page"),
      .app (.webEvent "jump" id "ideil:source/Ideil/Core/Buffer.lean:23:1")]
  check "D4 an ideil:source link asks for IDEiL's own source (findOwnSource job)"
    (hasJob c2 (· == .findOwnSource "Ideil/Core/Buffer.lean" 23)) s!"{repr c2}"
  -- the answer opens the file read-only at the line
  let p : System.FilePath := "/app/Contents/Resources/src/Ideil/Core/Buffer.lean"
  let (s3, c3) := evs s1 [.app (.ownSourceFound "Ideil/Core/Buffer.lean"
    "/app/Contents/Resources/src" (some (p, 22)))]
  let opens := c3.any fun
    | .openFile q true (some pos) => q == p && pos.line == 22
    | _ => false
  check "D4 the answer opens the shipped file read-only at the line" opens s!"{repr c3}"
  check "D4 the source tree is remembered for the status bar"
    (s3.ownSourceRoot == "/app/Contents/Resources/src") ""
  -- a read-only tab under it: the status bar says so
  let d4 : EditorDoc := { doc := { path := p }, buf := Buffer.ofString "x\n", readOnly := true }
  let s4 := s3.openDoc d4
  check "D4 the status bar names IDEiL's source on such a tab"
    ((statusText s4).contains "[read-only: IDEiL source]") (statusText s4)
  let d5 : EditorDoc :=
    { doc := { path := "/lib/X.lean" }, buf := Buffer.ofString "x\n", readOnly := true }
  let s5 := s3.openDoc d5
  check "D4 another read-only tab is just read-only"
    ((statusText s5).contains "[read-only]" && !(statusText s5).contains "IDEiL source") ""
  -- no file, no source tree
  let (s6, c6) := evs s1 [.app (.ownSourceFound "X.lean" "/src" none)]
  check "D4 a path that is no file of the source: a message, nothing opened"
    (s6.message.contains "X.lean is not a file of IDEiL's source" &&
      !c6.any (· matches .openFile ..)) s6.message
  let (s7, _) := evs s1 [.app (.ownSourceFound "X.lean" "" none)]
  check "D4 no source tree: a message" (s7.message.contains "not available") s7.message

private def boundsChecks (check : Check) : IO Unit := withRtTempDir fun t => do
  let root := t / "src"
  let out := t / "outside"
  for d in [root / "Ideil" / "Core", root / "c", out] do IO.FS.createDirAll d
  for f in [root / "Ideil.lean", root / "lakefile.lean", root / "Ideil" / "Core" / "Buffer.lean",
      root / "c" / "ideil_sys.c", root / "c" / "ideil_gui.h", root / "c" / "ideil_gui_ct.m",
      root / "MANIFEST", root / "notes.txt", out / "secret.lean"] do
    IO.FS.writeFile f "-- x\n"
  WebTabLinks.symlink out (root / "Out")  -- a link inside the tree to a folder outside
  let r (rel : String) : IO (Option String) := do
    return (← Ideil.Project.OwnSource.resolve root rel).map fun p =>
      (p.toString.drop (root.toString.length + 1)).toString
  check "D4 ideil:source: Lean, C, Objective-C and header files of the tree"
    ((← r "Ideil/Core/Buffer.lean") == some "Ideil/Core/Buffer.lean" &&
     (← r "c/ideil_sys.c") == some "c/ideil_sys.c" &&
     (← r "c/ideil_gui.h") == some "c/ideil_gui.h" &&
     (← r "c/ideil_gui_ct.m") == some "c/ideil_gui_ct.m") ""
  check "D4 ideil:source: other file types refused (the manifest, a text file)"
    ((← r "MANIFEST") == none && (← r "notes.txt") == none) ""
  check "D4 ideil:source: `..`, absolute paths, `~`, backslash and NUL refused"
    ((← r "../outside/secret.lean") == none && (← r "Ideil/../../outside/secret.lean") == none &&
     (← r (out / "secret.lean").toString) == none && (← r "/etc/hosts") == none &&
     (← r "~/x.lean") == none && (← r "Ideil\\Core\\Buffer.lean") == none &&
     (← r "Ideil.lean\x00") == none) ""
  check "D4 ideil:source: a link inside the tree to a folder outside is not followed"
    ((← r "Out/secret.lean") == none) ""
  check "D4 ideil:source: a missing file is none" ((← r "Ideil/Core/Nope.lean") == none) ""
  check "D4 OwnSource.isTree: a tree has Ideil.lean and lakefile.lean"
    ((← Ideil.Project.OwnSource.isTree root) && !(← Ideil.Project.OwnSource.isTree out)) ""
  check "D4 OwnSource.candidates: the bundle's Resources/src, then the checkout"
    ((Ideil.Project.OwnSource.candidates "/A/IDEiL.app/Contents/MacOS/IDEiL").map (·.toString) ==
      ["/A/IDEiL.app/Contents/MacOS/../Resources/src", "/A/IDEiL.app/Contents/MacOS/../../.."]) ""

private def identityChecks (check : Check) : IO Unit := do
  check "D4 an unstamped build: no identity, the version line says so"
    (Ideil.identity?.isNone &&
      Ideil.versionLine == s!"{Ideil.version} (development build, not stamped)" &&
      Ideil.identitySlot.length == 256 && Ideil.identitySlot.startsWith "@ideil-identity@") ""

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  jumpChecks check
  boundsChecks check
  identityChecks check

end OwnSourceLinks
