/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Lex

/-!
# The code tokens of a Lean file

`tokens?` gives the tokens of the code of a whole Lean file, each with the number of brackets that
are open around it and its place on its line. It is for a reader that must not guess, such as the
reader of a project's `lakefile.lean` (`Ideil.Project.DefaultTarget`). The text of comments, of
documentation comments, of string literals and of character literals is not code: a bracket or a
`--` in such text changes nothing.

The highlighting lexer (`Ideil.Lang.Lex`) colors each line and never refuses one. This function
refuses a text (`none`) when it cannot tell code from text with confidence:

* a block comment, a string literal or a `«…»` name does not close;
* a `'` does not start a character literal;
* a bracket closes that is not the last one opened, or a bracket stays open at the end;
* a string literal that can be an argument (it comes after an identifier, a literal or a closing
  bracket) ends at another place when it is read as an interpolated string (`strEnd?`). Such a
  string can be one (`throwError "… {x}"`), and only the elaborator knows. When the two readings
  end at the same place, the string is read. The same holds for the string of a `name!"…"` other
  than `s!`, `m!` and `f!` (`panic!"…"`): only its macro knows.

The scanner knows these forms:

* line comments (`--`) and nested block comments (`/- … -/`, `/-- … -/`, `/-! … -/`);
* string literals with `\` escapes, raw string literals (`r"…"`, `r#"…"#`) and interpolated
  string literals (`s!"… {term} …"`, `m!`, `f!`). The term of a hole is code. It is scanned with
  the same rules, and a string literal in it can have holes again;
* character literals (`'a'`, `'\n'`, `'\u{3b1}'`);
* names with `«…»` components, name literals (`` `A.B ``) and number literals;
* the brackets `( )`, `[ ]`, `{ }` and `⟨ ⟩`, with `@[` and `#[` as opening brackets.

## Main definitions

* `Tok`, `Kind`: a token of code.
* `tokens?`: the tokens of a text, or `none`.
-/

namespace Ideil.Lang.LeanTokens

open Ideil.Lang.Chars (at? strOf)
open Ideil.Lang.Lex (isIdFirst isIdRest rawOpen? charEnd? numberEnd)

/-- The kind of a token of code. -/
inductive Kind where
  /-- An identifier or a keyword, with its dots and its `«…»` components: `Lake.Glob.one`. -/
  | ident
  /-- A name literal, without its backticks: `A.B` for `` `A.B ``. -/
  | name
  /-- A string literal of any form, a character literal or a number literal. The text of a string
  or character literal is not kept. -/
  | lit
  /-- `:=`, `@[`, `#[`, or one other character. -/
  | sym
  deriving BEq, DecidableEq, Repr, Inhabited

/-- A token of code. -/
structure Tok where
  /-- Its kind. -/
  kind : Kind
  /-- Its text (empty for a string or character literal). -/
  text : String
  /-- The number of brackets that are open around it. An opening bracket and its closing bracket
  have the depth of the code around them. -/
  depth : Nat
  /-- True when no token comes before it on its line. -/
  first : Bool
  /-- Its column on its line, in codepoints, from 0. -/
  col : Nat
  deriving BEq, Repr, Inhabited

/-- True if the token is the symbol `s`. -/
def Tok.isSym (t : Tok) (s : String) : Bool := t.kind == .sym && t.text == s

/-- True if the token is the identifier or keyword `s`. -/
def Tok.isIdent (t : Tok) (s : String) : Bool := t.kind == .ident && t.text == s

/-- The first index from `j` whose character satisfies `p`, or the size of `cs`. -/
def findFrom (cs : Array Char) (j : Nat) (p : Char → Bool) : Nat := Id.run do
  for k in [j:cs.size] do
    if p (at? cs k) then return k
  return cs.size

/-- The end of a block comment whose text starts at `j` (after the two characters that open it),
with nested comments, or `none` when it does not close. -/
def blockEnd? (cs : Array Char) (j : Nat) : Option Nat := Id.run do
  let mut depth := 1
  -- the index before which the characters are already read (a pair of characters is read as one)
  let mut read := j
  for k in [j:cs.size] do
    if k < read then continue
    let c := at? cs k
    let c1 := at? cs (k + 1)
    if c == '/' && c1 == '-' then
      depth := depth + 1
      read := k + 2
    else if c == '-' && c1 == '/' then
      depth := depth - 1
      read := k + 2
      if depth == 0 then return some (k + 2)
  return none

/-- The end of a string literal whose characters start at `j` (after its `"`), and whether the
string can end at another place when it is read as an interpolated string: a `{` has no `}`
before the end, or the text between a `{` and its `}` has a `'`, a `\`, or the start of a comment.
`none` when it does not close. -/
def strEnd? (cs : Array Char) (j : Nat) : Option (Nat × Bool) := Id.run do
  let mut holes := 0
  let mut unsure := false
  let mut read := j
  for k in [j:cs.size] do
    if k < read then continue
    let c := at? cs k
    if c == '"' then return some (k + 1, unsure || holes != 0)
    if holes > 0 && (c == '\'' || c == '\\' ||
        ((c == '-' || c == '/') && at? cs (k + 1) == '-')) then unsure := true
    if c == '\\' then read := k + 2
    else if c == '{' then holes := holes + 1
    else if c == '}' then holes := holes - 1
  return none

/-- The end of a raw string literal whose characters start at `j`: after the first `"` that
`hashes` `#` characters follow. `none` when it does not close. -/
def rawEnd? (cs : Array Char) (j hashes : Nat) : Option Nat := Id.run do
  for k in [j:cs.size] do
    if at? cs k == '"' && (List.range hashes).all (fun h => at? cs (k + 1 + h) == '#') then
      return some (k + 1 + hashes)
  return none

/-- The end of the name that starts at `i`: components of identifier characters or `«…»`, joined
by dots. `none` when a `«` does not close. -/
def nameEnd? (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let mut k := i
  -- each step reads one component
  for _ in [i:cs.size] do
    let mut e := k + 1
    if at? cs k == '«' then
      e := findFrom cs (k + 1) (· == '»')
      if e ≥ cs.size then return none
      e := e + 1
    else e := findFrom cs (k + 1) (!isIdRest ·)
    if at? cs e == '.' && (isIdFirst (at? cs (e + 1)) || at? cs (e + 1) == '«') then k := e + 1
    else return some e
  return some cs.size

/-- The closing bracket of an opening bracket, when `c` is one. -/
def closerOf? (c : Char) : Option Char :=
  if c == '(' then some ')' else if c == '[' then some ']' else if c == '{' then some '}'
  else if c == '⟨' then some '⟩' else none

/-- True if `c` is a closing bracket. -/
def isCloser (c : Char) : Bool := c == ')' || c == ']' || c == '}' || c == '⟩'

/-- The names that start an interpolated string literal when a `"` follows them directly. -/
def interpolating : List String := ["s!", "m!", "f!"]

/-- Where the scan is: in code, with the closing brackets that it waits for (the last opened
first), or in the characters of an interpolated string literal. -/
inductive Ctx where
  /-- In code. -/
  | code (closers : List Char)
  /-- In the characters of an interpolated string literal. -/
  | text
  deriving Repr, Inhabited

/-- The state of the scan: the place, the contexts (the innermost first: the last one is the
file's code, each other code context is the term of a hole), the tokens, the start of the line,
whether the line has no token yet, and whether the last thing in the code context ends a term. -/
structure Scan where
  /-- The index of the next character. -/
  i : Nat := 0
  /-- The contexts, the innermost first. -/
  stack : List Ctx := [.code []]
  /-- The tokens of the file's code. -/
  out : Array Tok := #[]
  /-- The index of the first character of the line. -/
  line : Nat := 0
  /-- True when the line has no token yet. -/
  fresh : Bool := true
  /-- True when the last token of the code context ends a term (an identifier, a literal, a
  closing bracket), so that a string literal after it can be an argument. -/
  afterTerm : Bool := false
  deriving Inhabited

/-- The scan moved to `j` over text that is no token (a comment, or the characters between two
tokens): a line break in it starts a new line. -/
def Scan.skipTo (s : Scan) (cs : Array Char) (j : Nat) : Scan := Id.run do
  let mut s := s
  for k in [s.i:min j cs.size] do
    if at? cs k == '\n' then s := { s with line := k + 1, fresh := true }
  return { s with i := j }

/-- The scan moved to `j` over a token of `kind` and `text`, which is kept when the scan is in the
file's code (`top`). `closers` is the code context after the token and `depth` the token's depth. -/
def Scan.token (s : Scan) (cs : Array Char) (j : Nat) (kind : Kind) (text : String)
    (closers : List Char) (depth : Nat) (rest : List Ctx) : Scan :=
  let out := if rest.isEmpty then
    s.out.push { kind, text, depth, first := s.fresh, col := s.i - s.line } else s.out
  let s := { s with out, fresh := false }.skipTo cs j
  { s with fresh := false, stack := .code closers :: rest
           afterTerm := kind != .sym || (text.toList.all isCloser && !text.isEmpty) }

/-- One step of the scan at a character of code, in the code context with `closers` above the
contexts `rest`. `none` when the text cannot be read (see the module documentation). -/
def Scan.code? (s : Scan) (cs : Array Char) (closers : List Char) (rest : List Ctx) :
    Option Scan := do
  let i := s.i
  let c := at? cs i
  let c1 := at? cs (i + 1)
  let depth := closers.length
  let tok (j : Nat) (kind : Kind) (text : String) : Scan :=
    s.token cs j kind text closers depth rest
  if c == '\n' || c == ' ' || c == '\t' || c == '\r' then
    return s.skipTo cs (i + 1)
  if c == '-' && c1 == '-' then
    return s.skipTo cs (findFrom cs i (· == '\n'))
  if c == '/' && c1 == '-' then
    return s.skipTo cs (← blockEnd? cs (i + 2))
  if c == '"' then
    let (j, unsure) ← strEnd? cs (i + 1)
    if unsure && s.afterTerm then failure
    return tok j .lit ""
  if let some h := rawOpen? cs i then
    return tok (← rawEnd? cs (i + 2 + h) h) .lit ""
  if c == '«' || isIdFirst c then
    let e ← nameEnd? cs i
    if at? cs (e - 1) == '!' && at? cs e == '"' then
      if interpolating.contains (strOf cs i e) then
        -- an interpolated string literal: its characters are the next context
        let s := tok (e + 1) .lit ""
        return { s with stack := .text :: s.stack, afterTerm := false }
      -- another `name!"…"`: only its macro knows if the string is interpolated
      let (j, unsure) ← strEnd? cs (e + 1)
      if unsure then failure
      return tok j .lit ""
    return tok e .ident (strOf cs i e)
  if c == '`' then
    let k := if c1 == '`' then i + 2 else i + 1
    if at? cs k == '«' || isIdFirst (at? cs k) then
      let e ← nameEnd? cs k
      return tok e .name (strOf cs k e)
    return tok (i + 1) .sym "`"
  if c == '\'' then
    return tok (← charEnd? cs i) .lit ""
  if c.isDigit then
    let j := numberEnd cs i
    return tok j .lit (strOf cs i j)
  if c == ':' && c1 == '=' then return tok (i + 2) .sym ":="
  if (c == '@' || c == '#') && c1 == '[' then
    return s.token cs (i + 2) .sym (strOf cs i (i + 2)) (']' :: closers) depth rest
  if let some close := closerOf? c then
    return s.token cs (i + 1) .sym c.toString (close :: closers) depth rest
  if isCloser c then
    match closers with
    | top :: closers' =>
      if top != c then failure
      return s.token cs (i + 1) .sym c.toString closers' closers'.length rest
    | [] =>
      -- the `}` that ends the term of a hole
      if c != '}' || rest.isEmpty then failure
      return { s with i := i + 1, stack := rest, afterTerm := false }
  return tok (i + 1) .sym c.toString

/-- One step of the scan at a character of an interpolated string literal, above the contexts
`rest`. -/
def Scan.text (s : Scan) (cs : Array Char) (rest : List Ctx) : Scan :=
  let c := at? cs s.i
  if c == '\\' then s.skipTo cs (s.i + 2)
  else if c == '"' then { s with i := s.i + 1, stack := rest, afterTerm := false }
  else if c == '{' then
    { s with i := s.i + 1, stack := .code [] :: .text :: rest, afterTerm := false }
  else s.skipTo cs (s.i + 1)

/-- The tokens of the code of the Lean file `text`, or `none` when the text cannot be read with
confidence (see the module documentation). Each step moves on by one character or more. -/
def tokens? (text : String) : Option (Array Tok) := Id.run do
  let cs := Ideil.Lang.Chars.chars text
  let mut s : Scan := {}
  for _ in [0:cs.size] do
    if s.i ≥ cs.size then break
    match s.stack with
    | [] => return none
    | .text :: rest => s := s.text cs rest
    | .code closers :: rest =>
      match s.code? cs closers rest with
      | some s' => s := s'
      | none => return none
  match s.stack with
  | [.code []] => return some s.out
  | _ => return none

end Ideil.Lang.LeanTokens
