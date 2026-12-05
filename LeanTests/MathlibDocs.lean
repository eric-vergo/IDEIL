/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Fixtures
import LeanTests.Support.Flow
import LeanTests.Support.Mouse
import Ideil.UI.Panel

/-!
# Mathlib documentation lookup tests

Checks for the Mathlib docs lookup (`Ideil/UI/DocsUrl.lean`, `Ideil/UI/RunDocs.lean`), run from
`LeanTests/Gui.lean`'s `main`: the path → module page table (8 cases: Mathlib, Batteries, Init,
Std, Lean, Lake, project-local, a realpath-prefixed root), `fullNameOfSignature`, the reducer on
`EngineUpdate.docs` (GUI → `webOpen`, terminal → `openUrl`, project-local → message), the
command, key, palette title, Go menu and context-menu entries, the stub backend's `web open
https://…#Nat.add_comm`, and the cells of `tests/gui/open_docs_mouse.txt`.
-/

namespace MathlibDocs

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs cmd hasJob guiDoc)
open LeanTests.Support (Flow.mouseOnly Flow.presses Flow.hasStep Flow.expects)
open LeanTests.Support.Mouse (click)

/-- The GUI state of the script (140×40, sidebar, command bar and chrome on) on `text`. -/
def gui (text : String) (cols := 140) (rows := 40) : State :=
  guiDoc "/w/a.lean" text cols rows

/-- The terminal state on `text` (80×24). -/
def tui (text : String) : State :=
  { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString text }], cols := 80,
    rows := 24,
    tree := FileTree.ofRoot "/w" "/" }

/-- The cells `tests/gui/open_docs_mouse.txt` presses (140×40, chrome on, `tests/fixtures/ok.lean`):
`Nat` on line 5 (`def double (n : Nat) …`, column 16) and the `Open Documentation` row of the text
menu that a right press there opens. -/
structure ScriptCells where
  /-- The cell of `Nat` on line 5 of the fixture: (column, row). -/
  nat : Nat × Nat := (50, 7)
  /-- The cell of the `Open Documentation` row of the text menu: (column, row). -/
  docsRow : Nat × Nat := (52, 13)

private def mathlibSrc : String := "/w/.lake/packages/mathlib/Mathlib/Data/Nat/Defs.lean"
private def initSrc : String :=
  "/Users/u/.elan/toolchains/leanprover--lean4---v4.36.0/src/lean/Init/Data/Nat/Basic.lean"
private def natAddComm : String := "https://leanprover-community.github.io/mathlib4_docs/Init/Data/Nat/Basic.html#Nat.add_comm"

/-- The Mathlib documentation lookup checks. -/
def run (check : Check) : IO Unit := do
  -- 1. the path → module page table
  let cases : Array (String × String × Option String) := #[
    ("/w", mathlibSrc, some "Mathlib/Data/Nat/Defs"),
    ("/w", "/w/.lake/packages/batteries/Batteries/Data/List/Basic.lean",
      some "Batteries/Data/List/Basic"),
    ("/w", "/Users/u/.elan/toolchains/leanprover--lean4---v4.36.0/src/lean/Init/Prelude.lean",
      some "Init/Prelude"),
    ("/w", "/opt/lean/src/lean/Std/Data/HashMap/Basic.lean", some "Std/Data/HashMap/Basic"),
    ("/w", "/opt/lean/src/lean/Lean/Elab/Command.lean", some "Lean/Elab/Command"),
    ("/w", "/opt/lean/src/lean/lake/Lake/Config/Package.lean", some "Lake/Config/Package"),
    ("/w", "/w/Foo/Bar.lean", none),
    ("/tmp/p", "/private/tmp/p/.lake/packages/mathlib/Mathlib/Order/Basic.lean",
      some "Mathlib/Order/Basic")]
  let wrong := cases.filter fun (r, p, w) => DocsUrl.moduleOfPath r p != w
  check "moduleOfPath: the 8 cases" wrong.isEmpty
    s!"{wrong.map fun (r, p, _) => (p, DocsUrl.moduleOfPath r p)}"
  check
    "moduleOfPath: the other hosted packages; ImportGraph and a relative project file are none"
    (DocsUrl.moduleOfPath "/w" "/w/.lake/packages/aesop/Aesop/Frontend/Command.lean" ==
      some "Aesop/Frontend/Command" &&
     DocsUrl.moduleOfPath "/w" "/w/.lake/packages/plausible/Plausible/Random.lean" ==
       some "Plausible/Random" &&
     DocsUrl.moduleOfPath "/w" "/w/.lake/packages/proofwidgets/ProofWidgets/Component/Basic.lean" ==
       some "ProofWidgets/Component/Basic" &&
     DocsUrl.moduleOfPath "/w" "/w/.lake/packages/Qq/Qq/Macro.lean" == some "Qq/Macro" &&
     DocsUrl.moduleOfPath "/w" "/w/.lake/packages/importGraph/ImportGraph/Imports.lean" == none &&
     DocsUrl.moduleOfPath "/w" "Foo/Bar.lean" == none && DocsUrl.moduleOfPath "/w"
       "/w/.lake/packages/mathlib/README.md" == none) ""
  check "mathlib docs: docsUrl? and moduleOfName? build the page URL"
      (DocsUrl.docsUrl? "/w" initSrc "Nat.add_comm" ==
    some natAddComm &&
    DocsUrl.docsUrl? "/w" "/w/A.lean" "A.x" == none && DocsUrl.moduleOfName? "Init.Prelude" ==
      some "Init/Prelude" &&
    DocsUrl.moduleOfName? "MyProj.A" == none) s!"{DocsUrl.docsUrl? "/w" initSrc "Nat.add_comm"}"
  -- without the source, the folder of the module's build product decides, as the engine does: a
  -- module of the project's own build has no hosted page whatever its name
  let tc := "/Users/u/.elan/toolchains/leanprover--lean4---v4.36.0/lib/lean"
  check "mathlib docs: without the source, a module of the project's own build named under Lean \
      has no hosted page; a package's and the toolchain's have theirs"
    (DocsUrl.moduleOfBuildProduct? "/w" "/w/.lake/build/lib/lean/Lean/Foo.olean" == none &&
     DocsUrl.moduleOfBuildProduct? "/w/" "/w/./.lake/build/lib/lean/Std/Bar.olean" == none &&
     DocsUrl.moduleOfBuildProduct? "/w"
       "/w/.lake/packages/mathlib/.lake/build/lib/lean/Mathlib/Order/Basic.olean" ==
       some "Mathlib/Order/Basic" &&
     DocsUrl.moduleOfBuildProduct? "/w" s!"{tc}/Lean/Elab/Command.olean" ==
       some "Lean/Elab/Command" &&
     DocsUrl.moduleOfBuildProduct? "/w" "/elsewhere/.lake/build/lib/lean/MyProj/A.olean" ==
       none &&
     DocsUrl.moduleOfBuildProduct? "/w" s!"{tc}/Init/Prelude.ilean" == none &&
     DocsUrl.moduleOfName? "Lean.Foo" == some "Lean/Foo")
    s!"{DocsUrl.moduleOfBuildProduct? "/w" "/w/.lake/build/lib/lean/Lean/Foo.olean"}"
  let localLean : UILocation :=
    { path := "", selection := (⟨0, 0⟩, ⟨0, 1⟩), module? := some "Lean.Foo",
      buildProduct := "/w/.lake/build/lib/lean/Lean/Foo.olean" }
  let toolLean : UILocation := { localLean with buildProduct := s!"{tc}/Lean/Foo.olean" }
  check "mathlib docs: Open Documentation on a project module named under Lean whose source was \
      not found gives no link; the toolchain's module of that name gives its page"
    (RunDocs.urlFor (gui "") localLean "Lean.Foo.x" == none &&
     RunDocs.urlFor (gui "") toolLean "Lean.Foo.x" ==
       some "https://leanprover-community.github.io/mathlib4_docs/Lean/Foo.html#Lean.Foo.x")
    s!"{RunDocs.urlFor (gui "") localLean "Lean.Foo.x"}"
  -- a folder opened through a link: the engine names the build product by its real path, the
  -- tree by the link; the project's own module still gets no hosted page
  let real ← IO.FS.realPath (← Ideil.Rt.IO.createTempDir 0o700)
  let link := real.parent.getD real / s!"{real.fileName.getD "x"}-link"
  discard <| IO.Process.output { cmd := "ln", args := #["-s", real.toString, link.toString] }
  let ownReal := real / ".lake/build/lib/lean/Lean/Foo.olean"
  let viaLink ← EngineBridge.uiLocation (link / "A.lean")
    { path := "", range := default, selection := default, module? := some `Lean.Foo,
      buildProduct? := some ownReal }
  Ideil.Rt.IO.remove link
  Ideil.Rt.IO.removeAll real
  let tree := { gui "" with tree := { root := link } }
  check "mathlib docs: a project module named under Lean, its folder opened through a link and \
      its build product named by the real path, gives no link"
    (RunDocs.urlFor tree viaLink "Lean.Foo.x" == none)
    s!"{viaLink.buildProduct} {RunDocs.urlFor tree viaLink "Lean.Foo.x"}"
  -- 2. the hover signature's full name
  check "fullNameOfSignature: plain, attribute + keyword, «», universes, anonymous instance"
    (DocsUrl.fullNameOfSignature "Nat.add_comm (n m : Nat) : n + m = m + n" == "Nat.add_comm" &&
     DocsUrl.fullNameOfSignature "@[simp] theorem Nat.add_zero (n : Nat) : n + 0 = n" ==
       "Nat.add_zero" &&
     DocsUrl.fullNameOfSignature "protected theorem «weird name».foo : True" ==
       "«weird name».foo" &&
     DocsUrl.fullNameOfSignature
       "def List.map.{u, v} {α : Type u} {β : Type v} (f : α → β) : List α → List β" ==
       "List.map" &&
     DocsUrl.fullNameOfSignature "\ninstance : Foo" == "" && DocsUrl.fullNameOfSignature
       "x : Nat" == "x")
    s!"{DocsUrl.fullNameOfSignature "def List.map.{u, v} (f : α → β) : List α → List β"}"
  -- 3. the command: a request of kind docs; messages otherwise
  let text ← IO.FS.readFile "tests/fixtures/ok.lean"
  let g0 := (gui text).setCursorAt ⟨5, 17⟩
  let (g1, _) := evs g0 [.app (.command .openDocs)]
  check "openDocs: a docs request at the cursor" (g1.navReq?.any fun r => r.kind == .docs &&
    r.pos == ⟨5, 17⟩ && !r.auto)
    s!"{repr g1.navReq?}"
  let (b1, _) := evs ((gui text).setCursorAt ⟨4, 0⟩) [.app (.command .openDocs)]
  check "openDocs on a blank line: no docs request, a message"
    (!(b1.navReq?.any (·.kind == .docs)) && b1.message == RunDocs.noIdentMsg) b1.message
  let ro := (gui text).modifyDoc fun d => { d with readOnly := true }
  let (r1, _) := evs (ro.setCursorAt ⟨5, 17⟩) [.app (.command .openDocs)]
  check "openDocs on a read-only tab: no docs request" (!(r1.navReq?.any (·.kind == .docs)) &&
    r1.message.startsWith "No engine") r1.message
  -- 4. the answers: GUI → web window, terminal → browser, project-local / unknown → messages
  let id := g1.navReqId
  let mathlibLoc : UILocation :=
    { path := mathlibSrc, selection := (⟨3, 0⟩, ⟨3, 5⟩), module? := some "Mathlib.Data.Nat.Defs",
      readOnly := true }
  let (a1, c1) := g1.handleAnswer (.docs id (some mathlibLoc) "Nat.foo")
  let url := "https://leanprover-community.github.io/mathlib4_docs/Mathlib/Data/Nat/Defs.html#Nat.foo"
  check
    "answer (GUI): a web tab at the module page with the anchor, titled \
    Documentation"
    ((a1.curWeb?.map fun w => (w.url, w.title)) == some (url, "Documentation") && c1.contains
      .docSwitched && a1.message == "Documentation: Nat.foo") s!"{repr c1} {a1.message}"
  let (t0, _) := evs ((tui text).setCursorAt ⟨5, 17⟩) [.app (.command .openDocs)]
  let (t1, tc) := t0.handleAnswer (.docs t0.navReqId (some mathlibLoc) "Nat.foo")
  check "mathlib docs: the terminal answers with an open-URL command"
      (tc.contains (.openUrl url) && t1.message ==
    s!"Opening {url}") s!"{repr tc}"
  let (a2, c2) := g1.handleAnswer
    (.docs id (some { path := "/w/A.lean", selection := (⟨0, 0⟩, ⟨0, 1⟩) }) "A.x")
  check "answer: project-local → message, no job"
    (c2.isEmpty && a2.message == "No hosted docs for A.x (project-local)") a2.message
  let (a3, c3) := g1.handleAnswer (.docs id none "")
  check "answer: no definition → message"
    (c3.isEmpty && a3.message == "No definition found for Nat") a3.message
  let (a4, c4) := g1.handleAnswer
    (.docs id (some { path := "", selection := (⟨0, 0⟩, ⟨0, 0⟩), module? := some "Init.Prelude" })
    "")
  check "answer: source not found → the module name's page; the name from the cursor word"
    ((a4.curWeb?.map (·.url)) == some "https://leanprover-community.github.io/mathlib4_docs/Init/Prelude.html#Nat") s!"{repr c4}"
  let (a4b, c4b) := a1.handleAnswer (.docs a1.navReqId (some mathlibLoc) "Nat.bar")
  check "a second lookup reuses the documentation tab (loads the page)" (a4b.webTabs.size == 1 &&
    (a4b.curWeb?.map (·.loadSeq)) == some 1 && !c4b.contains .docSwitched) s!"{repr a4b.webTabs}"
  let (_, c5) := g1.handleAnswer (.docs (id + 7) (some mathlibLoc) "Nat.foo")
  check "answer: a stale id is dropped" c5.isEmpty ""
  let (a6, c6) := ({ g1 with docsBase := "file:///tmp/docs" }).handleAnswer
    (.docs id (some mathlibLoc) "Nat.foo")
  check "docsBase (IDEIL_DOCS_BASE) replaces the site"
    ((a6.curWeb?.map (·.url)) == some "file:///tmp/docs/Mathlib/Data/Nat/Defs.html#Nat.foo")
    s!"{repr c6}"
  -- 5. through the reducer and the stub: EngineUpdate.docs → navInbox → tick → `web open …`
  let r ← Stub.new 140 40
  let b := Stub.backend r
  let initLoc : UILocation :=
    { path := initSrc, selection := (⟨157, 18⟩, ⟨157, 26⟩), module? := some "Init.Data.Nat.Basic",
      readOnly := true }
  let st := g1.applyEngineUpdate
    { path := some "/w/a.lean", docs := some (id, some initLoc, "Nat.add_comm") }
  check "applyEngineUpdate: the answer is queued"
    (st.navInbox == #[.docs id (some initLoc) "Nat.add_comm"]) s!"{repr st.navInbox}"
  let some sh ← step b {} { st } | check "step" false ""; return
  let log ← Stub.take r
  check "stub: webview show 1 https://…/Init/Data/Nat/Basic.html#Nat.add_comm" (log.any (·.startsWith s!"webview show 1 {natAddComm} "))
    s!"{log.filter (·.startsWith "webview")}"
  check "opened: the documentation tab with the docs URL"
    ((sh.st.curWeb?.map (·.url)) == some natAddComm) s!"{repr sh.st.curWeb?}"
  -- 6. command table, key, menus
  check "Command: in all, title, not guiOnly, key"
    (Command.all.contains .openDocs && Command.openDocs.title == "Go: Open Documentation" &&
    !Command.openDocs.guiOnly && Command.openDocs.key == "openDocs") ""
  -- the macOS app has no key (VS Code's Cmd-Shift-D is Run and Debug): the Go menu, the palette
  check "KeyMap: Ctrl-Shift-D (GUI) → openDocs; Ctrl-D stays Duplicate Line"
    (KeyMap.lookup .editor (.key (.ctrl 'd') { ctrl := true, shift := true }) == some .openDocs &&
     KeyMap.lookup .editor (.key (.ctrl 'd') { ctrl := true }) == some .duplicateLine &&
     (KeyMap.guiKeysFor .openDocs) == (if System.Platform.isOSX then #[] else #["Ctrl-Shift-D"]) &&
     KeyMap.tuiKeysFor .openDocs == #[]) s!"{KeyMap.guiKeysFor .openDocs}"
  let (k1, _) := cmd g0 .openDocs
  check "the command makes the request" (k1.navReq?.any (·.kind == .docs)) ""
  check "Go menu: Open Documentation" ((Menu.menus.find? (·.1 == "Go")).any fun (_, its) =>
    its.any fun e => e.title == "Open Documentation" && e.cmd == some .openDocs) ""
  check "context menu: Open Documentation over an identifier only"
    ((ContextMenu.forText false true true true).any (·.title == "Open Documentation") &&
     !(ContextMenu.forText false false true true).any (·.title == "Open Documentation") &&
     ((ContextMenu.forText false true true true).find? (·.title == "Open Documentation")).any
       (·.action == .command .openDocs)) ""
  -- 7. the GUI script's cells (tests/gui/open_docs_mouse.txt), pinned here
  let sc : ScriptCells := {}
  let gs := gui text
  let l := layout gs
  let natCell := (l.text.x + 16 - gs.scrollCol, l.text.y + 5 - gs.scrollLine)
  check "script: the Nat cell" (natCell == sc.nat && gs.bufPosAt sc.nat.1 sc.nat.2 ==
    some ⟨5, 16⟩) s!"{natCell} {repr (gs.bufPosAt sc.nat.1 sc.nat.2)}"
  let (m1, _) := evs gs (click sc.nat.1 sc.nat.2 .right)
  let menu? := match m1.overlay with | some (.contextMenu m) => some m | _ => none
  let docsIdx := (menu?.bind fun m => m.items.findIdx? (·.title == "Open Documentation")).getD 99
  let docsCell := ((menu?.map (·.rect.x)).getD 0 + 2, (menu?.map (·.rect.y)).getD 0 + docsIdx)
  check "script: the right press opens the text menu with Open Documentation; its row is pinned"
    (menu?.isSome && docsIdx < 99 && docsCell == sc.docsRow && m1.buf.cur == ⟨5, 16⟩)
      s!"{docsCell} {repr (menu?.map (·.rect))} {docsIdx}"
  let (m2, _) := evs m1 (click sc.docsRow.1 sc.docsRow.2)
  check "script: the row makes the docs request"
    (m2.overlay.isNone && m2.navReq?.any (·.kind == .docs)) s!"{repr m2.navReq?}"
  let script ← IO.FS.readFile "tests/gui/open_docs_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: the mathlib docs flow parses into mouse-only steps"
      (steps.size > 4 && Flow.mouseOnly script) ""
  check "script: presses `Nat` and the menu's row by name, each step checked"
    (Flow.hasStep script "mouse press @text:Nat)_: right" &&
      Flow.presses script ["menu.item:Open_Documentation"] && Flow.expects script ≥ 3) ""

end MathlibDocs
