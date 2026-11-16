# WP6-B2: one table of Lean declaration heads (owner decision Q2)

Before round 6 B2, project search (Go to Symbol in the workspace, `Search.declaredName?`), the Sorries tab
(`Sorries.declName?`) and the outline's byte scanner (`Outline.leanSymbols`) each carried their own keyword and
modifier lists, and they disagreed. The owner chose to unify them (Q2). This is the one intended behaviour change of
B2's helper work (besides the fixes in `WP6-B2-fixes.md`).

## The table (`Ideil/Lang/LeanDecl.lean`)

- `declKeywords`: `def theorem lemma abbrev instance structure class inductive coinductive opaque axiom example
  irreducible_def` (Lean 4's declaring commands plus Mathlib's `lemma` and `irreducible_def`).
- `modifiers`: `private protected public noncomputable unsafe partial nonrec meta scoped local` (Lean 4.35, with the
  module system's `public` and `meta`).
- `head? line`: attributes `@[…]` (also over several words) and modifiers skipped, then a keyword; `class inductive` is
  one keyword and `instance (priority := n)` skips its priority — both as the outline already did. The name is cut at
  `.{`, `(`, `{`, `[`, `:`; nothing left = unnamed. `Search.declaredName? = head?.name`, `Sorries.declName? =
  head?.name.getD keyword` (an unnamed `instance :` is `instance`, an `example` is `example`, as before).
- The outline keeps its byte scanner and its column-0 command list (`otherCommands`); it takes `declKeywords` and
  `modifiers` from `LeanDecl`. Highlighting keeps `Lex.keywords` (every keyword, not only declaration heads).

## What each of the three gains / loses

Measured with `LeanTests/SharedHelpers.lean` "decl: …" on the old code (the three checks failed with the values in the
"before" columns) and the new code (pass):

| Line | Search before → after | Sorries before → after | Outline before → after |
|---|---|---|---|
| `meta def foo := 1` | none → `foo` | none → `foo` | `foo` (unchanged) |
| `local instance bar : C := ⟨⟩` | none → `bar` | `bar` (unchanged) | `bar` (unchanged) |
| `coinductive Stream' (α : Type) where` | none → `Stream'` | none → `Stream'` | `Stream'` (unchanged) |
| `irreducible_def baz : Nat := 1` | `baz` (unchanged) | `baz` (unchanged) | not listed → `baz` |
| `class inductive Q : Prop` | `inductive` → `Q` | `inductive` → `Q` | `Q` (unchanged) |
| `instance (priority := 100) inst : C := ⟨⟩` | none → `inst` | `instance` → `inst` | `inst` (unchanged) |
| `@[simp] private theorem t …`, `instance : Inhabited Nat …`, `example : True …`, `open Nat in` | unchanged | unchanged | unchanged |

So: **Search** gains the modifiers `meta`, `local`, the keyword `coinductive`, `class inductive` and priorities;
**Sorries** gains `meta`, `coinductive`, `class inductive` and priorities; the **outline** gains `irreducible_def`.
Nothing is lost by any of them. One formal difference with no Lean-visible effect: Search now also cuts a name at `[`
(Sorries always did; a Lean name cannot contain `[`).

User-visible where: the Sorries tab's "in <declaration>" column, workspace Go to Symbol / `lean:decl` jumps
(`Search.declLine?`), the outline and breadcrumbs of files with `irreducible_def`.

Not changed (noted for later): none of the three knows `elab`/`macro`/`syntax` declarations or `mutual` heads, and
`Lex.keywords` is a separate list on purpose.
