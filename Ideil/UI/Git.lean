/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Theme
import Ideil.Core.Path

/-!
# Git marks: the pure side

`parseStatus` reads `git status --porcelain=v1 -z -b` (the branch header and one `GitMark` per
path, relative to the repository's top level), `parseHunks` reads `git diff -U0` (one `Hunk` per
`@@ -a,b +c,d @@` header), `gutterMark` says what the editor gutter shows on a line (`▎` added /
modified, `▔` where lines were deleted). `GitState` is the reducer's view of the repository
(`State.git`); the IO side is `Ideil/Project/Git.lean`, the reducer `Ideil/UI/RunGit.lean`.

The gutter's hunk menu works on the same hunks: `hunkAt` (the hunk under a gutter mark),
`oldStart`, `hunkSummary` (Show diff) and `revertHunk` (Revert hunk).

## References

* `docs/decisions/WP3-U6-git.md`: git integration.
-/

namespace Ideil.UI

open Ideil.Term

/-- A file's state in `git status` (index and work tree folded into one mark). -/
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
  /-- A merge conflict (`U` on either side, `AA`, `DD`). -/
  | conflict
deriving Repr, BEq, Inhabited

namespace GitMark

/-- The tree suffix letter. -/
def glyph : GitMark → Char
  | modified => 'M' | added => 'A' | untracked => '?' | deleted => 'D' | renamed => 'R'
  | conflict => '!'

/-- The tree suffix style: added / untracked green, modified / renamed in the modified colour,
deleted / conflict red. -/
def style (th : Theme) : GitMark → Style
  | modified | renamed => th.gitModified
  | added | untracked => th.gitAdded
  | deleted | conflict => th.gitDeleted

/-- The colour of a file's name and letter in the file tree (VS Code's `gitDecoration.*`
colours): `git.tree*`, else the gutter's colour of the same kind (`style`). -/
def treeFg (th : Theme) : GitMark → Color
  | modified | renamed => th.fgOr .gitTreeModified th.gitModified.fg
  | added => th.fgOr .gitTreeAdded th.gitAdded.fg
  | untracked => th.fgOr .gitTreeUntracked th.gitAdded.fg
  | deleted => th.fgOr .gitTreeDeleted th.gitDeleted.fg
  | conflict => th.fgOr .gitTreeConflict th.gitDeleted.fg

/-- The colour of a folder holding changes, in the file tree (its name and its `•`), when its
children's marks are not known: the modified colour. -/
def dirFg (th : Theme) : Color := th.fgOr .gitTreeModified th.gitModified.fg

/-- How important a mark is when a folder takes the colour of its most important child: a
conflict, then deleted, then modified (and renamed), then added, then untracked. VS Code's git
extension ranks a conflict above a modified file above the rest (`Resource.priority`: 4, 2, 1), and
a folder shows its most important child's decoration; where that ranking ties (deleted against
modified, added against untracked), deleted and added come first here. -/
def weight : GitMark → Nat
  | conflict => 5
  | deleted => 4
  | modified | renamed => 3
  | added => 2
  | untracked => 1

/-- `git diff HEAD` has something to say about the file (the others get no gutter marks). -/
def diffable : GitMark → Bool
  | modified | added | renamed => true
  | _ => false

/-- The mark of a porcelain `XY` pair; `none` for ignored entries (`!!`). -/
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

/-- One `@@ -a,b +c,d @@` hunk of `git diff -U0` (1-based `newStart`; a pure deletion has
`newCount = 0` and `newStart` = the line after which the lines went). -/
structure Hunk where
  /-- The first new line (1-based; for a pure deletion the line after which lines went). -/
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
  /-- Lines were deleted just above this one (or after the last line). -/
  | deleted
deriving Repr, BEq, Inhabited

namespace GutterMark

/-- The gutter glyph: `▎` for added and modified lines, `▔` (on the line's top edge) for a
deletion. -/
def glyph : GutterMark → Char
  | deleted => '▔'
  | _ => '▎'

/-- The gutter mark's style: added green, modified in the modified colour, deleted red. -/
def style (th : Theme) : GutterMark → Style
  | added => th.gitAdded
  | modified => th.gitModified
  | deleted => th.gitDeleted

end GutterMark

namespace Git

/-- The branch of a `## …` header: `main` from `## main...origin/main [ahead 1]`, `main` from
`## No commits yet on main` (or `## Initial commit on main`); `none` when detached
(`## HEAD (no branch)`). -/
def branchOf (header : String) : Option String :=
  let h := (header.drop 3).toString
  let h := if h.startsWith "No commits yet on " then (h.drop 18).toString
    else if h.startsWith "Initial commit on " then (h.drop 18).toString else h
  if h.startsWith "HEAD (no branch)" then none
  else
    let b := (h.splitOn "...").headD h
    let b := (b.splitOn " ").headD b
    if b.isEmpty then none else some b

/-- Parse `git status --porcelain=v1 -z -b`: the branch (`none` when detached or no header)
and (path relative to the top level, mark) for each entry. A rename (`R  new\0old\0`) is one
entry for the new path (the old one is skipped). An untracked directory (`?? dir/`) is listed
without its slash. -/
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

/-- `a` or `a,b` of a hunk header (`b` defaults to 1). -/
private def range (s : String) : Option (Nat × Nat) :=
  match s.splitOn "," with
  | [a] => a.toNat?.map (·, 1)
  | [a, b] => do return (← a.toNat?, ← b.toNat?)
  | _ => none

/-- Parse the `@@ -a,b +c,d @@` headers of `git diff -U0`. -/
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

/-- The gutter mark of 0-based buffer `line`: inside a hunk's new lines, `added` (no old lines)
or `modified`; `deleted` on line `newStart` (0-based, the line below the gap: `▔` sits on its
top edge) of a pure deletion, or on the last line (`lines - 1`) when the deletion was at the end
of the file. -/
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

/-! ### The gutter's hunk menu -/

/-- The index of the hunk whose gutter mark 0-based `line` carries (`gutterMark`'s
rule: inside the hunk's new lines; a pure deletion on line `newStart`, or on the last line when
it was at the end of the file). -/
def hunkAt (hunks : Array Hunk) (line : Nat) (lines : Nat := 0) : Option Nat :=
  match hunks.findIdx? (fun h =>
      h.newCount > 0 && h.newStart ≤ line + 1 && line + 1 < h.newStart + h.newCount) with
  | some i => some i
  | none => hunks.findIdx? fun h => h.newCount == 0 &&
      (h.newStart == line || (lines > 0 && line + 1 == lines && h.newStart ≥ lines))

/-- The 1-based start of hunk `i`'s old lines at HEAD: its new start minus the net
lines the hunks before it added (`-U0` hunks come in file order); a pure deletion sits after new
line `newStart`, so its old lines start one later. -/
def oldStart (hunks : Array Hunk) (i : Nat) : Nat := Id.run do
  let mut delta : Int := 0
  for j in [0:min i hunks.size] do
    let h := hunks[j]!
    delta := delta + Int.ofNat h.newCount - Int.ofNat h.oldCount
  let h := hunks.getD i default
  let ns := if h.newCount == 0 then h.newStart + 1 else h.newStart
  Int.toNat (Int.ofNat ns - delta)

/-- `Show diff`'s one-line summary of hunk `i`. -/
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

/-- `Revert hunk`: the buffer lines after putting hunk `i`'s HEAD lines (from `head`,
the file at HEAD) back in place of its new lines in `buf` (the saved text the hunks describe), and
the 0-based line to put the cursor on; `none` when the hunk is out of range. -/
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

/-- The directories strictly between `root` and each marked path, each with its most important
child's mark (`GitMark.weight`): the colour of a folder holding changes. -/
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

/-- The directories strictly between `root` and each marked path (the tree's `•`). -/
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

/-- What a status job answered. `ok = false`: not a repository (or git failed); `missing`: the
`git` program could not be run (git is then off for the session). `entries` are absolute. -/
structure GitAnswer where
  /-- The status was read (a repository, git ran). -/
  ok : Bool := false
  /-- The `git` program could not be run. -/
  missing : Bool := false
  /-- The branch (`""`: detached, or no header). -/
  branch : String := ""
  /-- The marked paths (absolute) and their marks. -/
  entries : Array (System.FilePath × GitMark) := #[]
deriving Repr, BEq, Inhabited

/-- The reducer's git state (`State.git`). -/
structure GitState where
  /-- `IDEIL_GIT` is not `off` and `git` was found. -/
  enabled : Bool := false
  /-- The tree root of the last good status (`none`: not a repository, or not asked yet). -/
  root? : Option System.FilePath := none
  /-- The current branch (`""`: detached or unknown). -/
  branch : String := ""
  /-- Marked files (absolute paths). -/
  marks : Array (System.FilePath × GitMark) := #[]
  /-- Directories with something marked below them. -/
  dirs : Array System.FilePath := #[]
  /-- Those directories with their most important child's mark (`Git.dirMarksOf`; a directory not
  here takes the modified colour, `GitMark.dirFg`). -/
  dirMarks : Array (System.FilePath × GitMark) := #[]
  /-- The status job in flight. -/
  pending : Option Nat := none
  /-- The id the next status job gets. -/
  nextId : Nat := 1
  /-- A status is wanted (first frame, save, focus, F5, …); `gitKick` sends it. -/
  want : Bool := true
  /-- A status was wanted while one was in flight: ask again when it answers (coalesces). -/
  again : Bool := false
  /-- The diff job in flight: (id, absolute path). -/
  diffPending : Option (Nat × System.FilePath) := none
  /-- The commit to run once `git add -- <file>` succeeded (message, file). -/
  commitAfterAdd : Option (String × System.FilePath) := none
  /-- The untracked file IDEiL staged for a commit itself (unstaged again
  when that commit fails, so the index is as before the attempt). -/
  stagedForCommit : Option System.FilePath := none
deriving Repr, BEq, Inhabited

namespace GitState

/-- The mark of `p` (absolute); `none` when it has none. -/
def markOf (g : GitState) (p : System.FilePath) : Option GitMark :=
  (g.marks.find? (·.1 == p)).map (·.2)

/-- The tree colour of directory `p` when it holds changes (`none`: it holds none): its most
important child's (`dirMarks`), else the modified colour. -/
def dirFg? (g : GitState) (th : Theme) (p : System.FilePath) : Option Color :=
  match g.dirMarks.find? (·.1 == p) with
  | some (_, m) => some (m.treeFg th)
  | none => if g.dirs.contains p then some (GitMark.dirFg th) else none

end GitState

/-- Why a git command failed, from its output: the first line git marks as the reason
(`fatal:`, `error:`, `nothing to commit…`, `no changes added…`, `nothing added…`), else the
last non-empty line (git prints the context first: `On branch …`), else `""`. -/
def Git.failReason (out : String) : String :=
  let ls := ((out.splitOn "\n").map (·.trimAscii.toString)).filter (!·.isEmpty)
  let marked (l : String) := ["fatal:", "error:", "nothing to commit", "no changes added",
    "nothing added"].any fun p => l.startsWith p
  match ls.find? marked with
  | some l => l
  | none => ls.getLast?.getD ""

end Ideil.UI
