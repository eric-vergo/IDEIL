/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import IdeilGui.Script
import Ideil.UI.EngineBridge
import Ideil.Project.BlueprintAnchors
import Ideil.Project.Serve
import LeanTests.Support.Check
import LeanTests.Support.Events
import Ideil.UI.Panel

/-!
# Blueprint "Ready to Prove" tests

What is left of the non-HTML blueprint feature, run from `LeanTests/Gui.lean`'s `main`.

1. Blueprint: Ready to Prove: the `findReadyPage` job, the site opened at the page (web tab in the
   GUI, served first when no server runs), the message for a site without the page, the unbuilt /
   no-blueprint messages, the terminal (viewer).
2. `BlueprintAnchors.readyPage` / `isReadyPage` on the blueprint fixture
   (`Ready-to-Prove/index.html` in the fork's markup), on a site without the page, and on the
   real Noperthedron site under `/tmp/noper5` when it is there (skipped otherwise).
3. `BlueprintManifest` (Reveal's fallback): `splitHref`, `nodeOf` (literate declarations, unknown
   names, bad JSON).
4. Nothing of the reader / work queue is left: no such menu rows, commands or panel tab.
5. The site server's stable port (`Serve.preferredPort`: the page's origin, and so its stored
   light / dark choice, survives a restart).

## References

* `docs/design/blueprint.md`
-/

namespace ReadyToProve

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check evs hasJob)
open Ideil.Project.BlueprintManifest (splitHref nodeOf)

private def state (gui : Bool) : State :=
  let s : State := { docs := #[{ doc := { path := "/w/a.lean" }, buf := Buffer.ofString "a\n" }],
                     cols := 140, rows := 40, isGui := gui }
  let s := { s with tree := FileTree.ofRoot "/w" "/" }.initTheme {}
  { s with blueprint := { detected := true, outDir := "/w/_out/site/html-multi",
                          outExists := true } }

/-- The Blueprint: Ready to Prove checks. -/
def run (check : Check) : IO Unit := do
  -- 1. the reducer
  let g := state true
  let (g1, c1) := evs g [.app (.command .blueprintWorkQueue)]
  check "Ready to Prove → findReadyPage job, message"
    (hasJob c1 (· == .findReadyPage "/w/_out/site/html-multi") &&
    g1.message.startsWith "Looking for the blueprint's Ready to Prove page") s!"{repr c1}"
  let served := { g1 with site := { dir := "/w/_out/site/html-multi", url? := some "http://127.0.0.1:9/" } }
  let (g2, c2) := evs served [.app (.readyPageFound (some "Ready-to-Prove/index.html"))]
  check "readyPageFound (served) → a web tab at the page" ((g2.curWeb?.map (·.url)) == some "http://127.0.0.1:9/Ready-to-Prove/" &&
    c2.contains .docSwitched) s!"{repr g2.curWeb?}"
  let (g3, c3) := evs g1 [.app (.readyPageFound (some "Ready-to-Prove/index.html"))]
  check "readyPageFound (no server yet) → serveSite, pending with the page"
    (hasJob c3 (· == .serveSite "/w/_out/site/html-multi") &&
    (g3.site.pending?.bind (·.reveal?)) == some ("Ready-to-Prove/index.html", "")) s!"{repr c3}"
  let (g4, _) := evs g3 [.app (.siteServed "/w/_out/site/html-multi" (some "http://127.0.0.1:7/") "")]
  check "… and opened there once served" ((g4.curWeb?.map (·.url)) == some "http://127.0.0.1:7/Ready-to-Prove/") s!"{repr g4.curWeb?}"
  let (g5, c5) := evs g1 [.app (.readyPageFound none)]
  check "readyPageFound none → the no-page message, nothing opened"
    (g5.message == RunWebJump.noReadyMsg && c5.isEmpty &&
    g5.webTabs.isEmpty) g5.message
  let (g6, c6) := evs { g with blueprint := { g.blueprint with outExists := false } }
    [.app (.command .blueprintWorkQueue)]
  check "Ready to Prove without a built site → message, no job"
    (g6.message.startsWith "No built blueprint" &&
    !hasJob c6 (fun _ => true)) g6.message
  let (g7, _) := evs { g with blueprint := {} } [.app (.command .blueprintWorkQueue)]
  check "Ready to Prove without a blueprint → message"
    (g7.message == "No Verso blueprint in this workspace") g7.message
  let t := { state false with site := { dir := "/w/_out/site/html-multi", url? := some "http://127.0.0.1:9/" } }
  let (_, tc) := evs t [.app (.readyPageFound (some "Ready-to-Prove/index.html"))]
  check "terminal: the page in the viewer" (hasJob tc (· == .viewerOpen "http://127.0.0.1:9/Ready-to-Prove/")) s!"{repr tc}"
  check "ready to prove: the command is titled Blueprint: Ready to Prove"
      (Command.blueprintWorkQueue.title == "Blueprint: Ready to Prove") ""
  -- the declaration at the cursor: a `section` (namespace kind in Lean's symbols) adds nothing
  let syms : Array UISymbol := #[
    { name := "RC", kind := "namespace", selection := (⟨0, 10⟩, ⟨0, 12⟩), depth := 0,
      range := (⟨0, 0⟩, ⟨6, 0⟩) },
    { name := "Bounded", kind := "namespace", selection := (⟨1, 8⟩, ⟨1, 15⟩), depth := 1,
      range := (⟨1, 0⟩, ⟨5, 0⟩) },
    { name := "t", kind := "theorem", selection := (⟨2, 8⟩, ⟨2, 9⟩), depth := 2,
      range := (⟨2, 0⟩, ⟨3, 4⟩) }]
  let sd :=
    (g.modifyDoc fun d =>
    { d with
      buf := Buffer.ofString
        "namespace RC\nsection Bounded\ntheorem t : True := by\n  trivial\nend Bounded\nend RC\n",
      symbols := syms }).setCursorAt ⟨3, 2⟩
  check "declAtCursor: a section is not part of the name" (sd.declAtCursor == "RC.t")
    sd.declAtCursor
  -- a web tab has no infoview (it had one beside the page: "Plain Text file; no engine")
  let gi := { g2 with prefs := { g2.prefs with infoview := true } }
  check "a web tab: no infoview, the page gets the width"
    ((layout gi).infoview.w == 0 && gi.cur.kind.isWeb) s!"{(layout gi).infoview.w}"
  -- 2. finding the page
  let fx : System.FilePath := "tests/fixtures/blueprint/_out/site/html-multi"
  let p1 ← Ideil.Project.BlueprintAnchors.readyPage fx
  check "readyPage on the fixture" (p1 == some "Ready-to-Prove/index.html") s!"{p1}"
  let p2 ← Ideil.Project.BlueprintAnchors.readyPage "tests/fixtures/web-site"
  check "readyPage on a site without the page → none" p2.isNone s!"{p2}"
  check "isReadyPage: the class attribute, not the CSS rule"
    (Ideil.Project.BlueprintAnchors.isReadyPage "<div class=\"bp_work_queue\">" &&
     Ideil.Project.BlueprintAnchors.isReadyPage "<div class=\"bp_work_queue wide\">" &&
     !Ideil.Project.BlueprintAnchors.isReadyPage
       "<style>.bp_work_queue { max-width: 52rem; }</style><div class=\"bp_work_queue_list\">") ""
  let noper : System.FilePath := "/tmp/noper5/_out/site/html-multi"
  if ← Ideil.Rt.IO.fileExists (noper / "index.html") then
    let p3 ← Ideil.Project.BlueprintAnchors.readyPage noper
    let hasAnchors ← Ideil.Project.BlueprintAnchors.hasAnchors noper
      (← Ideil.Project.BlueprintAnchors.pages noper)
    -- only meaningful on a site built with the fork (it has the anchors and the page)
    if hasAnchors then
      check "real site (/tmp/noper5): readyPage" (p3 == some "Ready-to-Prove/index.html")
        s!"{p3}"
      let n ← Ideil.Project.BlueprintAnchors.findNode noper "Cayley.Bad"
      check "real site (/tmp/noper5): Cayley.Bad through data-lean-decls" (n.isSome) s!"{n}"
  -- 3. the manifest fallback
  check "ready to prove: splitHref splits a link into page and anchor"
      (splitHref "chap-a/#x" == ("chap-a/index.html", "x") && splitHref "A/B/#y" ==
    ("A/B/index.html", "y") &&
    splitHref "#z" == ("index.html", "z") && splitHref "./p.html#a#b" == ("p.html", "a#b")) ""
  let m :=
    "{\"previews\":[{\"facet\":\"proof\",\"kind\":\"theorem\",\"href\":\"wrong/#p\",\
      \"codeData\":{\"externalDecls\":[{\"canonical\":\"X.t\"}]}}," ++
    "{\"facet\":\"statement\",\"kind\":\"theorem\",\"href\":\"Ch/#t\",\
      \"codeData\":{\"externalDecls\":[{\"written\":\"X.t\"}]}}," ++
    "{\"facet\":\"statement\",\"kind\":\"definition\",\"href\":\"Ch/Sub/#d\",\
      \"codeData\":{\"literateDeclarations\":{\"definedDefs\":[{\"name\":\"X.d\"}]}}}]}"
  check "nodeOf: statement entries only, `written` when no `canonical`"
    (nodeOf m "X.t" == some ("Ch/index.html", "t")) s!"{nodeOf m "X.t"}"
  check "nodeOf: literate declarations, sub-pages"
    (nodeOf m "X.d" == some ("Ch/Sub/index.html", "d")) ""
  check "nodeOf: unknown name, bad JSON" (nodeOf m "X.none" == none && nodeOf "{" "X.t" == none)
    ""
  -- only the members the readers use are built; the answer is the full parse's
  let text := "{\"graphs\":[{\"nodes\":[{\"label\":\"X.t\",\"previewKey\":\"k1\",\"visual\":{}},\
    {\"label\":\"X.t\",\"previewKey\":\"k1\"},{\"label\":\"X.u\",\"previewKey\":\"k9\"}],\
    \"variants\":[[1,2,{\"deep\":[\"x\\\"y\"]}]],\"edges\":[]}],\"previews\":[{\"key\":\"k1\",\
    \"facet\":\"statement\",\"kind\":\"theorem\",\"href\":\"Ch/#t\",\"codeData\":{\
    \"externalDecls\":[{\"canonical\":\"X.t\",\"render\":\"<b>\\u00e9\\ud83d\\ude00</b>\"}]}}],\
    \"vbpInternalSchemaVersion\":2}"
  let pruned := (Ideil.Project.JsonCap.parsePruned text.toUTF8
    Ideil.Project.BlueprintManifest.readKeys.contains).toOption
  let kept := (Ideil.Project.JsonCap.parsePruned text.toUTF8 (fun _ => true)).toOption
  check "manifest: read with only the members its readers use, the same answer"
    (Ideil.Project.BlueprintManifest.graphNodeDecls text == #[("node=X.t", #["X.t"])] &&
      (pruned.map Ideil.Project.BlueprintManifest.graphNodeDeclsIn) ==
        some #[("node=X.t", #["X.t"])] &&
      (pruned.bind (·.getObjVal? "graphs" |>.toOption) |>.map (·.compress)) ==
        some "[{\"nodes\":[{\"label\":\"X.t\",\"previewKey\":\"k1\"},\
          {\"label\":\"X.t\",\"previewKey\":\"k1\"},{\"label\":\"X.u\",\"previewKey\":\"k9\"}]}]" &&
      kept == (Lean.Json.parse text).toOption &&
      (Ideil.Project.JsonCap.parsePruned "{\"a\":[1,".toUTF8 (fun _ => true)).toOption.isNone)
    s!"{pruned.map (·.compress)}"
  -- on a real site, the graph nodes' declarations are those of the whole manifest, read once
  let rokManifest : System.FilePath :=
    "/tmp/rok5/_out/site/html-multi/-verso-data/blueprint-manifest.json"
  if ← Ideil.Rt.IO.fileExists rokManifest then
    let full ← Ideil.Rt.IO.readFile rokManifest
    let reference : Array (String × Array String) := Id.run do
      let some j := (Lean.Json.parse full).toOption | return #[]
      let arr (x : Lean.Json) (k : String) : Array Lean.Json :=
        match x.getObjVal? k with | .ok (.arr a) => a | _ => #[]
      let str (x : Lean.Json) (k : String) : String :=
        match x.getObjVal? k with | .ok (.str t) => t | _ => ""
      let mut out : Array (String × Array String) := #[]
      for g in arr j "graphs" do
        for n in arr g "nodes" do
          let frag := "node=" ++ str n "label"
          if (str n "label").isEmpty || out.any (·.1 == frag) then continue
          let names := match (arr j "previews").find? (str · "key" == str n "previewKey") with
            | some e => Ideil.Project.BlueprintManifest.declNames e
            | none => #[]
          unless names.isEmpty do out := out.push (frag, names)
      return out
    let first ← Ideil.Project.BlueprintAnchors.graphNodeDeclsOf rokManifest
    let cached ← Ideil.Project.BlueprintAnchors.graphDeclsCache.get
    let again ← Ideil.Project.BlueprintAnchors.graphNodeDeclsOf rokManifest
    check "real site (/tmp/rok5): the graph nodes' declarations as from the whole manifest, kept"
      (first == reference && !first.isEmpty && again == first &&
        (cached.map (·.1)) == some rokManifest.toString) s!"{first.size} {reference.size}"
  -- 5. the stable port
  let pp := Ideil.Project.Serve.preferredPort "tests/fixtures/web-site"
  check "preferredPort: the same for the same root, in 41000..48999"
    (pp == Ideil.Project.Serve.preferredPort "tests/fixtures/web-site" && 41000 ≤ pp && pp < 49000)
      s!"{pp}"
  -- the port may be taken by another process: then any free port is fine
  let busy ← (try (do let (fd, _) ← Ideil.Rt.Net.listen pp; fd.close; pure false) catch _ =>
    pure true)
  let srv ← Ideil.Project.Serve.start "tests/fixtures/web-site" "ready-to-prove"
  -- "when it was free" is `busy || on pp` (the check had it inverted and failed whenever another
  -- checkout's test held the port: the root is the same relative path everywhere); a port taken by
  -- someone else between the probe and the start counts as busy
  let takenNow ← if srv.port == pp || busy then pure true else
    (try (do let (fd, _) ← Ideil.Rt.Net.listen pp; fd.close; pure false) catch _ => pure true)
  check "start: on the preferred port (when it was free)" (srv.port == pp || busy || takenNow)
    s!"{srv.port} {pp}"
  Ideil.Project.Serve.stop "ready-to-prove"
  -- 4. nothing left of the reader and the queue
  let titles := Command.all.map (·.title)
  check "no reader / work-queue command"
    (!titles.any (fun t => t == "Blueprint: Open Reader" || t == "Blueprint: Work Queue" ||
    t == "Blueprint: Refresh Work Queue")) ""
  let bp := (MenuTree.menus.find? (·.1 == "Blueprint")).map (·.2)
  let labels := (bp.getD #[]).map (·.title)
  check "Blueprint menu: Ready to Prove, no Open Reader / Work Queue"
    (labels.contains "Ready to Prove" &&
    !labels.contains "Open Reader" && !labels.contains "Work Queue") s!"{labels}"
  let panelTitles := (ContextMenu.forStatusPanel false).map (·.title)
  check "panel menu: no Work Queue" (!panelTitles.contains "Work Queue" && panelTitles.contains
    "Sorries") s!"{panelTitles}"

end ReadyToProve
