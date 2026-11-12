/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Metrics

/-!
# A TeX math layout spike

Throwaway research code, not product code. A tiny TeX math parser and box layout in
Lean that follows KaTeX 0.19.1's rules for symbols, inter-atom spacing, scripts (TeXbook rule 18)
and fractions (rule 15), with KaTeX's own font metrics (Metrics.lean). It prints each formula's
height, depth and width in em, so `diff.mjs` can compare them with what KaTeX lays out in a browser,
and times the layout. Question it answers: is a Lean layout at KaTeX parity a matter of
transcribing KaTeX's rules and tables (numbers agree to rounding), and how fast is it?
-/

namespace TexSpike

/-- TeX's atom classes (the ones the spike needs). -/
inductive Cls | ord | op | bin | rel | opn | cls | punct
  deriving BEq, Repr, Inhabited

/-- A parsed formula: symbols, groups, scripts and fractions. -/
inductive Node where
  | sym (cp : Nat) (k : Cls) (italicFont : Bool)
  | group (xs : Array Node)
  | supsub (base : Node) (sup sub : Option Node)
  | frac (num den : Node)
  deriving Inhabited

/-- A laid-out box in em of the text size: width, height, depth, italic correction. -/
structure Box where
  w : Float := 0
  h : Float := 0
  d : Float := 0
  italic : Float := 0
  deriving Inhabited

/-- A math style: size 0 display, 1 text, 2 script, 3 scriptscript; cramped or not. -/
structure Style where
  size : Nat
  cramped : Bool := false

def Style.idx (s : Style) : Nat := if s.size ≤ 1 then 0 else if s.size == 2 then 1 else 2
def Style.mult (s : Style) : Float := if s.size ≤ 1 then 1.0 else if s.size == 2 then 0.7 else 0.5
def Style.sup (s : Style) : Style := { s with size := if s.size ≤ 1 then 2 else 3 }
def Style.sub (s : Style) : Style := { size := if s.size ≤ 1 then 2 else 3, cramped := true }
def Style.num (s : Style) : Style := { s with size := min 3 (s.size + 1) }
def Style.den (s : Style) : Style := { size := min 3 (s.size + 1), cramped := true }

/-- KaTeX's sigma and xi table (fontMetrics.ts), per size index, in em of that size's font. -/
def sigma (key : String) : Array Float :=
  match key with
  | "xHeight" => #[0.431, 0.431, 0.431] | "quad" => #[1.0, 1.171, 1.472]
  | "num1" => #[0.677, 0.732, 0.925] | "num2" => #[0.394, 0.384, 0.387]
  | "denom1" => #[0.686, 0.752, 1.025] | "denom2" => #[0.345, 0.344, 0.532]
  | "sup1" => #[0.413, 0.503, 0.504] | "sup2" => #[0.363, 0.431, 0.404]
  | "sup3" => #[0.289, 0.286, 0.294] | "sub1" => #[0.150, 0.143, 0.200]
  | "sub2" => #[0.247, 0.286, 0.400] | "supDrop" => #[0.386, 0.353, 0.494]
  | "subDrop" => #[0.050, 0.071, 0.100] | "axisHeight" => #[0.25, 0.25, 0.25]
  | "rule" => #[0.04, 0.049, 0.049] | _ => #[0, 0, 0]

/-- A sigma in absolute em for style `s`. -/
def sg (s : Style) (key : String) : Float := (sigma key)[s.idx]! * s.mult

/-- The metrics of a code point: `[depth, height, italic, skew, width]`. -/
def metric (cp : Nat) (italicFont : Bool) : Array Float :=
  let t := if italicFont then mathItalic else mainRegular
  match t.find? (·.1 == cp) with
  | some (_, m) => m
  | none => #[0, 0, 0, 0, 0.5]

/-- TeX's spacing between atom classes in mu (0: none), and whether it is dropped in script
styles (TeXbook p. 170, KaTeX spacingData.ts). -/
def space (a b : Cls) : Nat × Bool :=
  match a, b with
  | .ord, .op | .op, .ord | .op, .op | .cls, .op => (3, false)
  | .ord, .bin | .bin, .ord | .bin, .op | .bin, .opn | .cls, .bin | .op, .bin => (4, true)
  | .ord, .rel | .rel, .ord | .rel, .op | .rel, .opn | .cls, .rel | .op, .rel => (5, true)
  | .punct, _ => (3, true)
  | _, _ => (0, false)

/-- The class an atom of a list ends up with: a binary operator after nothing, a binary
operator, an operator, a relation, an opening or a punctuation, or before a relation, closing or
punctuation, is an ordinary atom (TeXbook rules 5 and 6). -/
def fixBins (cs : Array Cls) : Array Cls := Id.run do
  let mut out := cs
  for i in [0:cs.size] do
    if out[i]! == .bin then
      let prevBad := i == 0 || [Cls.bin, .op, .rel, .opn, .punct].contains out[i - 1]!
      let nextBad := i + 1 < cs.size && [Cls.rel, .cls, .punct].contains cs[i + 1]!
      if prevBad || nextBad then out := out.set! i .ord
  return out

/-- The class of a node as an atom of its list. -/
def Node.cls : Node → Cls
  | .sym _ c _ => c
  | .supsub b _ _ => b.cls
  | _ => .ord

/-- A single symbol, or a group holding one (KaTeX's `isCharacterBox`). -/
partial def Node.isChar : Node → Bool
  | .sym .. => true
  | .group xs => xs.size == 1 && xs[0]!.isChar
  | _ => false

mutual
/-- Lay out a node in style `s`. -/
partial def lay (s : Style) : Node → Box
  | .sym cp _ it =>
    let m := metric cp it
    let k := s.mult
    { w := (m[4]! + m[2]!) * k, h := m[1]! * k, d := m[0]! * k, italic := m[2]! * k }
  | .group xs => layList s xs
  | .frac n d => Id.run do
    let nb := lay s.num n
    let db := lay s.den d
    let rw := sg s "rule"
    let disp := s.size == 0
    let clearance := if disp then 3 * rw else rw
    let mut ns := sg s (if disp then "num1" else "num2")
    let mut ds := sg s (if disp then "denom1" else "denom2")
    let ax := sg s "axisHeight"
    if (ns - nb.d) - (ax + 0.5 * rw) < clearance then
      ns := ns + clearance - ((ns - nb.d) - (ax + 0.5 * rw))
    if (ax - 0.5 * rw) - (db.h - ds) < clearance then
      ds := ds + clearance - ((ax - 0.5 * rw) - (db.h - ds))
    -- the null delimiters are at the base size (KaTeX: `baseSizingClasses`)
    return { w := max nb.w db.w + 2 * 0.12, h := ns + nb.h, d := ds + db.d }
  | .supsub base sup sub =>
    let b := lay s base
    let isChar := base.isChar
    let xh := sg s "xHeight"
    let ss := 0.05
    let minSup := if s.size == 0 then sg s "sup1" else if s.cramped then sg s "sup3"
      else sg s "sup2"
    let supb := sup.map (lay s.sup)
    let subb := sub.map (lay s.sub)
    let supShift0 := if isChar then 0 else b.h - sg s.sup "supDrop"
    let subShift0 := if isChar then 0 else b.d + sg s.sub "subDrop"
    let italicBack := if isChar then b.italic else 0
    match supb, subb with
    | some p, some q => Id.run do
      let mut sp := max (max supShift0 minSup) (p.d + 0.25 * xh)
      let mut sb := max subShift0 (sg s "sub2")
      let gap := 4 * sg s "rule"
      if (sp - p.d) - (q.h - sb) < gap then
        sb := gap - (sp - p.d) + q.h
        let psi := 0.8 * xh - (sp - p.d)
        if psi > 0 then
          sp := sp + psi
          sb := sb - psi
      let r : Box := { w := b.w + max (p.w + ss) (q.w - italicBack + ss),
                       h := max b.h (sp + p.h), d := max b.d (sb + q.d) }
      return r
    | some p, none =>
      let sp := max (max supShift0 minSup) (p.d + 0.25 * xh)
      { w := b.w + p.w + ss, h := max b.h (sp + p.h), d := max b.d (p.d - sp) }
    | none, some q =>
      let sb := max (max subShift0 (sg s "sub1")) (q.h - 0.8 * xh)
      { w := b.w + q.w - italicBack + ss, h := max b.h (q.h - sb), d := max b.d (sb + q.d) }
    | none, none => b

/-- Lay out a list: boxes side by side with TeX's inter-atom spacing. -/
partial def layList (s : Style) (xs : Array Node) : Box := Id.run do
  let cs := fixBins (xs.map Node.cls)
  let mu := sg s "quad" / 18
  let mut out : Box := {}
  for i in [0:xs.size] do
    let b := lay s xs[i]!
    if i > 0 then
      let (n, tight) := space cs[i - 1]! cs[i]!
      if !(tight && s.size ≥ 2) then out := { out with w := out.w + n.toFloat * mu }
    out := { w := out.w + b.w, h := max out.h b.h, d := max out.d b.d,
             italic := b.italic }
  return out
end

/-- A tiny parser: letters, digits, `+ - = ( ) ,`, braces, `^`, `_`, `\frac`, a few commands. -/
partial def parse (cs : List Char) : Array Node × List Char := Id.run do
  let mut out : Array Node := #[]
  let mut cs := cs
  repeat
    match cs with
    | [] => break
    | '}' :: _ => break
    | c :: rest =>
      if c == '^' || c == '_' then
        let (arg, rest') := atom rest
        let base := out.back?.getD (.group #[])
        out := out.pop
        out := out.push <| match base, c with
          | .supsub b p none, '_' => .supsub b p (some arg)
          | .supsub b none q, '^' => .supsub b (some arg) q
          | b, '^' => .supsub b (some arg) none
          | b, _ => .supsub b none (some arg)
        cs := rest'
      else
        let (n, rest') := atom (c :: rest)
        out := out.push n
        cs := rest'
  return (out, cs)
where
  /-- One atom: a group, a command with its arguments, or a character. -/
  atom : List Char → Node × List Char
  | '{' :: rest =>
    let (xs, rest') := parse rest
    (.group xs, rest'.drop 1)
  | '\\' :: rest =>
    let name := String.ofList (rest.takeWhile Char.isAlpha)
    let rest := rest.drop name.length
    match name with
    | "frac" =>
      let (n, r1) := atom rest
      let (d, r2) := atom r1
      (.frac n d, r2)
    | "cdot" => (.sym 0x22c5 .bin false, rest)
    | "alpha" => (.sym 0x3b1 .ord true, rest)
    | "beta" => (.sym 0x3b2 .ord true, rest)
    | "pi" => (.sym 0x3c0 .ord true, rest)
    | _ => (.sym 63 .ord false, rest)
  | c :: rest =>
    let k := if c == '+' || c == '-' then Cls.bin else if c == '=' then .rel
      else if c == '(' then .opn else if c == ')' then .cls else if c == ',' then .punct
      else .ord
    let cp := if c == '-' then 0x2212 else c.toNat
    (.sym cp k c.isAlpha, rest)
  | [] => (.group #[], [])

end TexSpike

open TexSpike in
/-- `spike FILE [display]`: one `h d w` line per formula; `spike FILE bench N`: time N passes. -/
def main (args : List String) : IO Unit := do
  let lines := (← IO.FS.lines args[0]!).filter (· ≠ "")
  let style : Style := { size := if args.contains "display" then 0 else 1 }
  let trees := lines.map fun l => (parse l.toList).1
  match args with
  | [_, "bench", n] =>
    let t0 ← IO.monoNanosNow
    let mut acc := 0.0
    for _ in [0:n.toNat!] do
      for l in lines do
        let b := layList style (parse l.toList).1
        acc := acc + b.w
    let t1 ← IO.monoNanosNow
    let k := (n.toNat! * lines.size).toFloat
    let us := (t1 - t0).toFloat / k / 1000.0
    IO.println s!"{k} formulas parsed and laid out, {us} µs each ({acc})"
  | _ =>
    for t in trees do
      let b := layList style t
      IO.println s!"{b.h} {b.d} {b.w}"
