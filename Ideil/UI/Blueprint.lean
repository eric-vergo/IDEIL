import Ideil.UI.Infoview
import Ideil.UI.BlueprintSite

/-!
# The blueprint reader tab: pure model and layout (round 4 B2)

`Ideil/Project/Blueprint.lean` reads the Verso site (`_out/site/html-multi`: the manifest, the
HTML fragment cache, the index and chapter pages) into a `UIBlueprintSite`; this module lays a
`BlueprintPage` out as rows of styled segments the tab draws (`View.drawBlueprint`) in both
shells and exposes as its buffer (`bufferLines`: plain text, so `Ln`, scrolling and the find
bar work as on any tab).

* `BpStatus` (`✓ ? ○ ✓ᵃ ·`): proved, contains `sorry`, missing, axiom-like, unknown.
* `BpNode`: one blueprint node (a manifest statement entry): label, kind, title (`Theorem 2.3`),
  anchor + chapter (from its `href`), status, the Lean declarations (`BpDecl`, with a source
  location when the manifest has one), `uses` / `usedBy` (label, title), the cached statement
  and proof fragments, the graph's `statementStatus` / `proofStatus`, `foldProof`.
* Pages: `chapter? = none` is the table of contents (title, build metadata, `[Rebuild] [Open in
  Web View] [Open in Browser]`, one `▸ Chapter N  title  (k nodes, ✓ a ? b ○ c)` row per
  chapter); a chapter page is `◀ Contents`, the headings and prose of its pages, and a card per
  node: `▾ Theorem 2.3 (label)  ✓  Lean: Name  [uses: a, b]` whose segments have their own
  actions (`RowAction`: fold, go to the Lean declaration, go to a label), the statement rows, a
  `▸ Proof` row (folded by default when the blueprint says so) and the proof rows. Card rows carry
  `box := some (id, first, last)`: the GUI outlines them (`Deco.box`), the terminal draws `│`.
* Fold ids: node `n` (its index in `site.nodes`) folds its card with `2n + 2` and its proof with
  `2n + 3`; prose `<details>` blocks count from `detailsBase` per page. `collapsed` holds the
  folded ids (`defaultCollapsed` seeds a page).
* `layout th width` wraps every logical line at `width` (`Infoview.wrapLineCellsSpans`, so the
  action spans follow the wrapping), `toggle id` flips a fold (the caller re-lays out),
  `rowActionAt` answers Enter / a click.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term Ideil.Project.Html

/-- What a row (or a segment of it) does on Enter / a click. -/
inductive RowAction where
  | fold (id : Nat)
  | gotoLabel (label : String)
  | gotoLean (d : BpDecl)
  | chapter (i : Nat)
  | url (href : String)
  | rebuild
  | openWeb
  | openBrowser
  | back
deriving Repr, BEq, Inhabited

/-- One screen row of the page. -/
structure BpRow where
  segs : Array (String × Style) := #[]
  fill : Style := {}
  /-- The row's default action (Enter anywhere on it, a click outside the action segments). -/
  action : Option RowAction := none
  /-- The card this row belongs to: `(fold id, first row, last row)`. -/
  box : Option (Nat × Bool × Bool) := none
  /-- The text (the tab's buffer line). -/
  plain : String := ""
  /-- Actions of segments: `[c0, c1)` cell columns. -/
  actions : Array (Nat × Nat × RowAction) := #[]
deriving Repr, Inhabited

/-- A reader page: the site, the chapter shown (`none`: contents), the folded ids, the width
the rows were laid out for, the rows, the last find query. -/
structure BlueprintPage where
  site : UIBlueprintSite
  chapter? : Option Nat := none
  collapsed : Array Nat := #[]
  width : Nat := 80
  rows : Array BpRow := #[]
  query : String := ""
  /-- F-2 (QA7-204): the contents page shows `[Open in Web View]` (the GUI; the terminal has no
  web window and hides the row's button, as the `≡` menu hides the command). -/
  webView : Bool := true
deriving Inhabited

instance : Repr BlueprintPage where
  reprPrec p _ := s!"BlueprintPage (chapter? := {repr p.chapter?}, collapsed := {repr p.collapsed}, width := {p.width}, rows := {p.rows.size})"

/-- Pages compare by what they show (the rows' text is a function of the rest). -/
instance : BEq BlueprintPage where
  beq a b := a.chapter? == b.chapter? && a.collapsed == b.collapsed && a.width == b.width &&
    a.site.title == b.site.title && a.site.builtAt == b.site.builtAt && a.site.nodes.size == b.site.nodes.size &&
    a.rows.size == b.rows.size

namespace Blueprint

/-- The fold id of node `n`'s card / proof. -/
def cardId (n : Nat) : Nat := 2 * n + 2
def proofId (n : Nat) : Nat := 2 * n + 3
/-- Prose `<details>` fold ids start here (per page, in order). -/
def detailsBase : Nat := 100000

/-- `("2", "Rokicki's constant")` from a Verso chapter title `2. Rokicki's constant`; no number
when the title has none (`Dependency Graph`). -/
def chapterNumber (title : String) : Option String × String :=
  match title.splitOn " " with
  | num :: rest =>
    if num.length ≥ 2 && num.endsWith "." && (num.dropEnd 1).toString.all (fun c => c.isDigit || c == '.') then
      (some (num.dropEnd 1).toString, " ".intercalate rest)
    else (none, title)
  | _ => (none, title)

/-- `Chapter 2  Rokicki's constant`, or the title itself when it has no number. -/
def chapterHeading (title : String) : String :=
  match chapterNumber title with
  | (some n, rest) => s!"Chapter {n}  {rest}"
  | (none, t) => t

/-- `Theorem` from `theorem`. -/
def kindWord (k : String) : String :=
  match k with
  | "theorem" => "Theorem" | "lemma" => "Lemma" | "definition" => "Definition"
  | "proposition" => "Proposition" | "corollary" => "Corollary" | "proof" => "Proof"
  | "" => "Node"
  | other => other.capitalize

/-- The label of a Verso node link (`…/#--informal-preview-<label>--statement`), if any. -/
def labelOfHref? (href : String) : Option String :=
  match href.splitOn "#--informal-preview-" with
  | [_, rest] =>
    let l := (rest.splitOn "--").headD rest
    if l.isEmpty then none else some l
  | _ => none

/-! ## Styles -/

def statusStyle (th : Theme) : BpStatus → Style
  | .proved | .axiom => { th.gitAdded with bold := true }
  | .sorry => { fg := th.messageFg .warning, bold := true }
  | .missing => { fg := th.messageFg .error, bold := true }
  | .unknown => th.dim

def mathStyle (th : Theme) : Style := { th.mdCode with italic := true }
def linkStyle (th : Theme) : Style := th.mdLink
def buttonStyle (th : Theme) : Style := { th.accent with bold := true }
def arrowStyle (th : Theme) : Style := th.accent

/-! ## Logical lines -/

/-- A line before wrapping. -/
structure LLine where
  segs : Array (String × Style) := #[]
  fill : Style := {}
  indent : Nat := 2
  action : Option RowAction := none
  box : Option Nat := none
  /-- Actions over `[a, b)` codepoint offsets of the concatenated segments. -/
  spans : Array (Nat × Nat × RowAction) := #[]
deriving Inhabited

namespace LLine

def len (l : LLine) : Nat := l.segs.foldl (fun n (s, _) => n + s.length) 0

def add (l : LLine) (s : String) (st : Style) : LLine :=
  if s.isEmpty then l else { l with segs := l.segs.push (s, st) }

/-- Add a segment with an action over it. -/
def addAct (l : LLine) (s : String) (st : Style) (a : RowAction) : LLine :=
  if s.isEmpty then l else
  let n := l.len
  { l with segs := l.segs.push (s, st), spans := l.spans.push (n, n + s.length, a) }

def isEmpty (l : LLine) : Bool := l.segs.isEmpty

end LLine

/-- Inlines appended to a line. -/
def addInlines (th : Theme) (l : LLine) (inl : Array HInline) (base : Style := {}) : LLine :=
  inl.foldl (init := l) fun l i => match i with
    | .text s => l.add s base
    | .em s => l.add s { base with fg := if th.mdEmph.fg == .default then base.fg else th.mdEmph.fg, italic := true }
    | .strong s => l.add s { base with bold := true }
    | .code s => l.add s { th.mdCode with bold := base.bold }
    | .math _ tex => l.add (texToUnicode tex) { mathStyle th with bold := base.bold }
    | .link href text =>
      let text := if text.isEmpty then href else text
      match labelOfHref? href with
      | some lab => l.addAct text (linkStyle th) (.gotoLabel lab)
      | none =>
        let lower := href.toLower
        if lower.startsWith "http://" || lower.startsWith "https://" || lower.startsWith "mailto:" then
          l.addAct text (linkStyle th) (.url href)
        else l.add text (linkStyle th)

/-- Display math splits a paragraph: the inlines up to it, each display formula on its own line,
the rest. -/
partial def paraLines (th : Theme) (inl : Array HInline) (indent : Nat) (box : Option Nat) (prefix_ : String := "") : Array LLine := Id.run do
  let mut out : Array LLine := #[]
  let mut cur : LLine := { indent, box }
  let mut first := true
  let pre (l : LLine) (first : Bool) : LLine :=
    if first then l.add prefix_ {} else l.add (String.ofList (List.replicate prefix_.length ' ')) {}
  cur := pre cur first
  for i in inl do
    match i with
    | .math true tex =>
      if cur.len > prefix_.length then out := out.push cur; first := false
      let m : LLine := { indent := indent + 4, box }
      out := out.push ((pre m first).add ("    " ++ texToUnicode tex) (mathStyle th))
      first := false
      cur := pre { indent, box } first
    | _ => cur := addInlines th cur #[i]
  if cur.len > prefix_.length || out.isEmpty then out := out.push cur
  return out

/-- The lines of a block list (prose). `prefix_` indents (and marks) card rows. -/
partial def blockLines (th : Theme) (blocks : Array HBlock) (width : Nat) (box : Option Nat) (prefix_ : String)
    (detailsCounter : Nat) (collapsed : Array Nat) (tight : Bool := false) : Array LLine × Nat := Id.run do
  let mut out : Array LLine := #[]
  let mut dc := detailsCounter
  let indent := prefix_.length
  let blank : LLine := { segs := #[(prefix_, {})], indent, box }
  let mut firstBlock := true
  for b in blocks do
    -- a blank row between blocks (not inside list items: `tight`)
    if !firstBlock && !tight then out := out.push blank
    firstBlock := false
    match b with
    | .heading lvl inl =>
      let st := if lvl ≤ 2 then th.mdHeading else { th.mdHeading with bold := true }
      out := out ++ paraLines th inl indent box prefix_ |>.map fun l => { l with segs := l.segs.map fun (s, _) => (s, st) }
    | .para inl => out := out ++ paraLines th inl indent box prefix_
    | .list ordered items =>
      let mut k := 0
      for item in items do
        k := k + 1
        let bullet := if ordered then s!"{k}. " else "• "
        let (ls, dc') := blockLines th item width box (prefix_ ++ bullet) dc collapsed (tight := true)
        dc := dc'
        -- the bullet only on the first line; continuation lines indented under it
        let pad := String.ofList (List.replicate bullet.length ' ')
        out := out ++ ls.zipIdx.map fun (l, j) =>
          if j == 0 then l else
          match l.segs[0]? with
          | some (s, st) => if s.startsWith (prefix_ ++ bullet) then { l with segs := l.segs.set! 0 (prefix_ ++ pad ++ (s.drop (prefix_ ++ bullet).length).toString, st) } else l
          | none => l
    | .code text =>
      for ln in text.splitOn "\n" do
        out := out.push ({ indent := indent + 2, box : LLine }.add (prefix_ ++ "  ") {} |>.add ln th.mdCode)
    | .rule => out := out.push ({ indent, box : LLine }.add prefix_ {} |>.add (String.ofList (List.replicate (max 8 (width - indent)) '─')) th.mdRule)
    | .table rows =>
      let ncol := rows.foldl (fun m r => max m r.size) 0
      let widths := (Array.range ncol).map fun c => rows.foldl (fun m r => max m (listWidth ((r.getD c "").toList))) 0
      let pad (s : String) (w : Nat) := s ++ String.ofList (List.replicate (w - min w (listWidth s.toList)) ' ')
      for r in rows.zipIdx do
        let (cells, ri) := r
        let mut l : LLine := { indent, box }
        l := l.add prefix_ {}
        for c in [0:ncol] do
          l := l.add (if c == 0 then "" else " │ ") th.mdRule
          l := l.add (pad (cells.getD c "") (widths.getD c 0)) (if ri == 0 then { bold := true } else {})
        out := out.push l
        if ri == 0 && rows.size > 1 then
          let mut sep : LLine := { indent, box }
          sep := sep.add prefix_ {}
          for c in [0:ncol] do
            sep := sep.add ((if c == 0 then "" else "─┼─") ++ String.ofList (List.replicate (widths.getD c 0) '─')) th.mdRule
          out := out.push sep
    | .details summary _ body =>
      let id := detailsBase + dc
      dc := dc + 1
      let folded := collapsed.contains id
      let l : LLine := { indent, box, action := some (.fold id) }
      let l := (l.add prefix_ {}).addAct (if folded then "▸ " else "▾ ") (arrowStyle th) (.fold id)
      out := out.push (addInlines th l summary { bold := true })
      if !folded then
        let (ls, dc') := blockLines th body width box (prefix_ ++ "  ") dc collapsed
        dc := dc'
        out := out ++ ls
    | .box kind heading folded body _ =>
      -- a box without a node (or a code panel): a plain framed block, foldable like details
      if kind == "code" then continue
      let id := detailsBase + dc
      dc := dc + 1
      let _ := folded  -- the default is applied by `defaultCollapsed`
      let isFolded := collapsed.contains id
      let l : LLine := { indent, box, action := some (.fold id) }
      let l := (l.add prefix_ {}).addAct (if isFolded then "▸ " else "▾ ") (arrowStyle th) (.fold id)
      let l := if heading.isEmpty then l.add (kindWord kind) { bold := true } else addInlines th l heading { bold := true }
      out := out.push l
      if !isFolded then
        let (ls, dc') := blockLines th body width box (prefix_ ++ "  ") dc collapsed
        dc := dc'
        out := out ++ ls
  return (out, dc)

/-- The default folds of a chapter page: the proofs the blueprint folds, closed `<details>`. -/
partial def defaultCollapsed (site : UIBlueprintSite) (chapter : Nat) : Array Nat := Id.run do
  let mut out : Array Nat := #[]
  let some ch := site.chapters[chapter]? | return out
  for n in site.nodes.zipIdx do
    if n.1.chapter == ch.dir && n.1.foldProof then out := out.push (proofId n.2)
  -- closed details / folded boxes in the prose, numbered as `blockLines` numbers them
  let rec walk (bs : Array HBlock) (dc : Nat) (out : Array Nat) : Nat × Array Nat := Id.run do
    let mut dc := dc
    let mut out := out
    for b in bs do
      match b with
      | .details _ isOpen body =>
        if !isOpen then out := out.push (detailsBase + dc)
        dc := dc + 1
        let (dc', out') := walk body dc out
        dc := dc'; out := out'
      | .box kind _ folded body label =>
        if kind == "code" then continue
        if (site.nodeIdx? label).isSome && kind != "proof" then
          -- a node card: its statement body is walked for details, the proof box too
          let (dc', out') := walk body dc out
          dc := dc'; out := out'
        else if kind == "proof" && (site.nodeIdx? label).isSome then
          let (dc', out') := walk body dc out
          dc := dc'; out := out'
        else
          if folded then out := out.push (detailsBase + dc)
          dc := dc + 1
          let (dc', out') := walk body dc out
          dc := dc'; out := out'
      | .list _ items =>
        for it in items do
          let (dc', out') := walk it dc out
          dc := dc'; out := out'
      | _ => pure ()
    return (dc, out)
  return (walk ch.blocks 0 out).2

/-! ## Node cards -/

/-- The heading line of node `n` (index `ni`): `▾ Theorem 2.3 (label)  ✓  Lean: Name  [uses: a, b]`. -/
def cardHeading (th : Theme) (site : UIBlueprintSite) (ni : Nat) (n : BpNode) (collapsed : Array Nat) : LLine := Id.run do
  let id := cardId ni
  let folded := collapsed.contains id
  -- column 0 stays free for the terminal's `│` edge (the GUI outlines the card instead)
  let mut l : LLine := { indent := 3, box := some id, action := some (.fold id) }
  l := l.add " " {}
  l := l.addAct (if folded then "▸ " else "▾ ") (arrowStyle th) (.fold id)
  let title := if n.title.isEmpty then kindWord n.kind else n.title
  l := l.addAct title { bold := true } (.fold id)
  l := l.add s!" ({n.label})" th.dim
  l := l.add "  " {}
  l := l.add n.status.glyph (statusStyle th n.status)
  if !n.decls.isEmpty then
    l := l.add "  Lean: " th.dim
    let shown := n.decls.extract 0 (min 3 n.decls.size)
    for (d, j) in shown.zipIdx do
      if j > 0 then l := l.add ", " th.dim
      l := l.addAct d.name (linkStyle th) (.gotoLean d)
      if d.status != n.status && d.status != .unknown then l := l.add d.status.glyph (statusStyle th d.status)
    if n.decls.size > 3 then l := l.add s!" +{n.decls.size - 3}" th.dim
  if !n.uses.isEmpty then
    l := l.add "  [uses: " th.dim
    for ((lab, title), j) in n.uses.zipIdx do
      if j > 0 then l := l.add ", " th.dim
      let text := if title.isEmpty then lab else title
      -- a label outside the site (Mathlib) stays plain
      if (site.nodeIdx? lab).isSome then l := l.addAct text (linkStyle th) (.gotoLabel lab) else l := l.add text th.dim
    l := l.add "]" th.dim
  return l

/-- The card of node `ni`: heading, statement rows, the proof row and rows. `stmt` / `proof` are
the page's blocks (the cache fragments when the page has none). -/
def cardLines (th : Theme) (site : UIBlueprintSite) (ni : Nat) (n : BpNode) (width : Nat) (collapsed : Array Nat)
    (stmt : Array HBlock) (proof : Option (Array HBlock)) (dc : Nat) : Array LLine × Nat := Id.run do
  let id := cardId ni
  let mut out : Array LLine := #[cardHeading th site ni n collapsed]
  let mut dc := dc
  if collapsed.contains id then return (out, dc)
  let stmt := if stmt.isEmpty then n.statementHtml else stmt
  let (ls, dc') := blockLines th stmt width (some id) "   " dc collapsed
  dc := dc'
  out := out ++ ls
  let proofBlocks := match proof with
    | some p => if p.isEmpty then n.proofHtml else p
    | none => n.proofHtml
  if !proofBlocks.isEmpty || proof.isSome then
    let pid := proofId ni
    let folded := collapsed.contains pid
    let l : LLine := { indent := 5, box := some id, action := some (.fold pid) }
    let l := (l.add "   " {}).addAct (if folded then "▸ " else "▾ ") (arrowStyle th) (.fold pid)
    let l := l.addAct "Proof" { bold := true } (.fold pid)
    let l := if n.proofStatus.isEmpty || n.proofStatus.startsWith "formalized" then l else l.add s!"  ({n.proofStatus})" th.dim
    out := out.push l
    if !folded then
      let (ls, dc') := blockLines th proofBlocks width (some id) "     " dc collapsed
      dc := dc'
      out := out ++ ls
  return (out, dc)

/-- The chapter's blocks with the node cards in place: the manifest's nodes matched by the box
label (or anchor), the proof box of the same label attached, code panels skipped; nodes of the
chapter the pages do not show come last from the cache. -/
partial def chapterLines (th : Theme) (site : UIBlueprintSite) (ci : Nat) (width : Nat) (collapsed : Array Nat) : Array LLine := Id.run do
  let some ch := site.chapters[ci]? | return #[]
  let mut out : Array LLine := #[]
  let mut dc := 0
  let mut seen : Array String := #[]
  let blank : LLine := { segs := #[], indent := 0 }
  -- walk the top-level blocks; node boxes become cards, the rest goes through blockLines
  let mut pending : Array HBlock := #[]
  let flush (out : Array LLine) (pending : Array HBlock) (dc : Nat) : Array LLine × Nat :=
    if pending.isEmpty then (out, dc) else
    let (ls, dc') := blockLines th pending width none "" dc collapsed
    ((if out.isEmpty then out else out.push blank) ++ ls, dc')
  let bs := ch.blocks
  -- the page's own `<h1>` repeats the chapter title shown on the `◀ Contents` row
  let mut i := match bs[0]? with | some (.heading 1 _) => 1 | _ => 0
  while i < bs.size do
    let b := bs[i]!
    i := i + 1
    match b with
    | .box kind _ _ body label =>
      if kind == "code" then continue
      match site.nodeIdx? label with
      | some ni =>
        if kind == "proof" then
          -- a proof box whose statement was not on the page: a card from the cache + this proof
          if seen.contains label then continue
          let (o, dc') := flush out pending dc
          out := o; dc := dc'; pending := #[]
          seen := seen.push label
          let (ls, dc') := cardLines th site ni site.nodes[ni]! width collapsed #[] (some body) dc
          dc := dc'
          out := (if out.isEmpty then out else out.push blank) ++ ls
        else
          let (o, dc') := flush out pending dc
          out := o; dc := dc'; pending := #[]
          seen := seen.push label
          -- the proof box right after (code panels between are skipped)
          let mut proof : Option (Array HBlock) := none
          let mut j := i
          while j < bs.size do
            match bs[j]! with
            | .box "code" .. => j := j + 1
            | .box "proof" _ _ pbody plabel =>
              if plabel == label then proof := some pbody; i := j + 1
              break
            | _ => break
          let (ls, dc') := cardLines th site ni site.nodes[ni]! width collapsed body proof dc
          dc := dc'
          out := (if out.isEmpty then out else out.push blank) ++ ls
      | none => pending := pending.push b
    | _ => pending := pending.push b
  let (o, dc') := flush out pending dc
  out := o; dc := dc'
  -- nodes of this chapter the pages did not show
  let rest := site.nodes.zipIdx.filter fun (n, _) => n.chapter == ch.dir && !seen.contains n.label
  if !rest.isEmpty then
    out := out.push blank
    out := out.push ({ indent := 0 : LLine }.add "Nodes" th.mdHeading)
    for (n, ni) in rest do
      out := out.push blank
      let (ls, dc'') := cardLines th site ni n width collapsed #[] none dc
      dc := dc''
      out := out ++ ls
  return out

/-! ## Pages -/

/-- The table of contents. -/
def tocLines (th : Theme) (site : UIBlueprintSite) (webView : Bool := true) : Array LLine := Id.run do
  let mut out : Array LLine := #[]
  let blank : LLine := { indent := 0 }
  out := out.push ({ indent := 0 : LLine }.add (if site.title.isEmpty then "Blueprint" else site.title) th.mdHeading)
  let (p, s, m) := UIBlueprintSite.counts site.nodes
  let built := if site.builtAt.isEmpty then "" else s!"Built {site.builtAt}  ·  "
  out := out.push ({ indent := 0 : LLine }.add
    s!"{built}{site.chapters.size} chapter{if site.chapters.size == 1 then "" else "s"}  ·  {site.nodes.size} node{if site.nodes.size == 1 then "" else "s"}  ·  ✓ {p}  ? {s}  ○ {m}" th.dim)
  out := out.push blank
  let mut b : LLine := { indent := 0 }
  b := b.addAct "[Rebuild]" (buttonStyle th) .rebuild
  b := b.add "  " {}
  if webView then  -- F-2 (QA7-204): GUI only
    b := b.addAct "[Open in Web View]" (buttonStyle th) .openWeb
    b := b.add "  " {}
  b := b.addAct "[Open in Browser]" (buttonStyle th) .openBrowser
  out := out.push b
  out := out.push blank
  for (ch, i) in site.chapters.zipIdx do
    let ns := site.nodesOf ch.dir
    let (p, s, m) := UIBlueprintSite.counts ns
    let mut l : LLine := { indent := 2, action := some (.chapter i) }
    l := l.addAct "▸ " (arrowStyle th) (.chapter i)
    l := l.addAct (chapterHeading ch.title) { bold := true } (.chapter i)
    if !ns.isEmpty then
      l := l.add s!"  ({ns.size} node{if ns.size == 1 then "" else "s"}, " th.dim
      l := l.add "✓ " (statusStyle th .proved) |>.add s!"{p} " th.dim
      l := l.add "? " (statusStyle th .sorry) |>.add s!"{s} " th.dim
      l := l.add "○ " (statusStyle th .missing) |>.add s!"{m})" th.dim
    out := out.push l
  out := out.push blank
  out := out.push ({ indent := 0 : LLine }.add "Enter opens · ◀ Contents / Backspace returns · ← → fold · F5 rebuilds · Ctrl-F finds · Esc closes" th.dim)
  return out

/-- A chapter page. -/
def chapterPageLines (th : Theme) (site : UIBlueprintSite) (ci : Nat) (width : Nat) (collapsed : Array Nat) : Array LLine := Id.run do
  let mut out : Array LLine := #[]
  let mut back : LLine := { indent := 0, action := some .back }
  back := back.addAct "◀ Contents" (buttonStyle th) .back
  if let some ch := site.chapters[ci]? then
    back := back.add s!"   {chapterHeading ch.title}" th.dim
  out := out.push back
  out := out.push { indent := 0 }
  out := out ++ chapterLines th site ci width collapsed
  return out

/-- Cells of one wrapped row as merged segments (`cont` cells skipped). -/
def segsOfCells (cells : Array Cell) : Array (String × Style) := Id.run do
  let mut out : Array (String × Style) := #[]
  for c in cells do
    if c.cont then continue
    match out.back? with
    | some (s, st) => if st == c.style then out := out.pop.push (s.push c.ch, st) else out := out.push (String.singleton c.ch, c.style)
    | none => out := out.push (String.singleton c.ch, c.style)
  -- drop trailing blank segments
  while (out.back?.any fun (s, st) => st == {} && s.trimAsciiEnd.isEmpty) do out := out.pop
  return out

/-- Wrap the logical lines at `width` into rows; the action spans follow the wrapping, the
card rows get their first / last flags. -/
def wrapLines (ls : Array LLine) (width : Nat) : Array BpRow := Id.run do
  let width := max width 8
  let mut rows : Array BpRow := #[]
  for l in ls do
    let spans : Array (Nat × Nat × SpanRef) := l.spans.zipIdx.map fun ((a, b, _), k) =>
      (a, b, { goal := 0, part := default, line := 0, col := 0, kind := "bp", name? := some (toString k) })
    let line : Infoview.Line := { segs := l.segs, fill := l.fill, indent := l.indent, spans }
    let (cellRows, spanRows) := Infoview.wrapLineCellsSpans line width
    for (cells, sps) in cellRows.zip spanRows do
      let acts := sps.filterMap fun (c0, c1, r) => (r.name?.bind String.toNat?).bind fun k => (l.spans[k]?).map fun (_, _, a) => (c0, c1, a)
      let plain := (Infoview.rowStrings #[cells]).getD 0 ""
      let row : BpRow :=
        { segs := segsOfCells cells, fill := l.fill, action := l.action,
          box := l.box.map (fun id => (id, false, false)), plain, actions := acts }
      rows := rows.push row
  -- first / last flags per run of the same box id
  let n := rows.size
  for i in [0:n] do
    if let some (id, _, _) := rows[i]!.box then
      let first := i == 0 || (rows[i-1]!.box.map (·.1)) != some id
      let last := i + 1 ≥ n || (rows[i+1]!.box.map (·.1)) != some id
      rows := rows.set! i { rows[i]! with box := some (id, first, last) }
  return rows

end Blueprint

namespace BlueprintPage

open Blueprint

/-- Lay the page out at `width`. -/
def layout (p : BlueprintPage) (th : Theme) (width : Nat) : BlueprintPage :=
  let ls := match p.chapter? with
    | none => tocLines th p.site p.webView
    | some ci => chapterPageLines th p.site ci width p.collapsed
  { p with width, rows := wrapLines ls width }

/-- Flip fold `id` (the caller lays out again). -/
def toggle (p : BlueprintPage) (id : Nat) : BlueprintPage :=
  { p with collapsed := if p.collapsed.contains id then p.collapsed.filter (· != id) else p.collapsed.push id }

def isFolded (p : BlueprintPage) (id : Nat) : Bool := p.collapsed.contains id

/-- The tab's buffer: the rows' text (never empty). -/
def bufferLines (p : BlueprintPage) : Array String :=
  if p.rows.isEmpty then #[""] else p.rows.map (·.plain)

/-- Show chapter `ci` (its default folds). -/
def openChapter (p : BlueprintPage) (ci : Nat) : BlueprintPage :=
  { p with chapter? := some ci, collapsed := defaultCollapsed p.site ci }

/-- Back to the contents. -/
def toContents (p : BlueprintPage) : BlueprintPage := { p with chapter? := none, collapsed := #[] }

/-- The action under cell column `col` of row `i` (the segment's, else the row's). -/
def actionAt (p : BlueprintPage) (i : Nat) (col : Option Nat) : Option RowAction := do
  let r ← p.rows[i]?
  match col with
  | some c => match r.actions.find? fun (a, b, _) => a ≤ c && c < b with
    | some (_, _, a) => some a
    | none => r.action
  | none =>
    -- Enter on a row: the row's own action, else its first segment action
    r.action.orElse fun _ => (r.actions[0]?).map (·.2.2)

/-- A segment action under cell column `col` of row `i` (for the hand pointer). -/
def segmentActionAt (p : BlueprintPage) (i col : Nat) : Option RowAction :=
  (p.rows[i]?.bind fun r => r.actions.find? fun (a, b, _) => a ≤ col && col < b).map (·.2.2)

/-- The fold id a Left / Right key on row `i` acts on: the row's fold action, else the card
it belongs to. -/
def foldIdAt (p : BlueprintPage) (i : Nat) : Option Nat := do
  let r ← p.rows[i]?
  match r.action with
  | some (.fold id) => some id
  | _ => match r.actions.findSome? (fun (_, _, a) => match a with | .fold id => some id | _ => none) with
    | some id => some id
    | none => r.box.map (·.1)

/-- The first row of node `label`'s card on the current page. -/
def nodeRow? (p : BlueprintPage) (label : String) : Option Nat := do
  let ni ← p.site.nodeIdx? label
  p.rows.findIdx? fun r => r.actions.any fun (_, _, a) => a == .fold (cardId ni)

/-- The rows `[first, last]` of the card around row `i`. -/
def cardRange? (p : BlueprintPage) (i : Nat) : Option (Nat × Nat × Nat) := do
  let (id, _, _) ← (← p.rows[i]?).box
  let first := (List.range (i + 1)).reverse.find? fun j => (p.rows[j]!.box.map (·.1)) == some id && (p.rows[j]!.box.map (·.2.1)) == some true
  let last := (List.range (p.rows.size - i)).find? fun k => (p.rows[i + k]!.box.map (·.1)) == some id && (p.rows[i + k]!.box.map (·.2.2)) == some true
  return (id, first.getD i, i + last.getD 0)

/-- The chapter and node of an anchor (`#--informal-preview-<label>--statement`, or a label). -/
def nodeOfAnchor? (site : UIBlueprintSite) (anchor : String) : Option BpNode :=
  let a := if anchor.startsWith "#" then (anchor.drop 1).toString else anchor
  match site.nodes.find? (fun n => n.anchor == a) with
  | some n => some n
  | none => (labelOfHref? ("#" ++ a)).bind site.node? |>.orElse fun _ => site.node? a

end BlueprintPage

end Ideil.UI
