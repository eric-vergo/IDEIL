/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Path helpers (pure, no file system)

The textual path functions that the file tree, git, the project setup, the search and the URL
builders share. The **subject comes first** in the arguments (`relTo? p root`: `p` relative to
`root`), in the order that dot notation reads.

There are two normalizations, as two functions, because they are different for the inputs of some
callers:

* `normPath` (the file tree):
  * `""` gives `.`.
  * The relative path `../a` gives `../a`. The function keeps it, because it works only on the
    text.
  * The absolute path `/a/../..` gives `/..`.
* `normPathRooted` (project setup):
  * `""` gives `/`.
  * The relative path `../a` gives `a`. The function drops a leading `..`.
  * The absolute path `/a/../..` gives `/`. A `..` at the root stays at the root.

Both functions give `/a/c`, `/a` and `/` for `/a/./b/../c/`, `//a` and `/`.

There are also two `relTo` functions:

* `relTo?`: `none` outside `root` and at `root` itself (the rule of git);
* `relToOr`: the path itself outside `root`, and `""` for `root` written with a final slash (the
  rule of the tree).
-/

namespace Ideil.Core.Path

/-- `s` with one `/` appended unless it already ends in one (`"a" ↦ "a/"`, `"a/" ↦ "a/"`). -/
def withSlash (s : String) : String := if s.endsWith "/" then s else s ++ "/"

/-- `p` with the `.` components dropped and the `..` components applied, purely as text. A `..` that
cannot be applied is kept (`../a`, `/..`). `""` is `.` (the rule of the file tree). -/
def normPath (p : System.FilePath) : System.FilePath := Id.run do
  let abs := p.toString.startsWith "/"
  let mut out : Array String := #[]
  for c in p.toString.splitOn "/" do
    if c == "" || c == "." then continue
    if c == ".." && !out.isEmpty && out.back! != ".." then out := out.pop
    else out := out.push c
  let body := "/".intercalate out.toList
  return if abs then "/" ++ body else if body.isEmpty then "." else body

/-- `p` with the `.` components dropped and the `..` components applied. A `..` at the root stays
there (`/a/../..` is `/`). A leading `..` of a relative path is dropped. `""` is read as `/` (the
rule of the project setup). -/
def normPathRooted (p : System.FilePath) : System.FilePath :=
  let cs := p.components.foldl (init := ([] : List String)) fun acc c =>
    if c == "." || (c.isEmpty && !acc.isEmpty) then acc
    else if c == ".." then (if acc == [""] then acc else acc.dropLast) else acc ++ [c]
  match cs with
  | [""] => "/"
  | cs => System.FilePath.mk ("/".intercalate cs)

/-- True if `p` is strictly below the directory `dir`. This is a textual prefix test on `dir/`, with
no normalization. `p == dir` is not below it, but `dir/` itself is. -/
def isStrictlyUnder (p dir : System.FilePath) : Bool :=
  p.toString.startsWith (withSlash dir.toString)

/-- True if the path `p` is the directory `base` or is below it. This is the one textual test for
"inside" (`withSlash`, so `/site2` is not inside `/site`). The function does not normalize the
paths. Callers give real paths (with links resolved) or normalize first (`isUnder`). -/
def within (base p : String) : Bool := p == base || p.startsWith (withSlash base)

/-- True if `p` is `dir` or is below it, after both are normalized with `normPathRooted`. -/
def isUnder (p dir : System.FilePath) : Bool :=
  within (normPathRooted dir).toString (normPathRooted p).toString

/-- `p` relative to `root`, `none` when `p` is not strictly below `root` (git's rule). -/
def relTo? (p root : System.FilePath) : Option String :=
  let r := withSlash root.toString
  let s := p.toString
  if s.startsWith r && s.length > r.length then some (s.drop r.length).toString else none

/-- `p` relative to `root` when `isStrictlyUnder p root`, else `p` itself (the file tree's
rule). -/
def relToOr (p root : System.FilePath) : String :=
  let r := withSlash root.toString
  if p.toString.startsWith r then (p.toString.drop r.length).toString else p.toString

/-- `p` as an absolute, normalized path. A relative path is taken against `cwd` (unless `cwd` is
empty), and then `normPath` applies. -/
def absOf (p cwd : System.FilePath) : System.FilePath :=
  normPath (if p.toString.startsWith "/" || cwd.toString.isEmpty then p else cwd / p)

end Ideil.Core.Path
