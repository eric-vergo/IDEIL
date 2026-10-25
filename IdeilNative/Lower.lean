import Lean.Compiler.IR.Basic
import Std.Data.HashMap
import IdeilNative.MIR

/-! # IdeilNative.Lower: scalar-only `Lean.IR.Decl` → MIR (WP-12)

Accepted IR (everything else is a typed `LowerError` naming the construct):
- parameter, result and `let` types `u8`/`u16`/`u32`/`u64`/`usize` (`Bool` and `Decidable`
  are `u8` in the IR);
- `let x := lit n` (numeric literal that fits the width), `let x := fap c ys` where `c` is a
  scalar primitive (table `primOp`) or another function being lowered (then a direct call);
- `case` on a scalar with `ctor` alternatives (their `cidx`) and an optional `default`;
- `jdecl`/`jmp` join points (blocks with parameters), `ret x`;
- a self call in tail position (`let r := f ys; ret r`) becomes `br 0 ys`, a loop, as the C
  backend does. -/

namespace IdeilNative.Lower
open Lean Lean.IR IdeilNative.MIR

inductive LowerError where
  | unsupportedType (fn : Name) (what : String) (ty : String)
  | unsupportedExpr (fn : Name) (ctor : String)
  | unsupportedBody (fn : Name) (ctor : String)
  | unknownCallee (fn : Name) (callee : Name)
  | erasedArg (fn : Name) (callee : Name)
  | literalTooWide (fn : Name) (n : Nat) (bits : Nat)
  | tooManyParams (fn : Name) (n : Nat)
  | notAFunction (fn : Name)
  | unboundVar (fn : Name) (x : Nat)
  deriving Inhabited

def LowerError.toString : LowerError → String
  | .unsupportedType f w t => s!"{f}: unsupported IR type {t} for {w}"
  | .unsupportedExpr f c => s!"{f}: unsupported IR expression `{c}`"
  | .unsupportedBody f c => s!"{f}: unsupported IR statement `{c}`"
  | .unknownCallee f c => s!"{f}: call to `{c}`, which is neither a scalar primitive nor lowered"
  | .erasedArg f c => s!"{f}: erased argument in call to `{c}`"
  | .literalTooWide f n b => s!"{f}: literal {n} does not fit {b} bits"
  | .tooManyParams f n => s!"{f}: {n} parameters (at most 8 register arguments are supported)"
  | .notAFunction f => s!"{f}: extern declaration, not a function body"
  | .unboundVar f x => s!"{f}: unbound variable x_{x}"

instance : ToString LowerError := ⟨LowerError.toString⟩

def widthOf? : IRType → Option Width
  | .uint8 => some .w8
  | .uint16 => some .w16
  | .uint32 => some .w32
  | .uint64 => some .w64
  | .usize => some .w64
  | _ => none

def tyName (t : IRType) : String := toString (repr t)

structure St where
  nregs : Nat := 0
  blocks : Array Block := #[]
  vars : Std.HashMap Nat (Reg × Width) := {}
  jps : Std.HashMap Nat Nat := {}

structure Ctx where
  fn : Name
  /-- Symbol of every function the object defines (lowered decls). -/
  symOf : Name → Option String

abbrev M := ReaderT Ctx (StateT St (Except LowerError))

def err {α : Type} (e : Name → LowerError) : M α := do throw (e (← read).fn)

def freshReg : M Reg := modifyGet fun s => (s.nregs, { s with nregs := s.nregs + 1 })

def newBlock (params : Array Reg := #[]) : M Nat :=
  modifyGet fun s => (s.blocks.size, { s with blocks := s.blocks.push { params } })

def emit (b : Nat) (i : Inst) : M Unit :=
  modify fun s => { s with blocks := s.blocks.modify b fun blk => { blk with insts := blk.insts.push i } }

def setTerm (b : Nat) (t : MIR.Term) : M Unit :=
  modify fun s => { s with blocks := s.blocks.modify b fun blk => { blk with term := t } }

def width (what : String) (t : IRType) : M Width := do
  match widthOf? t with
  | some w => pure w
  | none => err (.unsupportedType · what (tyName t))

def bindVar (x : VarId) (t : IRType) : M Reg := do
  let w ← width s!"x_{x.idx}" t
  let r ← freshReg
  modify fun s => { s with vars := s.vars.insert x.idx (r, w) }
  pure r

def varReg (x : VarId) : M Reg := do
  match (← get).vars[x.idx]? with
  | some (r, _) => pure r
  | none => err (.unboundVar · x.idx)

def argRegs (callee : Name) (ys : Array Arg) : M (Array Reg) :=
  ys.mapM fun
    | .var x => varReg x
    | .erased => err (.erasedArg · callee)

def constReg (b : Nat) (v : UInt64) : M Reg := do
  let r ← freshReg; emit b (.const r v); pure r

/-- Scalar type prefixes of the primitive table. -/
def scalarPrefix? (n : Name) : Option Width :=
  match n with
  | `UInt8 => some .w8 | `UInt16 => some .w16 | `UInt32 => some .w32
  | `UInt64 => some .w64 | `USize => some .w64
  | _ => none

/-- Emit the primitive `c` applied to `as` into `dst` (result width `dw`); `false` if `c` is
not a primitive. -/
def primOp (b : Nat) (c : Name) (dst : Reg) (dw : Width) (as : Array Reg) : M Bool := do
  let bin (op : BinOp) (narrowFix : Bool) : M Bool := do
    if h : as.size = 2 then
      emit b (.bin op dst as[0] as[1])
      if narrowFix && dw != .w64 then emit b (.zext dw dst dst)
      pure true
    else pure false
  let shift (op : BinOp) (w : Width) : M Bool := do
    if h : as.size = 2 then
      let m ← constReg b (w.bits - 1).toUInt64
      let amt ← freshReg
      emit b (.bin .and amt as[1] m)
      emit b (.bin op dst as[0] amt)
      if op == .shl && w != .w64 then emit b (.zext w dst dst)
      pure true
    else pure false
  let cmp (c : Cond) : M Bool := do
    if h : as.size = 2 then emit b (.cmp c dst as[0] as[1]); pure true else pure false
  match c with
  | .str (.str .anonymous ty) op =>
    if ty == "Bool" then
      match op, as with
      | "decEq", #[x, y] => emit b (.cmp .eq dst x y); pure true
      | "not", #[x] => let one ← constReg b 1; emit b (.bin .xor dst x one); pure true
      | "and", #[x, y] => emit b (.bin .and dst x y); pure true
      | "or", #[x, y] => emit b (.bin .or dst x y); pure true
      | "xor", #[x, y] => emit b (.bin .xor dst x y); pure true
      | _, _ => pure false
    else match scalarPrefix? (.mkSimple ty) with
    | none => pure false
    | some w =>
      match op with
      | "add" => bin .add true
      | "sub" => bin .sub true
      | "mul" => bin .mul true
      | "div" => bin .udiv false
      | "mod" => bin .urem false
      | "land" => bin .and false
      | "lor" => bin .or false
      | "xor" => bin .xor false
      | "shiftLeft" => shift .shl w
      | "shiftRight" => shift .lshr w
      | "decEq" => cmp .eq
      | "decLt" => cmp .ult
      | "decLe" => cmp .ule
      | "complement" =>
        if h : as.size = 1 then
          emit b (.not dst as[0])
          if w != .w64 then emit b (.zext w dst dst)
          pure true
        else pure false
      | "toUInt8" | "toUInt16" | "toUInt32" | "toUInt64" | "toUSize" =>
        if h : as.size = 1 then
          -- widening keeps the canonical value; narrowing drops the high bits
          if dw.bits < w.bits then emit b (.zext dw dst as[0]) else emit b (.mov dst as[0])
          pure true
        else pure false
      | _ => pure false
  | `not => if h : as.size = 1 then
      let one ← constReg b 1; emit b (.bin .xor dst as[0] one); pure true else pure false
  | `and => bin .and false
  | `or => bin .or false
  | `xor => bin .xor false
  | _ => pure false

def exprName : IR.Expr → String
  | .ctor .. => "ctor" | .reset .. => "reset" | .reuse .. => "reuse" | .proj .. => "proj"
  | .uproj .. => "uproj" | .sproj .. => "sproj" | .fap .. => "fap" | .pap .. => "pap"
  | .ap .. => "ap" | .box .. => "box" | .unbox .. => "unbox" | .lit (.str _) => "lit (string)"
  | .lit .. => "lit" | .isShared .. => "isShared"

def bodyName : FnBody → String
  | .vdecl .. => "vdecl" | .jdecl .. => "jdecl" | .set .. => "set" | .setTag .. => "setTag"
  | .uset .. => "uset" | .sset .. => "sset" | .inc .. => "inc" | .dec .. => "dec"
  | .del .. => "del" | .case .. => "case" | .ret .. => "ret" | .jmp .. => "jmp"
  | .unreachable => "unreachable"

partial def lowerBody (b : Nat) : FnBody → M Unit
  | .vdecl x ty e k => do
    match e with
    | .lit (.num n) =>
      let dst ← bindVar x ty
      let w ← width s!"x_{x.idx}" ty
      if n ≥ 2 ^ w.bits then err (.literalTooWide · n w.bits)
      emit b (.const dst n.toUInt64)
      lowerBody b k
    | .fap c ys =>
      let as ← argRegs c ys
      let self := (← read).fn
      -- self tail call: `let r := self ys; ret r` → loop back to block 0
      if c == self then
        if let .ret (.var r) := k then
          if r == x then
            setTerm b (.br 0 as)
            return
      let dst ← bindVar x ty
      let w ← width s!"x_{x.idx}" ty
      if ← primOp b c dst w as then lowerBody b k
      else match (← read).symOf c with
        | some sym =>
          emit b (.call dst sym as)
          if w != .w64 then emit b (.zext w dst dst)
          lowerBody b k
        | none => err (.unknownCallee · c)
    | e => err (.unsupportedExpr · (exprName e))
  | .jdecl j xs v k => do
    let ps ← xs.mapM fun p => bindVar p.x p.ty
    let jb ← newBlock ps
    modify fun s => { s with jps := s.jps.insert j.idx jb }
    lowerBody jb v
    lowerBody b k
  | .case _ x xty alts => do
    let _ ← width s!"case scrutinee x_{x.idx}" xty
    let xr ← varReg x
    let mut cur := b
    for h : i in [0:alts.size] do
      let alt := alts[i]
      let isLast := i + 1 == alts.size
      match alt with
      | .default body => lowerBody cur body
      | .ctor info body =>
        if isLast then lowerBody cur body
        else
          let k ← constReg cur info.cidx.toUInt64
          let t ← freshReg
          emit cur (.cmp .eq t xr k)
          let yes ← newBlock
          let no ← newBlock
          setTerm cur (.condbr t yes no)
          lowerBody yes body
          cur := no
  | .ret (.var x) => do setTerm b (.ret (← varReg x))
  | .jmp j ys => do
    let as ← argRegs `jmp ys
    match (← get).jps[j.idx]? with
    | some jb => setTerm b (.br jb as)
    | none => err (.unsupportedBody · s!"jmp to unknown block_{j.idx}")
  | .ret .erased => err (.unsupportedBody · "ret (erased)")
  | other => err (.unsupportedBody · (bodyName other))

/-- Lower one IR decl. `symOf` names every function in the object (including this one). -/
def lowerDecl (symOf : Name → Option String) : Decl → Except LowerError Fn
  | .extern f .. => throw (.notAFunction f)
  | .fdecl f xs ty body _ => do
    let go : M Fn := do
      if xs.size > 8 then err (.tooManyParams · xs.size)
      let _ ← width "result" ty
      let ps ← xs.mapM fun p => bindVar p.x p.ty
      let entry ← newBlock ps
      -- Apple arm64 leaves the high bits of narrow arguments unspecified: canonicalize them.
      -- Block 0 is also the self-tail-call target; re-masking a canonical value is a no-op.
      for p in xs, r in ps do
        let w ← width "parameter" p.ty
        if w != .w64 then emit entry (.zext w r r)
      lowerBody entry body
      let s ← get
      let sym := (symOf f).getD f.toString
      pure { sym, params := ps, blocks := s.blocks, nregs := s.nregs }
    (go.run { fn := f, symOf }).run' {}

/-- Every function a decl calls that is not a primitive (for the transitive closure). -/
partial def callees (d : Decl) : Array Name :=
  let rec goE (acc : Array Name) : IR.Expr → Array Name
    | .fap c _ => if acc.contains c then acc else acc.push c
    | _ => acc
  let rec go (acc : Array Name) : FnBody → Array Name
    | .vdecl _ _ e k => go (goE acc e) k
    | .jdecl _ _ v k => go (go acc v) k
    | .case _ _ _ alts => alts.foldl (fun a alt => go a alt.body) acc
    | b => if b.isTerminal then acc else go acc b.body
  match d with
  | .fdecl _ _ _ b _ => go #[] b
  | _ => #[]

end IdeilNative.Lower
