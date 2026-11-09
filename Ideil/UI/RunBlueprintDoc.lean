import Ideil.UI.RunNav
import Ideil.UI.RunSplit
import Ideil.UI.RunBlueprint
import Ideil.UI.RunWeb

/-!
# The blueprint reader tab: open, keys, mouse, jumps (round 4 B2)

`Blueprint: Open` (`RunBlueprint.openBlueprint`; the status item, the Blueprint menu, the
palette) reads the built site on a job (`AppJob.readBlueprint` → `AppMsg.blueprintRead`) and
`openBlueprintDoc` shows it in a read-only tab of kind `DocKind.blueprint page` (path
`<Blueprint>`, no engine, no git marks; one such tab, refreshed in place after a rebuild). The
page's rows are the tab's buffer, so Up/Down/PgDn/Home/End, the wheel, `Ln` and the find bar
(Ctrl-F) work as on any tab; `blueprintKick` lays the page out again when the text area's width
changes (resize, sidebar, split).

* Keys (`bpKey`): Esc closes the tab; Enter runs the action of the cursor row (fold a card,
  open a chapter, `◀ Contents`, a button, the first link of the row); Left folds the card / proof
  at the cursor (a second Left goes to the card's first row), Right unfolds; Backspace returns
  to the contents; F5 rebuilds (`Cmd.blueprint .build`) and re-reads the site when the build
  lands (`pendingOpen.tab`).
* Mouse (`bpMouse`): a left press puts the cursor on the row and runs the action of the segment
  under it (`Lean:` names, `uses:` labels, `▸`/`▾` arrows, `[Rebuild]`, chapter rows), else the
  row's own; the wheel and the right button stay the editor's. `bpPointer?` gives the GUI a hand
  over every action segment.
* Jumps: `gotoLean d` opens the declaration at its manifest location (`gotoLocation`, no engine
  needed), or asks `AppJob.findDecl root name` (`Project.Search.findDecl`) → `AppMsg.declFound`;
  `gotoLabel` scrolls to the node's card, switching chapter when needed; `RunWeb.jumpHook`'s job
  (an anchor from the web window) is `jumpFromUrl`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunBlueprintDoc

/-- The pseudo path of the reader tab. -/
def docPath : System.FilePath := "<Blueprint>"

def displayName : String := "Blueprint"

/-- The editor area of the tab: gutter and text. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- The page row on screen row `row`. -/
def rowAt (s : State) (l : Layout) (row : Nat) : Option Nat :=
  if row < l.text.y || row ≥ l.text.y + l.text.h then none else
  let i := s.scrollLine + (row - l.text.y)
  if i < s.buf.lineCount then some i else none

/-- GUI: a rounded outline around each node card visible in the active reader tab. -/
def decos (s : State) (l : Layout) : Array Deco := Id.run do
  let some page := s.cur.kind.blueprint? | return #[]
  if !s.isGui || l.tooSmall || l.text.h == 0 || l.text.w == 0 then return #[]
  let th := s.theme
  let mut out : Array Deco := #[]
  let mut run : Option (Nat × Nat × Nat) := none  -- (box id, first screen row, rows)
  let flush (out : Array Deco) (run : Option (Nat × Nat × Nat)) : Array Deco :=
    match run with
    | some (_, y, h) => out.push (.box l.text.x y l.text.w h th.borderLine th.radiusPx .all)
    | none => out
  for r in [0:l.text.h] do
    let id? := (page.rows[s.scrollLine + r]?).bind fun row => row.box.map (·.1)
    match id?, run with
    | some id, some (rid, y, h) =>
      if id == rid then run := some (rid, y, h + 1)
      else out := flush out run; run := some (id, l.text.y + r, 1)
    | some id, none => run := some (id, l.text.y + r, 1)
    | none, some _ => out := flush out run; run := none
    | none, none => pure ()
  return flush out run

end RunBlueprintDoc

namespace State

/-- The workspace root the blueprint belongs to: the open folder, else three levels above the
output directory (`<root>/_out/site/html-multi`). -/
def bpRoot (s : State) : System.FilePath :=
  if !s.tree.root.toString.isEmpty then s.tree.root else
  let out : System.FilePath := s.blueprint.outDir
  ((out.parent.bind (·.parent)).bind (·.parent)).getD out

/-- The reader tab of the focused group. -/
def blueprintDocIdx? (s : State) : Option Nat := s.docs.findIdx? (·.kind.isBlueprint)

/-- Replace the active reader tab's page: its rows become the buffer (cursor and scroll clamped),
and `blueprint.page?` keeps a copy. -/
def setBpPage (s : State) (p : BlueprintPage) : State :=
  let s := s.modifyDoc fun d =>
    let buf := Buffer.ofLines p.bufferLines
    { d with kind := .blueprint p, buf := buf.setCursor ⟨min d.buf.cur.line (buf.lineCount - 1), 0⟩,
             scrollLine := min d.scrollLine (buf.lineCount - 1), scrollCol := 0, anchor := none }
  { s with blueprint := { s.blueprint with page? := some p } }

/-- Lay `p` out for the text area and install it. -/
def bpRelayout (s : State) (p : BlueprintPage) : State :=
  -- F-2 (QA7-204): the terminal has no web window: no `[Open in Web View]` button
  setBpPage s ({ p with webView := s.isGui }.layout s.theme (max (layout s).text.w 8))

/-- Show `site` in the reader tab: a new tab, or the existing one refreshed (its chapter and
folds kept when it is the same site). -/
def openBlueprintDoc (s : State) (site : UIBlueprintSite) : State × Array Cmd :=
  let (s, c0) := s.toGroupWith (·.kind.isBlueprint)  -- round 4 C4: the tab may be in the other group
  let plural (n : Nat) (w : String) := s!"{n} {w}{if n == 1 then "" else "s"}"
  let msg := s!"Blueprint: {site.title} ({plural site.chapters.size "chapter"}, {plural site.nodes.size "node"}; Esc closes)"
  match s.blueprintDocIdx? with
  | some i =>
    let (s, c) := s.switchTab i
    let old := (s.cur.kind.blueprint?).getD { site }
    let keep := old.site.title == site.title && (old.chapter?.all (· < site.chapters.size))
    let page : BlueprintPage := if keep then { old with site } else { site }
    ({ s.bpRelayout page with focus := .editor, message := msg }, c0 ++ c)
  | none =>
    let doc : EditorDoc :=
      { doc := { path := RunBlueprintDoc.docPath, displayName := RunBlueprintDoc.displayName, existed := true },
        readOnly := true, kind := .blueprint { site }, gitHunks := some #[], lang := .text }
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    let s := { s with docs := s.docs.push doc, active := s.docs.size, focus := .editor, message := msg }
    (s.bpRelayout { site }, c0 ++ #[.docSwitched])

/-- `AppMsg.blueprintRead`. -/
def blueprintReadMsg (s : State) : Except String UIBlueprintSite → State × Array Cmd
  | .error e => ({ s with message := s!"Blueprint: {e}" }, #[])
  | .ok site => s.openBlueprintDoc site

/-- An absolute path of the project (the manifest may write relative ones). -/
def bpAbs (s : State) (p : String) : System.FilePath :=
  let fp : System.FilePath := p
  if fp.isAbsolute then fp else s.bpRoot / fp

/-- Go to declaration `d`: its manifest location, else search the project for it. -/
def bpGotoLean (s : State) (d : BpDecl) : State × Array Cmd :=
  match d.path?, d.line? with
  | some p, some ln => s.gotoLocation { path := s.bpAbs p, selection := (⟨ln, 0⟩, ⟨ln, 0⟩) }
  | some p, none => ({ s.pushNav with focus := .editor, message := s!"{d.name}: {p}" }, #[.openFile (s.bpAbs p)])
  | none, _ => ({ s with message := s!"Looking for {d.name} in the project…" }, #[.io (.findDecl s.bpRoot d.name)])

/-- `AppMsg.declFound`. -/
def declFoundMsg (s : State) (name : String) (loc? : Option (System.FilePath × Nat)) : State × Array Cmd :=
  match loc? with
  | some (p, ln) => s.gotoLocation { path := p, selection := (⟨ln, 0⟩, ⟨ln, 0⟩) }
  | none => ({ s with message := s!"{name} was not found in the project's .lean files (Mathlib? use Go to Definition from a use)" }, #[])

/-- Put the cursor on row `r` of the reader and scroll it to the top. -/
def bpGoRow (s : State) (r : Nat) : State :=
  let r := min r (s.buf.lineCount - 1)
  ((s.setBuf (s.buf.setCursor ⟨r, 0⟩)).setScroll r 0).ensureVisible

/-- Go to node `label`: its card on this chapter page, else its chapter first. -/
def bpGotoLabel (s : State) (label : String) : State × Array Cmd :=
  match s.cur.kind.blueprint? with
  | none => (s, #[])
  | some page =>
  match page.site.node? label with
  | none => ({ s with message := s!"No blueprint node labelled {label}" }, #[])
  | some n =>
    match page.site.chapterOf? n with
    | none => ({ s with message := s!"{label}: not on any chapter page" }, #[])
    | some ci =>
      let s := if page.chapter? == some ci then s else s.bpRelayout (page.openChapter ci)
      let page := (s.cur.kind.blueprint?).getD page
      -- a folded card still has its heading row
      match page.nodeRow? label with
      | some r => ({ s.bpGoRow r with message := s!"{n.title} ({label})" }, #[])
      | none => ({ s with message := s!"{label} is not shown on this page" }, #[])

/-- Run a row action. -/
def bpRunAction (s : State) (a : RowAction) : State × Array Cmd :=
  match s.cur.kind.blueprint? with
  | none => (s, #[])
  | some page =>
  match a with
  | .fold id =>
    let s := s.bpRelayout (page.toggle id)
    (s.ensureVisible, #[])
  | .chapter i => ((s.bpRelayout (page.openChapter i)).bpGoRow 0, #[])
  | .back => ((s.bpRelayout page.toContents).bpGoRow 0, #[])
  | .gotoLabel l => s.bpGotoLabel l
  | .gotoLean d => s.bpGotoLean d
  | .url href => ({ s with message := s!"Opening {href}" }, #[.openUrl href])
  | .rebuild =>
    let (s, cs) := RunBlueprint.startBuild s
    ({ s with blueprint := { s.blueprint with pendingOpen := some { (s.blueprint.pendingOpen.getD {}) with tab := true } } }, cs)
  | .openWeb => RunBlueprint.openServed s true
  | .openBrowser => RunBlueprint.openServed s false

/-- Enter (`col? = none`) or a press at cell column `col?` on page row `row`. -/
def bpActivate (s : State) (row : Nat) (col? : Option Nat) : State × Array Cmd :=
  match s.cur.kind.blueprint? with
  | none => (s, #[])
  | some page =>
    match page.actionAt row col? with
    | some a => s.bpRunAction a
    | none => (s, #[])

/-- Left / Right on row `row`: fold / unfold the card or proof there. -/
def bpFold (s : State) (row : Nat) (fold : Bool) : State × Array Cmd :=
  match s.cur.kind.blueprint? with
  | none => (s, #[])
  | some page =>
  match page.foldIdAt row with
  | none => (s, #[])
  | some id =>
    if fold then
      if page.isFolded id then
        -- already folded: go to the card's first row (its heading)
        match page.cardRange? row with
        | some (_, first, _) => (s.setBuf (s.buf.setCursor ⟨first, 0⟩) |>.ensureVisible, #[])
        | none => (s, #[])
      else
        -- fold and land on the heading row of what was folded
        let first := (page.cardRange? row).map (·.2.1)
        let s := s.bpRelayout (page.toggle id)
        let s := match first with
          | some f => s.setBuf (s.buf.setCursor ⟨min f (s.buf.lineCount - 1), 0⟩)
          | none => s
        (s.ensureVisible, #[])
    else if page.isFolded id then (s.bpRelayout (page.toggle id) |>.ensureVisible, #[])
    else (s, #[])

/-- Keys on the reader tab (see the module doc). -/
def bpKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || !s.cur.kind.isBlueprint || s.overlay.isSome || s.mode != .normal then none else
  if m.ctrl || m.alt then none else
  match k with
  | .esc => some (s.closeTabNow s.active)
  | .enter =>
    -- the segment under the cursor column (the find bar puts the cursor on a match), else the row
    let col := Ideil.Term.prefixWidth (s.buf.getLine s.buf.cur.line) s.buf.cur.col
    some (s.bpActivate s.buf.cur.line (some col))
  | .left => some (s.bpFold s.buf.cur.line true)
  | .right => some (s.bpFold s.buf.cur.line false)
  | .backspace =>
    match s.cur.kind.blueprint? with
    | some page => if page.chapter?.isSome then some (s.bpRunAction .back) else some (s, #[])
    | none => none
  | .fn 5 => some (s.bpRunAction .rebuild)
  | _ => none

/-- The mouse on the reader tab (see the module doc). -/
def bpMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if !s.cur.kind.isBlueprint || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  if !(RunBlueprintDoc.area l).contains m.col m.row then none else
  match m.kind with
  | .press =>
    if m.button != .left then none else
    let s := { s with focus := .editor }
    match RunBlueprintDoc.rowAt s l m.row with
    | none => some (s, #[])
    | some i =>
      let s := s.setBuf (s.buf.setCursor ⟨i, 0⟩)
      let col? := if m.col ≥ l.text.x then some (m.col - l.text.x) else none
      some (s.bpActivate i col?)
  | .drag | .release => some (s, #[])
  | _ => none

/-- The pointer over the reader: `some true` (a hand) over an action segment, `some false`
elsewhere in its area, `none` outside or on another tab. -/
def bpPointer? (s : State) (col row : Nat) : Option Bool :=
  if !s.cur.kind.isBlueprint || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  if !(RunBlueprintDoc.area l).contains col row then none else
  match s.cur.kind.blueprint?, RunBlueprintDoc.rowAt s l row with
  | some page, some i =>
    if col < l.text.x then some false else
    some ((page.segmentActionAt i (col - l.text.x)).isSome ||
      -- rows that act as a whole (chapters, `◀ Contents`)
      (page.rows[i]?.any fun r => match r.action with | some (.chapter _) | some .back => true | _ => false))
  | _, _ => some false

/-- Update hook: the active reader tab follows the text area's width (both groups). -/
def blueprintKickGroup (s : State) : State :=
  match s.cur.kind.blueprint? with
  | some page =>
    let w := max (layout s).text.w 8
    if page.width != w then s.bpRelayout page else s
  | none => s

def blueprintKick (s : State) : State :=
  let s := s.blueprintKickGroup
  if s.isSplit then s.swapped.blueprintKickGroup.swapped else s

/-- A web-window `jump` URL (`…/#--informal-preview-<label>--statement`, `lean:Name`): the node's
first Lean declaration, or the declaration named. -/
def jumpFromUrl (s : State) (url : String) : Option (State × Array Cmd) :=
  let lower := url.toLower
  if lower.startsWith "lean:" || lower.startsWith "ideil:" then
    let name := ((url.splitOn ":").drop 1 |> ":".intercalate).trimAscii.toString
    let name := if name.startsWith "//" then (name.drop 2).toString else name
    if name.isEmpty then none else some (s.bpGotoLean { name })
  else
    let site? := (s.cur.kind.blueprint?.map (·.site)).orElse fun _ => s.blueprint.page?.map (·.site)
    match site? with
    | none => none
    | some site =>
    let frag := match url.splitOn "#" with | _ :: f :: _ => f | _ => ""
    let n? := if frag.isEmpty then none else BlueprintPage.nodeOfAnchor? site frag
    match n? with
    | none => none
    | some n =>
      match n.decls[0]? with
      | some d => some (s.bpGotoLean d)
      | none => some ({ s with message := s!"{n.title} ({n.label}) has no Lean declaration yet" }, #[])

/-- `AppMsg.webEvent` with B2's jump: a `jump` (the web window's `Lean` button, a `lean:` /
`ideil:` link) goes to the declaration (`jumpFromUrl`); everything else is `webMsg`. (`RunWeb`
cannot import the reader, so the dispatch is here, hooked in `Update.updateCore`.) -/
def webMsgB2 (s : State) (kind url : String) : State × Array Cmd :=
  if kind == "jump" || ((kind == "nav" || kind == "done") && RunWeb.isLeanUrl url) then
    (s.jumpFromUrl url).getD ({ s with message := s!"Jump to Lean: {url} (no blueprint node or declaration matches)" }, #[])
  else s.webMsg kind url

end State

end Ideil.UI
