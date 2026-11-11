import Ideil.Rt.IO
import Ideil.Core.Document
import Ideil.Project.Tree
import Ideil.UI.Search
import Ideil.UI.Sorries  -- round 4 B5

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
def searchFiles (root : System.FilePath) (q : SearchQuery) (cap : Nat := 2000)
    (maxBytes : Nat := 2_000_000) (live : IO Bool := pure true) : IO (Array SearchHit × Bool) := do
  if q.text.isEmpty || q.error?.isSome then return (#[], false)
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

/-- Replace the hits by `r` in their files on disk (each file loaded and saved once; `$1` / `$&`
expanded when `q` is a regular expression). A hit whose line changed since the search is skipped.
Returns the number of files changed and of hits replaced. -/
def replaceOnDisk (edits : Array SearchHit) (r : String) (q : SearchQuery := {}) : IO (Nat × Nat) := do
  let mut files := 0
  let mut hits := 0
  for (p, hs) in Search.byFile edits do
    try
      let (d, b) ← Document.load p
      if d.loadError.isSome then continue
      let (lines, n) := Search.replaceHits b.lines hs r q
      if n == 0 then continue
      match ← Document.save d { b with lines } with
      | .saved _ => files := files + 1; hits := hits + n
      | .changedOnDisk => pure ()
    catch _ => pure ()
  return (files, hits)

end Ideil.Project.Search

namespace Ideil.Project.Search

/-! ## Round 4 B2: where is declaration `name`? (the blueprint reader's `Lean:` links) -/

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

/-- Find the declaration `name` (fully qualified, as the manifest writes it) in the `.lean` files
under `root`: a line declaring `name` itself, or the last components of `name` inside the matching
`namespace` nesting; failing that, a line declaring its last component anywhere. `(path, 0-based
line)`. -/
def findDecl (root : System.FilePath) (name : String) (maxBytes : Nat := 2_000_000) : IO (Option (System.FilePath × Nat)) := do
  if name.isEmpty then return none
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let last := (name.splitOn ".").getLast!
  let mut weak : Option (System.FilePath × Nat) := none
  for rel in files do
    unless rel.endsWith ".lean" do continue
    let p := root / rel
    let some lines ← textLines? p maxBytes | continue
    let mut ns : List String := []
    for (ln, i) in lines.zipIdx do
      if let some (opens, n) := nsChange ln then
        if opens then ns := n :: ns
        else ns := match ns with | top :: rest => if top == n then rest else ns | [] => ns
        continue
      let some d := declaredName? ln | continue
      if d == name then return some (p, i)
      let full := if ns.isEmpty then d else ".".intercalate (ns.reverse) ++ "." ++ d
      if full == name then return some (p, i)
      -- `theorem foo` inside `namespace A.B` when the manifest says `A.B.foo` is covered above;
      -- `_root_.X` and partial matches on the last component are the weak fallback
      if weak.isNone && (d == last || d.endsWith ("." ++ last)) then weak := some (p, i)
  return weak

end Ideil.Project.Search

namespace Ideil.Project.Search

/-! ## Round 4 B5: every `sorry` of the workspace (the panel's Sorries tab) -/

open Ideil.UI in
/-- The `sorry` hits of the `.lean` files under `root` (`Tree.walk`: `.lake`, `.git`, hidden
files skipped), scanned with `Sorries.scanLines` (comments and strings skipped); each hit carries
its enclosing declaration's name. Sorted by path; at most `cap` hits. -/
def sorryHits (root : System.FilePath) (cap : Nat := 5000) (maxBytes : Nat := 2_000_000) : IO (Array SorryHit) := do
  let files ← Ideil.Project.Tree.walk root
  let files := files.qsort (· < ·)
  let mut out : Array SorryHit := #[]
  for rel in files do
    unless rel.endsWith ".lean" do continue
    if out.size ≥ cap then break
    let p := root / rel
    let some lines ← textLines? p maxBytes | continue
    for (l, c) in Sorries.scanLines lines do
      out := out.push { path := p, line := l, col := c, text := lines.getD l "", decl := Sorries.declBefore lines l }
  return out

end Ideil.Project.Search
