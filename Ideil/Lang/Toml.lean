/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Std.Data.HashMap
import Std.Data.TreeMap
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
* arrays and inline tables nested more than `maxDepth` deep;
* a key of more than `maxKeyParts` simple keys, and more than `maxKeys` keys in the document.

Its time is proportional to the length of the text, times the logarithm of the number of keys for
the maps of declared keys: a key's path is numbered once (`Paths`) and found by its last simple
key, a table under construction finds a key by its index (`Built`), and the scopes of array tables
are persistent maps, so that keeping one for later copies nothing. With the limits above, no
document makes it slower than that (the extreme inputs of `LeanTests/Fuzz/Extreme.lean`).

## Main definitions

* `Value`: a value of a document.
* `maxDepth`, `maxKeyParts`, `maxKeys`: the limits of what the reader reads.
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

/-- The most arrays and inline tables nested in one another that `read?` reads: a value inside 64
of them is read, an array or inline table inside 64 of them is not. -/
def maxDepth : Nat := 64

/-- The most simple keys in one key that `read?` reads (`a.b.c` has three), in a pair, a table
header or an inline table. -/
def maxKeyParts : Nat := 64

/-- The most keys that `read?` reads in a document: its pairs, its table headers and the pairs of
its inline tables. -/
def maxKeys : Nat := 10000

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

/-- A key at `i`: simple keys joined by `.` (with spaces or tabs around it), in order, and the index
after its last simple key. `none` for a key of more than `maxKeyParts` simple keys. -/
def key? (cs : Array Char) (i : Nat) : Option (Array String × Nat) := Id.run do
  let some (k, j) := simpleKey? cs i | return none
  let mut ks := #[k]
  let mut j := j
  -- each step reads one more simple key
  for _ in [0:cs.size] do
    let d := skipWs cs j
    unless cs[d]? == some '.' do break
    if ks.size ≥ maxKeyParts then return none
    let some (k, e) := simpleKey? cs (skipWs cs (d + 1)) | return none
    ks := ks.push k
    j := e
  return some (ks, j)

/-- The keys of a document or of an inline table by their path, each path a number: `0` is the
path of no key, and `ids` maps a path and one more simple key to the path one key longer. A path
is thus looked up in time proportional to the length of its last key, not of the whole path. -/
structure Paths where
  /-- The path one key longer than a path, by that path and the key. -/
  ids : Std.HashMap (Nat × String) Nat := {}
  /-- The number of the next new path. -/
  size : Nat := 1

/-- The path of the key `k` below the path `p`, numbered when it is new. -/
def Paths.child (ps : Paths) (p : Nat) (k : String) : Paths × Nat :=
  match ps.ids[(p, k)]? with
  | some n => (ps, n)
  | none =>
    let n := ps.size
    ({ ids := ps.ids.insert (p, k) n, size := n + 1 }, n)

/-! ## Values -/

/-- A value as read, before dotted keys of inline tables are made into tables. -/
inductive Raw where
  /-- A string. -/
  | str (s : String)
  /-- An array. -/
  | arr (vs : Array Raw)
  /-- An inline table: each key as its simple keys, with its value. -/
  | table (kvs : Array (Array String × Raw))
  /-- A boolean or a plain decimal integer. -/
  | other (text : String)
  deriving Inhabited

/-- The number of pairs of the inline tables in `r`, with `fuel` more than the depth at which
arrays and inline tables nest in it (what is deeper is not counted). -/
def Raw.pairs : Nat → Raw → Nat
  | 0, _ => 0
  | f + 1, .arr vs => vs.foldl (fun n v => n + Raw.pairs f v) 0
  | f + 1, .table kvs => kvs.foldl (fun n (_, v) => n + 1 + Raw.pairs f v) 0
  | _ + 1, _ => 0

/-- A plain decimal integer at `i`, as written, and the index after it: `0`, or a digit from 1 to 9
and digits with single `_` between them. `none` when a character that can continue a number of
another form follows (a letter, a digit, `_`, `.`, `:`, `+` or `-`), and for one digit other than
`0` that ends the text. -/
def decInt? (cs : Array Char) (i : Nat) : Option (String × Nat) := do
  let c ← cs[i]?
  let mut j := i + 1
  if c ≠ '0' then
    guard (c ≥ '1' && c ≤ '9')
    -- one such digit that ends the text is no value here
    guard (j < cs.size)
    while h : j < cs.size do
      if cs[j].isDigit then j := j + 1
      else if cs[j] == '_' && (cs[j + 1]?.any Char.isDigit) then j := j + 2
      else break
  let more (d : Char) : Bool := d.isAlphanum || d == '_' || d == '.' || d == ':' || d == '+' ||
    d == '-'
  if cs[j]?.any more then none
  return (String.ofList (cs.extract i j).toList, j)

/-- The rest of an array whose elements start at `i` (after its `[`): the array and the index after
its `]`, each element read by `elem` at its index. Spaces, line breaks and comments may come around
the elements and the commas, and a comma may follow the last element. -/
def array? (cs : Array Char) (i : Nat) (elem : Nat → Option (Raw × Nat)) :
    Option (Raw × Nat) := Id.run do
  let some (j, _) := trailing cs i | return none
  if cs[j]? == some ']' then return some (.arr #[], j + 1)
  let mut vs : Array Raw := #[]
  let mut j := j
  -- each step reads one element and what follows it
  for _ in [0:cs.size] do
    let some (v, k) := elem j | return none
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
after its `}`, each value read by `elem` at its index. As Lake reads it: spaces, line breaks and
comments may follow the `{`, a pair is followed by spaces or tabs and then `,` or `}`, and no comma
may follow the last pair. A key is defined once, and a dotted key can extend only a table that
dotted keys of this inline table made. -/
def inlineTable? (cs : Array Char) (i : Nat) (elem : Nat → Option (Raw × Nat)) :
    Option (Raw × Nat) := Id.run do
  let some (j, _) := trailing cs i | return none
  if cs[j]? == some '}' then return some (.table #[], j + 1)
  let mut paths : Paths := {}
  -- the keys defined, by path: `false` for a table that dotted keys made, `true` for a value
  let mut defined : Std.HashMap Nat Bool := {}
  let mut kvs : Array (Array String × Raw) := #[]
  let mut j := j
  -- each step reads one pair and what follows it
  for _ in [0:cs.size] do
    let some (ks, k) := key? cs j | return none
    let some last := ks.back? | return none
    let k := skipWs cs k
    unless cs[k]? == some '=' do return none
    let some (v, k) := elem (skipWs cs (k + 1)) | return none
    let mut id := 0
    for p in ks.pop do
      let (ps, n) := paths.child id p
      paths := ps
      id := n
      match defined[id]? with
      | some true => return none
      | some false => pure ()
      | none => defined := defined.insert id false
    let (ps, n) := paths.child id last
    paths := ps
    if defined.contains n then return none
    defined := defined.insert n true
    kvs := kvs.push (ks, v)
    let k := skipWs cs k
    match cs[k]? with
    | some '}' => return some (.table kvs, k + 1)
    | some ',' => j := skipWs cs (k + 1)
    | _ => return none
  return none

/-- A value at `i` and the index after it, inside at most `depth` arrays and inline tables nested
in one another (`maxDepth`): a string, a boolean or an integer at any depth, an array or an inline
table when `depth` is at least one, its elements then read with one less. -/
def value? (cs : Array Char) (i : Nat) (depth : Nat) : Option (Raw × Nat) := do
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
  else if c == '[' then
    match depth with
    | 0 => none
    | d + 1 => array? cs (i + 1) fun j => value? cs j d
  else if c == '{' then
    match depth with
    | 0 => none
    | d + 1 => inlineTable? cs (i + 1) fun j => value? cs j d
  else
    let (t, j) ← decInt? cs i
    return (.other t, j)

/-! ## Tables -/

/-- A value while `read?` builds the table: as `Value`, with each table's index of its keys (the
position of each key among its pairs), so that a key is found without a scan of the pairs. -/
inductive Built where
  /-- A string. -/
  | str (s : String)
  /-- An array. -/
  | arr (vs : Array Built)
  /-- A table: its pairs in order, and the position of each key among them. -/
  | table (kvs : Array (String × Built)) (index : Std.HashMap String Nat)
  /-- A boolean or a plain decimal integer, as written. -/
  | other (text : String)
  deriving Inhabited

/-- The value of a built value. -/
def Built.toValue : Built → Value
  | .str s => .str s
  | .other t => .other t
  | .arr vs => .arr (vs.attach.map fun ⟨v, _⟩ => v.toValue)
  | .table kvs _ => .table (kvs.attach.map fun ⟨(k, v), _⟩ => (k, v.toValue))
termination_by b => sizeOf b
decreasing_by
  all_goals simp_wf
  · have := Array.sizeOf_lt_of_mem ‹_ ∈ vs›
    omega
  · have := Array.sizeOf_lt_of_mem ‹(k, v) ∈ kvs›
    simp only [Prod.mk.sizeOf_spec] at this
    omega

/-- The table `kvs` (with its index `index`) with `f` applied to the value of key `k`, or with `k`
added at the end with `f none`. -/
def alter (kvs : Array (String × Built)) (index : Std.HashMap String Nat) (k : String)
    (f : Option Built → Built) : Array (String × Built) × Std.HashMap String Nat :=
  match index[k]? with
  | some n => (kvs.modify n fun (k, v) => (k, f (some v)), index)
  | none =>
    let n := kvs.size
    (kvs.push (k, f none), index.insert k n)

/-- The table `kvs` (with its index `index`) with each pair of `new` set: a key of `kvs` gets
`new`'s value, a new key is added at the end. -/
def appendTable (kvs : Array (String × Built)) (index : Std.HashMap String Nat)
    (new : Array (String × Built)) : Array (String × Built) × Std.HashMap String Nat :=
  new.foldl (fun (t, i) (k, v) => alter t i k fun _ => v) (kvs, index)

/-- The table `kvs` (with its index `index`) with the value `nv` put at the key `k` and the keys
`ks` below it, as Lake puts it: a table or an array of tables that is there already gets the new
table's keys or the new array's elements, and the keys below go into the last element of an array
of tables. -/
def insert (kvs : Array (String × Built)) (index : Std.HashMap String Nat) (k : String)
    (ks : List String) (nv : Built) : Array (String × Built) × Std.HashMap String Nat :=
  match ks with
  | [] => alter kvs index k fun old => match old, nv with
    | some (.table vt vi), .table nt _ =>
      let (t, i) := appendTable vt vi nt
      .table t i
    | some (.arr vs), .arr nvs => .arr (vs ++ nvs)
    | some (.arr vs), nv => .arr (vs.push nv)
    | _, nv => nv
  | k' :: ks => alter kvs index k fun old => match old with
    | some (.arr vs) => .arr (vs.modify (vs.size - 1) fun
      | .table t' i' =>
        let (t, i) := insert t' i' k' ks nv
        .table t i
      | _ => .table #[] {})
    | some (.table t' i') =>
      let (t, i) := insert t' i' k' ks nv
      .table t i
    | _ =>
      let (t, i) := insert #[] {} k' ks nv
      .table t i

/-- The built value of a raw value, each inline table's dotted keys made into tables, with `fuel`
more than the depth at which arrays and inline tables nest in it; `none` when it nests deeper. -/
def simp : Nat → Raw → Option Built
  | 0, _ => none
  | _ + 1, .str s => some (.str s)
  | _ + 1, .other t => some (.other t)
  | f + 1, .arr vs => return .arr (← vs.mapM fun v => simp f v)
  | f + 1, .table kvs => do
    let (t, i) ← kvs.foldlM (init := (#[], {})) fun (t, i) (ks, v) => do
      let nv ← simp f v
      match ks.toList with
      | [] => return (t, i)
      | k :: ks => return insert t i k ks nv
    return .table t i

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
by their path from the root (`Paths`), in the scope of the array table being read, the scopes of
the array tables, the scope each array table was declared in, the current array table and table.
The maps are persistent trees, so that a scope kept for later and changed now costs a step
logarithmic in its size, not a copy. -/
structure ElabState where
  /-- The keys declared in the current scope. -/
  keyTys : Std.TreeMap Nat KeyKind := {}
  /-- The keys declared in the scope of each array table. -/
  arrKeyTys : Std.TreeMap Nat (Std.TreeMap Nat KeyKind) := {}
  /-- The scope in which each array table was declared. -/
  arrParents : Std.TreeMap Nat Nat := {}
  /-- The array table whose element is being read (`0`: none). -/
  currArrKey : Nat := 0
  /-- The table whose pairs are being read (`0`: the root). -/
  currKey : Nat := 0
  /-- The simple keys of the table whose pairs are being read. -/
  currParts : Array String := #[]

/-- A pair `ks = v` of the current table: the state, the paths, and whether the pair can be
declared (`false` when one of its keys is declared already in a way that it cannot extend). The
paths come back in every case, so that the caller's are never shared while they grow. -/
def ElabState.keyval (s : ElabState) (paths : Paths) (ks : Array String) :
    ElabState × Paths × Bool := Id.run do
  let mut s := s
  let mut paths := paths
  let mut id := s.currKey
  let mut ok := true
  for p in ks.pop do
    let (ps, n) := paths.child id p
    paths := ps
    id := n
    match s.keyTys[id]? with
    | some .dottedPrefix => pure ()
    | some _ =>
      ok := false
      break
    | none => s := { s with keyTys := s.keyTys.insert id .dottedPrefix }
  let some last := ks.back? | return (s, paths, false)
  let (ps, key) := paths.child id last
  if !ok || s.keyTys.contains key then return (s, ps, false)
  return ({ s with keyTys := s.keyTys.insert key .value }, ps, true)

/-- The keys of a header but its last (`ks`), from the root: the scope goes back to the root's, and
then into each array table the keys name. The state, the paths, the path of those keys, and
whether they can be declared so. -/
def ElabState.headerKeys (s : ElabState) (paths : Paths) (ks : Array String) :
    ElabState × Paths × Nat × Bool := Id.run do
  let arrKeyTys := s.arrKeyTys.insert s.currArrKey s.keyTys
  let mut s := { s with arrKeyTys, currArrKey := 0, keyTys := (arrKeyTys[0]?).getD {} }
  let mut paths := paths
  let mut k := 0
  let mut ok := true
  for p in ks do
    let (ps, n) := paths.child k p
    paths := ps
    k := n
    match s.keyTys[k]? with
    | some .array =>
      match s.arrKeyTys[k]? with
      | some keyTys => s := { s with keyTys, currArrKey := k }
      | none =>
        ok := false
        break
    | some .stdTable | some .headerPrefix | some .dottedPrefix => pure ()
    | some .value =>
      ok := false
      break
    | none => s := { s with keyTys := s.keyTys.insert k .headerPrefix }
  return (s, paths, k, ok)

/-- A table header `[ks]`: the state, the paths, and whether the table can be declared (`false`
when it is declared already). -/
def ElabState.stdTable (s : ElabState) (paths : Paths) (ks : Array String) :
    ElabState × Paths × Bool := Id.run do
  let (s, paths, k, ok) := s.headerKeys paths ks.pop
  let some last := ks.back? | return (s, paths, false)
  let (paths, k) := paths.child k last
  if !ok then return (s, paths, false)
  if let some ty := s.keyTys[k]? then
    unless ty == .headerPrefix do return (s, paths, false)
  return ({ s with currKey := k, currParts := ks, keyTys := s.keyTys.insert k .stdTable }, paths,
    true)

/-- An array table header `[[ks]]`, a new element of the array: the state, the paths, and whether
it can be declared (`false` when its key is declared as something else than an array table). -/
def ElabState.arrayTable (s : ElabState) (paths : Paths) (ks : Array String) :
    ElabState × Paths × Bool := Id.run do
  let (s, paths, k, ok) := s.headerKeys paths ks.pop
  let some last := ks.back? | return (s, paths, false)
  let (paths, k) := paths.child k last
  if !ok then return (s, paths, false)
  match s.keyTys[k]? with
  | some .array =>
    match s.arrParents[k]? >>= (s.arrKeyTys[·]?) with
    | some keyTys =>
      return ({ s with keyTys, currKey := k, currArrKey := k, currParts := ks }, paths, true)
    | none => return (s, paths, false)
  | some _ => return (s, paths, false)
  | none =>
    let keyTys := s.keyTys.insert k .array
    return ({ s with keyTys, currKey := k, currArrKey := k, currParts := ks,
                     arrKeyTys := s.arrKeyTys.insert s.currArrKey keyTys,
                     arrParents := s.arrParents.insert k s.currArrKey }, paths, true)

/-- The root table of the TOML document `text`, as Lake builds it, or `none` when Lake would not
accept the text or this reader cannot read it with confidence (the module doc). Its time is
proportional to the length of the text, times the logarithm of the number of keys for the maps of
declared keys. -/
def read? (text : String) : Option (Array (String × Value)) := Id.run do
  -- Lake reads the text with each carriage return and line feed made a line feed
  -- (`Lean.Parser.mkInputContext`), so a multi-line string holds a line feed there
  let cs := text.crlfToLf.toList.toArray
  let some (j, _) := trailing cs 0 | return none
  let mut s : ElabState := {}
  let mut paths : Paths := {}
  let mut items : Array (Array String × Raw) := #[]
  let mut keys := 0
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
      keys := keys + 1
      if arrayTable then
        unless cs[k]? == some ']' && cs[k + 1]? == some ']' do return none
        let (s', ps, ok) := s.arrayTable paths ks
        s := s'
        paths := ps
        unless ok do return none
        items := items.push (ks, .arr #[.table #[]])
        j := k + 2
      else
        unless cs[k]? == some ']' do return none
        let (s', ps, ok) := s.stdTable paths ks
        s := s'
        paths := ps
        unless ok do return none
        items := items.push (ks, .table #[])
        j := k + 1
    else
      let some (ks, k) := key? cs j | return none
      let k := skipWs cs k
      unless cs[k]? == some '=' do return none
      let some (v, k) := value? cs (skipWs cs (k + 1)) maxDepth | return none
      keys := keys + 1 + v.pairs (maxDepth + 1)
      let (s', ps, ok) := s.keyval paths ks
      s := s'
      paths := ps
      unless ok do return none
      items := items.push (s.currParts ++ ks, v)
      j := k
    if keys > maxKeys then return none
    let some (k, nl) := trailing cs j | return none
    j := k
    brokeLine := nl
  let mut root : Array (String × Built) := #[]
  let mut index : Std.HashMap String Nat := {}
  for (ks, v) in items do
    let some nv := simp (maxDepth + 1) v | return none
    match ks.toList with
    | [] => pure ()
    | k :: ks =>
      let (r, i) := insert root index k ks nv
      root := r
      index := i
  return some (root.map fun (k, v) => (k, v.toValue))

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
