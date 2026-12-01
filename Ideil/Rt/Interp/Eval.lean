/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.Interp.Env
import Ideil.Rt.Interp.Prim

/-!
# `Ideil.Rt.Interp.Eval`: the evaluator

A direct interpreter of `Lean.IR.FnBody`:

* Locals are in a `Frame` for each call (variable index → value, join point index → body).
* `inc`, `dec` and `del` do nothing, and `isShared` is `false`. `reset` gives `◾`, and `reuse`
  allocates a new constructor. Values are immutable. Thus, a destructive `set`, `sset` or `setTag`
  binds the variable again, and the IR guarantees that the variable is not shared.
* A `fap` in tail position (`let x := f ys; ret x`) does not make the native stack larger.
  `evalBody` returns `.tail f args`, and `callLoop` loops. Other calls count against
  `Config.maxDepth`.
* Declarations with zero parameters (constants, `_closed` terms) are evaluated one time and cached.
-/

namespace Ideil.Rt.Interp

open Lean
open Lean.IR (VarId Arg Param FnBody Decl Alt)

/-- The locals of one call: variables by index and join points by index. -/
structure Frame where
  /-- Indexed by `VarId.idx` (the indices are small and dense in one declaration). -/
  vars : Array (Option Value) := #[]
  /-- Join points by index: their parameters and body. -/
  joins : Std.HashMap Nat (Array Param × FnBody) := {}

/-- The result of the evaluation of a body. -/
inductive Res where
  /-- The value returned. -/
  | val (v : Value)
  /-- A call in tail position: the function and its arguments. The loop of the caller runs it, so
  the native stack does not become larger. -/
  | tail (f : Name) (args : Array Value)

namespace Frame

/-- The value of the variable `x`. The function fails when the variable is not bound. -/
def get (fr : Frame) (x : VarId) : M Value :=
  match fr.vars[x.idx]? with
  | some (some v) => pure v
  | _ => throw (.stuck s!"unbound x_{x.idx}")

/-- The value of an argument. An erased argument is `Value.irr`. -/
def arg (fr : Frame) : Arg → M Value
  | .var x => fr.get x
  | .erased => pure .irr

/-- The values of several arguments. -/
def args (fr : Frame) (ys : Array Arg) : M (Array Value) := ys.mapM fr.arg

/-- The frame with `x` bound to `v`. -/
def bind (fr : Frame) (x : VarId) (v : Value) : Frame :=
  let vs := fr.vars
  let vs := if x.idx < vs.size then vs else vs ++ Array.replicate (x.idx + 1 - vs.size) none
  { fr with vars := vs.set! x.idx (some v) }

end Frame

/-- The constructor tag that a `case` dispatches on. It is the tag of an object or a scalar, and 0
for an erased value. For an `Int`, it is 0 or 1 by the sign. -/
def tagOf : Value → M Nat
  | .ctor t .. => pure t
  | .num n => pure n
  | .irr => pure 0
  | .int i => pure (if i ≥ 0 then 0 else 1)
  | v => throw (.unsupported s!"case on {v.describe}")

/-- The scalar area `ss` with the field at byte offset `k` set to `v`. -/
def setScalar (ss : Array (Nat × Value)) (k : Nat) (v : Value) : Array (Nat × Value) :=
  match ss.findIdx? (·.1 == k) with
  | some i => ss.set! i (k, v)
  | none => ss.push (k, v)

/-- The scalar at byte offset `k` of the scalar area `ss`. The function fails when it was never set.
-/
def getScalar (ss : Array (Nat × Value)) (k : Nat) : M Value :=
  match ss.find? (·.1 == k) with
  | some (_, v) => pure v
  | none => throw (.stuck s!"scalar field at {k} not set")

/-- The parameters of a declaration. -/
def paramsOf : Decl → Array Param
  | .fdecl _ xs .. => xs
  | .extern _ xs .. => xs

mutual

/-- Apply a closure value to arguments (full, partial and over-application). -/
partial def apply (depth : Nat) (f : Value) (ys : Array Value) : M Value := do
  match f with
  | .pap g arity as =>
    let all := as ++ ys
    if all.size < arity then return .pap g arity all
    let r ← call depth g (all.extract 0 arity)
    if all.size == arity then return r
    apply depth r (all.extract arity all.size)
  | v => throw (.stuck s!"apply: not a closure: {v.describe}")

/-- The primitives that use the evaluator. -/
partial def special (depth : Nat) (f : Name) (args : Array Value) : M (Option Value) := do
  match f, args with
  | `dbgTrace, #[_, _, k] => some <$> apply depth k #[.irr]
  | `dbgTraceIfShared, #[_, _, v] => return some v
  | `Thunk.get, #[_, .thunk v] => return some v
  | `Thunk.mk, #[_, k] => return some (.thunk (← apply depth k #[.irr]))
  | `Thunk.pure, #[_, v] => return some (.thunk v)
  | `String.Internal.any, #[.str s, p] => do
    for c in s.toList do
      if let .num 1 ← apply depth p #[.num c.toNat] then return some (.num 1)
    return some (.num 0)
  | `String.Internal.nextWhile, #[.str s, p, .num i] => do
    let mut i : String.Pos.Raw := ⟨i⟩
    while !String.Pos.Raw.atEnd s i do
      let .num 1 ← apply depth p #[.num (String.Pos.Raw.get s i).toNat] | break
      i := String.Pos.Raw.next s i
    return some (.num i.byteIdx)
  | `String.Internal.foldl, #[f, init, .str s] => do
    let mut acc := init
    for c in s.toList do
      acc ← apply depth f #[acc, .num c.toNat]
    return some acc
  | _, _ => return none

/-- Call a declaration with exactly its parameter count of arguments. -/
partial def call (depth : Nat) (f : Name) (args : Array Value) : M Value := do
  if depth > (← read).cfg.maxDepth then throw .outOfFuel
  tick
  if args.isEmpty then
    if let some v := (← get).consts[f]? then return v
    let v ← callLoop depth f args
    modify fun s => { s with consts := s.consts.insert f v }
    return v
  callLoop depth f args

/-- Calls the function `f` on `args`. The function first tries the special forms and the primitive
table, then the IR of the declaration. A tail call replaces the current call. -/
partial def callLoop (depth : Nat) (f : Name) (args : Array Value) : M Value := do
  if let some v ← special depth f args then return v
  -- the table also overrides a few Lean-implemented declarations (e.g. `Nat.reprFast`)
  if let some p := Prim.table[f]? then
    match p args with
    | .ok v => return v
    | .error e => throw e
  match ← getDecl f with
  | .fdecl _ xs _ body _ =>
    if xs.size != args.size then
      throw (.stuck s!"{f}: {xs.size} params, {args.size} args")
    let mut fr : Frame := {}
    for h : i in [0:xs.size] do
      fr := fr.bind xs[i].x args[i]!
    match ← evalBody (depth + 1) fr body with
    | .val v => return v
    | .tail g as =>
      tick
      callLoop depth g as
  | .extern n _ _ ext =>
    -- (the primitive table was consulted above)
    if ext.entries.contains .opaque then throw (.unsupported s!"no exported IR for {n}")
    throw (.unsupported s!"extern {n}")

/-- Evaluate one IR expression in the frame `fr`. -/
partial def evalExpr (depth : Nat) (fr : Frame) : IR.Expr → M Value
  | .ctor i ys => do
    if i.isScalar then return .num i.cidx
    return .ctor i.cidx (← fr.args ys) #[]
  | .reset _ _ => pure .irr
  | .reuse _ i _ ys => do
    if i.isScalar then return .num i.cidx
    return .ctor i.cidx (← fr.args ys) #[]
  | .proj i x => do
    match ← fr.get x with
    | .ctor _ os _ => match os[i]? with
      | some v => pure v
      | none => throw (.stuck s!"proj {i} out of range")
    | .int v => if i == 0 then pure (if v ≥ 0 then .num v.toNat else .num (-v - 1).toNat)
                else throw (.stuck "proj on Int")
    | .thunk v => pure v
    | v => throw (.unsupported s!"proj {i} on {v.describe}")
  | .uproj i x => do
    match ← fr.get x with
    | .ctor _ _ ss => getScalar ss (8 * i)
    | v => throw (.unsupported s!"uproj on {v.describe}")
  | .sproj n o x => do
    match ← fr.get x with
    | .ctor _ _ ss => getScalar ss (8 * n + o)
    | v => throw (.unsupported s!"sproj on {v.describe}")
  | .fap c ys => do call depth c (← fr.args ys)
  | .pap c ys => do
    let d ← getDecl c
    return .pap c (paramsOf d).size (← fr.args ys)
  | .ap x ys => do apply depth (← fr.get x) (← fr.args ys)
  | .box _ x => fr.get x
  | .unbox x => fr.get x
  | .lit (.num n) => pure (.num n)
  | .lit (.str s) => pure (.str s)
  | .isShared _ => pure (.num 0)

/-- Evaluates a function body. The function returns a call in tail position as `Res.tail`, and does
not make the call. -/
partial def evalBody (depth : Nat) (fr : Frame) : FnBody → M Res
  | .vdecl x _ e b => do
    tick
    if let .fap c ys := e then
      if let .ret (.var y) := b then
        if y == x then
          return .tail c (← fr.args ys)
    let v ← evalExpr depth fr e
    evalBody depth (fr.bind x v) b
  | .jdecl j xs v b =>
    evalBody depth { fr with joins := fr.joins.insert j.idx (xs, v) } b
  | .set x i y b => do
    match ← fr.get x with
    | .ctor t os ss => evalBody depth (fr.bind x (.ctor t (os.set! i (← fr.arg y)) ss)) b
    | v => throw (.unsupported s!"set on {v.describe}")
  | .setTag x c b => do
    match ← fr.get x with
    | .ctor _ os ss => evalBody depth (fr.bind x (.ctor c os ss)) b
    | v => throw (.unsupported s!"setTag on {v.describe}")
  | .uset x i y b => do
    match ← fr.get x with
    | .ctor t os ss => evalBody depth (fr.bind x (.ctor t os (setScalar ss (8 * i) (← fr.get y)))) b
    | v => throw (.unsupported s!"uset on {v.describe}")
  | .sset x n o y _ b => do
    match ← fr.get x with
    | .ctor t os ss =>
      evalBody depth (fr.bind x (.ctor t os (setScalar ss (8 * n + o) (← fr.get y)))) b
    | v => throw (.unsupported s!"sset on {v.describe}")
  | .inc _ _ _ _ b => evalBody depth fr b
  | .dec _ _ _ _ b => evalBody depth fr b
  | .del _ b => evalBody depth fr b
  | .case _ x _ alts => do
    let t ← tagOf (← fr.get x)
    let some alt := alts.find? (fun
        | .ctor i _ => i.cidx == t
        | .default _ => true)
      | throw (.stuck s!"case: no alternative for tag {t}")
    evalBody depth fr alt.body
  | .ret y => return .val (← fr.arg y)
  | .jmp j ys => do
    tick
    let some (xs, b) := fr.joins[j.idx]? | throw (.stuck s!"unknown join point {j.idx}")
    let vs ← fr.args ys
    let mut fr := fr
    for h : i in [0:xs.size] do
      fr := fr.bind xs[i].x vs[i]!
    evalBody depth fr b
  | .unreachable => throw (.stuck "unreachable")

end

/-- Evaluates the declaration `n` with zero parameters (for example, `def p : String := ...`). -/
def evalConst (env : Environment) (n : Name) (cfg : Config := {}) : Except Error Value :=
  match ((call 0 n #[]).run { env, cfg }).run { fuel := cfg.fuel } with
  | .ok v _ => .ok v
  | .error e _ => .error e

/-- Like `evalConst`, rendered as text when the value is a `String` (or a number). -/
def evalString (env : Environment) (n : Name) (cfg : Config := {}) : Except Error String := do
  match ← evalConst env n cfg with
  | .str s => pure s
  | .num k => pure (toString k)
  | v => throw (.unsupported s!"result shape {v.describe}")

end Ideil.Rt.Interp
