import Ideil.UI.SearchHit
import Ideil.UI.Find
import Ideil.UI.FileTree

/-!
# Project-wide search and replace: the pure side (WP3-U5)

The search runs on the shell's job thread (`Ideil/Project/Search.lean`, job
`AppJob.searchFiles`) over the files on disk; its answer (`AppMsg.searchDone`) is merged here with
the open buffers (`Search.merge`: an open file's unsaved text wins over its disk copy). The
matching is the find bar's (`Find.search` on a `SearchQuery`: literal or regular expression,
single line, smart case, whole word on request). The panel's Search
tab lists the hits as `relPath:line:col  text`; the reducer side is `Ideil/UI/RunSearch.lean`.
See `docs/decisions/WP3-U5-search.md`.
-/

namespace Ideil.UI

open Ideil.Core

/-- Where the Find / Replace in Files prompts are (`RunSearch`): the next accepted prompt text is
the query (`thenReplace`: Replace in Files asked for it), the replacement, or the confirmation. -/
inductive SearchPhase where
  | idle
  | askQuery (thenReplace : Bool)
  | askReplacement
  | confirm
deriving Repr, BEq, Inhabited

structure SearchState where
  query : String := ""
  replacement : String := ""
  /-- Sorted by path, then position; at most `Search.cap`. -/
  hits : Array SearchHit := #[]
  /-- The cap cut the search (the tab reads `Search (2000+)`). -/
  truncated : Bool := false
  /-- The id of the search job in flight; answers with another id are stale and dropped. -/
  running : Option Nat := none
  nextId : Nat := 1
  /-- The directory searched (rows show paths relative to it). -/
  root : System.FilePath := ""
  phase : SearchPhase := .idle
  /-- A disk replace in flight: its job id and the matches / files already replaced in buffers. -/
  pendingReplace : Option (Nat × Nat × Nat) := none
  -- A3 begin
  /-- Round 6 A3: the Search tab's `Aa` (`none`: smart case), `ab` (whole word), `.*` (regex). -/
  matchCase : Option Bool := none
  wholeWord : Bool := false
  regex : Bool := false
  -- A3 end
  /-- The query as typed in the prompt when abbreviations changed it (`QuickPickState.typed?`):
  turning `.*` on searches for it instead (QA9-104). -/
  typed? : Option String := none
deriving Repr, Inhabited

/-- A3: the search's query with the tab's options. -/
def SearchState.toQuery (st : SearchState) : SearchQuery :=
  { text := st.query, matchCase := st.matchCase, wholeWord := st.wholeWord, regex := st.regex }

namespace Search

/-- At most this many hits are listed. -/
def cap : Nat := 2000

/-- F (QA6-503): a character that can be part of a Lean identifier (`Ideil.Core.isIdentChar`, the
one definition, shared with whole-word search). -/
abbrev isIdentChar (c : Char) : Bool := Ideil.Core.isIdentChar c

/-- F (QA6-503): `name` occurs in `line` as a whole identifier component (`X.name` and
`name.foo` count, `myname` and `name₂` do not). -/
def mentionsWord (line name : String) : Bool := Id.run do
  if name.isEmpty then return false
  let parts := (line.splitOn name).toArray
  for i in [0:parts.size - 1] do
    let before := parts[i]!.toList.getLast?
    let after := parts[i + 1]!.toList.head?
    if !(before.any isIdentChar) && !(after.any isIdentChar) then return true
  return false

/-- The matches of `q` in `lines` (the find bar's search, `Find.search`), at most `cap`; the flag
says the cap cut them. -/
def inLines (path : System.FilePath) (lines : Array String) (q : SearchQuery) (cap : Nat := cap) :
    Array SearchHit × Bool :=
  let (ms, cut) := Find.search lines q cap
  (ms.map fun (a, b) => { path, pos := a, len := b.col - a.col, text := lines.getD a.line "" }, cut)

/-- Hits ordered by path, then position. -/
def sortHits (hs : Array SearchHit) : Array SearchHit :=
  hs.qsort fun a b =>
    a.path.toString < b.path.toString || (a.path == b.path && decide (a.pos < b.pos))

/-- The disk hits with every open buffer's own matches in place of its file's disk hits (`openDocs`:
absolute path and the buffer's lines). Sorted; at most `cap`, the flag set when cut. -/
def merge (disk : Array SearchHit) (openDocs : Array (System.FilePath × Array String)) (q : SearchQuery)
    (cap : Nat := cap) : Array SearchHit × Bool := Id.run do
  let isOpen (p : System.FilePath) := openDocs.any (·.1 == p)
  let mut out := disk.filter (!isOpen ·.path)
  let mut cut := false
  for (p, lines) in openDocs do
    let (hs, c) := inLines p lines q cap
    out := out ++ hs
    cut := cut || c
  let sorted := sortHits out
  if sorted.size > cap then return (sorted.extract 0 cap, true)
  return (sorted, cut)

/-- The number of distinct files of `hs`. -/
def fileCount (hs : Array SearchHit) : Nat :=
  (hs.foldl (fun (acc : Array System.FilePath) h => if acc.contains h.path then acc else acc.push h.path) #[]).size

/-- The hits grouped by file, in order. -/
def byFile (hs : Array SearchHit) : Array (System.FilePath × Array SearchHit) := Id.run do
  let mut out : Array (System.FilePath × Array SearchHit) := #[]
  for h in hs do
    match out.findIdx? (·.1 == h.path) with
    | some i => out := out.modify i fun (p, xs) => (p, xs.push h)
    | none => out := out.push (h.path, #[h])
  return out

/-- `lines` with the hits (of one file) replaced by `r` (A3: with `$1` / `$&` expanded when `q` is
a regular expression). A hit whose line no longer reads `text` (the file changed since the
search) is skipped. Returns the new lines and the count. -/
def replaceHits (lines : Array String) (hs : Array SearchHit) (r : String) (q : SearchQuery := {}) :
    Array String × Nat :=
  let ok := (sortHits hs).filter fun h => lines.getD h.pos.line "" == h.text && h.pos.line < lines.size
  let ms := ok.map fun h => (h.pos, ({ h.pos with col := h.pos.col + h.len } : Pos))
  (Find.replaceAllWith lines (ms.zip (Find.replacements lines ms q r)), ok.size)

/-- The panel row of `h`: `relPath:line:col  text` (1-based, the line's leading blanks dropped,
long lines start a little before the match), and the cell range of the match in it. -/
def row (root : System.FilePath) (h : SearchHit) : String × Nat × Nat :=
  let rel := FileTree.relTo root h.path
  let pre := s!"{rel}:{h.pos.line + 1}:{h.pos.col + 1}  "
  let cs := h.text.toList
  let lead := (cs.takeWhile fun c => c == ' ' || c == '\t').length
  let lead := min lead h.pos.col
  -- keep about 30 characters before a match that is far into the line
  let skip := if h.pos.col - lead > 40 then h.pos.col - 30 else lead
  let body := String.ofList (cs.drop skip)
  let body := if skip > lead then "…" ++ body else body
  let at0 := pre.length + (h.pos.col - skip) + (if skip > lead then 1 else 0)
  (pre ++ body, at0, at0 + h.len)

/-- The tab label: `Search (12)`, `Search (2000+)`, `Search` while running. -/
def label (st : SearchState) : String :=
  if st.running.isSome then "Search"
  else s!"Search ({st.hits.size}{if st.truncated then "+" else ""})"

/-! ## Where a file declares a name -/

/-- The declaration keywords a line may start with (after `private` / `protected` /
`noncomputable` / `@[…]` / `partial` / `unsafe` / `scoped`). -/
private def declKeywords : List String :=
  ["theorem", "lemma", "def", "abbrev", "instance", "structure", "inductive", "class", "opaque", "axiom",
   "example", "irreducible_def"]

/-- The identifier declared by `line` (`theorem foo.bar ...` → `foo.bar`), if it declares one. -/
def declaredName? (line : String) : Option String := Id.run do
  let mut ws := (line.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  -- attributes and modifiers
  while true do
    match ws with
    | w :: rest =>
      if w.startsWith "@[" then
        -- drop up to the closing `]`
        let mut r := rest
        if !w.endsWith "]" then
          while true do
            match r with
            | x :: xs => r := xs; if x.endsWith "]" then break
            | [] => break
        ws := r
      else if ["private", "protected", "noncomputable", "partial", "unsafe", "scoped", "nonrec", "public", "@[simp]"].contains w then ws := rest
      else break
    | [] => break
  match ws with
  | kw :: name :: _ =>
    if !declKeywords.contains kw then return none
    -- `instance : Foo` has no name; `theorem foo.{u} (x` → `foo`
    let name := (name.splitOn ".{").headD name
    let name := (name.splitOn "(").headD name |>.splitOn ":" |>.headD name |>.splitOn "{" |>.headD name
    let name := name.trimAscii.toString
    if name.isEmpty || name == ":" || name.startsWith "(" || name.startsWith "[" || name.startsWith "{" then return none
    return some name
  | _ => return none

/-- The namespace a `namespace X` / `end X` / `section` line opens or closes. -/
private def nsChange (line : String) : Option (Bool × String) :=
  let ws := (line.trimAscii.toString.splitOn " ").filter (!·.isEmpty)
  match ws with
  | ["namespace", n] => some (true, n)
  | ["end", n] => some (false, n)
  | _ => none

/-- Where `lines` (one file) declare `name` (fully qualified): a line declaring `name` itself, or
its last components inside the matching `namespace` nesting (`(line, true)`); failing that, the
first line declaring its last component (`(line, false)`). Pure: `Project.Search.findDecl` on the
files on disk, the blueprint's `lean:decl` jump on an open buffer (QA9-112). -/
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
