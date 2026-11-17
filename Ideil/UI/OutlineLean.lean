/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Nav
import Ideil.Lang.Lex
import Ideil.Lang.LeanDecl

/-!
# Syntactic Lean outline

`Outline.leanSymbols lines` is the OUTLINE / breadcrumbs / Ctrl-T list of a Lean file computed
without an engine: shown at once for every Lean tab (read-only tabs and `engine: off` included)
and replaced by the engine's answer when a non-empty one arrives (`RunChrome.kick`, `RunNav`).
`mergeLean` adds to that answer what only the scanner finds, `reanchorLean` keeps an answer for an
older text usable.

What it recognises, mirroring the server's `handleDocumentSymbol` so the kinds (and so the
glyphs) agree with the engine's answer:

* `namespace A.B` … `end A.B`: `kind := "namespace"`, name `A.B`; `section Foo`: the same kind
  (Lean reports a named section as a namespace symbol); an anonymous `section`: name `<section>`,
  `kind := "section"`. `end` closes as many name components as it names (one without a name),
  and closes a `mutual` block;
* declarations (`Ideil.Lang.LeanDecl.declKeywords`: `def theorem lemma abbrev instance structure
  class (inductive) inductive coinductive opaque axiom example irreducible_def`), after any doc
  comment, `@[…]` attributes and modifiers (`LeanDecl.modifiers`: `private protected public
  noncomputable unsafe partial nonrec meta scoped local`):
  `kind := "declaration"`; an unnamed instance is named `instance <signature>`, `example`
  `example`. Declarations inside `mutual … end` are listed too (the server lists none);
* nesting depth = the number of open namespaces and sections.

A command is recognised only as the first token of a line (after comments, doc comments,
attributes and modifiers). Other commands (`open`, `variable`, `#check`, `set_option`, … at column
0, `/-! … -/`) end the previous declaration. Comments (nested block comments), doc comments,
strings (`"…"`, `s!"…"`, raw `r#"…"#`) and character literals are skipped, also across lines.

A declaration's range runs from its doc comment / first attribute / modifier to the end of its
last token before the next command; a namespace's to the end of its `end` (or the end of the
file). Columns are codepoints, as in the buffer.

Speed: one pass over the UTF-8 bytes of every line (no `Array Char`, no spans); strings are
built only for the first word of a line and for names.

## References

* `docs/design/search-and-symbols.md`: the syntactic outline.
-/

namespace Ideil.UI

open Ideil.Core

namespace Outline

namespace LeanScan

/-- The byte at index `i` of `s`'s UTF-8 encoding; 0 past the end. -/
@[inline] def byteAt (s : String) (i : Nat) : UInt8 :=
  if h : (⟨i⟩ : String.Pos.Raw) < s.rawEndPos then s.getUTF8Byte ⟨i⟩ h else 0

/-- The character at byte `i` and its length in bytes. -/
def charAt (s : String) (i : Nat) : Char × Nat :=
  let b0 := byteAt s i
  let cont (k : Nat) : Nat := ((byteAt s (i + k)) &&& 0x3F).toNat
  if b0 < 0x80 then (Char.ofNat b0.toNat, 1)
  else if b0 &&& 0xE0 == 0xC0 then (Char.ofNat (((b0 &&& 0x1F).toNat <<< 6) ||| cont 1), 2)
  else if b0 &&& 0xF0 == 0xE0 then
    (Char.ofNat (((b0 &&& 0x0F).toNat <<< 12) ||| (cont 1 <<< 6) ||| cont 2), 3)
  else (Char.ofNat (((b0 &&& 0x07).toNat <<< 18) ||| (cont 1 <<< 12) ||| (cont 2 <<< 6) |||
    cont 3), 4)

/-- Codepoint column of byte `b` in `s`. -/
def cpCol (s : String) (b : Nat) : Nat := Id.run do
  let mut n := 0
  for i in [0:min b s.utf8ByteSize] do
    if (byteAt s i) &&& 0xC0 != 0x80 then n := n + 1
  return n

/-- Whether byte `b` is a space, a tab or a carriage return. -/
@[inline] def isWsB (b : UInt8) : Bool := b == 32 || b == 9 || b == 13

/-- Whether ASCII byte `b` can continue an identifier (letters, digits, `_`, `'`, `!`, `?`). -/
@[inline] def isAsciiIdRest (b : UInt8) : Bool :=
  (b ≥ 97 && b ≤ 122) || (b ≥ 65 && b ≤ 90) || (b ≥ 48 && b ≤ 57) || b == 95 || b == 39 ||
  b == 33 || b == 63

/-- Whether ASCII byte `b` can start an identifier (letters, `_`). -/
@[inline] def isAsciiIdFirst (b : UInt8) : Bool :=
  (b ≥ 97 && b ≤ 122) || (b ≥ 65 && b ≤ 90) || b == 95

/-- An identifier (component) starts at byte `i`. -/
def idStartAt (s : String) (i : Nat) : Bool :=
  let b := byteAt s i
  if b < 0x80 then isAsciiIdFirst b
  else let (c, _) := charAt s i; c == '«' || Ideil.Lang.Lex.isIdFirst c

/-- End of one name component at `i` (`«…»` or `isIdFirst isIdRest*`). -/
def compEnd (s : String) (i : Nat) : Nat := Id.run do
  let n := s.utf8ByteSize
  let (c, l) := charAt s i
  if c == '«' then
    let mut j := i + l
    while j < n do
      let (d, k) := charAt s j
      j := j + k
      if d == '»' then return j
    return n
  let mut j := i + l
  while j < n do
    let b := byteAt s j
    if b < 0x80 then
      if isAsciiIdRest b then j := j + 1 else return j
    else
      let (d, k) := charAt s j
      if Ideil.Lang.Lex.isIdRest d then j := j + k else return j
  return j

/-- End of a dotted name at `i` and its number of components. -/
def nameEnd (s : String) (i : Nat) : Nat × Nat := Id.run do
  let mut e := compEnd s i
  let mut k := 1
  while byteAt s e == 46 && idStartAt s (e + 1) do
    e := compEnd s (e + 1)
    k := k + 1
  return (e, k)

/-- The first byte index at or after `i` that is not whitespace (`isWsB`). -/
def skipWs (s : String) (i : Nat) : Nat := Id.run do
  let mut j := i
  while j < s.utf8ByteSize && isWsB (byteAt s j) do j := j + 1
  return j

/-- The bytes `[a, b)` of `s` as a string (`a`, `b` at character boundaries). -/
def extract (s : String) (a b : Nat) : String := String.Pos.Raw.extract s ⟨a⟩ ⟨b⟩

/-- The ASCII word at `i` (letters, digits, `_`), at most 24 bytes; `""` otherwise. -/
def wordAt (s : String) (i : Nat) : String × Nat := Id.run do
  if !isAsciiIdFirst (byteAt s i) then return ("", i)
  let mut j := i + 1
  while j < s.utf8ByteSize && isAsciiIdRest (byteAt s j) do j := j + 1
  -- a non-ASCII identifier character continues the word: not a keyword
  if byteAt s j ≥ 0x80 || j - i > 24 then return ("", compEnd s i)
  return (extract s i j, j)

/-- Commands that end the previous declaration (only at column 0: inside a proof `open … in`
and `set_option … in` are tactics). -/
def otherCommands : Array String := #["open", "export", "universe", "variable", "import",
  "prelude", "set_option", "attribute", "macro", "macro_rules", "syntax", "notation", "infix",
  "infixl", "infixr", "prefix", "postfix", "elab", "elab_rules", "declare_syntax_cat",
  "initialize", "builtin_initialize", "include", "omit", "add_decl_doc", "run_cmd", "alias"]

/-- Lexer mode carried across lines. -/
inductive Mode where
  /-- Code. -/
  | normal
  /-- Inside `depth` nested block comments. -/
  | block (depth : Nat)
  /-- Inside a string literal. -/
  | str
  /-- Inside a raw string literal opened with `hashes` `#`s. -/
  | raw (hashes : Nat)
deriving BEq, Inhabited

/-- An open namespace / section (`idx`: its symbol) or `mutual` block (`idx = none`) and the
number of name components `end` has to close. -/
structure Entry where
  /-- The index of the namespace's or section's symbol; `none` for `mutual`. -/
  idx : Option Nat
  /-- The name components `end` has to close. -/
  comps : Nat
deriving Inhabited

/-- A raw-string opener `r"` / `r#…#"` at `i`: its number of hashes. -/
def rawOpen? (s : String) (i : Nat) : Option Nat := Id.run do
  if byteAt s i != 114 then return none
  let mut j := i + 1
  while byteAt s j == 35 do j := j + 1
  if byteAt s j == 34 then return some (j - i - 1) else return none

/-- Skips plain code from `i` (identifiers, numbers, symbols, blanks) up to the next byte that
may change the lexer mode: `"`, a comment opener, a `'` outside an identifier, a raw-string opener.
Non-ASCII bytes count as identifier characters. -/
partial def skipPlain (s : String) (n i : Nat) (inId : Bool) : Nat :=
  if i ≥ n then n else
  let b := byteAt s i
  if b ≥ 0x80 then skipPlain s n (i + 1) true
  else if isAsciiIdRest b then
    if !inId && (b == 39 || (b == 114 && (rawOpen? s i).isSome)) then i
    else skipPlain s n (i + 1) true
  else if b == 34 || ((b == 45 || b == 47) && byteAt s (i + 1) == 45) then i
  else skipPlain s n (i + 1) false

/-- Block comment text from `i` at nesting `d`: the end and the depth left (0 = closed). -/
partial def scanBlock (s : String) (n i d : Nat) : Nat × Nat :=
  if i ≥ n || d == 0 then (min i n, d) else
  let b := byteAt s i
  if b == 47 && byteAt s (i + 1) == 45 then scanBlock s n (i + 2) (d + 1)
  else if b == 45 && byteAt s (i + 1) == 47 then scanBlock s n (i + 2) (d - 1)
  else scanBlock s n (i + 1) d

/-- String text from `i`: the end and whether the closing `"` was found. -/
partial def scanStr (s : String) (n i : Nat) : Nat × Bool :=
  if i ≥ n then (n, false) else
  let b := byteAt s i
  if b == 92 then scanStr s n (i + 2)
  else if b == 34 then (i + 1, true)
  else scanStr s n (i + 1)

/-- Raw string text from `i`: the end and whether `"` + `h` hashes closed it. -/
partial def scanRaw (s : String) (n i h : Nat) : Nat × Bool :=
  if i ≥ n then (n, false) else
  if byteAt s i == 34 then
    let k := Id.run do
      let mut k := 0
      while k < h && byteAt s (i + 1 + k) == 35 do k := k + 1
      return k
    if k == h then (i + 1 + h, true) else scanRaw s n (i + 1) h
  else scanRaw s n (i + 1) h

/-- The rest of a line from `i` in mode `m`: the mode at its end and the end of its last code
token (`0`: none). One tail-recursive pass (no state allocated per byte). -/
partial def scanRest (s : String) (n i : Nat) (m : Mode) (sig : Nat) : Mode × Nat :=
  if i ≥ n then (m, sig) else
  match m with
  | .block d =>
    let (j, d') := scanBlock s n i d
    scanRest s n j (if d' == 0 then .normal else .block d') sig
  | .str =>
    let (j, closed) := scanStr s n i
    scanRest s n j (if closed then .normal else .str) j
  | .raw h =>
    let (j, closed) := scanRaw s n i h
    scanRest s n j (if closed then .normal else .raw h) j
  | .normal =>
    let b := byteAt s i
    let b1 := byteAt s (i + 1)
    if isWsB b then scanRest s n (i + 1) m sig
    else if b == 45 && b1 == 45 then (m, sig)
    else if b == 47 && b1 == 45 then scanRest s n (i + 2) (.block 1) sig
    else if b == 34 then scanRest s n (i + 1) .str (i + 1)
    else if b == 39 then
      -- a character literal (`'a'`, `'\n'`, `'"'`); else a lone `'`
      let j := if b1 == 92 then Id.run do
          let mut j := i + 3
          while j < n && j < i + 14 && byteAt s j != 39 do j := j + 1
          return j + 1
        else
          let k := (charAt s (i + 1)).2
          if byteAt s (i + 1 + k) == 39 then i + 2 + k else i + 1
      scanRest s n j m (min j n)
    else match rawOpen? s i with
      | some h => scanRest s n (i + 2 + h) (.raw h) (i + 2 + h)
      | none =>
        let j := skipPlain s n i false
        let j := if j == i then i + 1 else j
        scanRest s n j m j

/-- `b` moved back over trailing blanks. -/
def trimBack (s : String) (b : Nat) : Nat := Id.run do
  let mut j := b
  while j > 0 && isWsB (byteAt s (j - 1)) do j := j - 1
  return j

end LeanScan

open LeanScan in
/-- The syntactic outline of Lean `lines` (see the module doc). -/
def leanSymbols (lines : Array String) : Array UISymbol := Id.run do
  let pos (l b : Nat) : Pos := ⟨l, cpCol (lines.getD l "") b⟩
  let mut mode := Mode.normal
  let mut out : Array UISymbol := #[]
  let mut stack : Array Entry := #[]
  let mut depth := 0                               -- open namespaces / sections
  let mut openDecl : Option Nat := none            -- the declaration whose end is not known yet
  let mut lastSig : Option (Nat × Nat) := none     -- (line, byte) after the last code token
  let mut prefixStart : Option (Nat × Nat) := none -- doc comment / attribute / modifier start
  for l in [0:lines.size] do
    let s := lines[l]!
    let n := s.utf8ByteSize
    let mut i := 0
    let mut atStart := true      -- no code token on this line yet (prefixes do not count)
    let mut lineSig : Option Nat := none
    while i < n do
      match mode with
      | .block d =>
        let (j, d') := scanBlock s n i d
        mode := if d' == 0 then .normal else .block d'
        i := j
      | .str =>
        let (j, closed) := scanStr s n i
        mode := if closed then .normal else .str
        lineSig := some j
        i := j
      | .raw h =>
        let (j, closed) := scanRaw s n i h
        mode := if closed then .normal else .raw h
        lineSig := some j
        i := j
      | .normal =>
        let b := byteAt s i
        let b1 := byteAt s (i+1)
        if !atStart then
          -- past the command token: the rest of the line in one pass
          let (m', sig) := scanRest s n i .normal 0
          mode := m'
          if sig > 0 then lineSig := some sig
          i := n
        else if isWsB b then i := i + 1
        else if b == 45 && b1 == 45 then i := n                   -- `--`
        else if b == 47 && b1 == 45 then                          -- `/-`
          let b2 := byteAt s (i+2)
          let doc := b2 == 45 && byteAt s (i+3) != 47
          if atStart && doc then
            if prefixStart.isNone then prefixStart := some (l, i)
          else if atStart && b2 == 33 then                        -- `/-!`: a command
            if let some k := openDecl then
              if let some (ll, lb) := lastSig then
                out := out.modify k fun x => { x with range := (x.range.1, pos ll lb) }
              openDecl := none
            prefixStart := none
          mode := .block 1; i := i + 2
        else if atStart && b == 64 && b1 == 91 then               -- `@[…]` prefix
          if prefixStart.isNone then prefixStart := some (l, i)
          let mut j := i + 2
          let mut d := 1
          while j < n && d > 0 do
            let c := byteAt s j
            if c == 91 then d := d + 1 else if c == 93 then d := d - 1
            j := j + 1
          i := j
        else if atStart && b == 35 && isAsciiIdFirst b1 then      -- `#check …`: a command
          if let some k := openDecl then
            if let some (ll, lb) := lastSig then
              out := out.modify k fun x => { x with range := (x.range.1, pos ll lb) }
            openDecl := none
          atStart := false
          prefixStart := none
          let mut j := i + 1
          while j < n && isAsciiIdRest (byteAt s j) do j := j + 1
          i := j
          lineSig := some j
        else if atStart && isAsciiIdFirst b && !(b == 114 && (b1 == 34 || b1 == 35)) then
          let (w, we) := wordAt s i
          if Ideil.Lang.LeanDecl.modifiers.contains w then
            if prefixStart.isNone then prefixStart := some (l, i)
            i := we
          else
            atStart := false
            let isOther := (i == 0 && otherCommands.contains w) ||
              (w == "deriving" && (wordAt s (skipWs s we)).1 == "instance")
            let isCmd := Ideil.Lang.LeanDecl.declKeywords.contains w || w == "namespace" ||
              w == "section" || w == "end" || w == "mutual" || isOther
            if isCmd then
              -- the previous declaration ends at the last code token before this command
              if let some k := openDecl then
                if let some (ll, lb) := lastSig then
                  out := out.modify k fun x => { x with range := (x.range.1, pos ll lb) }
                openDecl := none
            let start := prefixStart.getD (l, i)
            prefixStart := none
            if Ideil.Lang.LeanDecl.declKeywords.contains w then
              let mut j := skipWs s we
              if w == "class" && (wordAt s j).1 == "inductive" then j := skipWs s (wordAt s j).2
              if w == "instance" && byteAt s j == 40 &&
                  (wordAt s (skipWs s (j + 1))).1 == "priority" then
                let mut d := 0
                let mut k := j
                while k < n do
                  let c := byteAt s k
                  if c == 40 then d := d + 1
                  else if c == 41 then
                    d := d - 1
                    if d == 0 then k := k + 1; break
                  k := k + 1
                j := skipWs s k
              let named := w != "example" && idStartAt s j
              let sym? : Option (String × Nat × Nat) :=
                if w == "example" then some ("example", i, we)
                else if named then
                  let e := (nameEnd s j).1
                  some (extract s j e, j, e)
                else if w == "instance" then
                  -- `instance <signature>` up to `:=` / `where` (the server prints the signature)
                  -- (with the whitespace before `:=` / `where`, as the server's reprint)
                  let rest := extract s j n
                  let a := (rest.splitOn ":=").headD rest
                  let w := (a.splitOn " where").headD a
                  let raw := if w.length < a.length then w ++ " " else a
                  let sig := if w.length < a.length || a.length < rest.length then raw
                    else raw.trimAsciiEnd.toString
                  let cut := raw.trimAsciiEnd.toString
                  some (if cut.isEmpty then "instance" else "instance " ++ sig, j,
                    j + cut.utf8ByteSize)
                else none
              if let some (name, a, e) := sym? then
                let p := pos (start.1) (start.2)
                out := out.push { name, kind := "declaration", selection := (pos l a, pos l e),
                                  depth, range := (p, p) }
                openDecl := some (out.size - 1)
            else if w == "namespace" || w == "section" then
              let j := skipWs s we
              let p := pos start.1 start.2
              if idStartAt s j then
                let (e, k) := nameEnd s j
                out := out.push { name := extract s j e, kind := "namespace",
                                  selection := (pos l j, pos l e), depth, range := (p, p) }
                stack := stack.push { idx := some (out.size - 1), comps := k }
                depth := depth + 1
              else if w == "section" then
                out := out.push { name := "<section>", kind := "section",
                                  selection := (pos l i, pos l we), depth, range := (p, p) }
                stack := stack.push { idx := some (out.size - 1), comps := 1 }
                depth := depth + 1
            else if w == "mutual" then
              stack := stack.push { idx := none, comps := 1 }
            else if w == "end" then
              let j := skipWs s we
              let (e, k) := if idStartAt s j then nameEnd s j else (we, 1)
              let endP := pos l e
              let mut k := k
              let mut go := true
              while go && stack.size > 0 do
                let top := stack.back!
                match top.idx with
                | none =>                                      -- `end` of `mutual`
                  stack := stack.pop; go := false
                | some x =>
                  if top.comps > k then                        -- `end B` of `namespace A.B`
                    stack := stack.set! (stack.size - 1) { top with comps := top.comps - k }
                    go := false
                  else
                    out := out.modify x fun y => { y with range := (y.range.1, endP) }
                    stack := stack.pop
                    depth := depth - 1
                    k := k - top.comps
                    if k == 0 then go := false
            i := we
            lineSig := some we
        else
          -- a code token first: a continuation line
          atStart := false
          prefixStart := none
    if let some e := lineSig then lastSig := some (l, trimBack s e)
  -- end of file: the open declaration ends at its last token, open namespaces at the end
  if let some k := openDecl then
    if let some (ll, lb) := lastSig then
      out := out.modify k fun x => { x with range := (x.range.1, pos ll lb) }
  let last := lines.size - min lines.size 1
  let eof : Pos := ⟨last, (lines.getD last "").length⟩
  for en in stack do
    if let some x := en.idx then out := out.modify x fun y => { y with range := (y.range.1, eof) }
  return out

/-! ### Merging with the engine's outline -/

/-- The engine's outline `eng` plus the declarations only the scanner found in `syn`
(`leanSymbols` of the current text). Lean's server lists nothing inside `mutual … end` and not
Mathlib's `lemma`, so without this those rows would vanish when the answer arrives.

A scanner declaration counts as listed when an engine declaration has its name line (`selection`
start line), or its name and start line. With `byLine := false` (the answer is for an older text,
so lines may have moved) it counts as listed when an engine declaration has its name.
Added rows go in source order: a merge of two position-sorted lists, the engine's preorder and
the scanner's. Each gets depth one more than the innermost engine namespace / section that
contains it (0 outside all). Scanner namespaces and sections are never added: the server lists
all of them, and adding them would duplicate the `end B` after `namespace A.B` case. -/
def mergeLean (eng syn : Array UISymbol) (byLine : Bool := true) : Array UISymbol := Id.run do
  let decls := eng.filter (·.kind == "declaration")
  let listed (x : UISymbol) : Bool := decls.any fun e =>
    if byLine then
      e.selection.1.line == x.selection.1.line ||
        (e.name == x.name && e.range.1.line == x.range.1.line)
    else e.name == x.name
  let extra := syn.filter fun x => x.kind == "declaration" && !listed x
  if extra.isEmpty then return eng
  let depthOf (x : UISymbol) : Nat := eng.foldl (init := 0) fun d e =>
    if e.kind != "declaration" && e.range.1 ≤ x.selection.1 && x.selection.1 < e.range.2 then
      max d (e.depth + 1) else d
  let mut out : Array UISymbol := Array.mkEmpty (eng.size + extra.size)
  let mut j := 0
  for e in eng do
    while h : j < extra.size do
      let x := extra[j]
      if x.range.1 < e.range.1 then
        out := out.push { x with depth := depthOf x }
        j := j + 1
      else break
    out := out.push e
  for x in extra.extract j extra.size do
    out := out.push { x with depth := depthOf x }
  return out

/-- Engine rows `eng` answered for an older text, checked against the current
`lines` and its scan `syn`: a row whose name still stands at its `selection` start is kept; else
it takes the position of the scanner row of the same name and kind; else it is dropped (the
declaration was deleted or undone). The scanner's own declarations are then merged in. -/
def reanchorLean (eng syn : Array UISymbol) (lines : Array String) : Array UISymbol :=
  let short (n : String) : String :=
    let n := ((n.splitOn ".").getLast?.getD n)
    ((n.dropWhile (· == '«')).toString.takeWhile (· != '»')).toString
  let stands (e : UISymbol) : Bool :=
    let t := String.ofList ((lines.getD e.selection.1.line "").toList.drop e.selection.1.col)
    let k := short e.name
    !k.isEmpty && (t.startsWith k || t.startsWith ("«" ++ k))
  let kept := eng.filterMap fun e =>
    if stands e then some e
    else (syn.find? fun x => x.kind == e.kind && short x.name == short e.name).map fun x =>
      { e with selection := x.selection, range := x.range }
  mergeLean kept syn

end Outline

end Ideil.UI
