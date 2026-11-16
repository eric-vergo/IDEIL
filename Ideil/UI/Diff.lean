/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Edit.Diff
import Ideil.UI.DeclStatus
import Ideil.UI.Image
import Ideil.Core.Text
import Ideil.Core.Url  -- a web page's fragment
import Ideil.UI.WebPolicy  -- what a page may make IDEiL do
import Ideil.Core.Url
import Ideil.UI.WebPolicy

/-!
# Tab kinds, diff documents and the Comparator audit: pure data

* `DocKind` is what a tab shows: text, a diff, the theme editor, the Welcome page, an image, a
  Markdown preview or a web page (`WebTab`, with the native views' last state `WebSync`).
* `DiffData` is what a side-by-side diff tab shows (`DocKind.diff` on `EditorDoc.kind`); its
  buffer holds the right-hand line of each row (`DiffData.bufferLines`), so scrolling, the
  cursor, `Ln N` and the movement keys work as in a text tab.
* `Comparator.compare` checks a Solution's `UIAuditDecl`s against the Challenge's: every
  Challenge declaration must be in the Solution under the same name with the same type, no
  Solution declaration may use `sorry`, and none may use an axiom beyond `propext`,
  `Classical.choice` and `Quot.sound`. The report is a verdict row plus one row per
  declaration (`PanelTab.audit`). `ComparatorRun` and `AuditCacheEntry` hold an audit in
  progress and the answers it collected.

## References

* `docs/decisions/WP3-U7-diff-audit.md`: diff tabs and the audit.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Edit

/-- A side-by-side diff: the left and right texts (lines) and their alignment. -/
structure DiffData where
  /-- The left side's title. -/
  leftTitle : String
  /-- The right side's title. -/
  rightTitle : String
  /-- The left text's lines. -/
  left : Array String
  /-- The right text's lines. -/
  right : Array String
  /-- The aligned rows (each names a left and / or a right line). -/
  rows : Array DiffRow
  /-- The middle was too large for the LCS and is aligned line by line. -/
  truncated : Bool := false
deriving BEq, Inhabited

/-- A web tab (`DocKind.web`; `Ideil/UI/RunWebTab.lean`). `State.webTabs` holds the live copy:
the doc's is refreshed on every change. -/
structure WebTab where
  /-- The id of its native view. -/
  id : Nat
  /-- The page shown (followed on the view's `done` event). -/
  url : String
  /-- The page's title. -/
  title : String := ""
  /-- The page lives in its own window. -/
  detached : Bool := false
  /-- Bumped, with the new `url`, by every load the reducer asks for (the shell then calls
  `webViewLoad`). -/
  loadSeq : Nat := 0
  /-- The last load of `url` failed (the view shows an error page; ⟳ loads `url`
  again instead of reloading that page). -/
  failed : Bool := false
  /-- The page has back history (the native view's `hist` event); the toolbar dims ◀ without
  it. -/
  canBack : Bool := false
  /-- The page has forward history; the toolbar dims ▶ without it. -/
  canForward : Bool := false
  /-- The Lean declarations of page `declsPage`: each blueprint node's `id` with its
  `data-lean-decls` names, in page order. The toolbar's `Lean` jumps to them; it is dimmed on a
  page without any. -/
  decls : Array (String × Array String) := #[]
  /-- The page `decls` describes (a URL without its fragment; empty: not known yet). -/
  declsPage : String := ""
  /-- `Lean` was pressed before `decls` were known: the answer acts. -/
  declsWanted : Bool := false
  /-- The base of the IDEiL site (manual, blueprint) the tab was opened on (`""`: none); its pages
  show their path in the site (`WebLocation.shown`). -/
  site : String := ""
  /-- The page's presses and the jumps and external opens they allowed (`WebGate`). -/
  gate : WebGate := {}
  /-- The page a navigation of the tab's own is going to (the view's `nav` event for another page
  than `url`), until the load ends (`done`, `fail`; `""`: none). A link of the page acts only when
  both pages may send it (`WebSource.allows`). -/
  navTo : String := ""
  /-- A load the reducer asked for (opening the tab, `loadSeq`) has not finished yet: a redirect
  of it to another origin is followed in the tab (`State.webTabMsg`'s `open`). -/
  loading : Bool := true
deriving Repr, BEq, Inhabited

namespace WebTab

/-- A URL without its fragment. -/
def pageOf (url : String) : String := (url.splitOn "#").headD url

/-- A URL's fragment, percent-decoded (`""`: none). -/
def fragOf (url : String) : String :=
  match url.splitOn "#" with
  | _ :: f :: _ => (Ideil.Core.Url.percentDecode f).getD f
  | _ => ""

/-- The declarations the toolbar's `Lean` jumps to (`decls` known for this page): the
node the URL's fragment names, else every node's, in page order, each once. A dependency graph's
node views (ids `node=<label>`) count only when the fragment names one: without a view open the
graph page documents none. -/
def leanTargets (w : WebTab) : Array String :=
  if w.declsPage != pageOf w.url then #[] else
  let frag := fragOf w.url
  match w.decls.find? fun (i, _) => !frag.isEmpty && i == frag with
  | some (_, ns) => ns
  | none =>
    (w.decls.filter fun (i, _) => !i.startsWith "node=").foldl (fun acc (_, ns) =>
      ns.foldl (fun a n => if a.contains n then a else a.push n) acc) #[]

/-- Whether `Lean` is off: the page is known to document no declaration. -/
def leanOff (w : WebTab) : Bool := w.declsPage == pageOf w.url && w.leanTargets.isEmpty

end WebTab

/-- What the GUI shell last told the native web views (`IdeilGui.WebSync`). -/
structure WebSync where
  /-- Live tabs: (id, detached, loadSeq). -/
  live : Array (Nat × Bool × Nat) := #[]
  /-- Shown this frame: id and rect in window points. -/
  shown : Array (Nat × Nat × Nat × Nat × Nat) := #[]
  /-- The holes each docked view's mask has (overlay boxes in window points, flattened): the
  shown views', and the last ones a hidden view was given. -/
  holes : Array (Nat × Array Nat) := #[]
  /-- A modal overlay (menu, quick pick, dialog) was open. -/
  modal : Bool := false
  /-- The window size (points) `shown` was laid out for: after a change every view is shown
  again (AppKit resizes the docked views with the window meanwhile). -/
  win : Nat × Nat := (0, 0)
deriving Repr, BEq, Inhabited

/-- What a tab shows. -/
inductive DocKind where
  /-- A text file (every file that is not one of the kinds below). -/
  | text
  /-- A side-by-side diff (read-only). -/
  | diff (d : DiffData)
  /-- The Color Theme editor. -/
  | themeEditor
  /-- The Welcome tab (`Ideil/UI/Welcome.lean`). -/
  | welcome
  /-- An image (read-only; `Ideil.UI.RunImage`). -/
  | image (info : ImageInfo)
  /-- The Markdown preview of `src` (read-only; `Ideil.UI.RunMarkdown`). -/
  | markdown (src : System.FilePath)
  /-- A web page (read-only; `Ideil.UI.RunWebTab`, the native view in the GUI). -/
  | web (w : WebTab)
  /-- The Library page (`Ideil/UI/Library.lean`). -/
  | library
deriving BEq, Inhabited

namespace DiffData

/-- Diff `left` against `right`. -/
def make (leftTitle rightTitle : String) (left right : Array String) (cap : Nat := 4_000_000) :
    DiffData :=
  let r := Diff.diffWith left right cap
  { leftTitle, rightTitle, left, right, rows := r.rows, truncated := r.truncated }

/-- The diff tab's buffer: the right-hand line of each row (`""` where the right has none). -/
def bufferLines (d : DiffData) : Array String :=
  let ls := d.rows.map fun r => match r.right with | some j => d.right.getD j "" | none => ""
  if ls.isEmpty then #[""] else ls

/-- Rows that differ. -/
def changedRows (d : DiffData) : Nat := (d.rows.filter (·.kind != .equal)).size

/-- The first row of every run of differing rows (a "change"). -/
def changeStarts (d : DiffData) : Array Nat := Id.run do
  let mut out := #[]
  for i in [0:d.rows.size] do
    if d.rows[i]!.kind != .equal && (i == 0 || d.rows[i - 1]!.kind == .equal) then out := out.push i
  return out

/-- The change F8 (`fwd`) / Shift-F8 goes to from row `cur`, wrapping:
`(index, row)`; `none` without changes. -/
def changeFrom? (d : DiffData) (cur : Nat) (fwd : Bool) : Option (Nat × Nat) :=
  let cs := d.changeStarts
  if cs.isEmpty then none else
  let i := if fwd then (cs.findIdx? (· > cur)).getD 0
    else ((cs.zipIdx.filter (·.1 < cur)).back?.map (·.2)).getD (cs.size - 1)
  some (i, cs[i]!)

end DiffData

/-- Whether the tab is a diff. -/
def DocKind.isDiff : DocKind → Bool
  | .diff _ => true
  | _ => false

/-- The image tab's header info. -/
def DocKind.image? : DocKind → Option ImageInfo
  | .image i => some i
  | _ => none

/-- Whether the tab is an image. -/
def DocKind.isImage (k : DocKind) : Bool := k.image?.isSome

/-- The web tab's data. -/
def DocKind.web? : DocKind → Option WebTab
  | .web w => some w
  | _ => none

/-- Whether the tab is a web page. -/
def DocKind.isWeb (k : DocKind) : Bool := k.web?.isSome

/-- The diff tab's data. -/
def DocKind.diff? : DocKind → Option DiffData
  | .diff d => some d
  | _ => none

/-! ### Comparator audit -/

/-- A row of the Audit tab; Enter jumps to `pos` in `path` (the Solution). -/
structure AuditRow where
  /-- The row's text. -/
  text : String
  /-- The row passes (`✓`). -/
  ok : Bool
  /-- The file Enter jumps to (`""`: none). -/
  path : System.FilePath := ""
  /-- Where Enter jumps to in `path` (`none`: no jump). -/
  pos : Option Pos := none
deriving Repr, BEq, Inhabited

namespace Comparator

/-- The axioms a Solution may use. -/
def stdAxioms : Array String := #["propext", "Classical.choice", "Quot.sound"]

/-- The name a declaration is matched by: an auto-generated instance name carries the file's
URI after `_external:`, which differs between the two files, so it is cut there. -/
def key (n : String) : String :=
  let n := if n.startsWith "«" then (n.drop 1).toString else n
  ((n.splitOn "_external:").headD n)

/-- The axioms of `d` beyond the standard three (and beyond `sorryAx`, reported as a sorry). -/
def extraAxioms (d : UIAuditDecl) : Array String :=
  d.axioms.filter fun a => !stdAxioms.contains a && a != "sorryAx"

/-- The main theorem of the Challenge: its last `theorem`, else its last declaration. -/
def mainOf (chal : Array UIAuditDecl) : Option UIAuditDecl :=
  (chal.filter (·.kind == "theorem")).back?.orElse fun _ => chal.back?

/-- An audit's result. -/
structure Report where
  /-- Every declaration of the Challenge is in the Solution under the same name with the same
  printed type, without `sorry` and without an axiom beyond the standard three. Printed types
  can be equal for different terms: the audit is a drafting aid, not `lake comparator`. -/
  ok : Bool
  /-- The verdict line (`✓ Printed statements match: …` / `✗ Solution differs: …`): it says
  what was compared. -/
  verdict : String
  /-- The verdict row first, then one row per declaration. -/
  rows : Array AuditRow
deriving Repr, Inhabited

/-- Compare the Solution's declarations `sol` (in `solPath`) with the Challenge's `chal`. -/
def compare (chal sol : Array UIAuditDecl) (solPath : System.FilePath := "") : Report := Id.run do
  let chalKeys := chal.map (key ·.name)
  let nameW := min 40 ((chal ++ sol).foldl (fun m d => max m d.name.length) 4)
  let kindW := (chal ++ sol).foldl (fun m d => max m d.kind.length) 4
  let row (d : UIAuditDecl) (at? : Option UIAuditDecl) (ok : Bool) (why : String) : AuditRow :=
    let line := (at?.map fun a => toString (a.line + 1)).getD "-"
    let mark := if ok then "✓" else "✗"
    { text := s!"{Ideil.Core.Text.padRight d.name nameW}  \
        {Ideil.Core.Text.padRight d.kind kindW}  {Ideil.Core.Text.padRight line 4}  \
        {mark}{if why.isEmpty then "" else " " ++ why}"
      ok, path := solPath, pos := at?.map fun a => (⟨a.line, 0⟩ : Pos) }
  let mut rows : Array AuditRow := #[]
  let mut missing : Array String := #[]
  let mut mismatched : Array String := #[]
  let mut sorries : Array String := #[]
  let mut extra : Array String := #[]
  let mut used : Array String := #[]
  for c in chal do
    match sol.find? (key ·.name == key c.name) with
    | none =>
      -- a Solution declaration with the same type that the Challenge does not name: renamed?
      let ren := sol.find? fun d => d.typeText == c.typeText && d.kind == c.kind &&
        !chalKeys.contains (key d.name) && !used.contains d.name
      match ren with
      | some d =>
        used := used.push d.name
        missing := missing.push s!"{c.name} (renamed to {d.name}?)"
        rows := rows.push (row c (some d) false s!"missing (renamed to {d.name}?)")
      | none =>
        missing := missing.push c.name
        rows := rows.push (row c none false "missing in Solution")
    | some d =>
      used := used.push d.name
      let ax := extraAxioms d
      if d.typeText != c.typeText then
        mismatched := mismatched.push c.name
        rows := rows.push (row c (some d) false s!"type differs: {d.typeText}")
      else if d.hasSorry then
        sorries := sorries.push c.name
        rows := rows.push (row c (some d) false "uses sorry")
      else if !ax.isEmpty then
        extra := extra.push s!"{", ".intercalate ax.toList} (in {c.name})"
        rows := rows.push (row c (some d) false s!"extra axioms: {", ".intercalate ax.toList}")
      else rows := rows.push (row c (some d) true "")
  -- the Solution's own helpers: no sorry, no extra axioms
  let mut newAxioms : Array String := #[]
  for d in sol do
    if used.contains d.name then continue
    let ax := extraAxioms d
    -- an axiom the Solution declares is not a helper, and is reported once, where
    -- it is used (below: only an unused one gets its own entry)
    if d.kind == "axiom" then
      newAxioms := newAxioms.push d.name
      rows := rows.push (row d (some d) false "axiom (not in Challenge)")
      continue
    if d.hasSorry then
      sorries := sorries.push d.name
      rows := rows.push (row d (some d) false "helper uses sorry")
    else if !ax.isEmpty then
      extra := extra.push s!"{", ".intercalate ax.toList} (in {d.name})"
      rows := rows.push
        (row d (some d) false s!"helper, extra axioms: {", ".intercalate ax.toList}")
    else rows := rows.push (row d (some d) true "helper")
  let usedAx :=
    (chal ++ sol).foldl (fun acc d => if d.kind == "axiom" then acc else acc ++ d.axioms) #[]
  for a in newAxioms do
    unless usedAx.contains a do extra := extra.push s!"{a} (declared, unused)"
  let main? := mainOf chal
  let mainSol? := main?.bind fun m => sol.find? (key ·.name == key m.name)
  let ok := missing.isEmpty && mismatched.isEmpty && sorries.isEmpty && extra.isEmpty
  let verdict := if ok then
      let axs := match mainSol? with
        | some m => if m.axioms.isEmpty then "none" else ", ".intercalate m.axioms.toList
        | none => "none"
      let mainName := (main?.map (·.name)).getD "-"
      s!"✓ Printed statements match: {chal.size} declarations, 0 sorry, axioms of {mainName}: \
        {axs}"
    else
      let parts :=
        (if missing.isEmpty then #[] else #[s!"missing: {", ".intercalate missing.toList}"]) ++
        (if mismatched.isEmpty then #[] else
          #[s!"type mismatch: {", ".intercalate mismatched.toList}"]) ++
        (if sorries.isEmpty then #[] else
          #[s!"{sorries.size} sorry ({", ".intercalate sorries.toList})"]) ++
        (if extra.isEmpty then #[] else #[s!"extra axioms: {"; ".intercalate extra.toList}"])
      s!"✗ Solution differs: {"; ".intercalate parts.toList}"
  let vrow : AuditRow := { text := verdict, ok, path := solPath,
                           pos := mainSol?.map fun m => (⟨m.line, 0⟩ : Pos) }
  return { ok, verdict, rows := #[vrow] ++ rows }

end Comparator

end Ideil.UI

namespace Ideil.UI

/-- A Comparator audit collecting the two files' declarations (`State.comparator?`). -/
structure ComparatorRun where
  /-- The Challenge file. -/
  challenge : System.FilePath
  /-- The Solution file. -/
  solution : System.FilePath
  /-- The tab that was active when the audit started (absolute path). -/
  returnTo : System.FilePath
  /-- The `NavKind.audit` request in flight: the file it is for and its id. -/
  req? : Option (System.FilePath × Nat) := none
  /-- The files that were not open were asked for (`Cmd.openFile`). -/
  openAsked : Bool := false
  /-- No engine can list declarations: open the diff only, with this message. -/
  diffOnly? : Option String := none
  /-- The file the audit is waiting for and `nowMs` when the wait began (tab
  switch or first ask); waiting for an idle engine and an answer is capped at `waitCapMs`. -/
  waitFrom? : Option (System.FilePath × Nat) := none
  /-- The pair files this audit opened (`Cmd.openFile`), each asked for once. -/
  openedFor : Array System.FilePath := #[]
deriving Repr, BEq, Inhabited

/-- An audit answer kept per file and text version (`hash` of the buffer lines). -/
structure AuditCacheEntry where
  /-- The file. -/
  path : System.FilePath
  /-- The `hash` of the buffer lines the answer is for. -/
  version : UInt64
  /-- The file's declarations. -/
  decls : Array UIAuditDecl
  /-- The engine answered with the file fully elaborated (`false`: nothing came
  within the wait cap; such an entry only finishes the audit that made it). -/
  ready : Bool := true
  /-- The file's error diagnostics when the answer came. -/
  errors : Nat := 0
deriving Repr, BEq, Inhabited

namespace Comparator

/-- How long the audit waits per file for an idle engine and an answer. -/
def waitCapMs : Nat := 60000

/-- Why the two answers cannot give a verdict (`none`: compare them). A ✓
needs a non-empty Challenge and a Solution, both elaborated without errors. -/
def incomplete? (chal sol : AuditCacheEntry) : Option String :=
  if !chal.ready then some "engine answered nothing for Challenge.lean (still elaborating?)"
  else if chal.decls.isEmpty then some "Challenge.lean has no declarations"
  else if chal.errors > 0 then some s!"Challenge.lean has errors: {chal.errors}"
  else if !sol.ready then some "engine answered nothing for Solution.lean (still elaborating?)"
  else if sol.errors > 0 then some s!"Solution.lean has errors: {sol.errors}"
  else none

/-- The verdict of an audit that could not compare. -/
def incompleteVerdict (why : String) : String := s!"✗ Audit incomplete: {why}"

end Comparator

end Ideil.UI
