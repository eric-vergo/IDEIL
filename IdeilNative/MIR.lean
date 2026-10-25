/-! # IdeilNative.MIR: a small target-independent machine IR (WP-12)

Functions are lists of basic blocks over virtual registers. Every register holds a 64-bit
machine word; its `Width` says how many low bits are meaningful. The invariant all lowering
keeps is *canonical zero extension*: a register of width `w` always holds a value `< 2^w`.
With it, `and/or/xor/udiv/urem/lshr` and every unsigned comparison can run at 64 bits, and
only `add/sub/mul/shl/not` need a `zext` afterwards to drop the carry bits.

Join points are blocks with parameters: `br b args` copies `args` into `b`'s parameters as a
parallel move. Block 0's parameters are the function's parameters, so a self tail call is
`br 0 args`. -/

namespace IdeilNative.MIR

/-- Meaningful bit width of a register. -/
inductive Width where
  | w8 | w16 | w32 | w64
  deriving BEq, Repr, Inhabited

def Width.bits : Width → Nat
  | .w8 => 8 | .w16 => 16 | .w32 => 32 | .w64 => 64

def Width.mask (w : Width) : UInt64 :=
  if w.bits == 64 then 0xFFFFFFFFFFFFFFFF else ((1 : UInt64) <<< w.bits.toUInt64) - 1

abbrev Reg := Nat

inductive BinOp where
  | add | sub | mul | udiv | urem | and | or | xor | shl | lshr
  deriving BEq, Repr, Inhabited

/-- Unsigned comparisons; the result register is 0 or 1. -/
inductive Cond where
  | eq | ne | ult | ule | ugt | uge
  deriving BEq, Repr, Inhabited

inductive Inst where
  | const (dst : Reg) (v : UInt64)
  | mov (dst src : Reg)
  | bin (op : BinOp) (dst a b : Reg)
  /-- `dst := ~~~a` (all 64 bits; follow with `zext` for narrow widths). -/
  | not (dst a : Reg)
  | cmp (c : Cond) (dst a b : Reg)
  /-- `dst := src &&& w.mask`. -/
  | zext (w : Width) (dst src : Reg)
  /-- Direct call to a symbol (an assembler name such as `_n_f1`); result in `dst`. -/
  | call (dst : Reg) (sym : String) (args : Array Reg)
  deriving Repr, Inhabited

inductive Term where
  | ret (r : Reg)
  | br (target : Nat) (args : Array Reg)
  /-- If `r ≠ 0` go to `t`, else to `f` (neither takes arguments). -/
  | condbr (r : Reg) (t f : Nat)
  deriving Repr, Inhabited

structure Block where
  params : Array Reg := #[]
  insts : Array Inst := #[]
  term : Term := .ret 0
  deriving Repr, Inhabited

structure Fn where
  /-- Assembler symbol, e.g. `_n_f1`. -/
  sym : String
  params : Array Reg
  blocks : Array Block
  /-- Number of virtual registers (`0 .. nregs-1`). -/
  nregs : Nat
  deriving Repr, Inhabited

def Inst.uses : Inst → Array Reg
  | .const .. => #[]
  | .mov _ s => #[s]
  | .bin _ _ a b => #[a, b]
  | .not _ a => #[a]
  | .cmp _ _ a b => #[a, b]
  | .zext _ _ s => #[s]
  | .call _ _ as => as

def Inst.defs : Inst → Option Reg
  | .const d _ | .mov d _ | .bin _ d _ _ | .not d _ | .cmp _ d _ _ | .zext _ d _ | .call d _ _ =>
    some d

def Fn.instCount (f : Fn) : Nat := f.blocks.foldl (fun n b => n + b.insts.size + 1) 0

end IdeilNative.MIR
