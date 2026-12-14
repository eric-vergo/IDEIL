/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap
import Ideil.Lang.Lex

/-!
# A reader of TOML documents, as Lake reads them

`read?` gives the root table of a TOML document, for a reader that must not guess, such as the
reader of a project's `lakefile.toml` (`Ideil.Project.DefaultTarget.parseToml`). It follows the
TOML reader of the Lake that IDEiL's toolchain ships (`Lake.Toml.loadToml`): its grammar, and the
rules by which it builds tables from keys, dotted keys and table headers. The tests compare the two
on real and hostile files (`LeanTests/LakefileDefaults.lean`, the fuzz target `lakefile-toml`).

A document is text, so the text of a string, of a quoted key or of a comment is never read as a key,
a value or a table header: a `#`, a `[`, a `=` or a line break inside a string is part of the
string. The reader decodes what Lake decodes:

* basic strings (`"…"`) with the escapes `\b`, `\t`, `\n`, `\f`, `\r`, `\"`, `\\`, `\uXXXX` and
  `\UXXXXXXXX` (a Unicode scalar value);
* literal strings (`'…'`), which have no escapes;
* multi-line strings (`"""…"""`, `'''…'''`), without a line break right after the opening
  delimiter, with `\` at a line's end dropping the white space and line breaks after it; as Lake
  reads the text with each carriage return and line feed made a line feed, a line break in such a
  string is a line feed;
* bare keys (ASCII letters, digits, `_`, `-`), quoted keys, dotted keys with spaces around the dots;
* arrays over several lines with comments and a trailing comma, inline tables, table headers
  (`[a.b]`) and array tables (`[[a.b]]`), and the rules on defining a key or a table twice.

It gives `none` for every text that Lake does not accept, and also where it cannot read the text
with confidence, so that a caller never states more than it knows:

* a value that is a number other than a plain decimal integer (`0`, `42`, `1_000`), a float or a
  date-time;
* arrays and inline tables nested more than `maxDepth` deep.

## Main definitions

* `Value`: a value of a document.
* `read?`: the root table of a document, or `none`.
* `Value.find?`, `Value.str?`, `Value.strings?`: what a reader asks of a table.
-/

namespace Ideil.Lang.Toml

open Ideil.Lang.Lex (isIdFirst isIdRest)

/-- A value of a TOML document. -/
inductive Value where
  /-- A string, decoded. -/
  | str (s : String)
  /-- An array. -/
  | arr (vs : Array Value)
  /-- A table: its keys, each once, in the order the document gives them, with their values. -/
  | table (kvs : Array (String × Value))
  /-- A boolean or a plain decimal integer, as written. -/
  | other (text : String)
  deriving Inhabited, Repr

/-- The most arrays and inline tables nested in one another that `read?` reads. -/
def maxDepth : Nat := 64

/-! ## The characters -/

/-- A control character in TOML's sense: U+0000 to U+001F but the tab, and U+007F. -/
def isControl (c : Char) : Bool := c.val == 0x7F || (c.val < 0x20 && c != '\t')

/-- A character of a bare key: an ASCII letter or digit, `_` or `-`. -/
def isBareKeyChar (c : Char) : Bool :=
  (c ≥ 'a' && c ≤ 'z') || (c ≥ 'A' && c ≤ 'Z') || (c ≥ '0' && c ≤ '9') || c == '_' || c == '-'

/-- The value of a hexadecimal digit, or `none`. -/
def hexValue? (c : Char) : Option Nat :=
  if c ≥ '0' && c ≤ '9' then some (c.toNat - '0'.toNat)
  else if c ≥ 'a' && c ≤ 'f' then some (c.toNat - 'a'.toNat + 10)
  else if c ≥ 'A' && c ≤ 'F' then some (c.toNat - 'A'.toNat + 10)
  else none

/-- The index after the spaces and tabs from `i`. -/
def skipWs (cs : Array Char) (i : Nat) : Nat := Id.run do
  let mut j := i
  while h : j < cs.size do
    if cs[j] == ' ' || cs[j] == '\t' then j := j + 1 else break
  return j

/-- The index after the line break at `i` (a line feed, or a carriage return and a line feed), or
`none` when no line break is there. -/
def newline? (cs : Array Char) (i : Nat) : Option Nat :=
  match cs[i]? with
  | some '\n' => some (i + 1)
  | some '\r' => if cs[i + 1]? == some '\n' then some (i + 2) else none
  | _ => none

/-- The index after the spaces, tabs and line breaks from `i`; `none` at a carriage return without
a line feed. -/
def skipWsNewlines (cs : Array Char) (i : Nat) : Option Nat := Id.run do
  let mut j := i
  while h : j < cs.size do
    let c := cs[j]
    if c == ' ' || c == '\t' || c == '\n' then j := j + 1
    else if c == '\r' then
      if cs[j + 1]? == some '\n' then j := j + 2 else return none
    else break
  return some j

/-- The index after the spaces, tabs, line breaks and comments from `i`, and whether a line feed
was passed; `none` at a carriage return without a line feed. A comment runs from `#` to the next
control character. -/
def trailing (cs : Array Char) (i : Nat) : Option (Nat × Bool) := Id.run do
  let mut j := i
  let mut nl := false
  while h : j < cs.size do
    let c := cs[j]
    if c == ' ' || c == '\t' then j := j + 1
    else if c == '\n' then
      j := j + 1
      nl := true
    else if c == '\r' then
      if cs[j + 1]? == some '\n' then
        j := j + 2
        nl := true
      else return none
    else if c == '#' then
      j := j + 1
      while h : j < cs.size do
        if isControl cs[j] then break else j := j + 1
    else break
  return some (j, nl)

/-! ## Strings -/

/-- The escape of a basic string whose letter is at `i` (after the `\`): its text and the index
after it. With `gap` (a multi-line string), a `\` followed by spaces or tabs and a line break, or by
a line break, stands for nothing and drops the spaces, tabs and line breaks after it. `none` for
any other escape, and for a `\u` or `\U` that is not a Unicode scalar value. -/
def escape? (cs : Array Char) (i : Nat) (gap : Bool) : Option (String × Nat) := do
  let c ← cs[i]?
  match c with
  | 'b' => some ("\x08", i + 1)
  | 't' => some ("\t", i + 1)
  | 'n' => some ("\n", i + 1)
  | 'f' => some ("\x0C", i + 1)
  | 'r' => some ("\r", i + 1)
  | '"' => some ("\"", i + 1)
  | '\\' => some ("\\", i + 1)
  | 'u' | 'U' =>
    let n := if c == 'u' then 4 else 8
    let mut v := 0
    for k in [0:n] do
      v := v * 16 + (← hexValue? (← cs[i + 1 + k]?))
    if h : v.isValidChar then some ((Char.ofNatAux v h).toString, i + 1 + n) else none
  | ' ' | '\t' =>
    guard gap
    let j ← newline? cs (skipWs cs i)
    return ("", ← skipWsNewlines cs j)
  | '\n' | '\r' =>
    guard gap
    let j ← newline? cs i
    return ("", ← skipWsNewlines cs j)
  | _ => none

/-- A basic string whose characters start at `i` (after its `"`): its text and the index after the
closing `"`. -/
def basicString? (cs : Array Char) (i : Nat) : Option (String × Nat) := Id.run do
  let mut out := ""
  let mut j := i
  while h : j < cs.size do
    let c := cs[j]
    if c == '"' then return some (out, j + 1)
    if c == '\\' then
      let some (t, k) := escape? cs (j + 1) false | return none
      out := out ++ t
      j := k
    else if isControl c then return none
    else
      out := out.push c
      j := j + 1
  return none

/-- A literal string whose characters start at `i` (after its `'`): its text and the index after
the closing `'`. -/
def literalString? (cs : Array Char) (i : Nat) : Option (String × Nat) := Id.run do
  let mut j := i
  while h : j < cs.size do
    let c := cs[j]
    if c == '\'' then return some (String.ofList (cs.extract i j).toList, j + 1)
    if isControl c then return none
    j := j + 1
  return none

/-- The text between the delimiters of a multi-line string, without a line break that follows the
opening delimiter. -/
def dropInitialNewline (s : List Char) : List Char :=
  match s with
  | '\r' :: _ :: rest => rest
  | '\n' :: rest => rest
  | _ => s

/-- The end of a multi-line string delimited by `q` (`"` or `'`) whose characters start at `i`
(after the opening delimiter), as Lake finds it: the index after the run of three to five
delimiters that closes it (the first one or two are characters of the string). With `escapes` (a
basic string) an escape is read as a whole. `none` when the string does not close, holds a control
character or a carriage return without a line feed, or six delimiters in a row. -/
def mlEnd? (cs : Array Char) (i : Nat) (q : Char) (escapes : Bool) : Option Nat := Id.run do
  let mut j := i
  let mut depth := 0
  while h : j < cs.size do
    let c := cs[j]
    if c == q then
      if depth ≥ 5 then return none
      depth := depth + 1
      j := j + 1
    else if depth ≥ 3 then return some j
    else
      depth := 0
      if c == '\n' then j := j + 1
      else if c == '\r' then
        let some k := newline? cs j | return none
        j := k
      else if escapes && c == '\\' then
        let some (_, k) := escape? cs (j + 1) true | return none
        j := k
      else if isControl c then return none
      else j := j + 1
  return if depth ≥ 3 then some j else none

/-- The text of a multi-line basic string's characters `body` (between its delimiters, its first
line break dropped), with its escapes decoded. -/
def decodeMl (body : Array Char) : Option String := Id.run do
  let mut out := ""
  let mut j := 0
  while h : j < body.size do
    let c := body[j]
    if c == '\\' then
      let some (t, k) := escape? body (j + 1) true | return none
      out := out ++ t
      j := k
    else
      out := out.push c
      j := j + 1
  return some out

/-- A string value starting at `i` (at its first quote): its text and the index after it. -/
def string? (cs : Array Char) (i : Nat) : Option (String × Nat) := do
  let q ← cs[i]?
  if cs[i + 1]? == some q && cs[i + 2]? == some q then
    let e ← mlEnd? cs (i + 3) q (q == '"')
    let body := (dropInitialNewline (cs.extract (i + 3) (e - 3)).toList).toArray
    if q == '"' then return (← decodeMl body, e) else return (String.ofList body.toList, e)
  else if q == '"' then basicString? cs (i + 1)
  else literalString? cs (i + 1)

/-! ## Keys -/

/-- A simple key at `i`: a bare key, a basic string or a literal string (never a multi-line
one), and the index after it. -/
def simpleKey? (cs : Array Char) (i : Nat) : Option (String × Nat) := do
  let c ← cs[i]?
  if c == '"' then basicString? cs (i + 1)
  else if c == '\'' then literalString? cs (i + 1)
  else if isBareKeyChar c then
    let mut j := i
    while h : j < cs.size do
      if isBareKeyChar cs[j] then j := j + 1 else break
    return (String.ofList (cs.extract i j).toList, j)
  else none

/-- A key at `i`: simple keys joined by `.` (with spaces or tabs around it), and the index after
its last simple key. -/
def key? (cs : Array Char) (i : Nat) : Option (List String × Nat) := Id.run do
  let some (k, j) := simpleKey? cs i | return none
  let mut ks := [k]
  let mut j := j
  -- each step reads one more simple key
  for _ in [0:cs.size] do
    let d := skipWs cs j
    unless cs[d]? == some '.' do break
    let some (k, e) := simpleKey? cs (skipWs cs (d + 1)) | return none
    ks := ks ++ [k]
    j := e
  return some (ks, j)

/-! ## Values -/

/-- A value as read, before dotted keys of inline tables are made into tables. -/
inductive Raw where
  /-- A string. -/
  | str (s : String)
  /-- An array. -/
  | arr (vs : Array Raw)
  /-- An inline table: each key as its simple keys, with its value. -/
  | table (kvs : Array (List String × Raw))
  /-- A boolean or a plain decimal integer. -/
  | other (text : String)
  deriving Inhabited

/-- A plain decimal integer at `i`, as written, and the index after it: `0`, or a digit from 1 to 9
and digits with single `_` between them. `none` when a character that can continue a number of
another form follows (a letter, a digit, `_`, `.`, `:`, `+` or `-`), and for one digit other than
`0` at the very end of the text, which Lake refuses. -/
def decInt? (cs : Array Char) (i : Nat) : Option (String × Nat) := do
  let c ← cs[i]?
  let mut j := i + 1
  if c ≠ '0' then
    guard (c ≥ '1' && c ≤ '9')
    -- Lake refuses one such digit at the very end of the text
    guard (j < cs.size)
    while h : j < cs.size do
      if cs[j].isDigit then j := j + 1
      else if cs[j] == '_' && (cs[j + 1]?.any Char.isDigit) then j := j + 2
      else break
  let more (d : Char) : Bool := d.isAlphanum || d == '_' || d == '.' || d == ':' || d == '+' ||
    d == '-'
  if cs[j]?.any more then none
  return (String.ofList (cs.extract i j).toList, j)

mutual

/-- A value at `i` and the index after it, with at most `depth` arrays and inline tables nested in
one another. -/
partial def value? (cs : Array Char) (i : Nat) : Nat → Option (Raw × Nat)
  | 0 => none
  | depth + 1 => do
    let c ← cs[i]?
    if c == '"' || c == '\'' then
      let (s, j) ← string? cs i
      return (.str s, j)
    else if c == 't' then
      guard (cs.extract i (i + 4) == "true".toList.toArray)
      return (.other "true", i + 4)
    else if c == 'f' then
      guard (cs.extract i (i + 5) == "false".toList.toArray)
      return (.other "false", i + 5)
    else if c == '[' then array? cs (i + 1) depth
    else if c == '{' then inlineTable? cs (i + 1) depth
    else
      let (t, j) ← decInt? cs i
      return (.other t, j)

/-- The rest of an array whose elements start at `i` (after its `[`): the array and the index after
its `]`. Spaces, line breaks and comments may come around the elements and the commas, and a comma
may follow the last element. -/
partial def array? (cs : Array Char) (i : Nat) (depth : Nat) : Option (Raw × Nat) := Id.run do
  let some (j, _) := trailing cs i | return none
  if cs[j]? == some ']' then return some (.arr #[], j + 1)
  let mut vs : Array Raw := #[]
  let mut j := j
  -- each step reads one element and what follows it
  for _ in [0:cs.size] do
    let some (v, k) := value? cs j depth | return none
    vs := vs.push v
    let some (k, _) := trailing cs k | return none
    match cs[k]? with
    | some ']' => return some (.arr vs, k + 1)
    | some ',' =>
      let some (k, _) := trailing cs (k + 1) | return none
      if cs[k]? == some ']' then return some (.arr vs, k + 1)
      j := k
    | _ => return none
  return none

/-- The rest of an inline table whose pairs start at `i` (after its `{`): the table and the index
after its `}`. As Lake reads it: spaces, line breaks and comments may follow the `{`, a pair is
followed by spaces or tabs and then `,` or `}`, and no comma may follow the last pair. A key is
defined once, and a dotted key can extend only a table that dotted keys of this inline table
made. -/
partial def inlineTable? (cs : Array Char) (i : Nat) (depth : Nat) :
    Option (Raw × Nat) := Id.run do
  let some (j, _) := trailing cs i | return none
  if cs[j]? == some '}' then return some (.table #[], j + 1)
  -- the keys defined: `false` for a table that dotted keys made, `true` for a value
  let mut defined : Std.HashMap (List String) Bool := {}
  let mut kvs : Array (List String × Raw) := #[]
  let mut j := j
  -- each step reads one pair and what follows it
  for _ in [0:cs.size] do
    let some (ks, k) := key? cs j | return none
    let k := skipWs cs k
    unless cs[k]? == some '=' do return none
    let some (v, k) := value? cs (skipWs cs (k + 1)) depth | return none
    let mut pre : List String := []
    for p in ks.dropLast do
      pre := pre ++ [p]
      match defined[pre]? with
      | some true => return none
      | some false => pure ()
      | none => defined := defined.insert pre false
    if defined.contains ks then return none
    defined := defined.insert ks true
    kvs := kvs.push (ks, v)
    let k := skipWs cs k
    match cs[k]? with
    | some '}' => return some (.table kvs, k + 1)
    | some ',' => j := skipWs cs (k + 1)
    | _ => return none
  return none

end

/-! ## Tables -/

/-- The table `t` with `f` applied to the value of key `k`, or with `k` added at the end with
`f none`. -/
def alter (t : Array (String × Value)) (k : String) (f : Option Value → Value) :
    Array (String × Value) :=
  match t.findIdx? (·.1 == k) with
  | some n => t.modify n fun (k, v) => (k, f (some v))
  | none => t.push (k, f none)

/-- The table `t` with each pair of `u` set: a key of `t` gets `u`'s value, a new key is added at
the end. -/
def appendTable (t u : Array (String × Value)) : Array (String × Value) :=
  u.foldl (fun t (k, v) => alter t k fun _ => v) t

mutual

/-- The value of a raw value: each inline table's dotted keys made into tables. -/
partial def simp : Raw → Value
  | .str s => .str s
  | .other t => .other t
  | .arr vs => .arr (vs.map simp)
  | .table kvs => .table (kvs.foldl (fun t (ks, v) => match ks with
      | [] => t
      | k :: ks => insert t k ks v) #[])

/-- The table `t` with the value `v` put at the key `k` and the keys `ks` below it, as Lake puts
it: a table or an array of tables that is there already gets the new table's keys or the new
array's elements, and the keys below go into the last element of an array of tables. -/
partial def insert (t : Array (String × Value)) (k : String) (ks : List String) (v : Raw) :
    Array (String × Value) :=
  match ks with
  | [] => alter t k fun old => match old, simp v with
    | some (.table vt), .table nt => .table (appendTable vt nt)
    | some (.arr vs), .arr nvs => .arr (vs ++ nvs)
    | some (.arr vs), nv => .arr (vs.push nv)
    | _, nv => nv
  | k' :: ks => alter t k fun old => match old with
    | some (.arr vs) => .arr (vs.modify (vs.size - 1) fun
      | .table t' => .table (insert t' k' ks v)
      | _ => .table #[])
    | some (.table t') => .table (insert t' k' ks v)
    | _ => .table (insert #[] k' ks v)

end

/-- How a key was declared, as Lake records it while it reads a document. -/
inductive KeyKind where
  /-- `key = v`. -/
  | value
  /-- `[key]`. -/
  | stdTable
  /-- `[[key]]`. -/
  | array
  /-- A prefix of a dotted key: `key.foo = v`. -/
  | dottedPrefix
  /-- A prefix of a header: `[key.foo]`, `[[key.foo]]`. -/
  | headerPrefix
  deriving BEq, Inhabited

/-- What the reading of a document keeps between its lines, as Lake keeps it: the keys declared,
by their full path from the root, in the scope of the array table being read, the scopes of the
array tables, the scope each array table was declared in, the current array table and table, and
the pairs read so far (a header puts an empty table or an array of one empty table). -/
structure ElabState where
  /-- The keys declared in the current scope. -/
  keyTys : Std.HashMap (List String) KeyKind := {}
  /-- The keys declared in the scope of each array table. -/
  arrKeyTys : Std.HashMap (List String) (Std.HashMap (List String) KeyKind) := {}
  /-- The scope in which each array table was declared. -/
  arrParents : Std.HashMap (List String) (List String) := {}
  /-- The array table whose element is being read (`[]`: none). -/
  currArrKey : List String := []
  /-- The table whose pairs are being read (`[]`: the root). -/
  currKey : List String := []
  /-- The pairs read so far, by their full path. -/
  items : Array (List String × Raw) := #[]

/-- A pair `ks = v` of the current table, or `none` when one of its keys is declared already in a
way that it cannot extend. -/
def ElabState.keyval (s : ElabState) (ks : List String) (v : Raw) : Option ElabState := do
  let mut s := s
  let mut k := s.currKey
  for p in ks.dropLast do
    k := k ++ [p]
    match s.keyTys[k]? with
    | some .dottedPrefix => pure ()
    | some _ => none
    | none => s := { s with keyTys := s.keyTys.insert k .dottedPrefix }
  let key := k ++ [← ks.getLast?]
  if s.keyTys.contains key then none
  return { s with items := s.items.push (key, v), keyTys := s.keyTys.insert key .value }

/-- The keys of a header but its last (`ks`), from the root: the scope goes back to the root's, and
then into each array table the keys name. -/
def ElabState.headerKeys (s : ElabState) (ks : List String) : Option (ElabState × List String) := do
  let arrKeyTys := s.arrKeyTys.insert s.currArrKey s.keyTys
  let root : List String := []
  let mut s := { s with arrKeyTys, currArrKey := [], keyTys := (arrKeyTys[root]?).getD {} }
  let mut k : List String := []
  for p in ks do
    k := k ++ [p]
    match s.keyTys[k]? with
    | some .array =>
      let keyTys ← s.arrKeyTys[k]?
      s := { s with keyTys, currArrKey := k }
    | some .stdTable | some .headerPrefix | some .dottedPrefix => pure ()
    | some .value => none
    | none => s := { s with keyTys := s.keyTys.insert k .headerPrefix }
  return (s, k)

/-- A table header `[ks]`, or `none` when the table is declared already. -/
def ElabState.stdTable (s : ElabState) (ks : List String) : Option ElabState := do
  let (s, k) ← s.headerKeys ks.dropLast
  let k := k ++ [← ks.getLast?]
  if let some ty := s.keyTys[k]? then
    unless ty == .headerPrefix do none
  return { s with currKey := k, keyTys := s.keyTys.insert k .stdTable,
                  items := s.items.push (k, .table #[]) }

/-- An array table header `[[ks]]`: a new element of the array, or `none` when its key is declared
as something else than an array table. -/
def ElabState.arrayTable (s : ElabState) (ks : List String) : Option ElabState := do
  let (s, k) ← s.headerKeys ks.dropLast
  let k := k ++ [← ks.getLast?]
  match s.keyTys[k]? with
  | some .array =>
    let keyTys ← s.arrParents[k]? >>= (s.arrKeyTys[·]?)
    return { s with keyTys, currKey := k, currArrKey := k,
                    items := s.items.push (k, .arr #[.table #[]]) }
  | some _ => none
  | none =>
    let keyTys := s.keyTys.insert k .array
    return { s with keyTys, currKey := k, currArrKey := k,
                    arrKeyTys := s.arrKeyTys.insert s.currArrKey keyTys,
                    arrParents := s.arrParents.insert k s.currArrKey,
                    items := s.items.push (k, .arr #[.table #[]]) }

/-- The root table of the TOML document `text`, as Lake builds it, or `none` when Lake would not
accept the text or this reader cannot read it with confidence (the module doc). -/
def read? (text : String) : Option (Array (String × Value)) := Id.run do
  -- Lake reads the text with each carriage return and line feed made a line feed
  -- (`Lean.Parser.mkInputContext`), so a multi-line string holds a line feed there
  let cs := text.crlfToLf.toList.toArray
  let some (j, _) := trailing cs 0 | return none
  let mut s : ElabState := {}
  let mut j := j
  let mut first := true
  let mut brokeLine := true
  -- each step reads one key/value pair or one header and what follows it
  for _ in [0:cs.size + 1] do
    if j ≥ cs.size then break
    unless first || brokeLine do return none
    first := false
    if cs[j]? == some '[' then
      let arrayTable := cs[j + 1]? == some '['
      let some (ks, k) := key? cs (skipWs cs (j + if arrayTable then 2 else 1)) | return none
      let k := skipWs cs k
      if arrayTable then
        unless cs[k]? == some ']' && cs[k + 1]? == some ']' do return none
        let some s' := s.arrayTable ks | return none
        s := s'
        j := k + 2
      else
        unless cs[k]? == some ']' do return none
        let some s' := s.stdTable ks | return none
        s := s'
        j := k + 1
    else
      let some (ks, k) := key? cs j | return none
      let k := skipWs cs k
      unless cs[k]? == some '=' do return none
      let some (v, k) := value? cs (skipWs cs (k + 1)) maxDepth | return none
      let some s' := s.keyval ks v | return none
      s := s'
      j := k
    let some (k, nl) := trailing cs j | return none
    j := k
    brokeLine := nl
  return some (s.items.foldl (fun t (ks, v) => match ks with
    | [] => t
    | k :: ks => insert t k ks v) #[])

/-! ## What readers ask -/

/-- The value of key `k` of the table `t`. -/
def find? (t : Array (String × Value)) (k : String) : Option Value :=
  (t.find? (·.1 == k)).map (·.2)

/-- The text of a string value. -/
def Value.str? : Value → Option String
  | .str s => some s
  | _ => none

/-- The texts of an array of strings. -/
def Value.strings? : Value → Option (Array String)
  | .arr vs => vs.mapM Value.str?
  | _ => none

/-- Whether `s` is a name that Lake reads as itself: components separated by `.`, each a plain
identifier (`isIdFirst`, then `isIdRest`), with no `«…»` and no number as a component. -/
def plainName (s : String) : Bool :=
  !s.isEmpty && (s.splitOn ".").all fun p =>
    match p.toList with
    | c :: cs => isIdFirst c && cs.all isIdRest
    | [] => false

end Ideil.Lang.Toml
