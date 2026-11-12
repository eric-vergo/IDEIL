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

/-- `*` / `?` glob of one name. -/
partial def globName (p s : List Char) : Bool :=
  match p, s with
  | [], [] => true
  | '*' :: p', _ => globName p' s || (match s with | _ :: s' => globName p s' | [] => false)
  | '?' :: p', _ :: s' => globName p' s'
  | c :: p', d :: s' => c == d && globName p' s'
  | _, _ => false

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
