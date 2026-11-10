import Ideil.Project.Blueprint

/-!
# Blueprint node of a declaration (round 5 B8, "Reveal in Blueprint")

The verso-blueprint fork's source anchors (`docs/decisions/WP5-S3-anchors.md`): the root element
of every node facet with Lean references carries `data-lean-decls="<Name1> <Name2>"` and the
node's `id`. `findNode root dir name` scans the site's `.html` pages for the first such element
naming `name` and returns the page (relative to the site, `/`-separated) and the `id`.

Fallback for sites built with upstream verso-blueprint (no page has the attribute): the manifest
(`Project.Blueprint.readSite`, `codeData.externalDecls`), whose node knows its chapter directory
and anchor.
-/

namespace Ideil.Project.BlueprintAnchors

open Ideil.Rt.IO

/-- HTML attribute unescaping (the entities verso writes). -/
def unescape (s : String) : String :=
  ((((s.replace "&quot;" "\"").replace "&#39;" "'").replace "&lt;" "<").replace "&gt;" ">").replace "&amp;" "&"

/-- The names of a `data-lean-decls` value: space separated, a `«…»` part (Lean's escaping) may
contain spaces. -/
def splitNames (v : String) : Array String := Id.run do
  let mut out : Array String := #[]
  let mut cur := ""
  let mut depth := 0
  for c in v.toList do
    if c == '«' then depth := depth + 1
    if c == '»' && depth > 0 then depth := depth - 1
    if c == ' ' && depth == 0 then
      if !cur.isEmpty then out := out.push cur
      cur := ""
    else cur := cur.push c
  if !cur.isEmpty then out := out.push cur
  return out

/-- The `id` of the element whose start tag contains `data-lean-decls` naming `name`, in one
page's text (the first in document order). -/
def idInPage (html name : String) : Option String := Id.run do
  let parts := html.splitOn "data-lean-decls=\""
  let mut before := parts.headD ""
  for p in parts.drop 1 do
    let value := (p.splitOn "\"").headD ""
    let names := splitNames (unescape value)
    if names.contains name then
      -- the start tag: from the last `<` before the attribute to the next `>` after it
      let tagStart := (before.splitOn "<").getLastD ""
      let tagEnd := (p.splitOn ">").headD ""
      let tag := tagStart ++ "data-lean-decls=\"" ++ tagEnd
      match (tag.splitOn " id=\"").drop 1 |>.head? with
      | some r => return some (unescape ((r.splitOn "\"").headD ""))
      | none => pure ()
    before := p
  return none

/-- The `.html` pages under `dir` (relative, `/`-separated), sorted. -/
partial def pages (dir : System.FilePath) (rel : String := "") : IO (Array String) := do
  let mut out : Array String := #[]
  for n in (← listDir dir).qsort (· < ·) do
    let p := dir / n
    let r := if rel.isEmpty then n else rel ++ "/" ++ n
    if ← isDir p then out := out ++ (← pages p r)
    else if n.endsWith ".html" then out := out.push r
  return out

/-- Whether any page carries the anchors (a site built with the fork). -/
def hasAnchors (dir : System.FilePath) (ps : Array String) : IO Bool := do
  for r in ps do
    if ((← readFile (dir / r)).splitOn "data-lean-decls=").length > 1 then return true
  return false

/-- `(page, id)` of the node of declaration `name` in the site `dir` (see the module doc). -/
def findNode (root dir : System.FilePath) (name : String) : IO (Option (String × String)) := do
  let ps ← pages dir
  for r in ps do
    let html ← try readFile (dir / r) catch _ => pure ""
    if let some id := idInPage html name then
      return some (r, id)
  if ← hasAnchors dir ps then return none
  -- upstream sites: the manifest
  match ← (try Ideil.Project.Blueprint.readSite { root, mainFile := root, outDir := dir } catch e => pure (.error s!"{e}")) with
  | .ok site =>
    match site.nodes.find? (·.decls.any (·.name == name)) with
    | some n => return some (if n.chapter.isEmpty then "index.html" else n.chapter ++ "/index.html", n.anchor)
    | none => return none
  | .error _ => return none

/-- The file of a source anchor's module-relative path `rel` (`Cayley/Soundness/X.lean`): under
`root`, under one of its top-level directories (a package checked out beside the root, such as
Noperthedron's `Noperthedron/`), or under `.lake/packages/*`. -/
def resolveSource (root : System.FilePath) (rel : String) : IO (Option System.FilePath) := do
  if rel.isEmpty || (rel.splitOn "/").contains ".." then return none
  if ← fileExists (root / rel) then return some (root / rel)
  for d in (← listDir root).qsort (· < ·) do
    if d.startsWith "." then continue
    let p := root / d / rel
    if ← fileExists p then return some p
  let pk := root / ".lake" / "packages"
  if ← isDir pk then
    for d in (← listDir pk).qsort (· < ·) do
      let p := pk / d / rel
      if ← fileExists p then return some p
  return none

end Ideil.Project.BlueprintAnchors
