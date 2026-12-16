/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.UI.SearchHit
import Ideil.UI.Find
import Ideil.UI.FileTree
import Ideil.Lang.LeanDecl

/-!
# Search and replace in the whole project: the pure side

The job searches editor snapshots and disk files. Each match identifies the tabs that hold
the same version. The preview has at most `Search.cap` hits. The report counts later matches
and records gaps in coverage and conflicts between versions.

The match is the match of the find bar (`Find.search` on a `SearchQuery`). It is literal or a
regular expression, single line, smart case, and whole word on request. The Search tab of the panel
lists the hits as `relPath:line:col  text`. The reducer side is `Ideil/UI/RunSearch.lean`.

The module also finds where a file declares a name (`Search.declLine?`), for the `lean:decl` jumps
of the blueprint and `Project.Search.findDecl`.

## References

* `docs/design/search-and-symbols.md`: search in the whole project.
-/

namespace Ideil.UI

open Ideil.Core

/-- Where the Find and Replace in Files prompts are (`RunSearch`). The next accepted prompt text is
the query, the replacement or the confirmation. `thenReplace` means that Replace in Files asked for
the query. -/
inductive SearchPhase where
  /-- No prompt of the search is open. -/
  | idle
  /-- The prompt asks for the query. With `thenReplace`, the replacement is asked next. -/
  | askQuery (thenReplace : Bool)
  /-- The prompt asks for the replacement. -/
  | askReplacement
  /-- The replace waits for its confirmation. -/
  | confirm
deriving Repr, BEq, Inhabited

/-- The exact search inputs and rows for which the replacement dialog asks permission. -/
structure ReplaceRequest where
  /-- Unique for each dialog, including repeated requests on one search. -/
  token : Nat
  /-- Search generation at the time of the question. -/
  generation : Nat
  /-- Workspace directory. -/
  root : System.FilePath
  /-- Query and matching options. -/
  query : SearchQuery
  /-- Replacement text. -/
  replacement : String
  /-- Tab identities and generations. -/
  tabs : Array SearchTab
  /-- The report used for the question. -/
  summary : SearchSummary
  /-- The rows that determine the edits. -/
  hits : Array SearchHit
  deriving Repr, BEq, Inhabited

/-- The search of the project: the last query and replacement, its hits and the job in flight. Also
the phase of the prompts and the options of the Search tab. -/
structure SearchState where
  /-- The last query. -/
  query : String := ""
  /-- The last replacement text. -/
  replacement : String := ""
  /-- Sorted by path, then by position, and at most `Search.cap`. When the search runs, these are
  the rows received so far, or the visible preview during a refresh. -/
  hits : Array SearchHit := #[]
  /-- The text snapshots of both editor groups in physical order. -/
  buffers : Array SearchBuffer := #[]
  /-- Details to display after the preview. -/
  notices : Array String := #[]
  /-- The report of the finished job. -/
  summary? : Option SearchSummary := none
  /-- True when the preview cannot show all matches. -/
  truncated : Bool := false
  /-- Paths to mask for callers of the disk-only batch helper `Search.addBatch`. -/
  openPaths : Array System.FilePath := #[]
  /-- Buffer hits for `Search.addBatch`. The workspace job sends merged rows directly. -/
  pendingOpen : Array SearchHit := #[]
  /-- The files searched so far, of `filesTotal` (the figures of the last batch). -/
  filesDone : Nat := 0
  /-- The files that the running search examines. -/
  filesTotal : Nat := 0
  /-- The id of the search job in flight. Answers with another id are stale, and are removed. -/
  running : Option Nat := none
  /-- The id that the next search job gets. -/
  nextId : Nat := 1
  /-- The directory searched (rows show paths relative to it). -/
  root : System.FilePath := ""
  /-- Where the Find / Replace in Files prompts are. -/
  phase : SearchPhase := .idle
  /-- A disk replace in flight: its job id, the matches and files already replaced in buffers, and
  the files open read-only that the replace does not change. -/
  pendingReplace : Option (Nat × Nat × Nat × Array NotReplaced) := none
  /-- The `Aa` of the Search tab: match case (`none` is smart case). -/
  matchCase : Option Bool := none
  /-- True if the `ab` of the Search tab (whole word) is on. -/
  wholeWord : Bool := false
  /-- True if the `.*` of the Search tab (regular expression) is on. -/
  regex : Bool := false
  /-- New preview rows that accumulate while a result opens in the editor. -/
  refresh? : Option (Array SearchHit) := none
  /-- Only this request can authorize the current replacement dialog. -/
  request? : Option ReplaceRequest := none
deriving Repr, Inhabited

/-- The query of the search with the options of the tab. -/
def SearchState.toQuery (st : SearchState) : SearchQuery :=
  { text := st.query, matchCase := st.matchCase, wholeWord := st.wholeWord, regex := st.regex }

/-- Capture the report and plan for comparison at confirmation. -/
def SearchState.request (st : SearchState) (token : Nat) : Option ReplaceRequest := do
  let summary ← st.summary?
  return { token, generation := st.nextId, root := st.root, query := st.toQuery,
           replacement := st.replacement, tabs := st.buffers.map (·.tab),
           summary, hits := st.hits }

namespace Search

/-- At most this many hits are listed: the default of `search.maxResults` of VS Code. -/
def cap : Nat := 20000

/-- Find in Files searches this long (ms) after the last key typed in its query box: the default of
`search.searchOnTypeDebounce` of VS Code. -/
def typeDelayMs : Nat := 300

/-- `n` with a comma between groups of three digits (`20,000`). -/
def grouped (n : Nat) : String :=
  let ds := (toString n).toList.reverse
  let rec go : List Char → Nat → List Char
    | [], _ => []
    | c :: cs, i => (if i > 0 && i % 3 == 0 then [',', c] else [c]) ++ go cs (i + 1)
  String.ofList (go ds 0).reverse

/-- The row after the hits of a search the cap cut. -/
def cutText : String := s!"Results cut at {grouped cap}: refine the query to see the rest"

/-- True if `name` occurs in `line` as a whole identifier component. `X.name` and `name.foo` count,
and `myname` and `name₂` do not. -/
def mentionsWord (line name : String) : Bool := Id.run do
  if name.isEmpty then return false
  let parts := (line.splitOn name).toArray
  for i in [0:parts.size - 1] do
    let before := parts[i]!.toList.getLast?
    let after := parts[i + 1]!.toList.head?
    if !(before.any Ideil.Core.isIdentChar) && !(after.any Ideil.Core.isIdentChar) then return true
  return false

/-- The count of a search in one document and a bounded preview. -/
structure Counted where
  /-- The first matches in document order. -/
  hits : Array SearchHit
  /-- The number of matches found, including those after the preview. -/
  count : Nat
  /-- The number of lines on which the regex budget ran out. -/
  cutLines : Nat

/-- Count a document with a prepared pattern and keep at most `cap` preview rows. -/
def countPrepared (path : System.FilePath) (lines : Array String) (pattern : Find.CountPattern)
    (cap : Nat := cap) : Counted :=
  let (ms, count, cutLines) := pattern.count lines cap
  let hits := ms.map fun (a, b) =>
    { path, pos := a, len := b.col - a.col, text := lines.getD a.line "" : SearchHit }
  { hits, count, cutLines }

/-- Count all matches of a valid query. Keep at most `cap` rows, even for a single long line.
The count is a lower bound if `cutLines` is positive. -/
def countInLines (path : System.FilePath) (lines : Array String) (q : SearchQuery)
    (cap : Nat := cap) (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) :
    Counted :=
  countPrepared path lines (Find.prepareCount q compiled) cap

/-- The matches of `q` in `lines` (the search of the find bar, `Find.searchCut`), at most `cap`.
Also `true` if the cap cut them. Also `true` if the step budget of a regular expression stopped a
line early (it is possible that matches are missing there). `compiled` is `q.compiled?`, passed when
one query searches many files. -/
def inLinesCut (path : System.FilePath) (lines : Array String) (q : SearchQuery)
    (cap : Nat := cap) (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) :
    Array SearchHit × Bool × Bool :=
  let f := Find.searchCut lines q cap compiled
  (f.hits.map fun (a, b) =>
    { path, pos := a, len := b.col - a.col, text := lines.getD a.line "" }, f.capped,
    f.cutLines > 0)

/-- `inLinesCut` without the flag of the step budget: the hits, and `true` if the cap cut them. -/
def inLines (path : System.FilePath) (lines : Array String) (q : SearchQuery) (cap : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) : Array SearchHit × Bool :=
  let (hs, capped, _) := inLinesCut path lines q cap compiled
  (hs, capped)

/-- True if hit `a` comes before hit `b`: by path, then by position. -/
def hitLt (a b : SearchHit) : Bool :=
  a.path.toString < b.path.toString || (a.path == b.path && decide (a.pos < b.pos))

/-- The hits ordered by path, then by position. -/
def sortHits (hs : Array SearchHit) : Array SearchHit :=
  hs.qsort hitLt

/-- Two arrays in `hitLt` order merged into one in that order. `fuel` is a limit on the steps: the
sum of their sizes. -/
def mergeSorted (a b : Array SearchHit) : Array SearchHit :=
  let rec go (i j : Nat) (acc : Array SearchHit) : Nat → Array SearchHit
    | 0 => acc
    | fuel + 1 =>
      match a[i]?, b[j]? with
      | some x, some y => if hitLt y x then go i (j + 1) (acc.push y) fuel
        else go (i + 1) j (acc.push x) fuel
      | some x, none => go (i + 1) j (acc.push x) fuel
      | none, some y => go i (j + 1) (acc.push y) fuel
      | none, none => acc
  go 0 0 (Array.mkEmpty (a.size + b.size)) (a.size + b.size)

/-- The disk hits, with each open buffer's own matches instead of the disk hits of its file.
`openDocs` has the absolute path and the lines of the buffer. The result is sorted, with at most
`cap` hits, and the flag set when the cap cut it. -/
def merge (disk : Array SearchHit) (openDocs : Array (System.FilePath × Array String))
    (q : SearchQuery) (cap : Nat := cap) : Array SearchHit × Bool := Id.run do
  let isOpen (p : System.FilePath) := openDocs.any (·.1 == p)
  let mut out := disk.filter (!isOpen ·.path)
  let mut cut := false
  for (p, lines) in openDocs do
    let (hs, c, short) := inLinesCut p lines q cap
    out := out ++ hs
    cut := cut || c || short
  let sorted := sortHits out
  if sorted.size > cap then return (sorted.extract 0 cap, true)
  return (sorted, cut)

/-- A batch of a running search: the disk hits `hs` of the files up to `upTo`, with `done` of
`total` files searched. The order of the walk is the order of `hitLt`.

* The hits of the open documents (`openPaths`) are removed. The buffers' own hits up to `upTo`
  (`pendingOpen`) take their place.
* The list stays sorted, and at most `cap` long (with the flag set when the cap cut it). -/
def addBatch (st : SearchState) (hs : Array SearchHit) (upTo : System.FilePath) (done total : Nat)
    (cap : Nat := cap) : SearchState :=
  let disk := hs.filter fun h => !st.openPaths.contains h.path
  let reached (h : SearchHit) := !(upTo.toString < h.path.toString)
  let now := st.pendingOpen.filter reached
  let later := st.pendingOpen.filter (!reached ·)
  let all := st.hits ++ mergeSorted disk now
  let (hits, cut) := if all.size > cap then (all.extract 0 cap, true) else (all, false)
  { st with hits, pendingOpen := later, truncated := st.truncated || cut, filesDone := done,
            filesTotal := total }

/-- The number of distinct files of `hs`. -/
def fileCount (hs : Array SearchHit) : Nat :=
  (hs.foldl (fun (acc : Array System.FilePath) h =>
    if acc.contains h.path then acc else acc.push h.path) #[]).size

/-- The hits grouped by file, in order. -/
def byFile (hs : Array SearchHit) : Array (System.FilePath × Array SearchHit) := Id.run do
  let mut out : Array (System.FilePath × Array SearchHit) := #[]
  for h in hs do
    match out.findIdx? (·.1 == h.path) with
    | some i => out := out.modify i fun (p, xs) => (p, xs.push h)
    | none => out := out.push (h.path, #[h])
  return out

/-- `lines`, with the hits (of one file) replaced by `r` (with `$1` and `$&` expanded when `q` is a
regular expression). A hit whose line no longer reads `text` (the file changed after the search) is
skipped. Returns the new lines and the count. -/
def replaceHits (lines : Array String) (hs : Array SearchHit) (r : String)
    (q : SearchQuery := {}) : Array String × Nat :=
  let ok := (sortHits hs).filter fun h =>
    lines.getD h.pos.line "" == h.text && h.pos.line < lines.size
  let ms := ok.map fun h => (h.pos, ({ h.pos with col := h.pos.col + h.len } : Pos))
  (Find.replaceAllWith lines (ms.zip (Find.replacements lines ms q r)), ok.size)

/-- The characters that a row keeps after its match: the search preview of VS Code
(`MAX_PREVIEW_CHARS`, 250). -/
def previewAfter : Nat := 250

/-- Prefix for a version that needs a group or an untitled tab to identify it. -/
def sourceLabel (h : SearchHit) : String :=
  match h.tabs[0]? with
  | some t => if h.conflict then s!"[{t.side}] "
    else if t.untitled then s!"[{t.side} unsaved] " else ""
  | none => ""

/-- Detail rows after the preview, including a count for each conflicting version. -/
def details (st : SearchState) : Array String := Id.run do
  let some r := st.summary? | return if st.truncated then #[cutText] else #[]
  let mut rows := r.gaps.map ("Incomplete: " ++ ·)
  if st.truncated then
    rows := rows.push s!"Showing {grouped st.hits.size} of {grouped r.count} matches found"
  for (p, q) in r.aliases do
    let name (f : System.FilePath) := Ideil.Term.Screen.safeText (Path.relToOr f st.root)
    rows := rows.push s!"Same file: {name p} and {name q} (replacement blocked)"
  for (tab, n) in r.conflicts do
    let name := Ideil.Term.Screen.safeText (Path.relToOr tab.path st.root)
    rows := rows.push s!"Conflict: {tab.side} {name} ({n} matches, replacement blocked)"
  return rows

/-- The panel row of `h`, and the cell range of the match in it. The row is `relPath:line:col  text`
(1-based):

* The blanks at the start of the line are removed.
* A long line starts a little before the match, and ends `previewAfter` characters after it.
* A match longer than `Ideil.Core.Text.renderLimit` is cut there.

Only those characters of the line are read. Thus a row from a line of millions of characters costs
the same as a short row. -/
def row (root : System.FilePath) (h : SearchHit) : String × Nat × Nat :=
  let rel := Path.relToOr h.path root
  let pre := s!"{sourceLabel h}{rel}:{h.pos.line + 1}:{h.pos.col + 1}  "
  -- the blanks are one byte each
  let lead := (h.text.takeWhile fun c => c == ' ' || c == '\t').utf8ByteSize
  let lead := min lead h.pos.col
  -- keep about 30 characters before a match that is far into the line
  let skip := if h.pos.col - lead > 40 then h.pos.col - 30 else lead
  let keep := h.pos.col - skip + min h.len Text.renderLimit + previewAfter
  let body := Text.window h.text skip keep
  let body := if skip > lead then "…" ++ body else body
  let at0 := pre.length + (h.pos.col - skip) + (if skip > lead then 1 else 0)
  (pre ++ body, at0, at0 + min h.len Text.renderLimit)

/-- The number of detail rows after the preview. -/
def noticeCount (st : SearchState) : Nat :=
  if st.notices.isEmpty && st.truncated then 1 else st.notices.size

/-- The detail row at index `i` in the full list. -/
def notice (st : SearchState) (i : Nat) : String :=
  st.notices.getD (i - st.hits.size) cutText

/-- Show the total after the job finishes. Mark incomplete coverage or conflicting versions.
While the job runs, show the number of rows already received. -/
def label (st : SearchState) : String :=
  if st.refresh?.isSome then "Search (refreshing)"
  else if st.running.isSome && st.hits.isEmpty then "Search"
  else if let some r := st.summary? then
    let status := if !r.gaps.isEmpty then "+ incomplete"
      else if !r.conflicts.isEmpty then " conflicts" else ""
    s!"Search ({r.count}{status})"
  else if !st.notices.isEmpty then "Search"
  else s!"Search ({st.hits.size}{if st.truncated then "+" else ""})"

/-! ### Where a file declares a name -/

/-- The identifier that `line` declares (`theorem foo.bar ...` → `foo.bar`), if it declares one and
names it (`Ideil.Lang.LeanDecl.head?`: one table with Sorries and the outline). -/
def declaredName? (line : String) : Option String :=
  (Ideil.Lang.LeanDecl.head? line).bind (·.2)

/-- The namespace a `namespace X` or `end X` line opens (`true`) or closes. -/
private def nsChange (line : String) : Option (Bool × String) :=
  let ws := (line.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  match ws with
  | ["namespace", n] => some (true, n)
  | ["end", n] => some (false, n)
  | _ => none

/-- Where `lines` (one file) declare `name` (fully qualified):

* a line that declares `name` itself, or its last components inside the matching `namespace` nesting
  (`(line, true)`);
* if there is no such line, the first line that declares its last component (`(line, false)`).

Pure. `Project.Search.findDecl` uses it on the files on disk, and the `lean:decl` jump of the
blueprint on an open buffer. -/
def declLine? (lines : Array String) (name : String) : Option (Nat × Bool) := Id.run do
  if name.isEmpty then return none
  let last := (name.splitOn ".").getLast!
  let mut weak : Option Nat := none
  let mut ns : List String := []
  for (ln, i) in lines.toList.zipIdx do
    if let some (opens, n) := nsChange ln then
      if opens then ns := n :: ns
      else ns := match ns with | top :: rest => if top == n then rest else ns | [] => ns
      continue
    let some d := declaredName? ln | continue
    if d == name then return some (i, true)
    let full := if ns.isEmpty then d else ".".intercalate (ns.reverse) ++ "." ++ d
    if full == name then return some (i, true)
    -- `_root_.X` and partial matches on the last component are the weak fallback
    if weak.isNone && (d == last || d.endsWith ("." ++ last)) then weak := some i
  return weak.map (·, false)

end Search

end Ideil.UI
