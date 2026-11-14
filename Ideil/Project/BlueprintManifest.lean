/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Rt.IO
import Ideil.Project.JsonCap
import Std.Data.HashMap
import Std.Data.HashSet

/-!
# The blueprint manifest, for Reveal's fallback

The node of a declaration in `-verso-data/blueprint-manifest.json`, for sites built with upstream
verso-blueprint, whose pages carry no `data-lean-decls` anchors (`BlueprintAnchors.findNode`
falls back to `findNode` here).

A node is a `previews[]` entry with `facet = "statement"` and a `kind`; its declarations are the
`codeData.externalDecls[].canonical` (else `written`) names and the
`codeData.literateDeclarations.{definedDefs, definedTheorems}[].name`; its place is `href =
"<chapter>/<sub>/#<anchor>"` (the node is on that page). Every field is read tolerantly (schema 9
and 10). Only the fields these readers use are built from the text (`readKeys`, `parse?`): the
manifest of a large site holds hundreds of megabytes of rendered HTML they never look at.
-/

namespace Ideil.Project.BlueprintManifest

open Lean (Json)

private def field? (j : Json) (k : String) : Option Json :=
  match j.getObjVal? k with
  | .ok v => if v.isNull then none else some v
  | .error _ => none

private def str (j : Json) (k : String) (d : String := "") : String :=
  match field? j k with
  | some (.str s) => s
  | _ => d

private def arr (j : Json) (k : String) : Array Json :=
  match field? j k with
  | some (.arr a) => a
  | _ => #[]

/-- The declaration names of a statement entry. -/
def declNames (entry : Json) : Array String := Id.run do
  let some cd := field? entry "codeData" | return #[]
  let mut out := (arr cd "externalDecls").map fun e => str e "canonical" (str e "written")
  if let some lit := field? cd "literateDeclarations" then
    out := out ++ (arr lit "definedDefs" ++ arr lit "definedTheorems").map (str · "name")
  return out.filter (!·.isEmpty)

/-- `(page, anchor)` of an href `A/B/#frag`: the page relative to the site (`A/B/index.html`,
`index.html` for the root). -/
def splitHref (href : String) : String × String :=
  let parts := href.splitOn "#"
  let path := parts.headD ""
  let anchor := if parts.length > 1 then "#".intercalate (parts.drop 1) else ""
  let path := if path.startsWith "./" then (path.drop 2).toString else path
  let path := if path.startsWith "/" then (path.drop 1).toString else path
  (if path.isEmpty then "index.html"
    else if path.endsWith "/" then path ++ "index.html" else path, anchor)

/-- The keys of the manifest's objects that `nodeIn` and `graphNodeDeclsIn` read; the rest of the
manifest (the nodes' rendered HTML, the graphs' layouts and edges: almost all of its size) is
stepped over unread (`JsonCap.parsePruned`). -/
def readKeys : Std.HashSet String := Std.HashSet.ofList
  ["graphs", "nodes", "label", "previewKey", "previews", "key", "facet", "kind", "href",
   "codeData", "externalDecls", "canonical", "written", "literateDeclarations", "definedDefs",
   "definedTheorems", "name"]

/-- The manifest whose UTF-8 text is `b`, with only the members `readKeys` names, if it is JSON
(nested at most `Core.JsonDepth.maxDepth` deep). -/
def parse? (b : ByteArray) : Option Json :=
  (JsonCap.parsePruned b readKeys.contains).toOption

/-- `(page, anchor)` of the node declaring `name` in the manifest `j`. -/
def nodeIn (j : Json) (name : String) : Option (String × String) := do
  let e ← (arr j "previews").find? fun e =>
    str e "facet" == "statement" && !(str e "kind").isEmpty && (declNames e).contains name
  return splitHref (str e "href")

/-- `(page, anchor)` of the node declaring `name` in a manifest's text (`nodeIn`). -/
def nodeOf (manifest : String) (name : String) : Option (String × String) :=
  (parse? manifest.toUTF8).bind (nodeIn · name)

/-- `nodeIn` on the manifest of the site `dir` (`none` when it has none). -/
def findNode (dir : System.FilePath) (name : String) : IO (Option (String × String)) := do
  let p := dir / "-verso-data" / "blueprint-manifest.json"
  unless ← Ideil.Rt.IO.fileExists p do return none
  return (parse? (← Ideil.Rt.IO.readBytes p)).bind (nodeIn · name)

/-- The URL fragment of a node's view on the dependency graph page (the fork's graph opens the
node's view when the page is loaded with it) as the web tab reads a fragment (percent-decoded):
`node=<label>`. -/
def nodeViewId (label : String) : String := "node=" ++ label

/-- Every node of the manifest `j`'s dependency graphs (`graphs[].nodes[]`) with the declarations
of its statement entry, as `(nodeViewId label, names)` in graph order, each node once; nodes
without declarations are left out. -/
def graphNodeDeclsIn (j : Json) : Array (String × Array String) := Id.run do
  let mut byKey : Std.HashMap String (Array String) := {}
  for e in arr j "previews" do
    let k := str e "key"
    unless byKey.contains k do byKey := byKey.insert k (declNames e)
  let mut seen : Std.HashSet String := {}
  let mut out : Array (String × Array String) := #[]
  for g in arr j "graphs" do
    for n in arr g "nodes" do
      let label := str n "label"
      let frag := nodeViewId label
      if label.isEmpty || seen.contains frag then continue
      let names := (byKey.get? (str n "previewKey")).getD #[]
      unless names.isEmpty do
        seen := seen.insert frag
        out := out.push (frag, names)
  return out

/-- `graphNodeDeclsIn` of a manifest's text (`#[]` when it is not JSON). -/
def graphNodeDecls (manifest : String) : Array (String × Array String) :=
  ((parse? manifest.toUTF8).map graphNodeDeclsIn).getD #[]

end Ideil.Project.BlueprintManifest
