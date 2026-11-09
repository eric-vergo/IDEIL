import Lean.Data.Json
import Ideil.Rt.IO
import Ideil.Project.Workspace
import Ideil.Project.Html
import Ideil.UI.Blueprint

/-!
# Reading a built Verso blueprint site (round 4 B2)

`readSite info` turns `<root>/_out/site/html-multi` into the reader's `UIBlueprintSite`
(`Ideil/UI/Blueprint.lean`):

* `-verso-data/blueprint-manifest.json` (the source of truth for nodes; schema version 9 on
  VersoBlueprint for Lean 4.34, 10 on 4.35; every field is read tolerantly and unknown ones are
  ignored): `previews[]` with `facet = "statement"` and a `kind` are the nodes (label, kind,
  title, `href = "<chapter>/<sub>/#<anchor>"`, `uses` / `usedBy`, `codeData` with the external
  declarations (`canonical`, `provedStatus`, `provenance.inWorkspace.sourcePath`, `selectionRange`
  / `range` positions, 1-based lines) and the literate ones (`name`, `provedStatus`,
  `sourceLocation.location.{path, range.start.line}`, 0-based), `foldProofBlock`); the
  `--proof` entry of the same label gives the proof fragment; `graphs[0].nodes[]` the
  `statementStatus` / `proofStatus`. `ProvedStatus` is `"proved" | "missing" | "axiomLike"` or an
  object (`containsSorry` on 4.34, `incomplete {knownSorry, unverified}` on 4.35).
* `-verso-data/blueprint-html-cache.json`: `entries[] {key, html}`, the statement / proof
  fragments (`Html.parse`); missing: the cards show the page's own text only.
* `index.html`: the title, the build time (`Compiled …`), the chapter list (`Html.tocLinks`, the
  top-level directories in order); `<dir>/index.html` and its sub-pages (`<dir>/<sub>/index.html`,
  found through the page's own TOC links) give a chapter's blocks.

Runs on a job thread (`AppJob.readBlueprint`); errors are strings for the message line.
-/

namespace Ideil.Project.Blueprint

open Lean (Json)
open Ideil.UI Ideil.Project.Html

/-! ## Tolerant JSON access -/

def field? (j : Json) (k : String) : Option Json :=
  match j.getObjVal? k with
  | .ok v => if v.isNull then none else some v
  | .error _ => none

def str (j : Json) (k : String) (d : String := "") : String :=
  match field? j k with
  | some (.str s) => s
  | _ => d

def arr (j : Json) (k : String) : Array Json :=
  match field? j k with
  | some (.arr a) => a
  | _ => #[]

def bool (j : Json) (k : String) (d : Bool := false) : Bool :=
  match field? j k with
  | some (.bool b) => b
  | _ => d

def nat? (j : Json) : Option Nat :=
  match j.getNat? with
  | .ok n => some n
  | .error _ => match j.getInt? with
    | .ok i => some i.toNat
    | .error _ => none

/-- A `ProvedStatus`: a string, or an object whose one key names the incomplete case. -/
def provedStatus (j : Option Json) : BpStatus :=
  match j with
  | none => .unknown
  | some (.str s) =>
    match s with
    | "proved" => .proved | "missing" => .missing | "axiomLike" => .axiom | "containsSorry" => .sorry
    | "incomplete" => .sorry
    | _ => .unknown
  | some j@(.obj _) =>
    let has (k : String) : Bool := (field? j k).isSome || (j.getObjVal? k).toOption.isSome
    if has "containsSorry" then .sorry
    else if has "incomplete" then
      let inner := (field? j "incomplete").getD .null
      let known := arr inner "knownSorry"
      let info := arr inner "info"
      if known.isEmpty && info.isEmpty && !(arr inner "unverified").isEmpty then .unknown else .sorry
    else if has "proved" then .proved
    else if has "missing" then .missing
    else if has "axiomLike" then .axiom
    else .unknown
  | some _ => .unknown

/-- `[line, column]` (1-based line) or `{line, character}` (0-based): a 0-based line. -/
def posLine? (j : Option Json) (oneBased : Bool) : Option Nat := do
  let j ← j
  match j with
  | .arr a => let l ← nat? (← a[0]?); if oneBased then some (l - 1) else some l
  | _ => match field? j "line" with
    | some l => let l ← nat? l; if oneBased then some (l - 1) else some l
    | none => none

/-- The declarations of a statement entry's `codeData`. -/
def declsOf (entry : Json) : Array BpDecl := Id.run do
  let some cd := field? entry "codeData" | return #[]
  let mut out : Array BpDecl := #[]
  for e in arr cd "externalDecls" do
    let name := str e "canonical" (str e "written")
    if name.isEmpty then continue
    let present := bool e "present" true
    let status := if !present then .missing else provedStatus (field? e "provedStatus")
    let path? := (field? e "provenance").bind fun p => (field? p "inWorkspace").map fun w => str w "sourcePath"
    let path? := path?.filter (!·.isEmpty)
    let line? := (posLine? ((field? e "selectionRange").bind (field? · "pos")) true).orElse fun _ =>
      posLine? ((field? e "range").bind (field? · "pos")) true
    out := out.push { name, status, path?, line? }
  if let some lit := field? cd "literateDeclarations" then
    for e in arr lit "definedDefs" ++ arr lit "definedTheorems" do
      let name := str e "name"
      if name.isEmpty then continue
      let status := provedStatus (field? e "provedStatus")
      let loc := (field? e "sourceLocation").bind fun r => if bool r "ok" then field? r "location" else none
      let path? := loc.map (str · "path") |>.filter (!·.isEmpty)
      let line? := loc.bind fun l => posLine? ((field? l "range").bind (field? · "start")) false
      out := out.push { name, status, path?, line? }
  return out

/-- `(chapter dir, anchor)` of an href `A/B/#frag`. -/
def splitHref (href : String) : String × String :=
  let parts := href.splitOn "#"
  let path := parts.headD ""
  let anchor := if parts.length > 1 then "#".intercalate (parts.drop 1) else ""
  let path := if path.startsWith "./" then (path.drop 2).toString else path
  let dir := ((path.splitOn "/").filter (!·.isEmpty)).headD ""
  (dir, anchor)

/-- The node status from its declarations, else from the graph statuses. -/
def nodeStatus (decls : Array BpDecl) (stmt proof kind : String) : BpStatus :=
  if !decls.isEmpty then decls.foldl (fun acc d => acc.join d.status) .unknown
  else if proof == "formalized" || proof == "formalizedWithAncestors" then .proved
  else if proof == "incomplete" then .sorry
  else if stmt == "mathlib" then .proved
  else if stmt == "formalized" && (kind == "definition" || proof == "none") then .proved
  else if stmt == "ready" || proof == "ready" then .missing
  else .unknown

def related (j : Json) (k : String) : Array (String × String) :=
  (arr j k).filterMap fun r =>
    let label := str r "label"
    if label.isEmpty then none else some (label, str r "title")

/-- The nodes of a manifest (+ the cached fragments). -/
def nodesOf (manifest : Json) (cache : Array (String × String)) : Array BpNode := Id.run do
  let previews := arr manifest "previews"
  let graphNodes := ((arr manifest "graphs")[0]?.map (arr · "nodes")).getD #[]
  let html (key : String) : Array HBlock :=
    match cache.find? (·.1 == key) with
    | some (_, h) => Html.parse h
    | none => #[]
  let mut out : Array BpNode := #[]
  for e in previews do
    if str e "facet" != "statement" then continue
    let kind := str e "kind"
    if kind.isEmpty then continue
    let label := str e "label" (str e "authoredLabel")
    if label.isEmpty || out.any (·.label == label) then continue
    let (chapter, anchor) := splitHref (str e "href")
    let proof? := previews.find? fun p => str p "facet" == "proof" && str p "label" == label
    let g := graphNodes.find? fun n => str n "label" == label
    let decls := declsOf e
    let stmtStatus := (g.map (str · "statementStatus")).getD ""
    let proofStatus := (g.map (str · "proofStatus")).getD ""
    let title := let t := str e "title"; if !t.isEmpty then t else
      (str e "displayCaption" (Blueprint.kindWord kind)) ++ (let l := str e "displayLabel"; if l.isEmpty then "" else " " ++ l)
    out := out.push {
      label, kind, title, anchor, chapter,
      status := nodeStatus decls stmtStatus proofStatus kind, decls,
      uses := related e "uses", usedBy := related e "usedBy",
      statementHtml := html (str e "key" s!"{label}--statement"),
      proofHtml := match proof? with | some p => html (str p "key" s!"{label}--proof") | none => #[],
      statementStatus := stmtStatus, proofStatus,
      foldProof := bool e "foldProofBlock" || (proof?.map (bool · "foldProofBlock")).getD false }
  return out

/-- The `<main>` part of a page (the whole page when there is none). -/
def mainOf (html : String) : String :=
  match html.splitOn "<main" with
  | _ :: rest@(_ :: _) => "<main" ++ "<main".intercalate rest
  | _ => html

/-- The chapter's title: its first `<h1>` (with Verso's `N. ` number, which the reader turns into
`Chapter N`; `Blueprint.chapterHeading`), else the TOC text. -/
def chapterTitle (page : String) (fallback : String) : String :=
  match Html.findTag? (Html.build (Html.tokenize (mainOf page))) "h1" with
  | some h =>
    let h := (h.splitOn "🔗").headD h |>.trimAscii.toString
    if h.isEmpty then fallback else h
  | none => fallback

/-- The build time the index page states (`Compiled 2026-11-09T06:19:04Z`). -/
def builtAtOf (index : String) : Option String :=
  match index.splitOn "bp_build_metadata_value\">" with
  | _ :: rest :: _ => let v := ((rest.splitOn "<").headD "").trimAscii.toString; if v.isEmpty then none else some v
  | _ => none

/-- Civil date `YYYY-MM-DD HH:MM` of epoch seconds (UTC). -/
def formatEpoch (secs : Nat) : String :=
  let days := secs / 86400
  let rem := secs % 86400
  -- days since 1970-01-01 → y/m/d (Howard Hinnant's algorithm)
  let z := days + 719468
  let era := z / 146097
  let doe := z - era * 146097
  let yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y := yoe + era * 400
  let doy := doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp := (5 * doy + 2) / 153
  let d := doy - (153 * mp + 2) / 5 + 1
  let m := if mp < 10 then mp + 3 else mp - 9
  let y := if m ≤ 2 then y + 1 else y
  let pad (n : Nat) := if n < 10 then s!"0{n}" else s!"{n}"
  s!"{y}-{pad m}-{pad d} {pad (rem / 3600)}:{pad (rem % 3600 / 60)} UTC"

/-- Read a page's blocks and sub-pages (depth-limited). -/
partial def readChapterBlocks (outDir : System.FilePath) (dir : String) (depth : Nat) : IO (Array HBlock) := do
  let file := outDir / dir / "index.html"
  let page ← try Ideil.Rt.IO.readFile file catch _ => pure ""
  if page.isEmpty then return #[]
  let mut blocks := Html.parse (mainOf page)
  if depth == 0 then return blocks
  -- sub-pages: TOC links below this directory, one level deeper, in order
  let links := Html.tocLinks page
  let mut seen : Array String := #[]
  for (href, _) in links do
    if !href.startsWith (dir ++ "/") then continue
    let sub := (href.drop (dir.length + 1)).toString
    if sub.isEmpty || sub.contains '/' || seen.contains sub then continue
    seen := seen.push sub
    let subBlocks ← readChapterBlocks outDir (dir ++ "/" ++ sub) (depth - 1)
    blocks := blocks ++ subBlocks
  -- sub-directories the TOC did not list
  for e in (← try Ideil.Rt.IO.listDir (outDir / dir) catch _ => pure #[]).qsort (· < ·) do
    if seen.contains e || e.startsWith "-" || e.startsWith "." then continue
    if ← Ideil.Rt.IO.fileExists (outDir / dir / e / "index.html") then
      seen := seen.push e
      blocks := blocks ++ (← readChapterBlocks outDir (dir ++ "/" ++ e) (depth - 1))
  return blocks

/-- F-2 (QA7-201): the manifest writes declaration paths under the project's *real* path
(`/private/tmp/rok4/…` for a workspace opened as `/tmp/rok4`); a location under `realRoot` is
respelled under `root`, so the tab it opens is the one the tree and quick open would open. -/
def respellUnder (root realRoot : System.FilePath) (p : String) : String :=
  let r := realRoot.toString
  if r.isEmpty || r == root.toString || r == "/" then p
  else if p == r then root.toString
  else if p.startsWith (r ++ "/") then (root / (p.drop (r.length + 1)).toString).toString
  else p

/-- `respellUnder` over every declaration of every node. -/
def respellNodes (root realRoot : System.FilePath) (nodes : Array BpNode) : Array BpNode :=
  nodes.map fun n => { n with decls := n.decls.map fun d => { d with path? := d.path?.map (respellUnder root realRoot) } }

/-- Read the site under `info.outDir`. -/
def readSite (info : BlueprintInfo) : IO (Except String UIBlueprintSite) := do
  let outDir := info.outDir
  let manifestPath := outDir / "-verso-data" / "blueprint-manifest.json"
  unless ← Ideil.Rt.IO.fileExists manifestPath do
    return .error s!"No blueprint manifest at {manifestPath} (Blueprint: Build writes it)"
  let manifestText ← try Ideil.Rt.IO.readFile manifestPath catch e => pure s!"\u0000{e}"
  if manifestText.startsWith "\u0000" then return .error s!"Could not read {manifestPath}: {manifestText.drop 1}"
  let manifest ← match Json.parse manifestText with
    | .ok j => pure j
    | .error e => return .error s!"The blueprint manifest is not valid JSON: {e}"
  let cacheText ← try Ideil.Rt.IO.readFile (outDir / "-verso-data" / "blueprint-html-cache.json") catch _ => pure ""
  let cache : Array (String × String) := match Json.parse cacheText with
    | .ok c => (arr c "entries").filterMap fun e => let k := str e "key"; if k.isEmpty then none else some (k, str e "html")
    | .error _ => #[]
  let index ← try Ideil.Rt.IO.readFile (outDir / "index.html") catch _ => pure ""
  let realRoot ← try IO.FS.realPath info.root catch _ => pure info.root
  let nodes := respellNodes info.root realRoot (nodesOf manifest cache)  -- F-2 (QA7-201)
  -- chapters: the index's TOC, top-level directories only; the node chapters not listed come last
  let toc := (Html.tocLinks index).filter fun (d, _) => !d.contains '/'
  let mut dirs : Array (String × String) := toc
  for n in nodes do
    if !n.chapter.isEmpty && !dirs.any (·.1 == n.chapter) then dirs := dirs.push (n.chapter, n.chapter.replace "-" " ")
  let mut chapters : Array BpChapter := #[]
  for (dir, text) in dirs do
    let page ← try Ideil.Rt.IO.readFile (outDir / dir / "index.html") catch _ => pure ""
    let blocks ← readChapterBlocks outDir dir 2
    chapters := chapters.push { dir, title := chapterTitle page text, blocks }
  let title := match Html.title? index with
    | some t => (t.splitOn "🔗").headD t |>.trimAscii.toString
    | none => info.root.fileName.getD "Blueprint"
  let builtAt ← match builtAtOf index with
    | some b => pure b
    | none => do
      match ← Ideil.Rt.IO.mtime? manifestPath with
      | some (s, _) => pure (formatEpoch s)
      | none => pure ""
  if nodes.isEmpty && chapters.isEmpty then
    return .error s!"The blueprint site under {outDir} has no chapters and no nodes"
  return .ok { title, chapters, nodes, builtAt }

end Ideil.Project.Blueprint
