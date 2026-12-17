/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import Ideil.Rt.IO
import Ideil.Project.Document
import Ideil.Project.Tree
import Ideil.UI.Search
import Ideil.UI.Sorries

/-!
# Project-wide search and replace: the file system side

`searchFiles` walks the workspace with `Tree.walkCapped`. It skips `.lake`, `.git`, `node_modules`
and hidden suffixes. It runs `Search.countPrepared` on each text file. It
skips a file over `maxBytes`, a file with a NUL byte in its first 8 KiB, and a file that is not
valid UTF-8. It gives its hits in batches when it runs (`Progress`). It keeps at most `cap` rows.
`searchReport` counts later matches, unless `live` says that a newer search started.

`replaceOnDisk` loads each file with `Document.loadExact` and preserves every physical boundary.
It leaves a file with a lone carriage return to its tab because Lean reads different text.
The shell runs both operations on a job thread (`App.runCmd`). The module also finds where a
declaration is defined
(`findDecl`), and lists the `sorry`s of the workspace (`sorryHits`).

## Main definitions

* `searchFiles`, `replaceOnDiskReport`, `replaceOnDisk`: project-wide search and replace.
* `filesMentioning`: how many files mention an identifier.
* `findDecl`: the file and line that declare a name.
* `sorryHits`: each `sorry` of the workspace.
-/

namespace Ideil.Project.Search

open Ideil.Core Ideil.UI

/-- The id of the newest search job. An older job stops at its next file. -/
initialize latest : IO.Ref Nat ← IO.mkRef 0

/-- True if `b` looks like a binary file: a NUL byte in its first 8 KiB. -/
def looksBinary (b : ByteArray) : Bool := Id.run do
  for i in [0:min b.size 8192] do
    if b[i]! == 0 then return true
  return false

/-- Text to search, a file outside the text rules, or a failed read. -/
private inductive Input where
  | text (lines : Array String) (identity : Option (Nat × Nat))
  | oversized
  | binary
  | invalidText
  | unreadable

/-- Apply the size limit to the open descriptor and check the bytes before decoding lines. -/
private def readText (p : System.FilePath) (maxBytes : Nat) : IO Input := do
  try
    match ← Ideil.Rt.IO.readUser p maxBytes with
    | .refused (.tooLarge ..) => return .oversized
    | .ok b st =>
      if b.size != st.size then return .unreadable
      if looksBinary b then return .binary
      if Ideil.Rt.IO.firstInvalidUtf8 b < b.size then return .invalidText
      let some raw := String.fromUTF8? b | return .invalidText
      return .text (Document.decode raw).buf.lines (some (st.dev, st.ino))
    | _ => return .unreadable
  catch _ => return .unreadable

/-- The buffer lines of a text file, or `none` (too big, binary, not UTF-8, unreadable). -/
def textLines? (p : System.FilePath) (maxBytes : Nat) : IO (Option (Array String)) := do
  let .text lines _ ← readText p maxBytes | return none
  return some lines

/-- What a search gives when it runs (the `emit` of `searchFiles`). It is the hits of the files up
to `upTo` that it did not give before, and the number of files that it searched. -/
structure Progress where
  /-- The new hits, sorted. -/
  hits : Array SearchHit
  /-- The last file searched (absolute). The walk goes in path order. -/
  upTo : System.FilePath
  /-- Files searched so far. -/
  done : Nat
  /-- Files to search. -/
  total : Nat

/-- `IDEIL_GUI_TRACE=1`: the search job logs `fts` lines on stderr (`searchFiles`). -/
builtin_initialize traceOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"

/-- One `fts` trace line of search `id` at time `t` (ns, `IO.monoNanosNow`). It has these values:

* `ev`: `batch` (hits given), `tenth` (a tenth of the files reached) or `done`;
* the files searched, of the total;
* the hits until now. -/
def traceLine (id : Nat) (ev : String) (t done total hits : Nat) : String :=
  s!"fts v=1 id={id} ev={ev} t={t} files={done}/{total} hits={hits}"

/-- Prints a trace line when the trace is on. -/
def trace (id : Nat) (ev : String) (done total hits : Nat) : IO Unit := do
  if traceOn then IO.eprintln (traceLine id ev (← IO.monoNanosNow) done total hits)

/-- The coverage of a disk search. Known text exclusions and masked paths are outside its scope. -/
structure Coverage where
  /-- A query error prevented the search. -/
  invalid : Bool := false
  /-- A newer search stopped this one. -/
  cancelled : Bool := false
  /-- A limit or a failed lookup prevented a full tree walk. -/
  treeGap : Bool := false
  /-- The number of paths that failed to read. -/
  unreadable : Nat := 0
  /-- The number of lines that exhausted the regex step budget. -/
  cutLines : Nat := 0
  /-- Files above the byte limit. -/
  oversized : Nat := 0
  /-- Files with a NUL byte in the first 8 KiB. -/
  binary : Nat := 0
  /-- Files without valid UTF-8 text. -/
  invalidText : Nat := 0
  /-- Files whose matches come from another source, such as an open buffer. -/
  masked : Nat := 0
  deriving Repr

/-- True if the search finished and counted every match in its disk scope. -/
def Coverage.complete (c : Coverage) : Bool :=
  !c.invalid && !c.cancelled && !c.treeGap && c.unreadable == 0 && c.cutLines == 0

/-- Disk counts include matches after the preview and all rows already sent to the caller. -/
structure Report where
  /-- The preview rows that the search did not send in a batch. -/
  hits : Array SearchHit := #[]
  /-- The count for each text file searched, in path order, including files with no matches. -/
  counts : Array (System.FilePath × Nat) := #[]
  /-- The sum of the file counts. This is a lower bound if coverage is incomplete. -/
  count : Nat := 0
  /-- Why a count can be incomplete, and which files the rules exclude. -/
  coverage : Coverage := {}
  /-- Conflicting tabs and counts, including versions without matches. -/
  conflicts : Array (SearchTab × Nat) := #[]
  /-- Matching paths with the same device and inode. -/
  aliases : Array (System.FilePath × System.FilePath) := #[]

/-- One disk path or one distinct editor version in the ordered search. -/
private structure Source where
  path : System.FilePath
  tabs : Array SearchTab := #[]
  lines? : Option (Array String) := none
  conflict : Bool := false

/-- Group aliases by the file on disk. A new file has only its canonical path. -/
private def fileKey (p : System.FilePath) : IO String := do
  if let some st ← (try some <$> Ideil.Rt.IO.stat p catch _ => pure none) then
    if st.kind == .file then return s!"file:{st.dev}:{st.ino}"
  return "path:" ++ (← ConfigDir.canonicalPath p)

/-- Compare versions before matching so that even an empty version can block replacement. -/
private def editorSources (root : System.FilePath) (files : Array String)
    (buffers : Array SearchBuffer) (live : IO Bool) :
    IO (Array Source × Std.HashSet String) := do
  let mut groups : Std.HashMap String (Array SearchBuffer) := {}
  let mut masks : Std.HashSet String := {}
  let mut eligible : Std.HashSet String := {}
  let realRoot ← ConfigDir.canonicalPath root
  for b in buffers do
    let t := b.tab
    let key ← if t.untitled then pure s!"tab:{t.uid}:{t.group}:{t.index}" else fileKey t.path
    if t.untitled then eligible := eligible.insert key
    else
      let real ← ConfigDir.canonicalPath t.path
      if Tree.insideReal realRoot real && !Tree.underGit realRoot real then
        eligible := eligible.insert key
      masks := masks.insert key
      masks := masks.insert ("name:" ++ t.path.toString)
    groups := groups.insert key ((groups.getD key #[]).push b)
  -- Only a workspace candidate can bring an otherwise out-of-scope identity into the search.
  if eligible.size < groups.size then
    for rel in files do
      if !(← live) then break
      let key ← fileKey (root / rel)
      if groups.contains key then eligible := eligible.insert key
      if eligible.size == groups.size then break
  let mut sources := #[]
  for (key, tabs) in groups do
    unless eligible.contains key do continue
    let some first := tabs[0]? | continue
    if tabs.all (sameLines first.lines ·.lines) then
      sources := sources.push
        { path := first.tab.path, tabs := tabs.map (·.tab), lines? := some first.lines }
    else
      for b in tabs do
        sources := sources.push
          { path := b.tab.path, tabs := #[b.tab], lines? := some b.lines, conflict := true }
  return (sources, masks)

/-- Order by name, then physical tab. A disk file can share an untitled tab's display name. -/
private def sourceLt (a b : Source) : Bool :=
  if a.path != b.path then a.path.toString < b.path.toString else
  match a.tabs[0]?, b.tabs[0]? with
  | some x, some y => if x.group == y.group then x.index < y.index else x.group < y.group
  | some _, none => true
  | _, _ => false

/-- Counts and coverage sent to the editor after the last batch. -/
def Report.summary (r : Report) : SearchSummary := Id.run do
  let c := r.coverage
  let mut gaps := #[]
  if c.invalid then gaps := gaps.push "Invalid regular expression"
  if c.cancelled then gaps := gaps.push "Search cancelled"
  if c.treeGap then gaps := gaps.push "Some workspace entries could not be listed"
  if c.unreadable > 0 then gaps := gaps.push s!"Unreadable files: {c.unreadable}"
  if c.cutLines > 0 then gaps := gaps.push s!"Regex step limit on {c.cutLines} lines"
  return { count := r.count, gaps, conflicts := r.conflicts, aliases := r.aliases }

/-- Count matches under `root`. Test the absolute path with `masked` before reading the file.
Stream at most `cap` rows in total, including the rows left in the answer. Check `coverage.complete`
before using the count as a total. -/
def searchReport (root : System.FilePath) (q : SearchQuery) (cap : Nat := Search.cap)
    (maxBytes : Nat := 2_000_000) (live : IO Bool := pure true)
    (emit : Option (Progress → IO Unit) := none) (everyMs : Nat := 10)
    (traceId : Option Nat := none) (masked : System.FilePath → Bool := fun _ => false)
    (buffers : Array SearchBuffer := #[]) : IO Report := do
  if q.text.isEmpty then return {}
  let pattern := Find.prepareCount q
  if let .invalid := pattern then return { coverage := { invalid := true } }
  if !(← live) then return { coverage := { cancelled := true } }
  let (files, treeGap) ← Ideil.Project.Tree.walkCapped root
  let (editors, masks) ← editorSources root files buffers live
  let sources := (editors ++ files.map fun (rel : String) =>
    { path := root / rel : Source }).qsort sourceLt
  let total := sources.size
  let mut conflicts := #[]
  let mut aliases := #[]
  let mut seen : Std.HashMap (Nat × Nat) System.FilePath := {}
  let mut coverage : Coverage := { treeGap }
  let mut counts := #[]
  let mut out : Array SearchHit := #[]
  let mut count := 0
  let mut done := 0
  let mut sent := false
  let mut lastAt ← IO.monoMsNow
  let mut tenth := false
  for src in sources do
    if !(← live) then
      coverage := { coverage with cancelled := true }
      break
    let p := src.path
    done := done + 1
    if !tenth && done * 10 ≥ total then
      tenth := true
      if let some id := traceId then trace id "tenth" done total count
    if src.tabs.isEmpty && (masked p || masks.contains ("name:" ++ p.toString) ||
        (!masks.isEmpty && masks.contains (← fileKey p))) then
      coverage := { coverage with masked := coverage.masked + 1 }
      continue
    let input ← match src.lines? with
      | some lines => pure (Input.text lines none)
      | none => readText p maxBytes
    match input with
    | .oversized => coverage := { coverage with oversized := coverage.oversized + 1 }
    | .binary => coverage := { coverage with binary := coverage.binary + 1 }
    | .invalidText => coverage := { coverage with invalidText := coverage.invalidText + 1 }
    | .unreadable => coverage := { coverage with unreadable := coverage.unreadable + 1 }
    | .text lines identity =>
      let found := Search.countPrepared p lines pattern (cap - count)
      if let some key := identity then
        if found.count > 0 then
          if let some first := seen[key]? then aliases := aliases.push (first, p)
          else seen := seen.insert key p
      if src.conflict then
        for tab in src.tabs do conflicts := conflicts.push (tab, found.count)
      for h in found.hits do
        out := out.push
          { h with tabs := src.tabs, conflict := src.conflict,
                   sourceCount := found.count }
      counts := counts.push (p, found.count)
      count := count + found.count
      coverage := { coverage with cutLines := coverage.cutLines + found.cutLines }
      if let some f := emit then
        let now ← IO.monoMsNow
        if !out.isEmpty && (!sent || now ≥ lastAt + everyMs) then
          if let some id := traceId then trace id "batch" done total count
          f { hits := out, upTo := p, done, total }
          out := #[]
          sent := true
          lastAt := now
  if !(← live) then coverage := { coverage with cancelled := true }
  if let some id := traceId then trace id "done" done total count
  return { hits := out, counts, count, coverage, conflicts, aliases }

/-- The first `cap` hits of `q` under `root` in path order. The flag reports a cut preview or
incomplete coverage. A cancelled job has no answer and reports no cut. Use `searchReport` to
distinguish cancellation, incomplete coverage and a full preview.

With `emit`, the search gives the hits when it runs. It gives the first as soon as a file has
any, then at most every `everyMs`. The answer then holds only the hits that it did not give.
`traceId` names the search in the trace. -/
def searchFiles (root : System.FilePath) (q : SearchQuery) (cap : Nat := Search.cap)
    (maxBytes : Nat := 2_000_000) (live : IO Bool := pure true)
    (emit : Option (Progress → IO Unit) := none) (everyMs : Nat := 10) (traceId : Nat := 0) :
    IO (Array SearchHit × Bool) := do
  let report ← searchReport root q cap maxBytes live emit everyMs (some traceId)
  if report.coverage.cancelled then return (#[], false)
  return (report.hits, report.count > cap || !report.coverage.complete)

/-- How many `.lean` files under `root` other than `exclude` mention `name` as a
whole identifier (`Search.mentionsWord`, on the text on disk). -/
def filesMentioning (root : System.FilePath) (name : String) (exclude : System.FilePath)
    (maxBytes : Nat := 2_000_000) : IO Nat := do
  let files ← Ideil.Project.Tree.walk root
  let mut n := 0
  for rel in files do
    unless rel.endsWith ".lean" do continue
    let p := root / rel
    if p == exclude then continue
    let some lines ← textLines? p maxBytes | continue
    if lines.any (Search.mentionsWord · name) then n := n + 1
  return n

/-- True if the file `p`, fully resolved, is inside the workspace whose real path is `rootReal`
(`Tree.insideReal`). It is also not in the `.git` folder of a repository there (`Tree.underGit`).
The result is `false` when it cannot be resolved (gone, a dangling link, a link cycle). -/
def insideWorkspace (rootReal : String) (p : System.FilePath) : IO Bool := do
  let some real ← Ideil.Project.ConfigDir.realPath? p.toString | return false
  return Ideil.Project.Tree.insideReal rootReal real && !Ideil.Project.Tree.underGit rootReal real

/-- Why a replace may not read or write the file `p` of the workspace whose real path is
`rootReal`, or `none` when it may (`insideWorkspace`). The reason is `no longer there` when nothing
is at `p`, not even a symbolic link (the file was deleted after the search), `a link to nothing`
for a symbolic link whose target does not exist, and `a link that cannot be followed` for one
that cannot be resolved for another reason (a loop). Otherwise it is `outside the workspace`. -/
def placeRefusal? (rootReal : String) (p : System.FilePath) : IO (Option String) := do
  if ← insideWorkspace rootReal p then return none
  if ← Ideil.Rt.IO.isLink p then
    if ← Ideil.Rt.IO.fileExists p then return some "outside the workspace"
    return some (if (← Ideil.Rt.IO.linkRefusal p) == "is a symbolic link to nothing" then
      "a link to nothing" else "a link that cannot be followed")
  if !(← Ideil.Rt.IO.fileExists p) then return some "no longer there"
  return some "outside the workspace"

/-- Replaces the hits by `r` in their files on disk under the workspace `root`. Each file is loaded
and saved one time. `$1` and `$&` are expanded when `q` is a regular expression. IDEiL skips a hit
whose line changed after the search.

IDEiL does not read or write a file whose real path is not inside the real path of `root`. The
same applies to a file in the `.git` folder of a repository there. The check runs before the file
is loaded, and again immediately before it is written. Thus a symbolic link put in after the search
cannot send a write outside the workspace. The write is `Document.saveImage` (`Rt.IO.writeChecked`).

The result is the number of files changed, the number of hits replaced, and each file in which
IDEiL did not replace all its hits (`NotReplaced`), in the order of the files. The reasons are
`no longer there`, `a link to nothing`, `a link that cannot be followed`, `outside the workspace`,
`not readable`, `read-only`, `open in an editor` (including aliases of `openPaths`),
`a carriage return without a line feed`, `cannot preserve line endings`, `changed since the search`,
`changed on disk` and `not written` for a
file that IDEiL did not change, and
`lines changed since the search` for a file that it wrote with only the hits whose lines did not
change. Thus the hits replaced and the hits that the records did not replace add up to the size of
`edits`. IDEiL never creates a file that is no longer there. -/
def replaceOnDiskReport (root : System.FilePath) (edits : Array SearchHit) (r : String)
    (q : SearchQuery := {}) (openPaths : Array System.FilePath := #[]) :
    IO (Nat × Nat × Array NotReplaced) := do
  let rootReal ← Ideil.Project.ConfigDir.canonical root.toString
  let mut files := 0
  let mut hits := 0
  let mut skipped : Array NotReplaced := #[]
  let mut masks : Std.HashSet String := {}
  for path in openPaths do
    masks := masks.insert (← fileKey path)
  for (p, hs) in Search.byFile edits do
    let skip (why : String) : NotReplaced :=
      { path := p, missed := hs.size, planned := hs.size, why }
    try
      if let some why ← placeRefusal? rootReal p then skipped := skipped.push (skip why); continue
      if openPaths.contains p || masks.contains (← fileKey p) then
        skipped := skipped.push (skip "open in an editor"); continue
      let .read d b raw ← Document.loadExact p
        | skipped := skipped.push (skip "not readable"); continue
      if d.leanDiffers then
        skipped := skipped.push (skip "a carriage return without a line feed"); continue
      let (lines, n) := Search.replaceHits b.lines hs r q
      if n == 0 then skipped := skipped.push (skip "changed since the search"); continue
      let x := Document.decodeLayout raw true
      let .ok image := Document.FileImage.prepare { x with lines }
        | skipped := skipped.push (skip "cannot preserve line endings"); continue
      let result ← Document.publicationLock.atomically do
        if let some why ← placeRefusal? rootReal p then return Except.error why
        if masks.contains (← fileKey p) then return .error "open in an editor"
        unless ← Ideil.Rt.IO.sysWritable p.toString do return .error "read-only"
        match ← d.saveImage ⟨0, p, 0⟩ image (create := false) with
        | .ok _ => return .ok ()
        | .error .absent => return .error "no longer there"
        | .error _ => return .error "changed on disk"
      match result with
      | .ok _ =>
        files := files + 1; hits := hits + n
        if n < hs.size then
          skipped := skipped.push
            { path := p, missed := hs.size - n, planned := hs.size,
              why := "lines changed since the search" }
      | .error why => skipped := skipped.push (skip why)
    catch _ => skipped := skipped.push (skip "not written")
  return (files, hits, skipped)

/-- `replaceOnDiskReport` without the files that it did not change: the number of files changed
and the number of hits replaced. -/
def replaceOnDisk (root : System.FilePath) (edits : Array SearchHit) (r : String)
    (q : SearchQuery := {}) : IO (Nat × Nat) := do
  let (files, hits, _) ← replaceOnDiskReport root edits r q
  return (files, hits)

end Ideil.Project.Search

namespace Ideil.Project.Search

/-! ## Where is declaration `name`? -/

/-- Finds the declaration `name` (fully qualified, as the manifest writes it) in the `.lean` files
under `root` (`Search.declLine?` for each file, in path order). The result is the first file that
declares `name` itself, else the first weak match, as `(path, 0-based line)`. -/
def findDecl (root : System.FilePath) (name : String) (maxBytes : Nat := 2_000_000) :
    IO (Option (System.FilePath × Nat)) := do
  if name.isEmpty then return none
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let mut weak : Option (System.FilePath × Nat) := none
  for rel in files do
    unless rel.endsWith ".lean" do continue
    let p := root / rel
    let some lines ← textLines? p maxBytes | continue
    match Ideil.UI.Search.declLine? lines name with
    | some (i, true) => return some (p, i)
    | some (i, false) => if weak.isNone then weak := some (p, i)
    | none => pure ()
  return weak

end Ideil.Project.Search

namespace Ideil.Project.Search

/-! ## Every `sorry` of the workspace (the panel's Sorries tab) -/

open Ideil.UI in
/-- The `sorry` hits of the `.lean` files under `root` (`Tree.walk`, which skips `.lake`, `.git` and
hidden files). IDEiL scans them with `Sorries.scanLines`, which skips comments and strings. Each
hit carries the name of its enclosing declaration. The hits are sorted by path, at most `cap`. -/
def sorryHits (root : System.FilePath) (cap : Nat := 5000) (maxBytes : Nat := 2_000_000) :
    IO (Array SorryHit) := do
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let mut out : Array SorryHit := #[]
  for rel in files do
    unless rel.endsWith ".lean" do continue
    if out.size ≥ cap then break
    let p := root / rel
    let some lines ← textLines? p maxBytes | continue
    for (l, c) in Sorries.scanLines lines do
      out := out.push { path := p, line := l, col := c, text := lines.getD l "",
                        decl := Sorries.declBefore lines l }
  return out

end Ideil.Project.Search
