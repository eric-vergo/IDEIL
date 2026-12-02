/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Git ignore rules for quick open

The quick open of VS Code does not show what `.gitignore` ignores (`search.useIgnoreFiles`, on by
default), or its `search.exclude` defaults. IDEiL reads the `.gitignore` of the workspace root (and
`.git/info/exclude`) with the usual subset of the syntax:

* blank lines and `#` comments are skipped;
* `!` includes again;
* a `/` at the end matches directories only;
* a pattern with a `/` before its end is anchored at the root, else it matches a name at any
  depth;
* `*` and `?` match in one name, and a `**/` at the start matches any depth.

Later rules win, as in git. The module is pure, so the stub tests cover it. The time to match a
name is bounded by the product of the lengths of the pattern and the name (`globName`).
-/

namespace Ideil.Project.Ignore

/-- One rule of a `.gitignore`. -/
structure Rule where
  /-- The pattern's `/`-separated components, without a leading `/`, `**/` or trailing `/`. -/
  parts : List String
  /-- True if the rule is a `!` rule: it re-includes what an earlier rule ignored. -/
  negate : Bool := false
  /-- True if the pattern ended in `/`: it matches directories only. -/
  dirOnly : Bool := false
  /-- True if the pattern matches from the root (it had a `/` before its end and no `**/` at the
  start). Else it matches a name at any depth. -/
  anchored : Bool := false
deriving Repr, BEq, Inhabited

/-! ## Matching one name

`globName` decides if a pattern of one path component matches a name. In the pattern, `*` is any
run of characters, `?` is any one character, and each other character is itself. The function
follows the set of pattern positions that the prefix of the name can get to, one character at a
time. Thus it takes at most `(p.length + 1) * (s.length + 1)` cell updates for any pattern.

This bound is necessary because the `.gitignore` of a repository is input from the person who
wrote the repository. IDEiL matches it against each name of the tree scan. A backtracking matcher
takes time exponential in the number of stars. `globNameRef` is the plain recursive definition
that `globName` replaces. It is kept with explicit fuel as the reference that the tests (and
proofs) compare against. -/

/-- True if pattern character `q` consumes character `c` and does not stay (`?`, or itself). A `*`
never does, because it stays (see `globStep`). -/
def globOne (q c : Char) : Bool :=
  q == '?' || (q != '*' && q == c)

/-- The positions that can be reached before any character is read, closed over stars. These are
position `0`, and each position after a run of stars at the start. `v` tells if the current position
can be reached. -/
def globStart : List Char → Bool → List Bool
  | q :: ps, v => v :: globStart ps (v && q == '*')
  | [], v => [v]

/-- One character `c` of the name. It goes from the positions `ss` that can be reached to the next
ones, closed over stars. `ss` has one entry for each pattern position, `p.length + 1` in total.

* `adv`: the previous position can be reached, and its pattern character consumed `c`.
* `star`: the previous position can be reached after `c`, and holds a `*`, which can match
  nothing. -/
def globStep : List Char → List Bool → Char → Bool → Bool → List Bool
  | q :: ps, s :: ss, c, adv, star =>
    -- reachable after `c`: by consuming it at the previous position, by a `*` here consuming it
    -- and staying, or by skipping the previous position's `*`
    let v := adv || (s && q == '*') || star
    v :: globStep ps ss c (s && globOne q c) (v && q == '*')
  | _, _ :: _, _, adv, star => [adv || star]
  | _, [], _, _, _ => []

/-- True if a pattern without `*` matches a name: the same length, and each pattern character
consumes the name's character at its place (at most `p.length` steps). -/
def globFixed : List Char → List Char → Bool
  | q :: ps, c :: cs => globOne q c && globFixed ps cs
  | [], [] => true
  | _, _ => false

/-- True if the name can match, as far as the last character of the pattern tells. A last character
other than `*` and `?` must be the last character of the name. This is a quick refusal only, and
`globName` decides the rest. -/
def globLastOk (p s : List Char) : Bool :=
  match p.getLast? with
  | some q => q == '*' || q == '?' || s.getLast? == some q
  | none => true

/-- True if the `*` and `?` glob `p` matches the one name `s` (see the docstring of the section):
the last position can be reached after the full name. A pattern without `*` (most lines of a
`.gitignore`) is compared place by place instead (`globFixed`). A name whose last character the
pattern refuses is refused immediately (`globLastOk`: `*.olean` and most names). -/
def globName (p s : List Char) : Bool :=
  if !p.contains '*' then globFixed p s
  else if !globLastOk p s then false
  else
    let final := s.foldl (fun ss c => globStep p ss c false false) (globStart p true)
    final.getLastD false

/-- The backtracking definition that `globName` replaced, with `fuel` as the bound of its recursion
depth. `globNameRef (p.length + s.length + 1) p s` is the answer of that definition, because each
call makes the pattern or the name shorter. The app does not use it. The tests compare `globName`
with it. -/
def globNameRef : Nat → List Char → List Char → Bool
  | 0, _, _ => false
  | _ + 1, [], [] => true
  | n + 1, '*' :: p', s =>
    globNameRef n p' s || (match s with | _ :: s' => globNameRef n ('*' :: p') s' | [] => false)
  | n + 1, '?' :: p', _ :: s' => globNameRef n p' s'
  | n + 1, c :: p', d :: s' => c == d && globNameRef n p' s'
  | _ + 1, _, _ => false

/-- The rules of a `.gitignore` text. -/
def parse (text : String) : Array Rule := Id.run do
  let mut out := #[]
  for l in text.splitOn "\n" do
    let l := (l.dropEndWhile (· == '\r')).toString
    let t := l.trimAscii.toString
    if t.isEmpty || t.startsWith "#" then continue
    let (negate, t) := if t.startsWith "!" then (true, (t.drop 1).toString) else (false, t)
    let (dirOnly, t) := if t.endsWith "/" then (true, (t.dropEnd 1).toString) else (false, t)
    let (deep, t) := if t.startsWith "**/" then (true, (t.drop 3).toString) else (false, t)
    let anchored := !deep && t.contains '/'
    let t := if t.startsWith "/" then (t.drop 1).toString else t
    let parts := (t.splitOn "/").filter (!·.isEmpty)
    if parts.isEmpty then continue
    out := out.push { parts, negate, dirOnly, anchored }
  return out

/-- True if rule `r` matches the path `rel` (components) of a file or directory. -/
def Rule.matches (r : Rule) (rel : List String) (isDir : Bool) : Bool :=
  if r.dirOnly && !isDir then false else
  let m (ps cs : List String) : Bool :=
    ps.length == cs.length && (ps.zip cs).all fun (p, c) => globName p.toList c.toList
  if r.anchored then m r.parts rel
  else
    -- a name pattern (or a `**/a/b` tail): a suffix of the path
    rel.length ≥ r.parts.length && m r.parts (rel.drop (rel.length - r.parts.length))

/-- True if `rules` ignore `rel` (`a/b/c`, relative to the root). The last match wins. -/
def ignored (rules : Array Rule) (rel : String) (isDir : Bool) : Bool :=
  let cs := (rel.splitOn "/").filter (!·.isEmpty)
  rules.foldl (init := false) fun acc r => if r.matches cs isDir then !r.negate else acc

/-- The `search.exclude` and `files.exclude` defaults of VS Code, and the Lean build outputs. Quick
open never shows them (the walk already skips `.lake`, and `_out` is the site output of Verso). -/
def defaults : Array Rule := parse "_out/\n.lake/\nbuild/\n.git/\nnode_modules/\n"

end Ideil.Project.Ignore
