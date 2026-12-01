/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean
import Ideil.Engine.Types

/-!
# Embedded engine: tagged goal text (spans)

`ppExprSpans e width` prints `e` as `(← ppExpr e).pretty width` does (the same string, see
`IDEIL_SPANS_CHECK`). For each printed line, it returns the `Span`s of that line, read from the tags
of the delaborator:

* `ppExprWithInfos` gives a tagged `Format` and the `Elab.Info` of each tag;
* `TaggedText.prettyTagged` lays it out exactly as `Format.pretty` does (both run `prettyM w 0`);
* `flatten` walks the result with the stack of the tags around each token.

`innermostTagAt` finds the tag under a character, for hovers in goals.

## References

* `docs/design/lean-features.md`: the design of goal spans.
-/

namespace Ideil.Engine.Embedded

open Lean Lean.Widget

/-- Words that are `.keyword` when their innermost tag is not more specific. That is untagged text,
or a tag whose expression is `.other`: a binder, `let`, a match, an application. -/
def spanKeywords : Array String :=
  #["fun", "λ", "↦", "let", "have", "show", "from", "match", "with", "do", "if", "then", "else",
    "∀", "∃", "Type", "Sort", "Prop", "by", "at"]

/-- What a tag says about the text directly in it: its kind and, for an application with a constant
head, that head. (The delaborator does not tag the head separately unless `pp.tagAppFns`.) Thus,
identifier tokens directly in the tag become `.const head`. Examples are `Nat.succ` in `Nat.succ n`
and `.x` in `p.x`. -/
structure TagKind where
  /-- The kind of the tag's expression. -/
  kind : SpanKind := .other
  /-- For an `.other` application: its constant head. -/
  head? : Option Name := none
  deriving BEq, Repr, Inhabited

/-- The span kind of an expression: constant, free variable, sort, literal (also a numeral
`OfNat.ofNat _ n _`), metavariable, else `other`. -/
def kindOfExpr (e : Expr) : SpanKind :=
  match e.consumeMData with
  | .const n _ => .const n
  | .fvar _ => .local
  | .sort _ => .sort
  | .lit _ => .literal
  | .mvar _ => .mvar
  | e => if e.isAppOfArity ``OfNat.ofNat 3 && (e.getArg! 1).consumeMData.isRawNatLit then .literal
    else .other

/-- The kind of a delaborator tag's info (`none`: tag without info, `.other`). -/
def kindOfInfo : Option Elab.Info → SpanKind
  | some (.ofTermInfo ti) => kindOfExpr ti.expr
  | some (.ofDelabTermInfo ti) => kindOfExpr ti.expr
  | some (.ofFieldInfo fi) => .const fi.projName
  | _ => .other

/-- The `TagKind` of a tag's info: its kind, plus the head constant when the kind is `other`. -/
def tagKindOfInfo (i? : Option Elab.Info) : TagKind :=
  let kind := kindOfInfo i?
  let expr? : Option Expr := match i? with
    | some (.ofTermInfo ti) => some ti.expr
    | some (.ofDelabTermInfo ti) => some ti.expr
    | _ => none
  let head? := match kind, expr? with
    | .other, some e => e.consumeMData.getAppFn.consumeMData.constName?
    | _, _ => none
  { kind, head? }

/-- Text pieces: `"\n"`, a run of blanks, a run of identifier characters (`isIdRest` or `.`),
or any other single character. -/
def spanTokens (s : String) : Array String := Id.run do
  let cls (c : Char) : Nat := if c == '\n' then 0 else if c == ' ' || c == '\t' then 1
    else if isIdRest c || c == '.' then 2 else 3
  let mut out : Array String := #[]
  let mut cur := ""
  let mut curCls := 4
  for c in s.toList do
    let k := cls c
    if k == curCls && (k == 1 || k == 2) then
      cur := cur.push c
    else
      unless cur.isEmpty do out := out.push cur
      cur := String.singleton c
      curCls := k
  unless cur.isEmpty do out := out.push cur
  return out

/-- The kind of a token that is not blank, whose innermost tag is `inner?`. -/
def classifyToken (tok : String) (inner? : Option TagKind) : SpanKind :=
  let kw := spanKeywords.contains tok
  match inner? with
  | none => if kw then .keyword else .other
  | some tk => match tk.kind with
    | .other =>
      if kw then .keyword
      else match tk.head? with
        | some h => if tok.any isIdFirst then .const h else .other
        | none => .other
    | k => k

/-- One token on a line: `[start, stop)`, kind, innermost tag id, blank. -/
structure SpanSeg where
  /-- The first codepoint column. -/
  start : Nat
  /-- The first codepoint column after the token. -/
  stop : Nat
  /-- The token's kind (`other` for a blank). -/
  kind : SpanKind
  /-- The id of the innermost tag around the token, if there is one. -/
  tag? : Option Nat
  /-- True if the token is a run of spaces or tabs. -/
  blank : Bool
  deriving Inhabited

/-- Tokens that are next to each other, are not blank, and have the same kind and innermost tag
become one span. The blanks between them go into the span, and the blanks around them are dropped.
-/
def mergeSegs (segs : Array SpanSeg) : Array Span := Id.run do
  let mut out : Array (Span × Option Nat) := #[]
  for s in segs do
    if s.blank then continue
    if let some (sp, t) := out.back? then
      if sp.kind == s.kind && t == s.tag? then
        out := out.pop.push ({ sp with stop := s.stop }, t)
        continue
    out := out.push ({ start := s.start, stop := s.stop, kind := s.kind }, s.tag?)
  return out.map (·.1)

/-- The walk of `flatten`. It appends the tokens of `tt` to the segments of the current line, under
the tags `stack` around them (innermost first). The state is the lines up to now and the column. -/
partial def flattenGo (kindOf : Nat → TagKind) (stack : List (Nat × TagKind)) :
    TaggedText (Nat × Nat) → StateM (Array (Array SpanSeg) × Nat) Unit
  | .text s => do
    for tok in spanTokens s do
      if tok == "\n" then
        modify fun (ls, _) => (ls.push #[], 0)
      else
        modify fun (ls, col) =>
          let n := tok.length
          let blank := tok.all (fun c => c == ' ' || c == '\t')
          let inner? := stack.head?
          let seg : SpanSeg := {
            start := col, stop := col + n, tag? := inner?.map (·.1), blank
            kind := if blank then .other else classifyToken tok (inner?.map (·.2)) }
          (ls.modify (ls.size - 1) (·.push seg), col + n)
  | .append as => as.forM (flattenGo kindOf stack)
  | .tag (n, _) a => flattenGo kindOf ((n, kindOf n) :: stack) a

/-- Spans per printed line of `tt` (`(stripTags tt).splitOn "\n"` has as many lines). -/
def flatten (kindOf : Nat → TagKind) (tt : TaggedText (Nat × Nat)) : Array (Array Span) :=
  let ((), (lines, _)) := (flattenGo kindOf [] tt).run (#[#[]], 0)
  lines.map mergeSegs

/-- The walk of `innermostTagAt`. The state is the current line and column and, after it is found,
the innermost tag at the target. `some none` means untagged, or the line ended before `col`. -/
partial def innermostGo (line col : Nat) (stack : List (Nat × Nat)) :
    TaggedText (Nat × Nat) → StateM (Nat × Nat × Option (Option (Nat × Nat))) Unit
  | .text s => do
    for c in s.toList do
      let (l, k, found) ← get
      if found.isSome then return
      if c == '\n' then
        if l == line then set (l, k, some (none : Option (Nat × Nat))) else set (l + 1, 0, found)
      else if l == line && k == col then set (l, k, some stack.head?)
      else set (l, k + 1, found)
  | .append as => as.forM (innermostGo line col stack)
  | .tag t a => innermostGo line col (t :: stack) a

/-- For hovers in goals: the innermost tag `(id, indent)` around the character at codepoint
`(line, col)` of the printed `tt`. The result is `none` for untagged text or past the end of the
line. `id` is a key of the `infos` map of the same `ppExprWithInfos` call. -/
def innermostTagAt (tt : TaggedText (Nat × Nat)) (line col : Nat) : Option (Nat × Nat) :=
  let ((), (_, _, found)) := (innermostGo line col [] tt).run (0, 0, none)
  found.getD none

/-- `IDEIL_SPANS_CHECK=1`: compare every span string with `ppExpr … |>.pretty`. -/
def spansCheck : IO Bool := return (← IO.getEnv "IDEIL_SPANS_CHECK") == some "1"

/-- `((← ppExpr e).pretty width, spans per printed line)`. -/
def ppExprSpans (e : Expr) (width : Nat) : MetaM (String × Array (Array Span)) := do
  let ⟨fmt, infos⟩ ← PrettyPrinter.ppExprWithInfos e
  let tt := TaggedText.prettyTagged fmt (w := width)
  let s := tt.stripTags
  if ← spansCheck then
    let p := (← PrettyPrinter.ppExpr e).pretty width
    if p != s then
      IO.eprintln s!"IDEIL_SPANS_CHECK: mismatch at width {width}:\n{p}\n--- tagged ---\n{s}"
  return (s, flatten (fun n => tagKindOfInfo infos[n]?) tt)

end Ideil.Engine.Embedded
