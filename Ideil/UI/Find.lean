/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Core.Buffer
import Ideil.Core.LineDiff
import Ideil.Core.Regex
import Ideil.Term.Input

/-!
# Find and replace bar

The state and the pure parts of the find bar. It has these parts:

* single-line search with smart case (`Find.search`): literal, or a regular expression from
  `Ideil/Core/Regex.lean`, with whole word as an option;
* the records of the current match;
* the edit of the text fields.

The bar is on the row (or rows) immediately above the message line (`Layout.find`). The editor
becomes one row shorter, or two rows with the replace row. What the bar shows is its view model
(`Ideil/UI/VM/Find.lean`). `CellFind` draws it in cells, and `PxFind` draws it in pixels. The
reducer side (keys, replace, current matches) is in `Ideil/UI/RunPanel.lean`, which can see
`State`. `State.findMatches?` and `findCurrent?` give the visible matches to layer 7 of
`drawEditorRow`.

The project-wide search (`Ideil/UI/Search.lean`) also uses `SearchQuery`, so both match in the
same way.

```
| editor ...                                                           |
| Find:    query                                 3/12  Enter next, Esc |
| Replace: text                         Enter replace, Alt-Enter all   |
| message line                                                         |
| status bar                                                           |
```
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- The text field of the bar that has the cursor. -/
inductive FindField
  /-- The query. -/
  | find
  /-- The replacement. -/
  | replace
deriving Repr, BEq, Inhabited

/-- The buttons of the bar: `[↑] [↓] [Aa] [ab] [.*] [×]` on the find row, `[Replace] [All]` on
the replace row. -/
inductive FindButton
  /-- `[↑]`: the previous match. -/
  | prev
  /-- `[↓]`: the next match. -/
  | next
  /-- `[Aa]`: match case. -/
  | matchCase
  /-- `[×]`: closes the bar. -/
  | close
  /-- `[Replace]`: replaces the current match. -/
  | replaceOne
  /-- `[All]`: replaces each match. -/
  | replaceAll
  /-- `[ab]`: whole word. -/
  | wholeWord
  /-- `[.*]`: regular expression. -/
  | regex
deriving Repr, BEq, Inhabited

/-! ### The query of the find bar and of the project search -/

/-- What to search for. It has the text, the case rule, whole word (Lean identifier edges), and if
the text is a regular expression. In the case rule, `none` means smart case, where a capital letter
makes the search match case. -/
structure SearchQuery where
  /-- The text or pattern. -/
  text : String := ""
  /-- True if match case is set to on, false if it is set to off. `none` means smart case. -/
  matchCase : Option Bool := none
  /-- True if matches must start and end at identifier edges. -/
  wholeWord : Bool := false
  /-- True if `text` is a regular expression. -/
  regex : Bool := false
deriving Repr, BEq, Inhabited

instance : Coe String SearchQuery := ⟨fun t => { text := t }⟩

namespace SearchQuery

/-- True if the search matches case (the effective case rule). It is the set value, else smart case.
Smart case matches case when the query holds a capital as the folding of the matcher sees it
(`Ideil.Core.isCapital`, outside escapes for a pattern). -/
def caseOn (q : SearchQuery) : Bool :=
  q.matchCase.getD
    (if q.regex then Ideil.Core.Regex.hasUpperLiteral q.text else q.text.any Ideil.Core.isCapital)

/-- The compiled pattern (regex mode only). -/
def compiled? (q : SearchQuery) : Option (Except String Ideil.Core.Regex) :=
  if q.regex && !q.text.isEmpty then some (Ideil.Core.Regex.compile q.text q.caseOn q.wholeWord)
  else none

/-- The error of the pattern, if it is an invalid regular expression. -/
def error? (q : SearchQuery) : Option String :=
  match q.compiled? with | some (.error e) => some e | _ => none

/-- A short tag that names the options (part of the staleness key of the find bar). -/
def tag (q : SearchQuery) : String :=
  (match q.matchCase with | some true => "A" | some false => "a" | none => "") ++
  (if q.wholeWord then "w" else "") ++ (if q.regex then "r" else "")

end SearchQuery

/-! ### The find bar -/

/-- The state of the find bar. -/
structure FindState where
  /-- The query. -/
  query : String := ""
  /-- The replacement. -/
  replacement : String := ""
  /-- True if the replace row is shown (second Ctrl-F, GUI Ctrl-H). -/
  showReplace : Bool := false
  /-- The field with the cursor. -/
  field : FindField := .find
  /-- The codepoint index into the active field. -/
  cursor : Nat := 0
  /-- True if the query is selected (the bar opened again on the last query or the selection). The
  first typed character replaces it, as in VS Code. Each field key clears it. -/
  selectAll : Bool := false
  /-- True if the bar takes the keys. It is `false` after a click in the text (the bar stays open).
  -/
  focused : Bool := true
  /-- Each match, in document order (capped at `Find.cap`). -/
  hits : Array (Pos × Pos) := #[]
  /-- True if there are more than `Find.cap` matches. -/
  capped : Bool := false
  /-- The current match, an index into `hits`. -/
  current : Option Nat := none
  /-- The cursor and scroll when the bar opened. Esc goes back there unless the user pressed Enter.
-/
  origin : Pos := ⟨0, 0⟩
  /-- The scroll (line, column) when the bar opened. -/
  originScroll : Nat × Nat := (0, 0)
  /-- True if the user used Enter, F3 or a replace. Then Esc keeps the cursor where it is. -/
  navigated : Bool := false
  /-- The document for which `hits` was calculated. -/
  forPath : System.FilePath := ""
  /-- The buffer lines for which `hits` was calculated. -/
  forLines : Array String := #[]
  /-- The query for which `hits` was calculated, after the tag of its options (`caseTag`). -/
  forQuery : String := ""
  /-- True if match case is set to on, false if it is set to off (`[Aa]`, Alt-C in the bar). `none`
  means smart case. -/
  matchCase : Option Bool := none
  /-- True if whole word is on (`[ab]`, Alt-W in the bar, Alt-Cmd-W in the GUI). -/
  wholeWord : Bool := false
  /-- True if the query is a regular expression (`[.*]`, Alt-R, Alt-Cmd-R). -/
  regex : Bool := false
  /-- The error of the query when it is an invalid regular expression (it then matches nothing). -/
  error : Option String := none
  /-- The lines whose regular-expression search the step budget stopped early (`Find.searchCut`).
  The count then reads `n+`, with a note that the search stopped early. -/
  cutLines : Nat := 0
  /-- True if the search of a large document is wanted (`recompute` on more than `Find.bigLines`
  lines). The `findKick` of the reducer starts it in a task (`AppJob.findSearch`) after the event.
  -/
  searchWanted : Bool := false
  /-- The search that runs in a task, by its job number. `hits` holds the matches of the lines that
  it searched until now (`searchedTo`), in document order. Its batches add the rest. -/
  searchJob : Option Nat := none
  /-- The lines that the running search searched. -/
  searchedTo : Nat := 0
  /-- The current match of the running search: the first match at or after this position. -/
  searchNear : Pos := ⟨0, 0⟩
  /-- True if IDEiL shows the current match (the cursor moves to it) when the running search finds
  it, as the synchronous search shows it immediately. -/
  showWhenFound : Bool := false
  /-- A step (next `true`, previous `false`) asked for while the running search did not yet find its
  match. IDEiL does the step when a batch brings the match. -/
  pendingStep : Option Bool := none
deriving Inhabited

namespace Find

/-- IDEiL keeps at most this number of matches. The count then reads `10000+`. -/
def cap : Nat := 10000

/-- Above this number of lines, the find bar searches in a task (`AppJob.findSearch`), and its
matches arrive in batches. Thus the typing of a query never waits for a scan of the full document.
-/
def bigLines : Nat := 20000

/-- The lines that the search of a large document covers between two batches (and between two
checks that it is still the newest search). -/
def batchLines : Nat := 20000

/-- The end of a match of the literal `qa` that starts at byte `p` of `line`, or `none`. The
characters of `qa` go through `norm`, and `qa` is not empty. The character at `p` is `c`, and the
character before it, as written, is `prev`. With `word`, the match must be at identifier edges
(`Regex.wordEdgeL` and `wordEdgeR`, on the characters as written). The function reads the line in
place (`String.Pos.Raw.get`), with no allocation. -/
def literalAt? (line : String) (p : String.Pos.Raw) (c : Char) (prev : Option Char)
    (qa : Array Char) (norm : Char → Char) (word : Bool) : Option String.Pos.Raw := Id.run do
  let stop := line.utf8ByteSize
  if norm c != qa[0]! then return none
  let mut q := String.Pos.Raw.next line p
  let mut j := 1
  let mut last := c
  while j < qa.size && q.byteIdx < stop do
    let d := String.Pos.Raw.get line q
    if norm d != qa[j]! then break
    last := d
    q := String.Pos.Raw.next line q
    j := j + 1
  if j != qa.size then return none
  if word then
    let after := if q.byteIdx < stop then some (String.Pos.Raw.get line q) else none
    let edgeL := !(prev.any Ideil.Core.isIdentChar) || !Ideil.Core.isIdentChar c
    let edgeR := !(after.any Ideil.Core.isIdentChar) || !Ideil.Core.isIdentChar last
    if !(edgeL && edgeR) then return none
  return some q

/-- Append at most the available rows. Count new matches until the first overflow, or to the
end of the line when `through` is true. -/
private def literalCount (line : String) (li : Nat) (qa : Array Char) (norm : Char → Char)
    (word : Bool) (limit : Nat) (out : Array (Pos × Pos)) (through : Bool) :
    Array (Pos × Pos) × Nat := Id.run do
  let qn := qa.size
  let stop := line.utf8ByteSize
  let mut out := out
  let mut count := 0
  let mut p : String.Pos.Raw := 0
  let mut col := 0
  -- the character before `p` as written (word edges)
  let mut prev : Option Char := none
  while p.byteIdx < stop do
    let c := String.Pos.Raw.get line p
    if let some q := literalAt? line p c prev qa norm word then
      count := count + 1
      if out.size ≥ limit then
        if !through then return (out, count)
      else out := out.push (⟨li, col⟩, ⟨li, col + qn⟩)
      prev := some (String.Pos.Raw.get line (String.Pos.Raw.prev line q))
      p := q
      col := col + qn
      continue
    prev := some c
    p := String.Pos.Raw.next line p
    col := col + 1
  return (out, count)

/-- The matches of the literal `qa` in `line` (the characters of `qa` through `norm`, `qa` not
empty). The function appends them to `out` as positions on line `li`, at most `limit` in `out`, and
returns if `limit` cut them. It reads the line in place, one character at a time from its UTF-8
bytes (`literalAt?`), so a line costs no allocation. Columns are codepoints, and matches do not
overlap. -/
def literalInLine (line : String) (li : Nat) (qa : Array Char) (norm : Char → Char)
    (word : Bool) (limit : Nat) (out : Array (Pos × Pos)) : Array (Pos × Pos) × Bool :=
  let size := out.size
  let (ms, n) := literalCount line li qa norm word limit out false
  (ms, size + n > ms.size)

/-- The pattern to reuse when counting matches across files. -/
inductive CountPattern where
  /-- An empty query has no matches. -/
  | empty
  /-- An invalid pattern cannot give a count. -/
  | invalid
  /-- A literal in the same case as the characters that `norm` produces. -/
  | literal (qa : Array Char) (norm : Char → Char) (word : Bool)
  /-- The compiled regular expression. -/
  | regex (r : Ideil.Core.Regex)

/-- Prepare only the matcher that the query selects. Reuse it for every document. -/
def prepareCount (q : SearchQuery)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) : CountPattern :=
  if q.text.isEmpty then .empty
  else if q.regex then
    match compiled with
    | some (.ok r) => .regex r
    | _ => .invalid
  else
    let norm : Char → Char := if q.caseOn then id else Ideil.Core.foldCase
    let qa := (q.text.toList.map norm).toArray
    .literal qa norm q.wholeWord

/-- Return the first `limit` positions, the total count and the number of lines cut short.
An invalid pattern leaves every line unsearched. -/
def CountPattern.count (pattern : CountPattern) (lines : Array String) (limit : Nat) :
    Array (Pos × Pos) × Nat × Nat := Id.run do
  let mut out := #[]
  let mut count := 0
  let mut cut := 0
  match pattern with
  | .empty => return (#[], 0, 0)
  | .invalid => return (#[], 0, lines.size)
  | .regex r =>
    for li in [0:lines.size] do
      let (ms, n, short) := r.countMatches lines[li]! (limit - out.size)
      if short then cut := cut + 1
      for (a, b) in ms do out := out.push (⟨li, a⟩, ⟨li, b⟩)
      count := count + n
  | .literal qa norm word =>
    if qa.isEmpty then return (#[], 0, 0)
    for li in [0:lines.size] do
      let (ms, n) := literalCount lines[li]! li qa norm word limit out true
      out := ms
      count := count + n
  return (out, count, cut)

/-- The first `limit` matches, the count across all lines, and the number of lines that exhausted
the regex step budget. Supply a valid query and its compiled pattern. -/
def countLines (lines : Array String) (q : SearchQuery) (limit : Nat)
    (compiled : Option (Except String Ideil.Core.Regex)) :
    Array (Pos × Pos) × Nat × Nat :=
  (prepareCount q compiled).count lines limit

/-- `line` with each match of the literal `qa` (as `literalInLine` finds them) replaced by `r`, and
the number of matches. The function copies the text between the matches by byte ranges. -/
def literalReplaceLine (line : String) (qa : Array Char) (norm : Char → Char) (word : Bool)
    (r : String) : String × Nat := Id.run do
  let stop := line.utf8ByteSize
  let mut out := ""
  let mut n := 0
  let mut from_ : String.Pos.Raw := 0
  let mut p : String.Pos.Raw := 0
  let mut prev : Option Char := none
  while p.byteIdx < stop do
    let c := String.Pos.Raw.get line p
    if let some q := literalAt? line p c prev qa norm word then
      out := out ++ String.Pos.Raw.extract line from_ p ++ r
      n := n + 1
      prev := some (String.Pos.Raw.get line (String.Pos.Raw.prev line q))
      p := q
      from_ := q
      continue
    prev := some c
    p := String.Pos.Raw.next line p
  if n == 0 then return (line, 0)
  return (out ++ String.Pos.Raw.extract line from_ ⟨stop⟩, n)

/-- The matches of a literal query in lines `[first, stop)` of `lines`, appended to `out`, at most
`limit` in `out`. It also returns if `limit` cut them (the literal case of `searchCut`). -/
def searchLiteral (lines : Array String) (q : SearchQuery) (limit : Nat)
    (first : Nat := 0) (stop : Nat := lines.size) (out : Array (Pos × Pos) := #[]) :
    Array (Pos × Pos) × Bool := Id.run do
  let cs := q.caseOn  -- `[Aa]` forces it
  let norm : Char → Char := if cs then id else Ideil.Core.foldCase
  let qa := (q.text.toList.map norm).toArray
  if qa.isEmpty then return (out, false)
  let mut out := out
  for li in [first:min stop lines.size] do
    let (o, cut) := literalInLine lines[li]! li qa norm q.wholeWord limit out
    out := o
    if cut then return (out, true)
  return (out, false)

/-- What `searchCut` found. It has the matches, and if `limit` cut them. It also has the number of
lines that the step budget of a regular expression (`Regex.stepBudget`) stopped before their end.
-/
structure Found where
  /-- The matches, in document order. -/
  hits : Array (Pos × Pos) := #[]
  /-- True if the search got to the limit. -/
  capped : Bool := false
  /-- The lines whose search the step budget stopped early (matches there can be missing). -/
  cutLines : Nat := 0

/-- The matches of `q` in lines `[first, stop)` of `lines`. They do not overlap on a line, and the
columns are codepoints. The function appends them to the matches `prior` found before `first`, at
most `limit` in all. It also gives (`Found`) if the limit cut them, and the number of lines that
the step budget of the regular expression cut short. Its `cutLines` counts these lines only.

A literal query is searched directly (whole word: identifier edges, `Regex.wordEdgeL` and
`wordEdgeR`). A regular expression goes through `Ideil.Core.Regex` (an invalid one matches
nothing, see `SearchQuery.error?`). `compiled` is `q.compiled?`. A caller that searches many files,
or one file in parts, gives it, compiled one time. -/
def searchRange (lines : Array String) (q : SearchQuery) (limit : Nat)
    (compiled : Option (Except String Ideil.Core.Regex)) (first stop : Nat)
    (prior : Array (Pos × Pos) := #[]) : Found := Id.run do
  if q.text.isEmpty then return { hits := prior }
  if q.regex then
    let some (.ok r) := compiled | return { hits := prior }
    let mut out := prior
    let mut cut := 0
    for li in [first:min stop lines.size] do
      let (ms, short) := r.findAll lines[li]!
      if short then cut := cut + 1
      for (a, b) in ms do
        if out.size ≥ limit then return { hits := out, capped := true, cutLines := cut }
        out := out.push (⟨li, a⟩, ⟨li, b⟩)
    return { hits := out, cutLines := cut }
  let (ms, capped) := searchLiteral lines q limit first stop prior
  return { hits := ms, capped }

/-- The matches of `q` in `lines`. They do not overlap on a line, and the columns are codepoints.
There are at most `limit`. It also gives (`Found`) if the limit cut them, and the number of lines
that the step budget of the regular expression cut short. It is `searchRange` over each line. -/
def searchCut (lines : Array String) (q : SearchQuery) (limit : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) : Found :=
  searchRange lines q limit compiled 0 lines.size

/-- The matches of `searchCut`, and if `limit` cut them. It does not give the cut lines of the step
budget. The callers that show a count use `searchCut`. -/
def search (lines : Array String) (q : SearchQuery) (limit : Nat := cap)
    (compiled : Option (Except String Ideil.Core.Regex) := q.compiled?) :
    Array (Pos × Pos) × Bool :=
  let f := searchCut lines q limit compiled
  (f.hits, f.capped)

/-- The replacement text of each match of `ms` (the matches of `q` in `lines`). It is `r` itself,
or, for a regular expression, `r` with `$1` and `$&` expanded (`Regex.expand`). -/
def replacements (lines : Array String) (ms : Array (Pos × Pos)) (q : SearchQuery) (r : String) :
    Array String :=
  match q.compiled? with
  | some (.ok rx) =>
    ms.map fun (a, b) =>
      match rx.matchAt? (lines.getD a.line "") a.col (b.col - a.col) with
      | some m => rx.expand m r
      | none => r
  | _ => ms.map fun _ => r

/-- The index of the first match that starts at or after `p`, with wraparound to the first match.
-/
def firstAtOrAfter (ms : Array (Pos × Pos)) (p : Pos) : Option Nat :=
  if ms.isEmpty then none else
  some ((ms.findIdx? fun (a, _) => decide (p ≤ a)).getD 0)

/-- The index of the first match with `line ≥ l` (a binary search). It is `ms.size` if there is
none. -/
def lowerLine (ms : Array (Pos × Pos)) (l : Nat) : Nat := Id.run do
  let mut lo := 0
  let mut hi := ms.size
  while lo < hi do
    let mid := (lo + hi) / 2
    if ms[mid]!.1.line < l then lo := mid + 1 else hi := mid
  return lo

/-- The matches that touch lines `[first, first + n)`. -/
def visible (ms : Array (Pos × Pos)) (first n : Nat) : Array (Pos × Pos) :=
  let i := lowerLine ms first
  (ms.extract i ms.size).takeWhile fun (a, _) => a.line < first + n

/-- Line `line` with each match of `ms` replaced by its own text (`ms` sorted, on that line). -/
def replaceInLineWith (line : String) (ms : Array ((Pos × Pos) × String)) : String := Id.run do
  let cs := line.toList.toArray
  let mut out := ""
  let mut i := 0
  for ((a, b), r) in ms do
    for k in [i:a.col] do out := out.push cs[k]!
    out := out ++ r
    i := b.col
  for k in [i:cs.size] do out := out.push cs[k]!
  return out

/-- Line `line` with each match of `ms` on it replaced by `r` (`ms` sorted, on that line). -/
def replaceInLine (line : String) (ms : Array (Pos × Pos)) (r : String) : String :=
  replaceInLineWith line (ms.map (·, r))

/-- Each match replaced by its own text (one pass over the affected lines). `ms` must be sorted. -/
def replaceAllWith (lines : Array String) (ms : Array ((Pos × Pos) × String)) : Array String :=
  Id.run do
  let mut lines := lines
  let mut i := 0
  while i < ms.size do
    let l := ms[i]!.1.1.line
    -- the matches on line `l`: `[i, j)`
    let mut j := i + 1
    while j < ms.size && ms[j]!.1.1.line == l do j := j + 1
    lines := lines.set! l (replaceInLineWith (lines[l]!) (ms.extract i j))
    i := j
  return lines

/-- Each match replaced by `r` (one pass over the affected lines). -/
def replaceAll (lines : Array String) (ms : Array (Pos × Pos)) (r : String) : Array String :=
  replaceAllWith lines (ms.map (·, r))

/-- Each match of `q` in `lines` replaced by `r` (for a regular expression, with `$1` and `$&`
expanded, `Regex.expand`), without a cap on the matches. It gives the new lines and the number of
replaced matches. It works on one line at a time, so it builds no array of all matches. The lines
without a match keep their strings. -/
def replaceEvery (lines : Array String) (q : SearchQuery) (r : String) : Array String × Nat :=
  Id.run do
  if q.text.isEmpty then return (lines, 0)
  let compiled := q.compiled?
  if q.regex then
    let some (.ok rx) := compiled | return (lines, 0)
    let mut out := lines
    let mut n := 0
    for li in [0:lines.size] do
      let line := lines[li]!
      let ms := rx.allMatches line
      if ms.isEmpty then continue
      let reps := ms.map fun m => ((⟨li, m.start⟩, ⟨li, m.stop⟩), rx.expand m r)
      out := out.set! li (replaceInLineWith line reps)
      n := n + ms.size
    return (out, n)
  let norm : Char → Char := if q.caseOn then id else Ideil.Core.foldCase
  let qa := (q.text.toList.map norm).toArray
  let mut out := lines
  let mut n := 0
  for li in [0:lines.size] do
    let (l, k) := literalReplaceLine lines[li]! qa norm q.wholeWord r
    if k == 0 then continue
    out := out.set! li l
    n := n + k
  return (out, n)

/-- The index of the first match that starts at or after `p`, without wraparound. -/
def firstFrom? (ms : Array (Pos × Pos)) (p : Pos) : Option Nat :=
  ms.findIdx? fun (a, _) => decide (p ≤ a)

/-- The index of the last match that starts before `p`, without wraparound. -/
def lastBefore? (ms : Array (Pos × Pos)) (p : Pos) : Option Nat :=
  let i := Find.lowerLine ms (p.line + 1)
  -- the matches before line `p.line + 1`; the last of them that starts before `p`
  Id.run do
    let mut k := i
    while k > 0 do
      k := k - 1
      if decide (ms[k]!.1 < p) then return some k
    return none

end Find

namespace FindState

/-- The rows that the bar takes (1, or 2 with the replace row). -/
def rows (f : FindState) : Nat := if f.showReplace then 2 else 1

/-- The text of the active field. -/
def text (f : FindState) : String := if f.field == .find then f.query else f.replacement

/-- `f` with the text of the active field set to `t` (the cursor unchanged). -/
def setText (f : FindState) (t : String) : FindState :=
  if f.field == .find then { f with query := t } else { f with replacement := t }

/-- The count text. It is one of these:

* `3/12`, `?/12` (no current match), or `No results`, with `10000+` past the cap;
* `n+` and `(stopped early)` when the step budget stopped the regular-expression search of a long
  line early;
* while the search of a large document runs, the matches found until now and `…` (`…` alone
  before the first match). -/
def countText (f : FindState) : String :=
  if f.query.isEmpty then "" else
  if let some e := f.error then s!"Error: {e}" else
  let early := if f.cutLines > 0 then " (stopped early)" else ""
  let running := f.searchJob.isSome || f.searchWanted
  if f.hits.isEmpty then
    if running then "…" else
    (if f.cutLines > 0 then "No results" ++ early else "No results") else
  let total := if f.capped then s!"{Find.cap}+"
    else if running then s!"{f.hits.size}…"
    else if f.cutLines > 0 then s!"{f.hits.size}+" else toString f.hits.size
  match f.current with
  | some i => s!"{i + 1}/{total}{early}"
  | none => s!"?/{total}{early}"

/-- The current match. -/
def currentMatch? (f : FindState) : Option (Pos × Pos) := f.current.bind (f.hits[·]?)

/-- The query of the bar with its options. -/
def toQuery (f : FindState) : SearchQuery :=
  { text := f.query, matchCase := f.matchCase, wholeWord := f.wholeWord, regex := f.regex }

/-- The prefix of `forQuery` that names the options (match case, whole word, regex). Thus a toggle
makes the hits stale. -/
def caseTag (f : FindState) : String := f.toQuery.tag ++ "|"

/-- True if the search matches case (the effective case rule). -/
def caseOn (f : FindState) : Bool := f.toQuery.caseOn

/-- Calculates `hits` again for `lines`, and keeps `current` on the match at or after `near`. A
document of more than `Find.bigLines` lines is not searched here. The function clears the matches
and marks the search as wanted (`searchWanted`), and the reducer starts it in a task. Its current
match will be the first at or after `near`, shown with `reveal` when found. -/
def recompute (f : FindState) (path : System.FilePath) (lines : Array String) (near : Pos)
    (reveal : Bool := false) : FindState :=
  let q := f.toQuery
  let base := { f with error := q.error?, forPath := path, forLines := lines,
                       forQuery := f.caseTag ++ f.query, searchWanted := false, searchJob := none,
                       pendingStep := none }
  if lines.size > Find.bigLines && !f.query.isEmpty && q.error?.isNone then
    { base with hits := #[], capped := false, cutLines := 0, current := none, searchWanted := true,
                searchedTo := 0, searchNear := near, showWhenFound := reveal }
  else
  let r := Find.searchCut lines q
  let ms := r.hits
  { base with hits := ms, capped := r.capped, cutLines := r.cutLines,
              current := Find.firstAtOrAfter ms near }

/-- The matches moved to `lines` from those of `forLines` without a search of each line, when the
change between them is small (`LineDiff`). The matches before the change stay. The matches after it
move by the change in the line count. The changed lines are searched again.

It is `none` when the result is not exact. This occurs in these cases:

* the matches are not complete (a search runs, or the step budget cut lines);
* the change spans more than `Find.batchLines` lines;
* the cap cut the matches, and the change left fewer matches than the cap (matches past the old cut
  are missing). -/
def followEdit (f : FindState) (lines : Array String) : Option FindState := do
  if f.searchJob.isSome || f.searchWanted || f.cutLines > 0 || f.error.isSome then none
  let old := f.forLines
  let d := LineDiff.of old lines
  let oldStop := old.size - min old.size d.suf
  let newStop := lines.size - min lines.size d.suf
  if newStop - min newStop d.pre > Find.batchLines then none
  let q := f.toQuery
  let before := f.hits.filter (·.1.line < d.pre)
  let after := (f.hits.filter (·.1.line ≥ oldStop)).map fun (a, b) =>
    let mv (p : Pos) : Pos := { p with line := p.line + newStop - oldStop }
    (mv a, mv b)
  let mid := Find.searchRange lines q (Find.cap + 1) q.compiled? d.pre newStop
  if mid.cutLines > 0 then none
  let all := before ++ mid.hits ++ after
  if f.capped && all.size < Find.cap then none
  let capped := f.capped || all.size > Find.cap
  let all := if all.size > Find.cap then all.extract 0 Find.cap else all
  let near := match f.currentMatch? with
    | some (a, _) => if a.line < d.pre then a
      else if a.line ≥ oldStop then { a with line := a.line + newStop - oldStop } else ⟨d.pre, 0⟩
    | none => ⟨0, 0⟩
  return { f with hits := all, capped, current := if f.current.isSome then
             Find.firstAtOrAfter all near else none, forLines := lines }

/-- The replacement text of each of `ms` (`$1` and `$&` expanded when regex is on). -/
def replacementsFor (f : FindState) (lines : Array String) (ms : Array (Pos × Pos)) :
    Array String :=
  Find.replacements lines ms f.toQuery f.replacement

/-- True if `hits` is stale for this document. IDEiL compares the lines with `sameLines`: one
pointer comparison when they are the same array, as on each frame without an edit. -/
def stale (f : FindState) (path : System.FilePath) (lines : Array String) : Bool :=
  f.forQuery != f.caseTag ++ f.query || f.forPath != path || !sameLines f.forLines lines

/-- The text-field edit on the active field. It is `none` when `k` is not a field key. -/
def editKey (f : FindState) (k : Key) : Option FindState :=
  -- typing, a paste or a delete replaces a selected query; movement keys deselect
  let f := if !f.selectAll then f else
    match k with
    | .char _ | .paste _ | .backspace | .delete =>
      { f.setText "" with cursor := 0, selectAll := false }
    | _ => { f with selectAll := false }
  let cs := f.text.toList
  let cur := min f.cursor cs.length
  let put (cs' : List Char) (c : Nat) : FindState :=
    { f.setText (String.ofList cs') with cursor := c }
  match k with
  | .char c => some (put (cs.take cur ++ [c] ++ cs.drop cur) (cur + 1))
  | .paste t =>
    -- single-line: line breaks and tabs become spaces
    let ins := t.toList.map fun c => if c == '\n' || c == '\r' || c == '\t' then ' ' else c
    some (put (cs.take cur ++ ins ++ cs.drop cur) (cur + ins.length))
  | .backspace => some (if cur == 0 then f else put (cs.take (cur - 1) ++ cs.drop cur) (cur - 1))
  | .delete => some (if cur ≥ cs.length then f else put (cs.take cur ++ cs.drop (cur + 1)) cur)
  | .left => some { f with cursor := cur - 1 }
  | .right => some { f with cursor := min (cur + 1) cs.length }
  | .home => some { f with cursor := 0 }
  | .endKey => some { f with cursor := cs.length }
  | _ => none

/-- The macOS text-field keys on the active field, as in each Mac text field (and the find input
of VS Code):

* Cmd-Left and Cmd-Right go to the start and the end;
* Option-Left and Option-Right move by word;
* Cmd-Backspace and Cmd-Delete delete to the start and the end;
* Option-Backspace and Option-Delete delete a word.

A selected query (`selectAll`) is deleted in full, and a move clears the selection. It is `none`
when the key is not one of them. -/
def macFieldKey (f : FindState) (k : Key) (m : Mods) : Option FindState :=
  let cs := f.text.toList.toArray
  let cur := min f.cursor cs.size
  let isW (c : Char) : Bool := c.isAlphanum || c == '_' || c == '\'' || c.toNat > 127
  let wordL : Nat := Id.run do
    let mut i := cur
    while i > 0 && !isW cs[i - 1]! do i := i - 1
    while i > 0 && isW cs[i - 1]! do i := i - 1
    return i
  let wordR : Nat := Id.run do
    let mut i := cur
    while i < cs.size && !isW cs[i]! do i := i + 1
    while i < cs.size && isW cs[i]! do i := i + 1
    return i
  let cut (a b : Nat) : FindState :=
    { f.setText (String.ofList (cs.toList.take a ++ cs.toList.drop b)) with
      cursor := a, selectAll := false }
  let move (c : Nat) : FindState := { f with cursor := c, selectAll := false }
  let del (a b : Nat) : FindState := if f.selectAll then cut 0 cs.size else cut a b
  if m.cmd && !m.alt && !m.shift then
    match k with
    | .left => some (move 0) | .right => some (move cs.size)
    | .backspace => some (del 0 cur) | .delete => some (del cur cs.size)
    | _ => none
  else if m.alt && !m.ctrl && !m.shift then
    match k with
    | .left => some (move wordL) | .right => some (move wordR)
    | .backspace => some (del wordL cur) | .delete => some (del cur wordR)
    | _ => none
  else none

end FindState

end Ideil.UI
