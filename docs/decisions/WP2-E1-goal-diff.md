# WP2-E1: insert/remove marks follow Lean's goal diff, not fvar unions

Status: accepted (WP-E1)

## Problem

engine.md 2.8 defines the marks with sets:
- `Hyp.isInserted := useAfter && fvarIds.all (∉ before)`
- `Hyp.isRemoved := !useAfter && fvarIds.all (∉ after)`
- `Goal.isRemoved := !useAfter && mvarId ∉ goalsAfter`

Here `before`/`after` are the unions of the fvars of all goals. On `features.lean` this gave noisy
results:
- Almost every tactic replaces the main goal with a fresh mvar, so with the cursor before a tactic
  every goal was marked `[-]`.
- When a tactic closes the goal (`exact`), every hypothesis was marked `[-]`.
- Term goals have no before/after state, so all their hypotheses were marked removed.

## Options

1. Keep the spec's formulas.
2. Mirror `Lean.Widget.diffInteractiveGoals` / `diffHypothesesBundle`, which is what VS Code's
   infoview shows:
   - Each displayed goal is paired with its counterpart on the other side of the tactic: the same
     mvar, or a parent/child goal found through the assignment.
   - A goal without a counterpart is inserted (after) or removed (before), and its hypotheses get no
     marks.
   - Otherwise a bundle is marked when one of its fvars is missing from the counterpart's context
     and no hypothesis there has the same user name. Same name means mutated (`rw at h`), which is
     not marked.
3. Same as 2, but read the parent links (`getMVars (.mvar g)`) in `mctxAfter` for both cursor
   modes. Lean reads them in the displayed context. Before the tactic that context is `mctxBefore`,
   where nothing is assigned yet, so Lean marks every replaced goal as removed.

## Chosen

Option 3. `goalToPlain` takes `(width) (ctx₀? : Option LocalContext) (useAfter) (mvarId)` instead of
`(width) (before after : HashSet FVarId) (mvarId)`, with `ctx₀?` the name-sanitised counterpart
context. Term goals pass `none`, so they get no marks. The `Hyp`/`Goal` types are exactly as in
engine.md section 1.

## Consequences

On `features.lean`:
- Before `obtain` the output is `[-] h : p ∧ q` with an unmarked `⊢`.
- After `obtain` it is `[+] hp`, `[+] hq`.
- After `have`/`let`, the new hypothesis is `[+]`.
- Before the closing `exact`, only the goal line is `[-]`.

The infoview (P5) can use the flags directly.
