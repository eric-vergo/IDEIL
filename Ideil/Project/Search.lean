import Ideil.Rt.IO
import Ideil.Core.Document
import Ideil.Project.Tree
import Ideil.UI.Search

/-!
# Project-wide search and replace: the file system side (WP3-U5)

`searchFiles` walks the workspace (`Tree.walk`, which skips `.lake`, `.git`, `node_modules` and
the hidden suffixes) and runs the find bar's search (`Search.inLines`) over every text file: a
file over `maxBytes`, with a NUL byte in its first 8 KiB, or not valid UTF-8 is skipped. It stops
at `cap` hits, and early when `live` says a newer search started. `replaceOnDisk` loads each file
with `Document.load` and writes it with `Document.save`, so CRLF line endings and the final
newline stay as they were. The shell runs both on a job thread (`App.runCmd`).
-/

namespace Ideil.Project.Search

open Ideil.Core Ideil.UI

/-- The id of the newest search job; an older job stops at its next file. -/
initialize latest : IO.Ref Nat ← IO.mkRef 0

/-- Whether `b` looks like a binary file: a NUL byte in its first 8 KiB. -/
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
    let (buf, _) := Document.parse (Document.toLf (Document.detectCrlf raw) raw)
    return some buf.lines
  catch _ => return none

/-- The hits of `q` under `root` (absolute paths), sorted by path, at most `cap`; the flag says
the cap was reached. -/
def searchFiles (root : System.FilePath) (q : String) (cap : Nat := 2000)
    (maxBytes : Nat := 2_000_000) (live : IO Bool := pure true) : IO (Array SearchHit × Bool) := do
  if q.isEmpty then return (#[], false)
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let mut out : Array SearchHit := #[]
  for rel in files do
    if !(← live) then break
    let p := root / rel
    let some lines ← textLines? p maxBytes | continue
    let (hs, cut) := Search.inLines p lines q (cap - out.size)
    out := out ++ hs
    -- at the cap the next file is searched with limit 0: any match there sets `cut`
    if cut then return (Search.sortHits out, true)
  return (Search.sortHits out, false)

/-- F (QA6-503): how many `.lean` files under `root` other than `exclude` mention `name` as a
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

/-- Replace the hits by `r` in their files on disk (each file loaded and saved once). A hit whose
line changed since the search is skipped. Returns the number of files changed and of hits
replaced. -/
def replaceOnDisk (edits : Array SearchHit) (r : String) : IO (Nat × Nat) := do
  let mut files := 0
  let mut hits := 0
  for (p, hs) in Search.byFile edits do
    try
      let (d, b) ← Document.load p
      if d.loadError.isSome then continue
      let (lines, n) := Search.replaceHits b.lines hs r
      if n == 0 then continue
      match ← Document.save d { b with lines } with
      | .saved _ => files := files + 1; hits := hits + n
      | .changedOnDisk => pure ()
    catch _ => pure ()
  return (files, hits)

end Ideil.Project.Search
