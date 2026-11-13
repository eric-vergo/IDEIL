# WP7-BP8 status: axioms per declaration, memoised; the node view's Axioms row

Worktree `../IDEIL-wt-bp8`, branch `wt-bp8` (from `7f3de0e3`). Fork work: verso-blueprint
`feat/declaration-axioms` off `sbs` (`fad89488`), worktree
`/Users/eric/Github/verso-blueprint/.worktrees/declaration-axioms` (the fork's
`blueprint_harness create-worktree`, reference sync skipped). Fork tooling: `/tmp/bp8-env.sh`
(WP5-S3's recipe). Pins are not moved here (BP13 moves them).

## Steps

1. Read the brief, AGENT-RULES, the fork decisions, BP2's records and the stats discovery.
   On the pinned toolchain (`v4.35.0`) `native_decide` adds a fresh axiom per use named
   `<decl>._native.native_decide.ax_<n>_<m>` (`Lean.Meta.nativeEqTrue`); `Lean.ofReduceBool`,
   `Lean.ofReduceNat` and `Lean.trustCompiler` no longer exist. Lean's `collectAxioms` already
   answers imported declarations from each module's exported axiom table.
2. Fork commits `ff1e14ad` (capture: `Informal.Data.declarationAxioms`, `AxiomClass`,
   `ExternalRef.axioms`, literate declarations) and `b5e1e8d5` (node view row, CSS); Lean test
   `BlueprintAxioms` (fixture with a sorry, a project axiom, `native_decide`, classical and
   axiom-free theorems, a literate declaration) and `BlueprintNodeView` updated.
