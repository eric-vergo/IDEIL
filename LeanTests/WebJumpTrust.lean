/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import Ideil.Project.BlueprintCache
import Ideil.Project.BlueprintAnchors
import LeanTests.TrustPrompt
import LeanTests.WorkspaceTrust
import LeanTests.Support.TempDir
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import LeanTests.Support.Mouse

/-!
# Jumps out of web tabs under workspace trust

Run from `LeanTests/Gui.lean`'s `main`, through the stub shell (`IdeilGui.Loop.step`: the jobs run
for real, with the shell's trust chokepoint) on a small project on disk, with workspace trust on:

1. **a trusted folder**: Blueprint: Open serves the folder's site and opens it in a web tab; after a
   press in the page, a `lean:decl/` link and a `lean:source/` link open the declaration's file in
   the editor at the declaration's line; on the dependency graph's page with a node's view in the
   URL (`#node=<label>`), a press on the toolbar's `Lean` reads the node's declarations from the
   site's manifest and opens the file at the line too;
2. **a restricted folder**: Blueprint: Open serves nothing and opens the trust prompt instead;
   with the prompt answered Stay restricted, the same links from a page of IDEiL's own manual
   (served in any mode) still open the file at the line (reading a file and finding a declaration
   run none of the folder's code), and a `lean:scratch/` link from a bundled book's page fills the
   Scratchpad; the same links from a file's page are refused, with the reason;
3. **the GUI flows' copy of a real site** (`tests/gui/site-copy.sh`, the `nodeview` and `stats`
   flows of `tests/gui/app-flows.sh`): a project whose `lake-manifest.json` is newer than its built
   site is stale to the freshness check (and the flows' fake toolchain would rebuild it, writing a
   stub over the manifest the toolbar's `Lean` reads); the flows' copy of it is fresh (adopted),
   keeps the graph's node declarations and names its trust file.
-/

namespace LeanTests.WebJumpTrust

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check withRtTempDir guiDocs evs)
open LeanTests.WorkspaceTrust (withMode)

/-- The declaration's file: `B.alpha` on line 4 (0-based 3). -/
def alphaText : String :=
  "namespace B\n\n/-- The first. -/\ntheorem alpha : True := trivial\n\nend B\n"

/-- The dependency graph's page: the graph data script only (`BlueprintAnchors.isGraphPage`). -/
def graphPage : String :=
  "<html><body><script type=\"application/json\" class=\"bp-graph-data\">{}</script>\
    </body></html>"

/-- The site's manifest: one graph node `alpha_node` whose statement is `B.alpha`. -/
def manifest : String :=
  "{\"graphs\":[{\"nodes\":[{\"label\":\"alpha_node\",\"previewKey\":\"alpha--statement\"}]}],\
    \"previews\":[{\"key\":\"alpha--statement\",\"codeData\":{\"externalDecls\":\
    [{\"canonical\":\"B.alpha\"}]}}]}"

/-- A Lake project with `B/Alpha.lean` and a built site with the graph page at `root`. -/
def mkProject (root : System.FilePath) : IO Unit := do
  let site := root / "_out" / "site" / "html-multi"
  IO.FS.createDirAll (root / "B")
  IO.FS.createDirAll (site / "Dependency-Graph")
  IO.FS.createDirAll (site / "-verso-data")
  IO.FS.writeFile (root / "lakefile.toml") "name = \"fx\"\n\n[[lean_lib]]\nname = \"B\"\n"
  IO.FS.writeFile (root / "B" / "Alpha.lean") alphaText
  IO.FS.writeFile (site / "index.html") "<html><body><h1>Blueprint</h1></body></html>\n"
  IO.FS.writeFile (site / "Dependency-Graph" / "index.html") graphPage
  IO.FS.writeFile (site / "-verso-data" / "blueprint-manifest.json") manifest

/-- The GUI state on the project at `root` (opened as a folder, no file), trust on, its blueprint
known to be built. -/
def state (root : System.FilePath) : State :=
  let s := guiDocs #[] (tree := FileTree.ofRoot root "/")
  { s with trust := { enabled := true },
           blueprint := { detected := true, outDir := (root / "_out/site/html-multi").toString,
                          outExists := true } }

/-- Step the stub shell with `evs` injected first, then until `done` holds, for at most `waitMs`
of wall time (`LeanTests.Support.waitUntil`; each step waits up to 50 ms for input, less while a
job runs); the last shell, `none` when the shell quit. The limit is on time, not on steps: a step
returns early while a job is pending, so a count of steps ran out before a job that a loaded
machine delayed had answered. A wait that runs out says so on stderr, so the check after it, which
reads the state, names why it failed. -/
def stepUntil (r : Stub.Rec) (sh : Shell) (evs : Array Event) (done : Shell → Bool)
    (waitMs : Nat := 60000) : IO (Option Shell) := do
  r.events.set evs
  let last ← IO.mkRef (some sh)
  let steps ← IO.mkRef 0
  LeanTests.Support.waitUntil (stepMs := 0) (limitMs := waitMs) do
    let some sh := ← last.get | return true
    steps.modify (· + 1)
    match ← step (Stub.backend r) {} sh 50 with
    | some sh' => last.set (some sh'); return done sh'
    | none => last.set none; return true
  let sh? ← last.get
  if sh?.any (!done ·) then
    IO.eprintln s!"stepUntil: the condition did not hold within {waitMs} ms ({← steps.get} steps)"
  return sh?

/-- The active tab shows file `p` with the cursor on line `ln` (0-based). -/
def atLine (p : System.FilePath) (ln : Nat) (sh : Shell) : Bool :=
  sh.st.cur.kind matches .text && sh.st.doc.path == p && sh.st.buf.cur.line == ln

/-- The web tab's events for a press in its page, then a link the page follows. -/
def follow (id : Nat) (url : String) : Array Event :=
  #[.app (.webEvent "press" id ""), .app (.webEvent "jump" id url)]

/-- Back to web tab `id` (the editor shows the file the last jump opened). -/
def toWeb (sh : Shell) (id : Nat) : Shell := { sh with st := (sh.st.activateWebTab id none).1 }

/-- The steps of `trusted` (the caller stops the site's server). -/
def trustedSteps (check : Check) (root : System.FilePath) : IO Unit := do
  let alpha := root / "B" / "Alpha.lean"
  let r ← Stub.new 140 40
  let some sh ← stepUntil r { st := state root } #[.app (.command .blueprintOpen)]
      (·.st.curWeb?.isSome) | check "trusted: step" false ""; return
  let w? := sh.st.curWeb?
  check "trusted folder: Blueprint: Open serves the site and shows it in a web tab"
    (sh.st.site.url?.isSome && w?.isSome && sh.st.dialog?.isNone) s!"{repr sh.st.site.url?}"
  let some w := w? | return
  let base := sh.st.site.url?.getD ""
  let some sh ← stepUntil r sh (follow w.id "lean:decl/B.alpha") (atLine alpha 3)
    | check "trusted: step" false ""; return
  check "trusted folder: a lean:decl link from the web tab opens the file at its line"
    (atLine alpha 3 sh) s!"{sh.st.doc.path} {repr sh.st.buf.cur} {sh.st.message}"
  let sh := { sh with st := sh.st.setCursorAt ⟨0, 0⟩ }
  let sh := toWeb sh w.id
  let some sh ← stepUntil r sh (follow w.id "lean:source/B/Alpha.lean:4:0") (atLine alpha 3)
    | check "trusted: step" false ""; return
  check "trusted folder: a lean:source link from the web tab opens the file at its line"
    (atLine alpha 3 sh) s!"{sh.st.doc.path} {repr sh.st.buf.cur} {sh.st.message}"
  -- the graph's page with a node's view in the URL: the toolbar's Lean
  let sh := { sh with st := sh.st.setCursorAt ⟨0, 0⟩ }
  let sh := toWeb sh w.id
  let url := base ++ "Dependency-Graph/#node=alpha_node"
  let some sh ← stepUntil r sh #[.app (.webEvent "done" w.id url)]
      (fun sh => (sh.st.webTab? w.id).any (·.declsPage == WebTab.pageOf url))
    | check "trusted: step" false ""; return
  let w2 := (sh.st.webTab? w.id).getD default
  check "trusted folder: the graph page's declarations: the node view's from the manifest"
    (w2.leanTargets == #["B.alpha"])
    s!"{w2.decls} on {w2.declsPage} (want {WebTab.pageOf url}); tab at {w2.url}; {sh.st.message}"
  -- a press and a release on the toolbar's Lean (the stub draws the cell chrome: its cell; the
  -- served site's page shows the slim row)
  let a := RunWebTab.area (layout sh.st)
  let bx := ((RunWebTab.toolbar a.w (sh.st.webSlim w2)).find? (·.2.2 == .lean)).map (·.1) |>.getD 0
  let some sh ← stepUntil r sh #[LeanTests.Support.Mouse.press (a.x + bx + 1) a.y,
      LeanTests.Support.Mouse.release (a.x + bx + 1) a.y] (atLine alpha 3)
    | check "trusted: step" false ""; return
  check "trusted folder: the toolbar's Lean on #node= opens the node's declaration, its line"
    (atLine alpha 3 sh) s!"{sh.st.doc.path} {repr sh.st.buf.cur} {sh.st.message}"

/-- A trusted folder: the site served and shown; links and the toolbar's Lean open the file at
the declaration's line. -/
def trusted (check : Check) (root : System.FilePath) : IO Unit := do
  let store := root.parent.get! / "trust-on"
  IO.FS.writeFile store (TrustStore.add "" root.toString)
  -- the site's server is keyed by the root's real path; stopped at the end (a live server keeps
  -- the test process from exiting)
  let key ← Ideil.Project.Session.canonical root.toString
  try withMode (.store (some store)) (trustedSteps check root)
  finally Ideil.Project.Serve.stop key

/-- A restricted folder: no site, the prompt; after Stay restricted the links of a page still
open the file at the line, and a scratch link fills the Scratchpad; a file's page's links do not. -/
def restricted (check : Check) (root : System.FilePath) : IO Unit := do
  let alpha := root / "B" / "Alpha.lean"
  let store := root.parent.get! / "trust-off"
  IO.FS.writeFile store ""
  withMode (.store (some store)) do
    let r ← Stub.new 140 40
    let some sh ← stepUntil r { st := state root } #[.app (.command .blueprintOpen)]
        (·.st.dialog?.isSome) | check "restricted: step" false ""; return
    check "restricted folder: Blueprint: Open serves nothing and opens the trust prompt"
      (sh.st.site.url?.isNone && sh.st.curWeb?.isNone &&
       (sh.st.dialog?.any (·.title == TrustPrompt.title))) s!"{repr sh.st.site.url?}"
    let sh := { sh with st := (LeanTests.TrustPrompt.pressButton sh.st "Stay restricted").1 }
    -- a file's page in a web tab: its links do not act
    let (st, _) := sh.st.openWebTab "file:///tmp/fx-page.html" "Page"
    let fid := (st.curWeb?.map (·.id)).getD 0
    let (st, _) := evs st (follow fid "lean:decl/B.alpha").toList
    check "restricted folder: a lean:decl link from a file's page is refused, with the reason"
      (st.cur.kind.isWeb && st.message.startsWith "Only IDEiL's own pages") st.message
    -- a page of IDEiL's manual in a web tab (not the folder's site): its links
    let docs := "http://127.0.0.1:41234/0123456789abcdef0123456789abcdef/"
    let st := { st with site := { st.site with docsUrl? := some docs, docsBooks := ["reference"] } }
    let (st, _) := st.openWebTab (docs ++ "manual/") "Manual"
    let sh := { sh with st }
    let id := (sh.st.curWeb?.map (·.id)).getD 0
    let some sh ← stepUntil r sh (follow id "lean:decl/B.alpha") (atLine alpha 3)
      | check "restricted: step" false ""; return
    check "restricted folder: a lean:decl link from a web tab opens the file at its line"
      (atLine alpha 3 sh && sh.st.dialog?.isNone)
      s!"{sh.st.doc.path} {repr sh.st.buf.cur} {sh.st.message}"
    let sh := { sh with st := sh.st.setCursorAt ⟨0, 0⟩ }
    let sh := toWeb sh id
    let some sh ← stepUntil r sh (follow id "lean:source/B/Alpha.lean:4:0") (atLine alpha 3)
      | check "restricted: step" false ""; return
    check "restricted folder: a lean:source link from a web tab opens the file at its line"
      (atLine alpha 3 sh) s!"{sh.st.doc.path} {repr sh.st.buf.cur} {sh.st.message}"
    let sh := toWeb sh id
    let sh := { sh with st := sh.st.loadWebTab id (docs ++ "reference/Terms/") }
    let code := "lean:scratch/example%20%3A%20True%20%3A%3D%20trivial"
    let some sh ← stepUntil r sh (follow id code)
        (fun sh => Scratch.shown sh.st.scratch.input == "example : True := trivial")
      | check "restricted: step" false ""; return
    check "restricted folder: a lean:scratch link from a book's page fills the Scratchpad"
      (Scratch.shown sh.st.scratch.input == "example : True := trivial")
      (Scratch.shown sh.st.scratch.input)

/-- The GUI flows' copy of a real site whose `lake-manifest.json` is newer than the site. -/
def siteCopy (check : Check) (tmp : System.FilePath) : IO Unit := do
  let src := tmp / "src"
  mkProject src
  IO.FS.writeFile (src / "lean-toolchain") "leanprover/lean4:v4.36.0\n"
  IO.FS.writeFile (src / "BlueprintMain.lean")
    "-- blueprintMain\ndef main : IO Unit := pure ()\n"
  IO.sleep 20
  -- written after the site: as the shared test projects' manifest after a move of the pins
  IO.FS.writeFile (src / "lake-manifest.json") "{\"version\": \"1.1.0\", \"packages\": []}\n"
  let verdictOf (root : System.FilePath) : IO BlueprintVerdict := do
    let some ws ← Ideil.Project.find? root | return .failed "no workspace"
    let some info ← ws.blueprint? | return .failed "no blueprint"
    Ideil.Project.BlueprintCache.check ws info
  let v0 ← verdictOf src
  check "a site older than lake-manifest.json, no record: stale (Open rebuilds it)"
    (v0 matches .stale _ true _) (Ideil.Project.BlueprintCache.verdictText v0)
  let dst := tmp / "copy"
  let out ← IO.Process.output
    { cmd := "bash", args := #["tests/gui/site-copy.sh", src.toString, dst.toString] }
  check "web jump trust: the site copy script exits with status 0" (out.exitCode == 0) out.stderr
  let v1 ← verdictOf (dst / "proj")
  check "the flows' copy (site-copy.sh): the site fresh (adopted), so no fake rebuild"
    (v1 == .fresh true) (Ideil.Project.BlueprintCache.verdictText v1)
  let ds ← Ideil.Project.BlueprintAnchors.pageDecls
    (dst / "proj" / "_out/site/html-multi/Dependency-Graph/index.html")
  check "the flows' copy keeps the graph's node declarations"
    (ds == #[("node=alpha_node", #["B.alpha"])]) s!"{ds}"
  let trust ← try IO.FS.readFile (dst / "trust") catch _ => pure ""
  let realDst ← try IO.FS.realPath dst catch _ => pure dst
  check "the flows' copy names its trust: the copy by its real path"
    (trust.trimAscii.toString == (realDst / "proj").toString) trust

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  withRtTempDir fun tmp => do
    let tmp ← IO.FS.realPath tmp
    IO.FS.createDirAll (tmp / "on")
    IO.FS.createDirAll (tmp / "off")
    mkProject (tmp / "on" / "proj")
    mkProject (tmp / "off" / "proj")
    trusted check (tmp / "on" / "proj")
    restricted check (tmp / "off" / "proj")
    siteCopy check tmp

end LeanTests.WebJumpTrust
