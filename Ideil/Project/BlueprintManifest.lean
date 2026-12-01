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

The node of a declaration in `-verso-data/blueprint-manifest.json`. This is for sites built with
upstream verso-blueprint, whose pages carry no `data-lean-decls` anchors. When
`BlueprintAnchors.findNode` finds no anchor, it uses `findNode` here.

A node is a `previews[]` entry with `facet = "statement"` and a `kind`. It has these parts:

* its declarations: the `codeData.externalDecls[].canonical` names (else the `written` names) and
  the `codeData.literateDeclarations.{definedDefs, definedTheorems}[].name`;
* its place: `href = "<chapter>/<sub>/#<anchor>"` (the node is on that page).

The readers read each field in a tolerant way (schema 9 and 10). IDEiL builds
from the text only the fields that these readers use (`readKeys`, `parse?`). The manifest of a
large site holds hundreds of megabytes of rendered HTML that the readers never examine.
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

/-- The keys of the manifest objects that `nodeIn` and `graphNodeDeclsIn` read. The parser steps
over the rest of the manifest and does not read it (`JsonCap.parsePruned`). The rest is the
rendered HTML of the nodes and the layouts and edges of the graphs: almost all of its size. -/
def readKeys : Std.HashSet String := Std.HashSet.ofList
  ["graphs", "nodes", "label", "previewKey", "previews", "key", "facet", "kind", "href",
   "codeData", "externalDecls", "canonical", "written", "literateDeclarations", "definedDefs",
   "definedTheorems", "name"]

/-- The manifest whose UTF-8 text is `b`, with only the members `readKeys` names, if it is JSON
(nested at most `Core.JsonDepth.maxDepth` deep). -/
def parse? (b : ByteArray) : Option Json :=
  (JsonCap.parsePruned b readKeys.contains).toOption

/-- `(page, anchor)` of the node that declares `name` in the manifest `j`. -/
def nodeIn (j : Json) (name : String) : Option (String × String) := do
  let e ← (arr j "previews").find? fun e =>
    str e "facet" == "statement" && !(str e "kind").isEmpty && (declNames e).contains name
  return splitHref (str e "href")

/-- `(page, anchor)` of the node that declares `name` in the text of a manifest (`nodeIn`). -/
def nodeOf (manifest : String) (name : String) : Option (String × String) :=
  (parse? manifest.toUTF8).bind (nodeIn · name)

/-- `nodeIn` on the manifest of the site `dir` (`none` when it has none). -/
def findNode (dir : System.FilePath) (name : String) : IO (Option (String × String)) := do
  let p := dir / "-verso-data" / "blueprint-manifest.json"
  unless ← Ideil.Rt.IO.fileExists p do return none
  return (parse? (← Ideil.Rt.IO.readBytes p)).bind (nodeIn · name)

/-- The URL fragment of the view of a node on the dependency graph page: `node=<label>`. The graph
of the fork opens the view of the node when the page loads with it. The fragment is as the web tab
reads it (percent-decoded). -/
def nodeViewId (label : String) : String := "node=" ++ label

/-- Each node of the dependency graphs of the manifest `j` (`graphs[].nodes[]`), with the
declarations of its statement entry. The result is `(nodeViewId label, names)` in graph order,
with each node one time. Nodes without declarations are not included. -/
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
