/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Hex
import Ideil.Core.Text
import Ideil.Lang.Chars
/-!
# Lean 4 lexer for syntax highlighting

The lexer is pure and has no dependencies (no `Lean.*` import). Thus, the view, the GUI stub tests
and the reducer can use it.

`scanLine st line` lexes one line that starts in the carried `State`. It returns the spans and the
state at the end of the line. The spans have codepoint columns, are half-open and sorted, and do not
overlap. Columns that no span covers are plain `text` (whitespace, and the dots between name
components). `LexCache` keeps the start state of each line, so a redraw lexes only the visible rows.
`overlay` puts the semantic tokens of the engine over the lexer spans.
-/

namespace Ideil.Lang.Lex

/-- The kind of a highlighted span. The view maps each kind to a theme color. -/
inductive Kind where
  /-- Plain text: whitespace and anything no other kind covers. -/
  | text
  /-- A line or block comment. -/
  | comment
  /-- A doc comment (`/-- … -/`) or module doc (`/-! … -/`). -/
  | docComment
  /-- A string literal (or the characters of an interpolated one). -/
  | string
  /-- The `{` / `}` delimiters of a hole inside `s!"…"`, `m!"…"` or `f!"…"`. -/
  | interp
  /-- A character literal. -/
  | char
  /-- A number literal. -/
  | number
  /-- A keyword from `keywords`. -/
  | keyword
  /-- A `#command` at the start of a line. -/
  | hashCommand
  /-- An attribute, `@[…]`, but the comments inside it, which are `comment` or `docComment`. -/
  | attribute
  /-- `sorry`, `admit` or `stop`. -/
  | sorry
  /-- An identifier. -/
  | ident
  /-- An operator or punctuation character. -/
  | symbol
  /-- A variable: only from the engine's semantic tokens (`overlay`), never from the lexer. -/
  | variable
  /-- A structure field or property: only from the engine's semantic tokens, never the lexer. -/
  | property
  /-- A function: only from the engine's semantic tokens, never from the lexer. -/
  | function
  deriving BEq, DecidableEq, Repr, Inhabited

/-- The lexer state carried from one line to the next. -/
inductive State where
  /-- In code. -/
  | normal
  /-- In a block comment at nesting `depth`. `doc` is true for a doc comment or a module doc. `attr`
  is the bracket depth of the attribute `@[…]` that holds the comment (0 when the comment is in
  code). When the comment closes, the line continues in that attribute. -/
  | blockComment (depth : Nat) (doc : Bool) (attr : Nat := 0)
  /-- In a string literal. If `holeDepth = 0`, the line is in string characters. If `holeDepth > 0`,
  the line is in code in an interpolation hole, and `holeDepth` is the nesting depth of the braces.
  -/
  | string (interp : Bool) (holeDepth : Nat)
  /-- Inside a raw string literal closed by `"` followed by `hashes` `#`s. -/
  | rawString (hashes : Nat)
  /-- Inside an attribute `@[` … `]` that continues over lines, at bracket depth `bracketDepth`. -/
  | attribute (bracketDepth : Nat)
  deriving BEq, DecidableEq, Repr, Inhabited

/-- Codepoint columns, half-open. -/
structure Span where
  /-- The 0-based codepoint column where the span starts. -/
  start : Nat
  /-- The column directly after the span (exclusive). -/
  stop : Nat
  /-- What the span is. -/
  kind : Kind
  deriving BEq, DecidableEq, Repr, Inhabited

/-! ## Identifier character classes

These functions are copied from the Lean 4.36.0 toolchain, `src/lean/Init/Meta/Defs.lean`
(`Lean.isLetterLike`, `Lean.isNumericSubscript`, `Lean.isSubScriptAlnum`, `Lean.isIdFirst`,
`Lean.isIdRest`). Thus, this module does not use the parser definitions of the `Lean` namespace. -/

/-- True if `c` is letter-like, as the `isLetterLike` of Lean says. It is true for Greek (but not
`λ`, `Π`, `Σ`), Coptic, polytonic Greek and letter-like symbols. It is also true for script and
double-struck letters, and the Latin-1 and Latin Extended-A letters. -/
def isLetterLike (c : Char) : Bool :=
  -- Lower greek, but lambda
  (0x3b1  ≤ c.val && c.val ≤ 0x3c9 && c.val ≠ 0x3bb) ||
  -- Upper greek, but Pi and Sigma
  (0x391  ≤ c.val && c.val ≤ 0x3A9 && c.val ≠ 0x3A0 && c.val ≠ 0x3A3) ||
  -- Coptic letters
  (0x3ca  ≤ c.val && c.val ≤ 0x3fb) ||
  -- Polytonic Greek Extended
  (0x1f00 ≤ c.val && c.val ≤ 0x1ffe) ||
  -- Letter like block
  (0x2100 ≤ c.val && c.val ≤ 0x214f) ||
  -- Script, Double-struck, Fraktur
  (0x1d49c ≤ c.val && c.val ≤ 0x1d59f) ||
  -- Latin-1 letters but × and ÷
  (0x00c0 ≤ c.val && c.val ≤ 0x00ff && c.val ≠ 0x00d7 && c.val ≠ 0x00f7) ||
  -- Latin Extended-A
  (0x0100 ≤ c.val && c.val ≤ 0x017f)

/-- True if `c` is a subscript digit `₀`–`₉`. -/
@[inline] def isNumericSubscript (c : Char) : Bool :=
  0x2080 ≤ c.val && c.val ≤ 0x2089

/-- True if `c` is a subscript digit or one of the subscript letters Lean accepts in identifiers.
-/
def isSubScriptAlnum (c : Char) : Bool :=
  isNumericSubscript c ||
  (0x2090 ≤ c.val && c.val ≤ 0x209c) ||
  (0x1d62 ≤ c.val && c.val ≤ 0x1d6a) ||
  c.val == 0x2c7c

/-- True if `c` can start a Lean identifier: it is a letter, `_` or a letter-like symbol. -/
@[inline] def isIdFirst (c : Char) : Bool :=
  c.isAlpha || c = '_' || isLetterLike c

/-- True if `c` can continue a Lean identifier: it is a letter or a digit, one of `_ ' ! ?`, a
letter-like symbol or a subscript. -/
@[inline] def isIdRest (c : Char) : Bool :=
  c.isAlphanum || c = '_' || c = '\'' || c == '!' || c == '?' || isLetterLike c ||
    isSubScriptAlnum c

/-! ## Keywords -/

/-- The static keyword list. Tactic names are left to the
semantic `keyword` token. -/
def keywords : Array String := #[
  -- commands
  "theorem", "lemma", "def", "abbrev", "instance", "structure", "class", "inductive",
  "coinductive", "axiom", "example", "opaque", "namespace", "section", "end", "open", "export",
  "universe", "variable", "import", "prelude", "set_option", "attribute", "deriving", "mutual",
  "where", "extends", "with", "macro", "macro_rules", "syntax", "notation", "infix", "infixl",
  "infixr", "prefix", "postfix", "elab", "elab_rules", "declare_syntax_cat", "initialize",
  "builtin_initialize", "private", "protected", "public", "noncomputable", "partial", "unsafe",
  "nonrec", "local", "scoped", "meta", "include", "omit",
  -- terms
  "fun", "λ", "let", "have", "show", "from", "by", "do", "then", "else", "if", "match", "return",
  "for", "in", "unless", "break", "continue", "try", "catch", "finally", "at", "calc", "Type",
  "Sort", "Prop", "forall", "∀", "∃", "exists"]

/-- The words highlighted as `Kind.sorry`. -/
def sorryWords : Array String := #["sorry", "admit", "stop"]

/-- True if `s` is in `keywords`. -/
def isKeyword (s : String) : Bool := keywords.contains s

/-! ## Scanner helpers (all take the line as an `Array Char`) -/

open Ideil.Lang.Chars (at? isWs strOf)

/-- Scans block-comment text from `j` at nesting `depth`. Returns the end column and the depth that
is left (0 means closed). -/
private def scanComment (cs : Array Char) (j depth : Nat) : Nat × Nat := Id.run do
  let n := cs.size
  let mut j := j
  let mut d := depth
  while j < n && d > 0 do
    let c := cs[j]!
    if c == '/' && at? cs (j+1) == '-' then d := d + 1; j := j + 2
    else if c == '-' && at? cs (j+1) == '/' then d := d - 1; j := j + 2
    else j := j + 1
  return (j, d)

/-- How the scan of string characters stopped. -/
inductive StrEnd where
  /-- The function consumed the closing `"`. -/
  | closed
  /-- It stopped at a `{` that opens an interpolation hole (not consumed). -/
  | hole
  /-- The string continues on the next line. -/
  | eol
  deriving BEq

/-- Scan string characters from `j`. -/
private def scanStrBody (cs : Array Char) (j : Nat) (interp : Bool) : Nat × StrEnd := Id.run do
  let n := cs.size
  let mut j := j
  while j < n do
    let c := cs[j]!
    if c == '\\' then
      if j + 1 ≥ n then return (n, .eol)   -- `\` + newline: continuation
      j := j + 2
    else if c == '"' then return (j + 1, .closed)
    else if interp && c == '{' then
      if at? cs (j+1) == '{' then j := j + 2   -- `{{` escape
      else return (j, .hole)
    else j := j + 1
  return (n, .eol)

/-- Scans raw-string characters from `j`. The string closes at `"` followed by `hashes` `#`
characters. -/
private def scanRaw (cs : Array Char) (j hashes : Nat) : Nat × Bool := Id.run do
  let n := cs.size
  let mut j := j
  while j < n do
    if cs[j]! == '"' then
      let mut k := 0
      while k < hashes && at? cs (j+1+k) == '#' do k := k + 1
      if k == hashes then return (j + 1 + hashes, true)
    j := j + 1
  return (n, false)

/-- Scans attribute text from `j` with bracket depth `depth`, and steps over string literals. A
string that does not close on the line continues to the end of the line. The function returns three
values:

* the end;
* the depth that is left;
* a flag that is true if the scan stopped at the opener of a block comment or a line comment (with
  depth left). -/
private def scanAttr (cs : Array Char) (j depth : Nat) : Nat × Nat × Bool := Id.run do
  let n := cs.size
  let mut j := j
  let mut d := depth
  while j < n && d > 0 do
    let c := cs[j]!
    if (c == '/' || c == '-') && at? cs (j+1) == '-' then return (j, d, true)
    if c == '"' then j := (scanStrBody cs (j + 1) false).1
    else
      if c == '[' then d := d + 1
      else if c == ']' then d := d - 1
      j := j + 1
  return (j, d, false)

/-- Lexes attribute text that starts at column `a`. This column is the `@` of `@[`, or the place
where a line continues in the attribute. The scan starts from `j` at bracket depth `d > 0`. It stops
at the end of the attribute, at the end of the line, or after a comment that opened in the brackets.
Such a comment gets its own `comment` or `docComment` span, as in all other places. Returns the
spans, the place where the scan stopped, and the state there. -/
private def attrStep (cs : Array Char) (a j d : Nat) : Array Span × Nat × State := Id.run do
  let n := cs.size
  let (e, d', opener) := scanAttr cs j d
  let mut out : Array Span := if e > a then #[⟨a, e, .attribute⟩] else #[]
  if !opener then return (out, e, if d' == 0 then .normal else .attribute d')
  if cs[e]! == '-' then return (out.push ⟨e, n, .comment⟩, n, .attribute d')
  let c2 := at? cs (e+2)
  let doc := (c2 == '-' && at? cs (e+3) != '/') || c2 == '!'
  let (k, cd) := scanComment cs (e + 2) 1
  out := out.push ⟨e, k, if doc then .docComment else .comment⟩
  return (out, k, if cd == 0 then .attribute d' else .blockComment cd doc d')

/-- The end of one name component that starts at `k` (`«…»` or `isIdFirst isIdRest*`). -/
private def compEnd (cs : Array Char) (k : Nat) : Nat := Id.run do
  let n := cs.size
  if at? cs k == '«' then
    let mut j := k + 1
    while j < n && cs[j]! != '»' do j := j + 1
    return if j < n then j + 1 else n
  let mut j := k + 1
  while j < n && isIdRest cs[j]! do j := j + 1
  return j

/-- A raw-string opener `r"` / `r#…#"` at `i`: returns the number of hashes. -/
private def rawOpen? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  if at? cs i != 'r' then return none
  let mut j := i + 1
  while at? cs j == '#' do j := j + 1
  if at? cs j == '"' then return some (j - i - 1) else return none

/-- A char literal at `i` (`'a'`, `'\n'`, `'\x41'`, `'\u{3b1}'`): returns its end. -/
private def charEnd? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let n := cs.size
  if i + 2 ≥ n then return none
  let c := cs[i+1]!
  if c == '\\' then
    let e := at? cs (i+2)
    let mut j := i + 3
    if e == 'x' then j := i + 5
    else if e == 'u' && at? cs (i+3) == '{' then
      j := i + 4
      while j < n && cs[j]! != '}' do j := j + 1
      j := j + 1
    if at? cs j == '\'' then return some (j + 1) else return none
  if c == '\'' then return none
  if at? cs (i+2) == '\'' then return some (i + 3) else return none

/-- The end of a number literal that starts at digit `i`. -/
private def numberEnd (cs : Array Char) (i : Nat) : Nat := Id.run do
  let n := cs.size
  let c1 := at? cs (i+1)
  if cs[i]! == '0' &&
      (c1 == 'x' || c1 == 'X' || c1 == 'b' || c1 == 'B' || c1 == 'o' || c1 == 'O') then
    let ok : Char → Bool :=
      if c1 == 'x' || c1 == 'X' then fun c => Ideil.Core.Hex.isHexDigit c || c == '_'
      else if c1 == 'b' || c1 == 'B' then fun c => c == '0' || c == '1' || c == '_'
      else fun c => ('0' ≤ c && c ≤ '7') || c == '_'
    let mut j := i + 2
    while j < n && ok cs[j]! do j := j + 1
    return j
  let mut j := i + 1
  while j < n && (cs[j]!.isDigit || cs[j]! == '_') do j := j + 1
  if at? cs j == '.' && (at? cs (j+1)).isDigit then
    j := j + 2
    while j < n && cs[j]!.isDigit do j := j + 1
  let e := at? cs j
  if e == 'e' || e == 'E' then
    let s := at? cs (j+1)
    if s.isDigit then j := j + 2
    else if (s == '+' || s == '-') && (at? cs (j+2)).isDigit then j := j + 3
    else return j
    while j < n && cs[j]!.isDigit do j := j + 1
  return j

/-! ## The line scanner -/

/-- Lexes one line that starts in state `st`. The function does not scan a line of
`Ideil.Core.Text.tokenLimit` codepoints or more (as `editor.maxTokenizationLineLength` in VS Code).
Such a line gets no spans, and the state does not change. -/
def scanLine (st : State) (line : String) : Array Span × State := Id.run do
  if Ideil.Core.Text.tooLongToLex line then return (#[], st)
  let cs := line.toList.toArray
  let n := cs.size
  let mut i := 0
  let mut st := st
  let mut out : Array Span := Array.mkEmpty 16
  let mut first := st == .normal   -- no token yet on a line that starts in code
  while i < n do
    match st with
    | .blockComment d doc r =>
      let (j, d') := scanComment cs i d
      if j > i then out := out.push ⟨i, j, if doc then .docComment else .comment⟩
      st := if d' != 0 then .blockComment d' doc r else if r == 0 then .normal else .attribute r
      i := j
    | .rawString h =>
      let (j, closed) := scanRaw cs i h
      out := out.push ⟨i, j, .string⟩
      if closed then st := .normal
      i := j
    | .attribute d =>
      if isWs cs[i]! then i := i + 1
      else if d == 0 then st := .normal
      else
        let (sp, j, st') := attrStep cs i i d
        out := out ++ sp; st := st'; i := j
    | .string interp 0 =>
      let (j, e) := scanStrBody cs i interp
      if j > i then out := out.push ⟨i, j, .string⟩
      match e with
      | .closed => st := .normal; i := j
      | .eol => i := j
      | .hole => out := out.push ⟨j, j+1, .interp⟩; st := .string interp 1; i := j + 1
    | _ =>
      -- code: `.normal` or inside an interpolation hole (`.string true (k+1)`)
      let hole : Nat := match st with | .string _ k => k | _ => 0
      let c := cs[i]!
      if isWs c then i := i + 1
      else
        let wasFirst := first
        first := false
        let c1 := at? cs (i+1)
        if c == '-' && c1 == '-' then
          out := out.push ⟨i, n, .comment⟩; i := n
        else if c == '/' && c1 == '-' && hole == 0 then
          let c2 := at? cs (i+2)
          let doc := (c2 == '-' && at? cs (i+3) != '/') || c2 == '!'
          let (j, d') := scanComment cs (i + 2) 1
          out := out.push ⟨i, j, if doc then .docComment else .comment⟩
          if d' != 0 then st := .blockComment d' doc 0
          i := j
        else if c == '"' then
          let (j, e) := scanStrBody cs (i + 1) false
          out := out.push ⟨i, j, .string⟩
          if e == .eol && hole == 0 then st := .string false 0
          i := j
        else if let some h := rawOpen? cs i then
          let (j, closed) := scanRaw cs (i + 2 + h) h
          out := out.push ⟨i, j, .string⟩
          if !closed && hole == 0 then st := .rawString h
          i := j
        else if c == '\'' then
          match (if i > 0 && isIdRest cs[i-1]! then none else charEnd? cs i) with
          | some j => out := out.push ⟨i, j, .char⟩; i := j
          | none => out := out.push ⟨i, i+1, .symbol⟩; i := i + 1
        else if c == '«' || isIdFirst c then
          -- a dotted name: one span per component
          let mut comps : Array (Nat × Nat) := #[]
          let mut k := i
          let mut go := true
          while go do
            let e := compEnd cs k
            comps := comps.push (k, e)
            if at? cs e == '.' && (isIdFirst (at? cs (e+1)) || at? cs (e+1) == '«') then k := e + 1
            else go := false
          let e := (comps.back?.getD (i, i + 1)).2
          if e ≥ 1 && cs[e-1]! == '!' && at? cs e == '"' then
            -- `s!"…"`: interpolated string (inside a hole the string is not interpolated)
            let interp := hole == 0
            let (j, r) := scanStrBody cs (e + 1) interp
            out := out.push ⟨i, j, .string⟩
            match r with
            | .closed => i := j
            | .eol =>
              if hole == 0 then st := .string interp 0
              i := j
            | .hole => out := out.push ⟨j, j+1, .interp⟩; st := .string true 1; i := j + 1
          else
            if comps.size == 1 then
              let w := strOf cs i e
              let kd := if isKeyword w then Kind.keyword
                else if sorryWords.contains w then .sorry else .ident
              out := out.push ⟨i, e, kd⟩
            else
              for (a, b) in comps do out := out.push ⟨a, b, .ident⟩
            i := e
        else if c == '#' && wasFirst && hole == 0 && isIdFirst c1 then
          let mut j := i + 2
          while j < n && isIdRest cs[j]! do j := j + 1
          out := out.push ⟨i, j, .hashCommand⟩; i := j
        else if c.isDigit then
          let j := numberEnd cs i
          out := out.push ⟨i, j, .number⟩; i := j
        else if c == '@' && c1 == '[' && hole == 0 then
          let (sp, j, st') := attrStep cs i (i + 2) 1
          out := out ++ sp; st := st'; i := j
        else if c == 'λ' || c == '∀' || c == '∃' then
          out := out.push ⟨i, i+1, .keyword⟩; i := i + 1
        else if hole > 0 && c == '}' then
          out := out.push ⟨i, i+1, if hole == 1 then .interp else .symbol⟩
          st := .string true (hole - 1)
          i := i + 1
        else if hole > 0 && c == '{' then
          out := out.push ⟨i, i+1, .symbol⟩; st := .string true (hole + 1); i := i + 1
        else
          out := out.push ⟨i, i+1, .symbol⟩; i := i + 1
  return (out, st)

/-! ## Per-line cache -/

/-- `starts[i]` is the lexer state at the start of line `i`, and `starts.size = lines.size + 1`. -/
structure LexCache where
  /-- The lexer state at the start of every line, plus the state after the last line. -/
  starts : Array State := #[.normal]
  deriving BEq, Repr, Inhabited

/-- Lex every line. -/
def LexCache.build (lines : Array String) : LexCache := Id.run do
  let mut starts : Array State := Array.mkEmpty (lines.size + 1)
  let mut st := State.normal
  starts := starts.push st
  for l in lines do
    st := (scanLine st l).2
    starts := starts.push st
  return { starts }

/-- Lexes again from `fromLine`, whose start state is trusted. The function stops at the first line
at or after `toLine` that meets a condition. The condition is that the new end state is equal to the
stored start state of the next line. Returns the cache and the number of lines lexed. If the size of
the cache does not agree with `lines`, the function builds the cache again. -/
def LexCache.rescanN (c : LexCache) (lines : Array String) (fromLine : Nat)
    (toLine : Nat := fromLine) : LexCache × Nat := Id.run do
  if c.starts.size != lines.size + 1 || fromLine > lines.size then
    return (LexCache.build lines, lines.size)
  let mut starts := c.starts
  let mut i := fromLine
  let mut count := 0
  while i < lines.size do
    let e := (scanLine starts[i]! lines[i]!).2
    count := count + 1
    let same := starts[i+1]! == e
    starts := starts.set! (i+1) e
    if same && i ≥ toLine then break
    i := i + 1
  return ({ starts }, count)

/-- Splice for `k` lines inserted after line `ln` (new lines `ln+1 … ln+k`). Follow with
`rescanN lines ln (ln + k)`. -/
def LexCache.insertLines (c : LexCache) (ln k : Nat) : LexCache :=
  { starts := Chars.insertAfter c.starts ln k (c.starts.getD ln .normal) }

/-- The splice for `k` lines deleted from line `ln` (the old lines `ln … ln+k-1`). Call
`rescanN lines ln` after it. -/
def LexCache.deleteLines (c : LexCache) (ln k : Nat) : LexCache :=
  { starts := Chars.deleteAt c.starts ln k }

/-! ## Semantic overlay -/

/-- The kind of a semantic token from the engine, reduced to what the highlighting uses. -/
inductive SemKind where
  /-- A keyword. -/
  | keyword
  /-- A variable. -/
  | variable
  /-- A structure field or property. -/
  | property
  /-- A function. -/
  | function
  /-- A `sorry`-like token. -/
  | sorryLike
  /-- A different token type. It does not change the color of a span. -/
  | other
  deriving BEq, DecidableEq, Repr, Inhabited

/-- A semantic token on one line (codepoint columns). The UI maps engine tokens to this type. -/
structure SemTok where
  /-- The 0-based codepoint column where the token starts. -/
  col : Nat
  /-- The length in codepoints (a token of length 0 is ignored). -/
  len : Nat
  /-- The token's kind. -/
  kind : SemKind
  deriving BEq, Repr, Inhabited

/-- The lexer kind that a semantic kind changes a span to. The result is `none` for `other`. -/
def SemKind.toKind? : SemKind → Option Kind
  | .keyword => some .keyword
  | .variable => some .variable
  | .property => some .property
  | .function => some .function
  | .sorryLike => some .sorry
  | .other => none

/-- The lexer kinds that a semantic token can change. -/
def overlayable : Kind → Bool
  | .ident | .keyword | .symbol | .text => true
  | _ => false

private def applyTok (spans : Array Span) (a b : Nat) (k : Kind) : Array Span := Id.run do
  let mut out : Array Span := Array.mkEmpty (spans.size + 2)
  let mut cursor := a   -- gap filling: uncovered columns are `text`, hence overlayable
  for s in spans do
    if s.stop ≤ a || b ≤ s.start then out := out.push s
    else
      if s.start > cursor then out := out.push ⟨cursor, min s.start b, k⟩
      cursor := max cursor s.stop
      if overlayable s.kind then
        if s.start < a then out := out.push ⟨s.start, a, s.kind⟩
        out := out.push ⟨max a s.start, min b s.stop, k⟩
        if b < s.stop then out := out.push ⟨b, s.stop, s.kind⟩
      else out := out.push s
  if cursor < b then out := out.push ⟨cursor, b, k⟩
  return out.qsort (fun x y => x.start < y.start)

/-- Puts the semantic tokens of one line over its lexer spans. A token replaces the lexer kind on
its range only where that kind is `ident`, `keyword`, `symbol` or plain text. -/
def overlay (spans : Array Span) (toks : Array SemTok) : Array Span :=
  toks.foldl (init := spans) fun acc t =>
    match t.kind.toKind? with
    | some k => if t.len == 0 then acc else applyTok acc t.col (t.col + t.len) k
    | none => acc

/-- Kind at column `col` (`text` where no span covers it). -/
def kindAt (spans : Array Span) (col : Nat) : Kind :=
  match spans.find? (fun s => s.start ≤ col && col < s.stop) with
  | some s => s.kind
  | none => .text

end Ideil.Lang.Lex
