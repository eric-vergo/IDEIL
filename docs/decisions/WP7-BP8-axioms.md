# WP7-BP8: axioms per declaration, and the node view's Axioms row

The owner decided (2026-11-12, stats page) that axioms are computed for every blueprint node,
memoised, and that the node view's Axioms row (built by BP2, empty until now) shows them. The stats
page's trust ledger (BP9 onward) reads the same data. The work is in the verso-blueprint fork,
branch `feat/declaration-axioms`.

## What the pinned toolchain does

- `Lean.collectAxioms` (Lean `v4.35.0`) answers an imported declaration from an axiom table every
  module exports with its `.olean`; it walks bodies only for declarations of the module being
  elaborated, and only within that module. So the walk never crosses into Mathlib.
- `native_decide` (and `bv_decide`) no longer use `Lean.ofReduceBool`: each use adds a fresh axiom
  `<declaration>._native.<tactic>.ax_<n>_<m>` (`Lean.Meta.nativeEqTrue`). `Lean.ofReduceBool`,
  `Lean.ofReduceNat` and `Lean.trustCompiler` do not exist on this toolchain (checked with
  `#print axioms` and the source).

## Choices

1. **Memoisation: a per-name answer cache on top of Lean's own walk**, not a new graph walk. The
   cache is an environment extension holding one map per environment (the pattern the fork's
   `importedInspectionCache` already uses), filled only for names present in the checked
   environment, so an answer stays exact. Alternative considered: a strongly-connected-component
   walk that memoises every constant it visits. Rejected: Lean already memoises across module
   boundaries, so the extra walk would only duplicate it, and it is more code to offer upstream.
2. **Classes, from the name alone** (`Informal.Data.AxiomClass.ofName`): standard (`propext`,
   `Classical.choice`, `Quot.sound`), `sorryAx`, compiler-trusted (a name with a `_native`
   component), other. A pure function of the name, so a generator that only has names (BP3's
   extractor) gets the same classes.
3. **Stored with each declaration** (`ExternalRef.axioms`, and `axioms` on the declarations a
   blueprint defines itself), so the site manifest's `codeData` carries them too; the node view
   takes the union over the node's declarations.
4. **`NodeView.axioms?` is an option of names** (was an array of strings that nothing filled):
   `none` = unknown, no row; `some #[]` = the row says "none".

## Defaults taken, pending the owner's review

- **Order and tags in the row**: a `sorry` first, then extra axioms, then compiler-trusted ones,
  the standard three last; the first three carry a small visible tag ("sorry", "extra axiom",
  "trusts compiled code") in the existing error / warning tint tokens, the standard ones none; a
  tooltip on each names its class. A node with Lean declarations and no axioms shows "none"; a
  node without Lean declarations has no row. (The shared status tokens of BP-later packages may
  restyle the tags.)
- **"Extra axiom"** is the visible word for the class "other" (an axiom the project or a
  dependency declares), since "other" says nothing to a reader.
