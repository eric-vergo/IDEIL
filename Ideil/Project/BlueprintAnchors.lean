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

The source anchors of the verso-blueprint fork. The root element of each node facet with Lean
references carries `data-lean-decls="<Name1> <Name2>"` and the `id` of the node. This module
does these tasks:

* it finds the node of a declaration in a built site ("Reveal in Blueprint");
* it lists the declarations of a page;
* it finds the "Ready to Prove" page of the site;
* it finds the file of the project that a `lean:source` link of a page refers to.

The Blueprint viewer and its commands use this module.

## Main definitions

* `findNode`: scans the `.html` pages of the site for the first element that names a declaration.
  It returns the page (relative to the site, `/`-separated) and the `id`.
* `declsInPage`, `pageDecls`: each anchored element of one page, with its names.
* `readyPage`: the "Ready to Prove" page of the site.
* `resolveSource`: the file that a source anchor can open, never one outside the project.

## Implementation notes

Sites built with upstream verso-blueprint have no page with the attribute. For them, the fallback
is the manifest (`Project.BlueprintManifest`, `codeData.externalDecls`), whose node knows its page
and anchor.

## References

* `docs/design/blueprint.md`: the source anchors of the verso-blueprint fork.
* `docs/design/site-server.md`: which source paths the link of a page can open.
-/

namespace Ideil.Project.BlueprintAnchors

open Ideil.Rt.IO

/-- Removes HTML attribute escapes (the entities that verso writes). -/
def unescape (s : String) : String :=
  ((((s.replace "&quot;" "\"").replace "&#39;" "'").replace "&lt;" "<").replace "&gt;" ">").replace
    "&amp;" "&"

/-- The names of a `data-lean-decls` value. Spaces separate the names, but a `«…»` part (the escape
of Lean) can contain spaces. -/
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

/-- The `id` of the element whose start tag contains `data-lean-decls` that names `name`, in the
text of one page (the first in document order). -/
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

/-- True if a page holds a dependency graph (the graph data script of verso-blueprint). -/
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

/-- The view of each graph node of the site manifest at `p`, with its declarations
(`BlueprintManifest.graphNodeDeclsIn`). IDEiL reads it one time for each version of the file
(size and modification time). A dependency graph page asks on each load. The manifest of a large
site is hundreds of megabytes, and IDEiL builds only the few fields that
`BlueprintManifest.readKeys` names. The result is `#[]` when the file cannot be read. -/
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
page, the result also has the view of each graph node (`graphNodeDeclsOf` the site manifest).
There, the id is the URL fragment `node=<label>` of the view. Thus `Lean` in the toolbar follows
the node view that the URL names. -/
def pageDecls (path : System.FilePath) : IO (Array (String × Array String)) := do
  let html ← try readFile path catch _ => pure ""
  let own := declsInPage html
  if !isGraphPage html then return own
  let some site ← siteOfPage path | return own
  return own ++ (← graphNodeDeclsOf (site / "-verso-data" / "blueprint-manifest.json"))

/-- The `.html` pages under `dir` (relative, `/`-separated), in the order of a depth-first walk by
name (`Tree.depthFirstLt`). The walk is `Tree.walkWith`. It does not follow a symbolic link to a
directory, and it lists a linked page only when the page is inside `dir`. Thus a link cycle
cannot trap the walk. The limits are 200000 pages and 64 levels. -/
def pages (dir : System.FilePath) : IO (Array String) := do
  let (ps, _) ← Ideil.Project.Tree.walkWith dir
    { keepFile := (·.endsWith ".html"), links := .files, cap := 200000, depthCap := 64 }
  return ps.qsort Ideil.Project.Tree.depthFirstLt

/-- True if at least one page carries the anchors (a site built with the fork). -/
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

/-- True if a page is the "Ready to Prove" page of the fork (`{blueprint_work_queue}`). Its list is
a `class="bp_work_queue"` element. Each page has the class in its inline CSS, but never as an
attribute. -/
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

/-- True if file `p` is inside directory `base`, both with their symbolic links resolved
(`ConfigDir.canonical`). Thus a link inside the project to a different place does not count. -/
def within (base p : System.FilePath) : IO Bool := do
  let b ← Ideil.Project.ConfigDir.canonical base.toString
  let q ← Ideil.Project.ConfigDir.canonical p.toString
  return q.startsWith (Ideil.Core.Path.withSlash b)

/-- True if `rel` is a `lean:source` path that IDEiL can open. It must be relative, have no `..`
part, not start with `~`, have no backslash or NUL, and be a `.lean` file. -/
def sourceRelOk (rel : String) : Bool :=
  !rel.isEmpty && !rel.startsWith "/" && !rel.startsWith "~" && !rel.contains '\\' &&
    !rel.contains '\x00' && !(rel.splitOn "/").contains ".." && rel.endsWith ".lean"

/-- The file of the module-relative path `rel` of a source anchor (`Cayley/Soundness/X.lean`). IDEiL
looks for it in these places:

* under `root`;
* under one of the top-level directories of `root` (a package checked out next to the root,
  such as `Noperthedron/` of Noperthedron);
* under `.lake/packages/*`.

IDEiL accepts only a path that `sourceRelOk` accepts. For the first two places, the file must be
inside the root, and for the last, inside the directory of that package (`within`, links
resolved). Any other path gives `none`. Thus the link of a page cannot open a file outside the
project and its packages. -/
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
