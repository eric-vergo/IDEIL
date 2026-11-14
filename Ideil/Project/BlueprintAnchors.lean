/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.BlueprintManifest
import Ideil.Project.ConfigDir
import Ideil.Core.Path
import Ideil.Project.Tree

/-!
# Blueprint node of a declaration

The verso-blueprint fork's source anchors: the root element of every node facet with Lean
references carries `data-lean-decls="<Name1> <Name2>"` and the node's `id`. This module finds the
node of a declaration in a built site ("Reveal in Blueprint"), lists the declarations of a page,
locates the site's "Ready to Prove" page, and resolves a `lean:source` link of a page to a file
of the project. It is used by the Blueprint viewer and its commands.

## Main definitions

* `findNode`: scans the site's `.html` pages for the first element naming a declaration and
  returns the page (relative to the site, `/`-separated) and the `id`.
* `declsInPage`, `pageDecls`: every anchored element of one page, with its names.
* `readyPage`: the site's "Ready to Prove" page.
* `resolveSource`: the file a source anchor may open, never one outside the project.

## Implementation notes

Fallback for sites built with upstream verso-blueprint (no page has the attribute): the manifest
(`Project.BlueprintManifest`, `codeData.externalDecls`), whose node knows its page and anchor.

## References

* `docs/decisions/WP5-S3-anchors.md`: the source anchors of the verso-blueprint fork.
* `docs/decisions/WP6-F2-web-links.md`: which source paths a page's link may open.
-/

namespace Ideil.Project.BlueprintAnchors

open Ideil.Rt.IO

/-- HTML attribute unescaping (the entities verso writes). -/
def unescape (s : String) : String :=
  ((((s.replace "&quot;" "\"").replace "&#39;" "'").replace "&lt;" "<").replace "&gt;" ">").replace
    "&amp;" "&"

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

/-- Every element of one page's text that carries `data-lean-decls`, in document
order: its `id` (empty when it has none) and its names. A node's statement and proof facets
share the `id`, so a later element with the same `id` adds its names to the first. -/
def declsInPage (html : String) : Array (String × Array String) := Id.run do
  let parts := html.splitOn "data-lean-decls=\""
  let mut before := parts.headD ""
  let mut out : Array (String × Array String) := #[]
  for p in parts.drop 1 do
    let names := splitNames (unescape ((p.splitOn "\"").headD ""))
    let tag := (before.splitOn "<").getLastD "" ++ "data-lean-decls=\"" ++ (p.splitOn ">").headD ""
    let id := match (tag.splitOn " id=\"").drop 1 |>.head? with
      | some r => unescape ((r.splitOn "\"").headD "")
      | none => ""
    before := p
    if names.isEmpty then continue
    match out.findIdx? (·.1 == id) with
    | some i => out := out.modify i fun (k, ns) => (k, ns ++ names.filter (!ns.contains ·))
    | none => out := out.push (id, names)
  return out

/-- Whether a page holds a dependency graph (verso-blueprint's graph data script). -/
def isGraphPage (html : String) : Bool :=
  (html.splitOn "class=\"bp-graph-data\"").length > 1

/-- The site directory of page file `path`: the nearest directory above it that has
`-verso-data/blueprint-manifest.json` (at most four levels up). -/
def siteOfPage (path : System.FilePath) : IO (Option System.FilePath) := do
  let mut d := path.parent
  for _ in [0:4] do
    match d with
    | some dir =>
      if ← fileExists (dir / "-verso-data" / "blueprint-manifest.json") then return some dir
      d := dir.parent
    | none => return none
  return none

/-- The graph nodes' declarations of the last manifest read (`graphNodeDeclsOf`): its path, its size
and modification time, the answer. -/
initialize graphDeclsCache : IO.Ref (Option (String × String × Array (String × Array String))) ←
  IO.mkRef none

/-- Every graph node's view of the site manifest at `p` with its declarations
(`BlueprintManifest.graphNodeDeclsIn`), read once per version of the file (size and modification
time): a dependency graph page asks on every load, and a large site's manifest is hundreds of
megabytes, of which only the few fields `BlueprintManifest.readKeys` names are built. `#[]` when it
cannot be read. -/
def graphNodeDeclsOf (p : System.FilePath) : IO (Array (String × Array String)) := do
  let some st ← (try some <$> Ideil.Rt.IO.stat p catch _ => pure none) | return #[]
  let stamp := s!"{st.size}:{st.mtimeSec}.{st.mtimeNsec}"
  if let some (q, s, ds) ← graphDeclsCache.get then
    if q == p.toString && s == stamp then return ds
  let ds ← try
      pure (((Ideil.Project.BlueprintManifest.parse? (← Ideil.Rt.IO.readBytes p)).map
        Ideil.Project.BlueprintManifest.graphNodeDeclsIn).getD #[])
    catch _ => pure #[]
  graphDeclsCache.set (some (p.toString, stamp, ds))
  return ds

/-- `declsInPage` of the page file `path` (`#[]` when it cannot be read). On a dependency graph
page, also every graph node's view (`graphNodeDeclsOf` the site's manifest: the id is the view's
URL fragment `node=<label>`), so the toolbar's `Lean` follows the node view the URL names. -/
def pageDecls (path : System.FilePath) : IO (Array (String × Array String)) := do
  let html ← try readFile path catch _ => pure ""
  let own := declsInPage html
  if !isGraphPage html then return own
  let some site ← siteOfPage path | return own
  return own ++ (← graphNodeDeclsOf (site / "-verso-data" / "blueprint-manifest.json"))

/-- The `.html` pages under `dir` (relative, `/`-separated), in the order of a depth-first walk by
name (`Tree.depthFirstLt`). The walk is `Tree.walkWith`: a symbolic link to a directory is not
followed and a linked page is listed only when it lies inside `dir`, so a link cycle cannot trap
the walk; at most 200000 pages and 64 levels. -/
def pages (dir : System.FilePath) : IO (Array String) := do
  let (ps, _) ← Ideil.Project.Tree.walkWith dir
    { keepFile := (·.endsWith ".html"), links := .files, cap := 200000, depthCap := 64 }
  return ps.qsort Ideil.Project.Tree.depthFirstLt

/-- Whether any page carries the anchors (a site built with the fork). -/
def hasAnchors (dir : System.FilePath) (ps : Array String) : IO Bool := do
  for r in ps do
    if ((← readFile (dir / r)).splitOn "data-lean-decls=").length > 1 then return true
  return false

/-- `(page, id)` of the node of declaration `name` in the site `dir` (see the module doc). -/
def findNode (dir : System.FilePath) (name : String) : IO (Option (String × String)) := do
  let ps ← pages dir
  for r in ps do
    let html ← try readFile (dir / r) catch _ => pure ""
    if let some id := idInPage html name then
      return some (r, id)
  if ← hasAnchors dir ps then return none
  -- upstream sites: the manifest
  try Ideil.Project.BlueprintManifest.findNode dir name catch _ => pure none

/-- Whether a page is the fork's "Ready to Prove" page (`{blueprint_work_queue}`: its list is a
`class="bp_work_queue"` element; every page has the class in its inline CSS, never as an
attribute). -/
def isReadyPage (html : String) : Bool :=
  (html.splitOn "class=\"bp_work_queue\"").length > 1 ||
    (html.splitOn "class=\"bp_work_queue ").length > 1

/-- The site's "Ready to Prove" page (relative, `/`-separated): `Ready-to-Prove/index.html` when
it is that page (the fork's default title), else the first page that is. `none`: the site has none
(upstream verso-blueprint, or a blueprint without `{blueprint_work_queue}`). -/
def readyPage (dir : System.FilePath) : IO (Option String) := do
  let guess := "Ready-to-Prove/index.html"
  if ← fileExists (dir / guess) then
    if isReadyPage (← readFile (dir / guess)) then return some guess
  for r in ← pages dir do
    let html ← try readFile (dir / r) catch _ => pure ""
    if isReadyPage html then return some r
  return none

/-- Whether file `p` lies inside directory `base`, both with their symbolic links resolved
(`ConfigDir.canonical`), so a link inside the project to elsewhere does not count. -/
def within (base p : System.FilePath) : IO Bool := do
  let b ← Ideil.Project.ConfigDir.canonical base.toString
  let q ← Ideil.Project.ConfigDir.canonical p.toString
  return q.startsWith (Ideil.Core.Path.withSlash b)

/-- Whether `rel` is a `lean:source` path IDEiL may open: relative, no `..` part, not starting
with `~`, no backslash or NUL, a `.lean` file. -/
def sourceRelOk (rel : String) : Bool :=
  !rel.isEmpty && !rel.startsWith "/" && !rel.startsWith "~" && !rel.contains '\\' &&
    !rel.contains '\x00' && !(rel.splitOn "/").contains ".." && rel.endsWith ".lean"

/-- The file of a source anchor's module-relative path `rel` (`Cayley/Soundness/X.lean`): under
`root`, under one of its top-level directories (a package checked out beside the root, such as
Noperthedron's `Noperthedron/`), or under `.lake/packages/*`. Only a path `sourceRelOk` accepts,
and only a file inside the root (for the first two) or inside that package's directory (`within`,
links resolved); any other path is `none`, so a page's link cannot open a file outside the project
and its packages. -/
def resolveSource (root : System.FilePath) (rel : String) : IO (Option System.FilePath) := do
  if !sourceRelOk rel then return none
  let ok (base p : System.FilePath) : IO Bool := do return (← fileExists p) && (← within base p)
  if ← ok root (root / rel) then return some (root / rel)
  for d in (← listDir root).qsort (· < ·) do
    if d.startsWith "." then continue
    let p := root / d / rel
    if ← ok root p then return some p
  let pk := root / ".lake" / "packages"
  if ← isDir pk then
    for d in (← listDir pk).qsort (· < ·) do
      let p := pk / d / rel
      if ← ok (pk / d) p then return some p
  return none

end Ideil.Project.BlueprintAnchors
