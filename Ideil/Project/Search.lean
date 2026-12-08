/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Project.Document
import Ideil.Project.Tree
import Ideil.UI.Search
import Ideil.UI.Sorries

/-!
# Project-wide search and replace: the file system side

`searchFiles` walks the workspace (`Tree.walk`, which skips `.lake`, `.git`, `node_modules` and the
hidden suffixes). It runs the search of the find bar (`Search.inLines`) over each text file. It
skips a file over `maxBytes`, a file with a NUL byte in its first 8 KiB, and a file that is not
valid UTF-8. It gives its hits in batches when it runs (`Progress`). It stops at `cap` hits (the
20,000 of VS Code), and early when `live` says that a newer search started.

`replaceOnDisk` loads each file with `Document.load` and writes it with `Document.save`. Thus the
end-of-line sequence of the file and the final newline stay as they were (a file with mixed line
ends is written with the sequence that most of its line ends use, as an editor tab saves it). It
does not write a file that Lean reads as a different text than its buffer
(`Document.leanDiffers`, a `\r` that no `\n` follows): a save of it changes lines without a hit,
so the file is left to its tab, and reported with the reason. The
shell runs both on a job thread (`App.runCmd`). The module also finds where a declaration is defined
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

/-- The buffer lines of a text file, or `none` (too big, binary, not UTF-8, unreadable). -/
def textLines? (p : System.FilePath) (maxBytes : Nat) : IO (Option (Array String)) := do
  try
    let st ← Ideil.Rt.IO.stat p
    if st.size > maxBytes then return none
    let b ← Ideil.Rt.IO.readBytes p
    if looksBinary b || Ideil.Rt.IO.firstInvalidUtf8 b < b.size then return none
    let some raw := String.fromUTF8? b | return none
    return some (Document.decode raw).buf.lines
  catch _ => return none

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

/-- The hits of `q` under `root` (absolute paths), sorted by path, at most `cap`. The flag says that
the result is not complete. This occurs when the cap was reached, or when the step budget of a
regular expression stopped a line early. The search then continues with the next files.

With `emit`, the search gives the hits when it runs. It gives the first as soon as a file has
any, then at most every `everyMs`. The answer then holds only the hits that it did not give.
`traceId` names the search in the trace. -/
def searchFiles (root : System.FilePath) (q : SearchQuery) (cap : Nat := Search.cap)
    (maxBytes : Nat := 2_000_000) (live : IO Bool := pure true)
    (emit : Option (Progress → IO Unit) := none) (everyMs : Nat := 10) (traceId : Nat := 0) :
    IO (Array SearchHit × Bool) := do
  if q.text.isEmpty || q.error?.isSome then return (#[], false)
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let compiled := q.compiled?  -- once per query, not per file
  let total := files.size
  let mut out : Array SearchHit := #[]  -- not handed on yet
  let mut count := 0  -- every hit so far
  let mut short := false
  let mut done := 0
  let mut sent := false
  let mut lastAt ← IO.monoMsNow
  let mut tenth := false
  for rel in files do
    if !(← live) then break
    let p := root / rel
    done := done + 1
    if !tenth && done * 10 ≥ total then
      tenth := true
      trace traceId "tenth" done total count
    let some lines ← textLines? p maxBytes | continue
    let (hs, cut, s) := Search.inLinesCut p lines q (cap - count) compiled
    out := out ++ hs
    count := count + hs.size
    short := short || s
    -- at the cap the next file is searched with limit 0: any match there sets `cut`
    if cut then
      trace traceId "done" done total count
      return (Search.sortHits out, true)
    if let some f := emit then
      let now ← IO.monoMsNow
      if !out.isEmpty && (!sent || now ≥ lastAt + everyMs) then
        trace traceId "batch" done total count
        f { hits := Search.sortHits out, upTo := p, done, total }
        out := #[]
        sent := true
        lastAt := now
  trace traceId "done" done total count
  return (Search.sortHits out, short)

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
cannot send a write outside the workspace. The write is `Document.save` (`Rt.IO.writeChecked`).

The result is the number of files changed, the number of hits replaced, and each file in which
IDEiL did not replace all its hits (`NotReplaced`), in the order of the files. The reasons are
`no longer there`, `a link to nothing`, `a link that cannot be followed`, `outside the workspace`,
`not readable`, `read-only`, `changed since the search`, `changed on disk` and `not written` for a
file that IDEiL did not change, and
`lines changed since the search` for a file that it wrote with only the hits whose lines did not
change. Thus the hits replaced and the hits that the records did not replace add up to the size of
`edits`. IDEiL never creates a file that is no longer there. -/
def replaceOnDiskReport (root : System.FilePath) (edits : Array SearchHit) (r : String)
    (q : SearchQuery := {}) : IO (Nat × Nat × Array NotReplaced) := do
  let rootReal ← Ideil.Project.ConfigDir.canonical root.toString
  let mut files := 0
  let mut hits := 0
  let mut skipped : Array NotReplaced := #[]
  for (p, hs) in Search.byFile edits do
    let skip (why : String) : NotReplaced :=
      { path := p, missed := hs.size, planned := hs.size, why }
    try
      if let some why ← placeRefusal? rootReal p then skipped := skipped.push (skip why); continue
      let (d, b) ← Document.load p
      if d.loadError.isSome then skipped := skipped.push (skip "not readable"); continue
      -- a save of such a file also changes line ends that no hit is in: left to its tab
      if d.leanDiffers then
        skipped := skipped.push (skip "a carriage return without a line feed"); continue
      let (lines, n) := Search.replaceHits b.lines hs r q
      if n == 0 then skipped := skipped.push (skip "changed since the search"); continue
      if let some why ← placeRefusal? rootReal p then skipped := skipped.push (skip why); continue
      -- (`writeChecked` refuses such a file too; this names the reason)
      unless ← Ideil.Rt.IO.sysWritable p.toString do
        skipped := skipped.push (skip "read-only"); continue
      match ← Document.save d { b with lines } (create := false) with
      | .saved _ =>
        files := files + 1; hits := hits + n
        if n < hs.size then
          skipped := skipped.push
            { path := p, missed := hs.size - n, planned := hs.size,
              why := "lines changed since the search" }
      | .changedOnDisk .absent => skipped := skipped.push (skip "no longer there")
      | .changedOnDisk _ => skipped := skipped.push (skip "changed on disk")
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
