/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Path helpers (pure, no file system)

Round 6 B2: one home for the textual path functions the file tree, git, project setup, search and
the URL builders each carried. Arguments are **subject first** (`relTo? p root`: `p` relative to
`root`), the order dot notation reads.

Two normalisations stay two functions (owner decision Q4: they differ for some callers' inputs):

| | `normPath` (the file tree) | `normPathRooted` (project setup) |
|---|---|---|
| `""` | `.` | `/` |
| relative `../a` | `../a` (kept: purely textual) | `a` (a leading `..` is dropped) |
| absolute `/a/../..` | `/..` | `/` (`..` at the root stays at the root) |
| `/a/./b/../c/`, `//a`, `/` | `/a/c`, `/a`, `/` | the same |

And two `relTo`s: `relTo?` (`none` outside `root` and at `root` itself, git's rule) and `relToOr`
(the tree's: the path itself outside `root`, `""` for `root` written with a final slash).
-/

namespace Ideil.Core.Path

/-- `s` ending in exactly one more `/` unless it already ends in one (`"a" ↦ "a/"`, `"a/" ↦ "a/"`). -/
def withSlash (s : String) : String := if s.endsWith "/" then s else s ++ "/"

/-- `p` with `.` components dropped and `..` applied, purely textually: a `..` that cannot be
applied is kept (`../a`, `/..`), `""` is `.` (the file tree's rule). -/
def normPath (p : System.FilePath) : System.FilePath := Id.run do
  let abs := p.toString.startsWith "/"
  let mut out : Array String := #[]
  for c in p.toString.splitOn "/" do
    if c == "" || c == "." then continue
    if c == ".." && !out.isEmpty && out.back! != ".." then out := out.pop
    else out := out.push c
  let body := "/".intercalate out.toList
  return if abs then "/" ++ body else if body.isEmpty then "." else body

/-- `p` with `.` components dropped and `..` applied, `..` at the root staying there (`/a/../..` is
`/`), a leading `..` of a relative path dropped, `""` read as `/` (project setup's rule). -/
def normPathRooted (p : System.FilePath) : System.FilePath :=
  let cs := p.components.foldl (init := ([] : List String)) fun acc c =>
    if c == "." || (c.isEmpty && !acc.isEmpty) then acc
    else if c == ".." then (if acc == [""] then acc else acc.dropLast) else acc ++ [c]
  match cs with
  | [""] => "/"
  | cs => System.FilePath.mk ("/".intercalate cs)

/-- `p` lies strictly below the directory `dir` (textual prefix test on `dir/`, no normalisation;
`p == dir` is not below it, `dir/` itself is). -/
def isStrictlyUnder (p dir : System.FilePath) : Bool := p.toString.startsWith (withSlash dir.toString)

/-- `p` is `dir` or lies below it, both normalised with `normPathRooted`. -/
def isUnder (p dir : System.FilePath) : Bool :=
  let p := (normPathRooted p).toString
  let d := (normPathRooted dir).toString
  p == d || p.startsWith (withSlash d)

/-- `p` relative to `root`, `none` when `p` is not strictly below `root` (git's rule). -/
def relTo? (p root : System.FilePath) : Option String :=
  let r := withSlash root.toString
  let s := p.toString
  if s.startsWith r && s.length > r.length then some (s.drop r.length).toString else none

/-- `p` relative to `root` when `isStrictlyUnder p root`, else `p` itself (the file tree's rule). -/
def relToOr (p root : System.FilePath) : String :=
  let r := withSlash root.toString
  if p.toString.startsWith r then (p.toString.drop r.length).toString else p.toString

/-- `p` as an absolute, normalised path: relative paths are taken against `cwd` (unless `cwd` is
empty), then `normPath`. -/
def absOf (p cwd : System.FilePath) : System.FilePath :=
  normPath (if p.toString.startsWith "/" || cwd.toString.isEmpty then p else cwd / p)

end Ideil.Core.Path
