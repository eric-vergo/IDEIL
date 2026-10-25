import Std.Data.HashMap
import IdeilNative.MIR
import IdeilNative.RegAlloc

/-! # IdeilNative.Arm64: arm64 instruction selection and encoding (WP-12)

`AInst` is the small set of A64 instructions the code generator uses. Each one has two
renderings that must agree: `encode` (the 32-bit word, from the Arm ARM encodings) and
`AInst.text` (llvm-mc syntax). `native-test/run.sh` assembles the text with
`llvm-mc -triple arm64-apple-macos` and compares the bytes, so a wrong encoding shows up as a
byte diff at its offset.

Calling convention (AAPCS64 / Apple arm64): arguments in `x0`..`x7`, result in `x0`, frame
record `x29`/`x30`, 16-byte aligned `sp`. Apple's ABI leaves the high bits of a narrow
(8/16/32-bit) argument unspecified, so `Lower` starts block 0 with a `zext` of each narrow
parameter, which restores the MIR's canonical-form invariant. Narrow results are already canonical. Only
`x0`..`x11` are used, all caller-saved, so nothing besides `x29`/`x30` needs saving. Calls are
`bl sym`: resolved directly when `sym` is defined in this object (as llvm-mc does for a
global symbol in the same section when `.subsections_via_symbols` is absent), otherwise left as
imm26 = 0 with an `ARM64_RELOC_BRANCH26` against the undefined symbol. -/

namespace IdeilNative.Arm64
open IdeilNative.MIR IdeilNative.RegAlloc

/-- Condition codes (A64 encoding). -/
inductive CC where
  | eq | ne | hs | lo | hi | ls
  deriving BEq, Repr, Inhabited

def CC.code : CC → Nat
  | .eq => 0 | .ne => 1 | .hs => 2 | .lo => 3 | .hi => 8 | .ls => 9

def CC.name : CC → String
  | .eq => "eq" | .ne => "ne" | .hs => "hs" | .lo => "lo" | .hi => "hi" | .ls => "ls"

def CC.ofCond : Cond → CC
  | .eq => .eq | .ne => .ne | .ult => .lo | .ule => .ls | .ugt => .hi | .uge => .hs

/-- Three-register data-processing instructions (64-bit forms). -/
inductive RRR where
  | add | sub | mul | udiv | and | orr | eor | lsl | lsr
  deriving BEq, Repr, Inhabited

def RRR.base : RRR → UInt32
  | .add => 0x8B000000 | .sub => 0xCB000000 | .mul => 0x9B007C00 | .udiv => 0x9AC00800
  | .and => 0x8A000000 | .orr => 0xAA000000 | .eor => 0xCA000000
  | .lsl => 0x9AC02000 | .lsr => 0x9AC02400

def RRR.name : RRR → String
  | .add => "add" | .sub => "sub" | .mul => "mul" | .udiv => "udiv" | .and => "and"
  | .orr => "orr" | .eor => "eor" | .lsl => "lsl" | .lsr => "lsr"

/-- Register 31 is `sp` in `add/sub (immediate)` and load/store bases, `xzr` elsewhere. -/
inductive AInst where
  | label (name : String)
  | movz (rd imm16 hw : Nat)
  | movk (rd imm16 hw : Nat)
  | addImm (rd rn imm12 : Nat)
  | subImm (rd rn imm12 : Nat)
  | rrr (op : RRR) (rd rn rm : Nat)
  | msub (rd rn rm ra : Nat)
  | mvn (rd rm : Nat)
  /-- `and xd, xn, #(2^bits - 1)` for `bits ∈ {8, 16, 32}`. -/
  | andLow (rd rn bits : Nat)
  | cmp (rn rm : Nat)
  | cset (rd : Nat) (cc : CC)
  | cbnz (rt : Nat) (target : String)
  | b (target : String)
  | bl (sym : String)
  | ret
  | ldr (rt rn off : Nat)
  | str (rt rn off : Nat)
  /-- `stp x29, x30, [sp, #-16]!` -/
  | pushFrame
  /-- `ldp x29, x30, [sp], #16` -/
  | popFrame
  deriving Repr, Inhabited

def xr (n : Nat) : String := s!"x{n}"
def spr (n : Nat) : String := if n == 31 then "sp" else s!"x{n}"
def hex (n : Nat) : String := "0x" ++ String.ofList (Nat.toDigits 16 n)

def AInst.text : AInst → String
  | .label n => s!"{n}:"
  | .movz d i hw => s!"\tmovz\t{xr d}, #{hex i}" ++ (if hw == 0 then "" else s!", lsl #{16 * hw}")
  | .movk d i hw => s!"\tmovk\t{xr d}, #{hex i}" ++ (if hw == 0 then "" else s!", lsl #{16 * hw}")
  | .addImm d n i => s!"\tadd\t{spr d}, {spr n}, #{i}"
  | .subImm d n i => s!"\tsub\t{spr d}, {spr n}, #{i}"
  | .rrr op d n m => s!"\t{op.name}\t{xr d}, {xr n}, {xr m}"
  | .msub d n m a => s!"\tmsub\t{xr d}, {xr n}, {xr m}, {xr a}"
  | .mvn d m => s!"\tmvn\t{xr d}, {xr m}"
  | .andLow d n bits => s!"\tand\t{xr d}, {xr n}, #{hex (2 ^ bits - 1)}"
  | .cmp n m => s!"\tcmp\t{xr n}, {xr m}"
  | .cset d cc => s!"\tcset\t{xr d}, {cc.name}"
  | .cbnz t l => s!"\tcbnz\t{xr t}, {l}"
  | .b l => s!"\tb\t{l}"
  | .bl s => s!"\tbl\t{s}"
  | .ret => "\tret"
  | .ldr t n o => s!"\tldr\t{xr t}, [{spr n}, #{o}]"
  | .str t n o => s!"\tstr\t{xr t}, [{spr n}, #{o}]"
  | .pushFrame => "\tstp\tx29, x30, [sp, #-16]!"
  | .popFrame => "\tldp\tx29, x30, [sp], #16"

def AInst.size : AInst → Nat
  | .label _ => 0
  | _ => 4

def u (n : Nat) : UInt32 := n.toUInt32

/-- Encode one instruction at byte offset `pc`; `labels` resolves branch targets. -/
def encode (labels : Std.HashMap String Nat) (pc : Nat) : AInst → Except String UInt32
  | .label _ => throw "label has no encoding"
  | .movz d i hw => pure (u 0xD2800000 ||| (u hw <<< 21) ||| (u i <<< 5) ||| u d)
  | .movk d i hw => pure (u 0xF2800000 ||| (u hw <<< 21) ||| (u i <<< 5) ||| u d)
  | .addImm d n i => pure (u 0x91000000 ||| (u i <<< 10) ||| (u n <<< 5) ||| u d)
  | .subImm d n i => pure (u 0xD1000000 ||| (u i <<< 10) ||| (u n <<< 5) ||| u d)
  | .rrr op d n m => pure (op.base ||| (u m <<< 16) ||| (u n <<< 5) ||| u d)
  | .msub d n m a => pure (u 0x9B008000 ||| (u m <<< 16) ||| (u a <<< 10) ||| (u n <<< 5) ||| u d)
  | .mvn d m => pure (u 0xAA2003E0 ||| (u m <<< 16) ||| u d)
  | .andLow d n bits => pure (u 0x92400000 ||| (u (bits - 1) <<< 10) ||| (u n <<< 5) ||| u d)
  | .cmp n m => pure (u 0xEB00001F ||| (u m <<< 16) ||| (u n <<< 5))
  | .cset d cc => pure (u 0x9A9F07E0 ||| (u (cc.code ^^^ 1) <<< 12) ||| u d)
  | .cbnz t l => do
    let off ← rel l 19
    pure (u 0xB5000000 ||| (off <<< 5) ||| u t)
  | .b l => do
    let off ← rel l 26
    pure (u 0x14000000 ||| off)
  | .bl s =>
    -- a symbol defined in this section is resolved here (llvm-mc does the same without
    -- `.subsections_via_symbols`); an undefined one keeps imm26 = 0 for its relocation
    if labels.contains s then do pure (0x94000000 ||| (← rel s 26)) else pure 0x94000000
  | .ret => pure 0xD65F03C0
  | .ldr t n o => pure (u 0xF9400000 ||| (u (o / 8) <<< 10) ||| (u n <<< 5) ||| u t)
  | .str t n o => pure (u 0xF9000000 ||| (u (o / 8) <<< 10) ||| (u n <<< 5) ||| u t)
  | .pushFrame => pure 0xA9BF7BFD
  | .popFrame => pure 0xA8C17BFD
where
  rel (l : String) (bits : Nat) : Except String UInt32 := do
    let some t := labels[l]? | throw s!"undefined label {l}"
    let d : Int := (Int.ofNat t - Int.ofNat pc) / 4
    let lim : Int := 2 ^ (bits - 1)
    if d < -lim || d ≥ lim then throw s!"branch to {l} out of range"
    pure ((d % (2 ^ bits : Int)).toNat.toUInt32)

/-- Code for one function, before label resolution. -/
structure FnCode where
  sym : String
  insts : Array AInst

def blockLabel (sym : String) (b : Nat) : String := s!"L{sym}_b{b}"

def scratch0 : Nat := 9
def scratch1 : Nat := 10
def scratch2 : Nat := 11
def sp : Nat := 31

/-- Instruction selection for one MIR function under the all-spill allocation. -/
def selectFn (f : Fn) : Except String FnCode := do
  let fr ← frameOf f
  let mut out : Array AInst := #[]
  let ld := fun (r : Nat) (v : Reg) => AInst.ldr r sp (slot v)
  let st := fun (r : Nat) (v : Reg) => AInst.str r sp (slot v)
  -- prologue
  out := out.push .pushFrame |>.push (.addImm 29 sp 0)
  if fr.bytes > 0 then out := out.push (.subImm sp sp fr.bytes)
  if f.blocks.isEmpty then throw s!"{f.sym}: no blocks"
  for h : i in [0:f.params.size] do
    out := out.push (st i f.params[i])
  for h : bi in [0:f.blocks.size] do
    let blk := f.blocks[bi]
    out := out.push (.label (blockLabel f.sym bi))
    for ins in blk.insts do
      match ins with
      | .const d v =>
        out := out.push (.movz scratch0 (v &&& 0xFFFF).toNat 0)
        for k in [1:4] do
          let c := ((v >>> (16 * k).toUInt64) &&& 0xFFFF).toNat
          if c != 0 then out := out.push (.movk scratch0 c k)
        out := out.push (st scratch0 d)
      | .mov d s => out := out.push (ld scratch0 s) |>.push (st scratch0 d)
      | .bin op d a b =>
        out := out.push (ld scratch0 a) |>.push (ld scratch1 b)
        match op with
        | .urem =>
          out := out.push (.rrr .udiv scratch2 scratch0 scratch1)
            |>.push (.msub scratch2 scratch2 scratch1 scratch0)
        | _ =>
          let r : RRR := match op with
            | .add => .add | .sub => .sub | .mul => .mul | .udiv => .udiv | .and => .and
            | .or => .orr | .xor => .eor | .shl => .lsl | .lshr => .lsr | .urem => .udiv
          out := out.push (.rrr r scratch2 scratch0 scratch1)
        out := out.push (st scratch2 d)
      | .not d a => out := out.push (ld scratch0 a) |>.push (.mvn scratch2 scratch0) |>.push (st scratch2 d)
      | .cmp c d a b =>
        out := out.push (ld scratch0 a) |>.push (ld scratch1 b) |>.push (.cmp scratch0 scratch1)
          |>.push (.cset scratch2 (CC.ofCond c)) |>.push (st scratch2 d)
      | .zext w d s =>
        out := out.push (ld scratch0 s)
        if w != .w64 then out := out.push (.andLow scratch0 scratch0 w.bits)
        out := out.push (st scratch0 d)
      | .call d sym as =>
        if as.size > 8 then throw s!"{f.sym}: call to {sym} with {as.size} arguments"
        for h : i in [0:as.size] do out := out.push (ld i as[i])
        out := out.push (.bl sym) |>.push (st 0 d)
    match blk.term with
    | .ret r =>
      out := out.push (ld 0 r) |>.push (.addImm sp 29 0) |>.push .popFrame |>.push .ret
    | .br t as =>
      let some tb := f.blocks[t]? | throw s!"{f.sym}: branch to missing block {t}"
      if as.size > 8 || as.size != tb.params.size then
        throw s!"{f.sym}: block {t} takes {tb.params.size} arguments, got {as.size} (max 8)"
      -- parallel move: load every source before writing any destination
      for h : i in [0:as.size] do out := out.push (ld i as[i])
      for h : i in [0:as.size] do out := out.push (st i tb.params[i]!)
      out := out.push (.b (blockLabel f.sym t))
    | .condbr r t e =>
      out := out.push (ld scratch0 r) |>.push (.cbnz scratch0 (blockLabel f.sym t))
        |>.push (.b (blockLabel f.sym e))
  pure { sym := f.sym, insts := out }

/-- A whole `__text` section: bytes, its llvm-mc twin, symbol offsets, branch relocations. -/
structure Text where
  bytes : ByteArray
  asm : String
  syms : Array (String × Nat)
  /-- `(offset, symbol)` of every `bl` to a symbol not defined in this section. -/
  relocs : Array (Nat × String)

def assemble (fns : Array FnCode) : Except String Text := do
  -- pass 1: label and symbol offsets
  let mut labels : Std.HashMap String Nat := {}
  let mut syms : Array (String × Nat) := #[]
  let mut pc := 0
  for f in fns do
    syms := syms.push (f.sym, pc)
    labels := labels.insert f.sym pc
    for i in f.insts do
      if let .label n := i then labels := labels.insert n pc
      pc := pc + i.size
  -- pass 2: encode
  let mut bytes := ByteArray.empty
  let mut asm := "\t.section\t__TEXT,__text,regular,pure_instructions\n"
  let mut relocs := #[]
  pc := 0
  for f in fns do
    asm := asm ++ s!"\t.globl\t{f.sym}\n\t.p2align\t2\n{f.sym}:\n"
    for i in f.insts do
      asm := asm ++ i.text ++ "\n"
      if i.size == 0 then continue
      if let .bl s := i then
        if !labels.contains s then relocs := relocs.push (pc, s)
      let w ← encode labels pc i
      bytes := bytes.push (w &&& 0xFF).toUInt8 |>.push ((w >>> 8) &&& 0xFF).toUInt8
        |>.push ((w >>> 16) &&& 0xFF).toUInt8 |>.push ((w >>> 24) &&& 0xFF).toUInt8
      pc := pc + 4
  pure { bytes, asm, syms, relocs }

end IdeilNative.Arm64
