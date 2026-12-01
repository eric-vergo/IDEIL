/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Git ignore rules for quick open

VS Code's quick open leaves out what `.gitignore` ignores (`search.useIgnoreFiles`, on by default)
and its `search.exclude` defaults. IDEiL reads the workspace root's `.gitignore` (and
`.git/info/exclude`) with the common subset of the syntax: blank lines and `#` comments skipped,
`!` re-includes, a trailing `/` matches directories only, a pattern with a `/` before its end is
anchored at the root, otherwise it matches a name at any depth; `*` and `?` within one name, a
leading `**/` (any depth). Later rules win, as in git. Pure, so the stub tests cover it.
Matching a name takes time bounded by the product of the pattern's and the name's lengths
(`globName`).
-/

namespace Ideil.Project.Ignore

/-- One rule of a `.gitignore`. -/
structure Rule where
  /-- The pattern's `/`-separated components, without a leading `/`, `**/` or trailing `/`. -/
  parts : List String
  /-- A `!` rule: it re-includes what an earlier rule ignored. -/
  negate : Bool := false
  /-- The pattern ended in `/`: it matches directories only. -/
  dirOnly : Bool := false
  /-- The pattern matches from the root (it had a `/` before its end and no leading `**/`); else
  it matches a name at any depth. -/
  anchored : Bool := false
deriving Repr, BEq, Inhabited

/-! ## Matching one name

`globName` decides whether a pattern of one path component (`*` any run of characters, `?` any one
character, every other character itself) matches a name. It follows the set of pattern positions
the name's prefix can have reached, one character at a time, so it takes at most
`(p.length + 1) * (s.length + 1)` cell updates whatever the pattern: a repository's `.gitignore`
is input from whoever wrote the repository, matched against every name of the tree scan, and a
backtracking matcher takes time exponential in the number of stars. `globNameRef` is the plain
recursive definition it replaces, kept with explicit fuel as the reference that the tests (and
proofs) compare it with. -/

/-- Whether pattern character `q` consumes character `c` without staying (`?`, or itself; a `*`
never does: it stays, see `globStep`). -/
def globOne (q c : Char) : Bool :=
  q == '?' || (q != '*' && q == c)

/-- The positions reachable before any character is read, closed over stars: position `0`, and
every position after a run of leading stars. `v` is whether the current position is reachable. -/
def globStart : List Char → Bool → List Bool
  | q :: ps, v => v :: globStart ps (v && q == '*')
  | [], v => [v]

/-- One character `c` of the name: from the reachable positions `ss` (one per pattern position,
`p.length + 1` of them) to the next ones, closed over stars. `adv`: the previous position was
reachable and its pattern character consumed `c`; `star`: the previous position is reachable after
`c` and holds a `*`, which may match nothing. -/
def globStep : List Char → List Bool → Char → Bool → Bool → List Bool
  | q :: ps, s :: ss, c, adv, star =>
    -- reachable after `c`: by consuming it at the previous position, by a `*` here consuming it
    -- and staying, or by skipping the previous position's `*`
    let v := adv || (s && q == '*') || star
    v :: globStep ps ss c (s && globOne q c) (v && q == '*')
  | _, _ :: _, _, adv, star => [adv || star]
  | _, [], _, _, _ => []

/-- A pattern without `*` against a name: the same length, and each pattern character consumes
the name's character at its place (at most `p.length` steps). -/
def globFixed : List Char → List Char → Bool
  | q :: ps, c :: cs => globOne q c && globFixed ps cs
  | [], [] => true
  | _, _ => false

/-- Whether the name can match as far as the pattern's last character tells: a last character
other than `*` and `?` must be the name's last character. A quick refusal only; `globName` decides
the rest. -/
def globLastOk (p s : List Char) : Bool :=
  match p.getLast? with
  | some q => q == '*' || q == '?' || s.getLast? == some q
  | none => true

/-- `*` / `?` glob of one name (see the section's docstring): the last position is reachable
after the whole name. A pattern without `*` (most lines of a `.gitignore`) is compared place by
place instead (`globFixed`), and a name whose last character the pattern's refuses is refused at
once (`globLastOk`: `*.olean` and most names). -/
def globName (p s : List Char) : Bool :=
  if !p.contains '*' then globFixed p s
  else if !globLastOk p s then false
  else
    let final := s.foldl (fun ss c => globStep p ss c false false) (globStart p true)
    final.getLastD false

/-- The backtracking definition `globName` replaced, with `fuel` bounding its recursion depth;
`globNameRef (p.length + s.length + 1) p s` is that definition's answer (every call shortens the
pattern or the name). Not used by the app: the tests compare `globName` with it. -/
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

/-- Whether rule `r` matches the path `rel` (components) of a file or directory. -/
def Rule.matches (r : Rule) (rel : List String) (isDir : Bool) : Bool :=
  if r.dirOnly && !isDir then false else
  let m (ps cs : List String) : Bool :=
    ps.length == cs.length && (ps.zip cs).all fun (p, c) => globName p.toList c.toList
  if r.anchored then m r.parts rel
  else
    -- a name pattern (or a `**/a/b` tail): a suffix of the path
    rel.length ≥ r.parts.length && m r.parts (rel.drop (rel.length - r.parts.length))

/-- Whether `rel` (`a/b/c`, relative to the root) is ignored by `rules` (the last match wins). -/
def ignored (rules : Array Rule) (rel : String) (isDir : Bool) : Bool :=
  let cs := (rel.splitOn "/").filter (!·.isEmpty)
  rules.foldl (init := false) fun acc r => if r.matches cs isDir then !r.negate else acc

/-- VS Code's `search.exclude` / `files.exclude` defaults plus the Lean build outputs, always left
out of quick open (`.lake` is already skipped by the walk; `_out` is Verso's site output). -/
def defaults : Array Rule := parse "_out/\n.lake/\nbuild/\n.git/\nnode_modules/\n"

end Ideil.Project.Ignore
