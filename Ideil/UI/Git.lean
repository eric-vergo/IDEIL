/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Theme
import Ideil.Core.Path

/-!
# Git marks: the pure side

* `parseStatus` reads `git status --porcelain=v1 -z -b`: the branch header, and one `GitMark` for
  each path, relative to the top level of the repository.
* `parseHunks` reads `git diff -U0`: one `Hunk` for each `@@ -a,b +c,d @@` header.
* `gutterMark` tells what the editor gutter shows on a line (`▎` added or modified, `▔` where lines
  were deleted).

`GitState` is the view of the repository that the reducer has (`State.git`). The IO side is
`Ideil/Project/Git.lean`, and the reducer is `Ideil/UI/RunGit.lean`.

The hunk menu of the gutter works on the same hunks. It uses `hunkAt` (the hunk under a gutter
mark), `oldStart`, `hunkSummary` (Show diff) and `revertHunk` (Revert hunk).

## References

* `docs/design/git-marks.md`: git integration.
-/

namespace Ideil.UI

open Ideil.Term

/-- The state of a file in `git status` (index and work tree folded into one mark). -/
inductive GitMark where
  /-- Changed in the index or the work tree. -/
  | modified
  /-- Added to the index. -/
  | added
  /-- Not tracked (`??`). -/
  | untracked
  /-- Deleted in the index or the work tree. -/
  | deleted
  /-- Renamed or copied (shown for the new path). -/
  | renamed
  /-- A merge conflict (`U` on one of the two sides, `AA`, `DD`). -/
  | conflict
deriving Repr, BEq, Inhabited

namespace GitMark

/-- The suffix letter in the tree. -/
def glyph : GitMark → Char
  | modified => 'M' | added => 'A' | untracked => '?' | deleted => 'D' | renamed => 'R'
  | conflict => '!'

/-- The style of the suffix in the tree. Added and untracked are green, modified and renamed are in
the modified color, and deleted and conflict are red. -/
def style (th : Theme) : GitMark → Style
  | modified | renamed => th.gitModified
  | added | untracked => th.gitAdded
  | deleted | conflict => th.gitDeleted

/-- The color of the name and the letter of a file in the file tree (the `gitDecoration.*` colors
of VS Code). It is `git.tree*`, else the gutter color of the same kind (`style`). -/
def treeFg (th : Theme) : GitMark → Color
  | modified | renamed => th.fgOr .gitTreeModified th.gitModified.fg
  | added => th.fgOr .gitTreeAdded th.gitAdded.fg
  | untracked => th.fgOr .gitTreeUntracked th.gitAdded.fg
  | deleted => th.fgOr .gitTreeDeleted th.gitDeleted.fg
  | conflict => th.fgOr .gitTreeConflict th.gitDeleted.fg

/-- The color of a folder that holds changes in the file tree (its name and its `•`). It applies
when the marks of its children are not known, and it is the modified color. -/
def dirFg (th : Theme) : Color := th.fgOr .gitTreeModified th.gitModified.fg

/-- How important a mark is when a folder takes the color of its most important child. The order
is a conflict, then deleted, then modified (and renamed), then added, then untracked. The git
extension of VS Code ranks a conflict above a modified file above the rest (`Resource.priority`:
4, 2, 1). A folder shows the decoration of its most important child. Where that ranking has a tie
(deleted against modified, added against untracked), deleted and added come first here. -/
def weight : GitMark → Nat
  | conflict => 5
  | deleted => 4
  | modified | renamed => 3
  | added => 2
  | untracked => 1

/-- True if `git diff HEAD` has something to say about the file (the others get no gutter marks). -/
def diffable : GitMark → Bool
  | modified | added | renamed => true
  | _ => false

/-- The mark of a porcelain `XY` pair. It is `none` for ignored entries (`!!`). -/
def ofXY (x y : Char) : Option GitMark :=
  if x == '?' && y == '?' then some .untracked
  else if x == '!' && y == '!' then none
  else if x == 'U' || y == 'U' || (x == 'A' && y == 'A') || (x == 'D' && y == 'D') then
    some .conflict
  else if x == 'R' || y == 'R' || x == 'C' then some .renamed
  else if x == 'A' then some .added
  else if x == 'D' || y == 'D' then some .deleted
  else some .modified

end GitMark

/-- One `@@ -a,b +c,d @@` hunk of `git diff -U0` (1-based `newStart`). A pure deletion has
`newCount = 0`, and `newStart` is the line after which the lines were. -/
structure Hunk where
  /-- The first new line (1-based). For a pure deletion, it is the line after which the lines were.
  -/
  newStart : Nat
  /-- The number of new lines (0: a pure deletion). -/
  newCount : Nat
  /-- The number of old lines (0: a pure addition). -/
  oldCount : Nat
deriving Repr, BEq, Inhabited

/-- What the gutter shows on a line. -/
inductive GutterMark where
  /-- The line was added. -/
  | added
  /-- The line was changed. -/
  | modified
  /-- Lines were deleted immediately above this one (or after the last line). -/
  | deleted
deriving Repr, BEq, Inhabited

namespace GutterMark

/-- The gutter glyph: `▎` for added and modified lines, `▔` (on the top edge of the line) for a
deletion. -/
def glyph : GutterMark → Char
  | deleted => '▔'
  | _ => '▎'

/-- The style of the gutter mark: added is green, modified is in the modified color, deleted is
red. -/
def style (th : Theme) : GutterMark → Style
  | added => th.gitAdded
  | modified => th.gitModified
  | deleted => th.gitDeleted

end GutterMark

namespace Git

/-- The branch of a `## …` header:

* `main` from `## main...origin/main [ahead 1]`;
* `main` from `## No commits yet on main` (or `## Initial commit on main`);
* `none` when detached (`## HEAD (no branch)`). -/
def branchOf (header : String) : Option String :=
  let h := (header.drop 3).toString
  let h := if h.startsWith "No commits yet on " then (h.drop 18).toString
    else if h.startsWith "Initial commit on " then (h.drop 18).toString else h
  if h.startsWith "HEAD (no branch)" then none
  else
    let b := (h.splitOn "...").headD h
    let b := (b.splitOn " ").headD b
    if b.isEmpty then none else some b

/-- Parses `git status --porcelain=v1 -z -b`. It gives the branch (`none` when detached or with no
header), and (path relative to the top level, mark) for each entry. A rename (`R  new\0old\0`) is
one entry for the new path, and the old path is skipped. An untracked directory (`?? dir/`) is
listed without its slash. -/
def parseStatus (out : String) : Option String × Array (String × GitMark) := Id.run do
  let fields := (out.splitOn "\x00").toArray
  let mut branch : Option String := none
  let mut entries : Array (String × GitMark) := #[]
  let mut i := 0
  while i < fields.size do
    let f := fields[i]!
    i := i + 1
    if f.startsWith "## " then
      branch := branchOf f
      continue
    let cs := f.toList
    if cs.length < 4 then continue
    let x := cs[0]!
    let y := cs[1]!
    let path := String.ofList (cs.drop 3)
    let path := if path.endsWith "/" then (path.dropEnd 1).toString else path
    -- renames and copies carry the source path in the next field
    if x == 'R' || x == 'C' || y == 'R' || y == 'C' then i := i + 1
    if let some m := GitMark.ofXY x y then entries := entries.push (path, m)
  return (branch, entries)

/-- `a` or `a,b` of a hunk header (the default of `b` is 1). -/
private def range (s : String) : Option (Nat × Nat) :=
  match s.splitOn "," with
  | [a] => a.toNat?.map (·, 1)
  | [a, b] => do return (← a.toNat?, ← b.toNat?)
  | _ => none

/-- Parses the `@@ -a,b +c,d @@` headers of `git diff -U0`. -/
def parseHunks (diff : String) : Array Hunk := Id.run do
  let mut hs : Array Hunk := #[]
  for l in diff.splitOn "\n" do
    unless l.startsWith "@@ -" do continue
    match l.splitOn " " with
    | _ :: o :: n :: _ =>
      if let (some (_, oc), some (ns, nc)) :=
          (range (o.drop 1).toString, range (n.drop 1).toString) then
        hs := hs.push { newStart := ns, newCount := nc, oldCount := oc }
    | _ => pure ()
  return hs

/-- The gutter mark of 0-based buffer `line`:

* in the new lines of a hunk, `added` (no old lines) or `modified`;
* `deleted` on line `newStart` of a pure deletion (0-based, the line below the gap: `▔` is on its
  top edge);
* `deleted` on the last line (`lines - 1`) when the deletion was at the end of the file. -/
def gutterMark (hunks : Array Hunk) (line : Nat) (lines : Nat := 0) : Option GutterMark :=
  let inHunk := hunks.find? fun h =>
    h.newCount > 0 && h.newStart ≤ line + 1 && line + 1 < h.newStart + h.newCount
  match inHunk with
  | some h => some (if h.oldCount == 0 then .added else .modified)
  | none =>
    if hunks.any (fun h => h.newCount == 0 &&
        (h.newStart == line || (lines > 0 && line + 1 == lines && h.newStart ≥ lines))) then
      some .deleted
    else none

/-! ### The hunk menu of the gutter -/

/-- The index of the hunk whose gutter mark 0-based `line` carries. The rule is that of
`gutterMark`: the mark is in the new lines of the hunk. For a pure deletion, it is on line
`newStart`, or on the last line when the deletion was at the end of the file. -/
def hunkAt (hunks : Array Hunk) (line : Nat) (lines : Nat := 0) : Option Nat :=
  match hunks.findIdx? (fun h =>
      h.newCount > 0 && h.newStart ≤ line + 1 && line + 1 < h.newStart + h.newCount) with
  | some i => some i
  | none => hunks.findIdx? fun h => h.newCount == 0 &&
      (h.newStart == line || (lines > 0 && line + 1 == lines && h.newStart ≥ lines))

/-- The 1-based start of the old lines of hunk `i` at HEAD. It is its new start minus the net lines
that the hunks before it added (`-U0` hunks come in file order). A pure deletion is after new line
`newStart`, so its old lines start one line later. -/
def oldStart (hunks : Array Hunk) (i : Nat) : Nat := Id.run do
  let mut delta : Int := 0
  for j in [0:min i hunks.size] do
    let h := hunks[j]!
    delta := delta + Int.ofNat h.newCount - Int.ofNat h.oldCount
  let h := hunks.getD i default
  let ns := if h.newCount == 0 then h.newStart + 1 else h.newStart
  Int.toNat (Int.ofNat ns - delta)

/-- The one-line summary of hunk `i` for `Show diff`. -/
def hunkSummary (hunks : Array Hunk) (i : Nat) : String :=
  let h := hunks.getD i default
  let plural (n : Nat) := if n == 1 then "" else "s"
  if h.oldCount == 0 then
    s!"Hunk: {h.newCount} line{plural h.newCount} added at {h.newStart} (not at HEAD)"
  else if h.newCount == 0 then
    s!"Hunk: {h.oldCount} line{plural h.oldCount} deleted after line {h.newStart} \
      (HEAD lines {oldStart hunks i}–{oldStart hunks i + h.oldCount - 1})"
  else
    s!"Hunk: lines {h.newStart}–{h.newStart + h.newCount - 1} changed \
      (HEAD lines {oldStart hunks i}–{oldStart hunks i + h.oldCount - 1}, \
      {h.oldCount} line{plural h.oldCount})"

/-- `Revert hunk`. It puts the HEAD lines of hunk `i` back instead of its new lines in `buf`. `head`
is the file at HEAD, and `buf` is the saved text that the hunks describe. It gives the new buffer
lines and the 0-based line for the cursor. It is `none` when the hunk is out of range. -/
def revertHunk (hunks : Array Hunk) (i : Nat) (head buf : Array String) :
    Option (Array String × Nat) := do
  let h ← hunks[i]?
  let os := oldStart hunks i
  if os == 0 then none
  let old := (head.extract (os - 1) (os - 1 + h.oldCount))
  if old.size != h.oldCount then none
  -- the new lines: [newStart - 1, newStart - 1 + newCount) 0-based; a deletion inserts after line
  -- newStart
  let from_ := if h.newCount == 0 then h.newStart else h.newStart - 1
  if from_ > buf.size then none
  let after := buf.extract (from_ + h.newCount) buf.size
  let lines := buf.extract 0 from_ ++ old ++ after
  let lines := if lines.isEmpty then #[""] else lines
  return (lines, min from_ (lines.size - 1))

/-- The directories strictly between `root` and each marked path, each with the mark of its most
important child (`GitMark.weight`). This gives the color of a folder that holds changes. -/
def dirMarksOf (root : System.FilePath) (entries : Array (System.FilePath × GitMark)) :
    Array (System.FilePath × GitMark) := Id.run do
  let mut ds : Array (System.FilePath × GitMark) := #[]
  for (p, m) in entries do
    let some rel := Ideil.Core.Path.relTo? p root | continue
    let parts := rel.splitOn "/"
    let mut cur := root
    for part in parts.dropLast do
      cur := cur / part
      match ds.findIdx? (·.1 == cur) with
      | some i => if m.weight > ds[i]!.2.weight then ds := ds.set! i (cur, m)
      | none => ds := ds.push (cur, m)
  return ds

/-- The directories strictly between `root` and each marked path (the `•` of the tree). -/
def dirsOf (root : System.FilePath) (paths : Array System.FilePath) :
    Array System.FilePath := Id.run do
  let mut ds : Array System.FilePath := #[]
  for p in paths do
    let some rel := Ideil.Core.Path.relTo? p root | continue
    let parts := rel.splitOn "/"
    let mut cur := root
    for part in parts.dropLast do
      cur := cur / part
      unless ds.contains cur do ds := ds.push cur
  return ds

end Git

/-- What a status job answered. `ok = false` means that it is not a repository (or that git
failed). `missing` means that IDEiL cannot run the `git` program (git is then off for the
session). `entries` are absolute. -/
structure GitAnswer where
  /-- True if IDEiL read the status (a repository, and git ran). -/
  ok : Bool := false
  /-- True if IDEiL cannot run the `git` program. -/
  missing : Bool := false
  /-- The branch (`""`: detached, or no header). -/
  branch : String := ""
  /-- The marked paths (absolute) and their marks. -/
  entries : Array (System.FilePath × GitMark) := #[]
deriving Repr, BEq, Inhabited

/-- The git state of the reducer (`State.git`). -/
structure GitState where
  /-- True if `IDEIL_GIT` is not `off` and `git` was found. -/
  enabled : Bool := false
  /-- The tree root of the last good status (`none`: not a repository, or not asked yet). -/
  root? : Option System.FilePath := none
  /-- The current branch (`""`: detached or unknown). -/
  branch : String := ""
  /-- The marked files (absolute paths). -/
  marks : Array (System.FilePath × GitMark) := #[]
  /-- The directories with a marked item below them. -/
  dirs : Array System.FilePath := #[]
  /-- Those directories, with the mark of their most important child (`Git.dirMarksOf`). A
  directory that is not here takes the modified color (`GitMark.dirFg`). -/
  dirMarks : Array (System.FilePath × GitMark) := #[]
  /-- The status job in progress. -/
  pending : Option Nat := none
  /-- The id that the next status job gets. -/
  nextId : Nat := 1
  /-- True if a status is wanted (first frame, save, focus, F5, …). `gitKick` sends it. -/
  want : Bool := true
  /-- True if a status was wanted while one was in progress. Then IDEiL asks again when it answers
  (the requests merge). -/
  again : Bool := false
  /-- The diff job in progress: (id, absolute path). -/
  diffPending : Option (Nat × System.FilePath) := none
  /-- The commit to run when `git add -- <file>` was successful (message, file). -/
  commitAfterAdd : Option (String × System.FilePath) := none
  /-- The untracked file that IDEiL itself staged for a commit. IDEiL unstages it again when that
  commit fails, so the index is as before the attempt. -/
  stagedForCommit : Option System.FilePath := none
deriving Repr, BEq, Inhabited

namespace GitState

/-- The mark of `p` (absolute), or `none` when it has none. -/
def markOf (g : GitState) (p : System.FilePath) : Option GitMark :=
  (g.marks.find? (·.1 == p)).map (·.2)

/-- The tree color of directory `p` when it holds changes (`none`: it holds none). It is the color
of its most important child (`dirMarks`), else the modified color. -/
def dirFg? (g : GitState) (th : Theme) (p : System.FilePath) : Option Color :=
  match g.dirMarks.find? (·.1 == p) with
  | some (_, m) => some (m.treeFg th)
  | none => if g.dirs.contains p then some (GitMark.dirFg th) else none

end GitState

/-- Why a git command failed, from its output. It is the first line that git marks as the reason
(`fatal:`, `error:`, `nothing to commit…`, `no changes added…`, `nothing added…`). Else it is the
last line that is not empty (git prints the context first: `On branch …`). Else it is `""`. -/
def Git.failReason (out : String) : String :=
  let ls := ((out.splitOn "\n").map (·.trimAscii.toString)).filter (!·.isEmpty)
  let marked (l : String) := ["fatal:", "error:", "nothing to commit", "no changes added",
    "nothing added"].any fun p => l.startsWith p
  match ls.find? marked with
  | some l => l
  | none => ls.getLast?.getD ""

end Ideil.UI
