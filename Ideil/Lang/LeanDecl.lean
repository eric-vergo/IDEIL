/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Lean declaration heads

This module has one table of the words that start a Lean declaration, and of the modifiers before
them. These parts of IDEiL use the table:

* Go to Symbol in the project search (`Search.declaredName?`);
* the Sorries tab (`Sorries.declName?`);
* the byte scanner of the outline (`Outline.leanSymbols`), which keeps its own scanner and takes the
  tables from here.

They use one list, so that they agree on what a declaration is. `docs/design/lean-features.md` gives
the changes from their earlier separate lists.

`head?` reads one line by words, in the same way as Search and Sorries. It skips attributes `@[…]`
(also over more than one word) and modifiers. Then a declaration keyword must follow.
`class inductive` is one keyword, and `instance (priority := n)` skips its priority (both as the
outline does).

Syntax highlighting has its own, larger keyword list (`Lex.keywords`). That list has all keywords,
not only declaration heads.
-/

namespace Ideil.Lang.LeanDecl

/-- Words that start a declaration: Lean 4's commands that declare a constant, plus Mathlib's
`lemma` and `irreducible_def`. -/
def declKeywords : Array String := #["def", "theorem", "lemma", "abbrev", "instance", "structure",
  "class", "inductive", "coinductive", "opaque", "axiom", "example", "irreducible_def"]

/-- The modifiers that can come before a declaration keyword (Lean 4.36, with `public` and `meta` of
the module system). -/
def modifiers : Array String := #["private", "protected", "public", "noncomputable", "unsafe",
  "partial", "nonrec", "meta", "scoped", "local"]

/-- The words of `ws` after the leading attributes (`@[…]`, which can continue over more than one
word) and the modifiers. -/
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

/-- `ws` with `(priority := n)` at its head dropped (the words up to the word that ends in `)`). -/
private def dropPriority (ws : List String) : List String :=
  match ws with
  | w :: _ => if w.startsWith "(priority" then go ws else ws
  | [] => ws
where
  go : List String → List String
    | x :: xs => if x.endsWith ")" then xs else go xs
    | [] => []

/-- A declared name as written after the keyword, cut at its universe list, binders or type.
Examples are `foo.{u}`, `foo(x`, `foo{α`, `foo[i` and `foo:`. The result is `none` when nothing is
left (`instance :`, `example (x`). -/
def nameOf? (w : String) : Option String :=
  let cut (s sep : String) : String := (s.splitOn sep).headD s
  let n := (cut (cut (cut (cut (cut w ".{") "(") "{") "[") ":").trimAscii.toString
  if n.isEmpty then none else some n

/-- The declaration that `line` starts: its keyword (`class inductive` as `class`) and the name, if
the line has it. The result is `none` when the line starts no declaration. -/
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
