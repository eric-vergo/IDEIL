/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Lean declaration heads (round 6 B2)

One table of the words that start a Lean declaration and of the modifiers before them, shared by
project search's Go to Symbol (`Search.declaredName?`), the Sorries tab (`Sorries.declName?`) and
the outline's byte scanner (`Outline.leanSymbols`, which keeps its own scanner and takes the
tables from here). Before round 6 B2 each carried its own lists, and they disagreed (owner decision
Q2: unify; the changes are listed in `docs/decisions/WP6-B2-decl-heads.md`).

`head?` reads one line the word-split way Search and Sorries always did: attributes `@[…]` (also
over several words) and modifiers are skipped, then a declaration keyword must follow; `class
inductive` is one keyword, and `instance (priority := n)` skips its priority (both as the outline
always did).

Syntax highlighting has its own, larger keyword list (`Lex.keywords`): every keyword, not only
declaration heads.
-/

namespace Ideil.Lang.LeanDecl

/-- Words that start a declaration: Lean 4's commands that declare a constant, plus Mathlib's
`lemma` and `irreducible_def`. -/
def declKeywords : Array String := #["def", "theorem", "lemma", "abbrev", "instance", "structure",
  "class", "inductive", "coinductive", "opaque", "axiom", "example", "irreducible_def"]

/-- Modifiers that may precede a declaration keyword (Lean 4.35, with the module system's
`public` and `meta`). -/
def modifiers : Array String := #["private", "protected", "public", "noncomputable", "unsafe",
  "partial", "nonrec", "meta", "scoped", "local"]

/-- The words of `ws` after leading attributes (`@[…]`, possibly spread over several words) and
modifiers. -/
partial def dropPrefix : List String → List String
  | w :: rest =>
    if w.startsWith "@[" then
      if w.endsWith "]" then dropPrefix rest else dropPrefix (afterBracket rest)
    else if modifiers.contains w then dropPrefix rest
    else w :: rest
  | [] => []
where
  /-- The words after the one that closes an attribute (`…]`). -/
  afterBracket : List String → List String
    | x :: xs => if x.endsWith "]" then xs else afterBracket xs
    | [] => []

/-- `(priority := n)` at the head of `ws` dropped (the words up to the one ending in `)`). -/
private def dropPriority (ws : List String) : List String :=
  match ws with
  | w :: _ => if w.startsWith "(priority" then go ws else ws
  | [] => ws
where
  go : List String → List String
    | x :: xs => if x.endsWith ")" then xs else go xs
    | [] => []

/-- A declared name as written after the keyword, cut at its universe list, binders or type
(`foo.{u}`, `foo(x`, `foo{α`, `foo[i`, `foo:`); `none` when nothing is left (`instance :`,
`example (x`). -/
def nameOf? (w : String) : Option String :=
  let cut (s sep : String) : String := (s.splitOn sep).headD s
  let n := (cut (cut (cut (cut (cut w ".{") "(") "{") "[") ":").trimAscii.toString
  if n.isEmpty then none else some n

/-- The declaration `line` starts: its keyword (`class inductive` as `class`) and the name, if
it is written there; `none` when the line starts no declaration. -/
def head? (line : String) : Option (String × Option String) :=
  match dropPrefix ((line.trimAscii.toString.splitOn " ").filter (!·.isEmpty)) with
  | kw :: rest =>
    if !declKeywords.contains kw then none else
    let rest := match kw, rest with
      | "class", "inductive" :: r => r
      | "instance", r => dropPriority r
      | _, r => r
    some (kw, rest.head?.bind nameOf?)
  | [] => none

end Ideil.Lang.LeanDecl
