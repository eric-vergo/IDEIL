/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Data.Json
import Ideil.Rt.IO

/-!
# The blueprint manifest, for Reveal's fallback

The node of a declaration in `-verso-data/blueprint-manifest.json`, for sites built with upstream
verso-blueprint, whose pages carry no `data-lean-decls` anchors (`BlueprintAnchors.findNode`
falls back to `findNode` here).

A node is a `previews[]` entry with `facet = "statement"` and a `kind`; its declarations are the
`codeData.externalDecls[].canonical` (else `written`) names and the
`codeData.literateDeclarations.{definedDefs, definedTheorems}[].name`; its place is `href =
"<chapter>/<sub>/#<anchor>"` (the node is on that page). Every field is read tolerantly (schema 9
and 10).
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

/-- `(page, anchor)` of the node declaring `name` in a manifest's text. -/
def nodeOf (manifest : String) (name : String) : Option (String × String) := do
  let j ← (Json.parse manifest).toOption
  let e ← (arr j "previews").find? fun e =>
    str e "facet" == "statement" && !(str e "kind").isEmpty && (declNames e).contains name
  return splitHref (str e "href")

/-- `nodeOf` on the manifest of the site `dir` (`none` when it has none). -/
def findNode (dir : System.FilePath) (name : String) : IO (Option (String × String)) := do
  let p := dir / "-verso-data" / "blueprint-manifest.json"
  unless ← Ideil.Rt.IO.fileExists p do return none
  return nodeOf (← Ideil.Rt.IO.readFile p) name

/-- JavaScript's `encodeURIComponent` (UTF-8 percent-encoding; `A–Z a–z 0–9 - _ . ! ~ * ' ( )`
kept), as the dependency graph writes a node's label into its URL. -/
def uriComponent (s : String) : String := Id.run do
  let keep (b : UInt8) : Bool :=
    (b ≥ 65 && b ≤ 90) || (b ≥ 97 && b ≤ 122) || (b ≥ 48 && b ≤ 57) ||
      "-_.!~*'()".toUTF8.toList.contains b
  let hex := "0123456789ABCDEF".toList.toArray
  let mut out := ""
  for b in s.toUTF8.toList do
    if keep b then out := out.push (Char.ofNat b.toNat)
    else out := ((out.push '%').push hex[(b / 16).toNat]!).push hex[(b % 16).toNat]!
  return out

/-- The URL fragment of a node's view on the dependency graph page (the fork's graph opens the
node's view when the page is loaded with it): `node=<label>`, the label percent-encoded. -/
def nodeFragment (label : String) : String := "node=" ++ uriComponent label

/-- `nodeFragment` as the web tab reads a fragment (percent-decoded): `node=<label>`. -/
def nodeViewId (label : String) : String := "node=" ++ label

/-- Every node of the manifest's dependency graphs (`graphs[].nodes[]`) with the declarations of
its statement entry, as `(nodeViewId label, names)` in graph order, each node once; nodes
without declarations are left out. -/
def graphNodeDecls (manifest : String) : Array (String × Array String) := Id.run do
  let some j := (Json.parse manifest).toOption | return #[]
  let previews := arr j "previews"
  let mut out : Array (String × Array String) := #[]
  for g in arr j "graphs" do
    for n in arr g "nodes" do
      let label := str n "label"
      let frag := nodeViewId label
      if label.isEmpty || out.any (·.1 == frag) then continue
      let names := match previews.find? (str · "key" == str n "previewKey") with
        | some e => declNames e
        | none => #[]
      unless names.isEmpty do out := out.push (frag, names)
  return out

end Ideil.Project.BlueprintManifest
