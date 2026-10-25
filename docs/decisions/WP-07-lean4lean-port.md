# WP-07: porting lean4lean to Lean 4.35

The port was done inside the 45-minute box, so the `Lean.Environment.replay` fallback (`kernel: cpp-replay`) was not needed. The changes live in `vendor/patches/lean4lean.patch`, made against upstream commit `67f63b0`. `scripts/bootstrap.sh` now checks out that commit before it applies the patch.

## The `Nat.div` failure was not about `Nat.div`

`Primitive.lean:616: invalid form for primitive def Nat.div` came from the shared `Condition.natLE.check`, not from the fuel recursion. In 4.35, `Decidable` is a structure:

```lean
class Decidable (p : Prop) where
  intro ::
  decide : Bool
  reflects_decide (p) : decide.Reflects p   -- Bool.Reflects true p = p, false p = ¬p
```

`Nat.decLe n m` is `⟨Nat.ble n m, _⟩`, and `dite` is `h.decide.casesOn e t h.reflects_decide`. The recognizer still modelled the old two-constructor `Decidable`, through the `Reflection.defn₁`/`defn₂` encodings of `isTrue`/`isFalse`. Its definitional check `fun n m => toDec (n ≤ m) (ble n m) proof ≡ Nat.decLe` could therefore never succeed.

The fix keeps every check, and keeps them all structural:

- **`Reflection.reflects`** replaces `defn₁`/`defn₂`:
  - `type := fun p b => Bool.Reflects b p`
  - `toDec := fun p b H => Decidable.intro b H`
  - `ofTrue`/`ofFalse` are the identity at `Reflects true p` = `p` and `Reflects false p` = `¬p`.

  The checks that use it are unchanged: `Reflection.check`, `checkITE`, `checkNatDITE`, and `isDefEq (fun n m => toDec …) cond.dec`. They now verify the reductions against the 4.35 definitions.
- **The `proof` fields of `Condition.natLE` and `Condition.natEq`** now build a `Bool.Reflects` proof by `Bool.casesOn` on `ble n m` (resp. `beq n m`). It is assembled from `Nat.le_of_ble_eq_true`, `Nat.not_le_of_not_ble_eq_true`, `Nat.eq_of_beq_eq_true` and `Nat.ne_of_beq_eq_false`. A first version used `Eq.symm`/`Eq.trans`, and replaying `Init.Prelude` then failed with "unknown constant Eq.trans" at `Nat.mod`, because those are declared later in the Prelude. The proof now uses only `Eq.rec`, `Bool.noConfusion` and the lemmas above, all of which come before `Nat.decLe`.
- **`Condition.decide`** (used by `Nat.bitwise`) is now `@Decidable.decide (prop args) (dec args)`, the structure projection that 4.35 elaborates `decide` to. The old `ite … true false` form is not definitionally equal to it at open arguments (that would need eta for `Bool`).

The `Nat.div`/`Nat.modCore` fuel recursion (`checkNatFuelRec`) needed no change. The 4.35 `HAdd.hAdd (go …) 1` is definitionally equal to the recognizer's `succ (go …)`, and `0 < y` to `1 ≤ y`.

The recognizer's compile-time self-test (`run_meta` over `Environment.primitives`) passes. `lean4lean Init.Prelude` replays 2002 declarations. `lean4lean Init` replays the whole `Init` tree in 77 s. Its only failures are 23 "constant has already been declared" errors on realized equation lemmas (`List.max.congr_simp`, `Option.toList.eq_2`, …), which come from the replay harness re-adding reserved-name constants. There were no type-checking failures.

## Batteries dropped

The `Lean4Lean` library used Batteries in four places:
- `open private` in `Quot`, `Environment`, `Environment/Basic`, `Replay` and `Primitive`;
- `Batteries.UnionFind` in `EquivManager`;
- an unused `Batteries.Data.List.Basic` import in `Inductive/Add`;
- the `Std/Basic` and `NodupKeys` modules, which only `Verify` imports.

The patch replaces them:
- `Lean4Lean/Std/OpenPrivate.lean`: the `in`/`from` forms of Batteries' command, cut down to 40 lines, as `l4l_open private` so that it cannot clash with Batteries.
- `Lean4Lean/Std/UnionFind.lean`: parent array, union by rank and path compression, with fuel instead of proofs.
- The `require batteries` is gone and the manifest has no packages. `defaultTargets` is `Lean4Lean` and `lean4lean`.

Consequence: `Lean4Lean.Theory`, `Lean4Lean.Verify` and `Lean4Lean.Tests` no longer build in this clone. They are proofs about lean4lean, not part of the checker. A clean `lake build Lean4Lean lean4lean` takes 24 s.
