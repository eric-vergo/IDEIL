/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lake.Toml.Load
import Ideil.Lang.Toml
import Ideil.Project.DefaultTarget
import LeanTests.Fuzz.Harness

/-!
# Fuzz target: a `lakefile.toml` read as Lake reads it

IDEiL reads a project's `lakefile.toml` without running Lake (`Ideil.Lang.Toml.read?`, under
`Ideil.Project.DefaultTarget.parseToml`). The oracle is the TOML reader of the Lake that the
toolchain ships (`Lake.Toml.loadToml`), run in this process on the same text:

* `lakefile-toml`: when IDEiL's reader gives a table, Lake accepts the text and builds the same
  table (the same keys in the same order, the same strings, arrays, tables, booleans and
  integers); when IDEiL's reader gives none, Lake refuses the text too, or the text holds what the
  reader refuses on purpose (a number other than a plain decimal integer, a float, a date-time,
  nesting deeper than `Ideil.Lang.Toml.maxDepth`, counted apart from the reader by `nesting`);
  and the default targets that `DefaultTarget.parseToml` reads from the text are those that
  `DefaultTarget.parseRoot` reads from Lake's table, none when the reader gives none. The random
  documents are far smaller than the reader's limits on key parts and keys (`maxKeyParts`,
  `maxKeys`), which `LeanTests/LakefileDefaults.lean` tests. Its generator mutates real and
  hostile `lakefile.toml` texts (`seeds`), or puts TOML's tokens together (`tomlToks`), or writes
  documents of random keys, strings, escapes, arrays, inline tables and headers (`docGen`),
  mutated or not. The stored cases
  (`tests/fixtures/fuzz/lakefile-toml/`) are hostile files, replayed in every run.
-/

namespace LeanTests.Fuzz.LakefileToml

open LeanTests.Fuzz
open Ideil.Lang

/-- What Lake's table becomes in IDEiL's form: `none` for a value that IDEiL's reader refuses on
purpose (a float, a date-time, an integer that is not written as a plain decimal integer). `text`
is the document as Lake parsed it (its input context's), from which an integer's spelling is
read. -/
partial def ofLake (text : String) : Lake.Toml.Value → Option Toml.Value
  | .string _ s => some (.str s)
  | .boolean _ b => some (.other (toString b))
  | .integer ref n =>
    match ref.getPos?, ref.getTailPos? with
    | some p, some q =>
      let spelling := String.Pos.Raw.extract text p q
      if plainDecimal spelling && toString n == spelling.replace "_" "" then
        some (.other spelling)
      else none
    | _, _ => none
  | .float .. | .dateTime .. => none
  | .array _ vs => .arr <$> vs.mapM (ofLake text)
  | .table _ t => .table <$> t.items.mapM fun (k, v) => (keyText k, ·) <$> ofLake text v
where
  /-- `0`, or a digit from 1 to 9 and digits with single `_` between them. -/
  plainDecimal (s : String) : Bool :=
    match s.toList with
    | ['0'] => true
    | c :: cs => c ≥ '1' && c ≤ '9' && (cs.all fun d => d.isDigit || d == '_') &&
        (s.splitOn "__").length == 1 && !s.endsWith "_"
    | [] => false
  /-- The text of one key of Lake's table (one component of a name). -/
  keyText (k : Lean.Name) : String :=
    match k with
    | .str .anonymous s => s
    | n => n.toString

/-- Whether two values are the same. -/
partial def same : Toml.Value → Toml.Value → Bool
  | .str a, .str b => a == b
  | .other a, .other b => a == b
  | .arr as, .arr bs => as.size == bs.size && (as.zip bs).all fun (a, b) => same a b
  | .table as, .table bs => as.size == bs.size && (as.zip bs).all fun ((k, a), (l, b)) =>
      k == l && same a b
  | _, _ => false

/-- Lake's reading of `text`: its table in IDEiL's form; `.error none` when Lake refuses the text,
`.error (some why)` when Lake accepts it with a value that IDEiL's reader refuses on purpose. -/
def lakeRead (text : String) : IO (Except (Option String) (Array (String × Toml.Value))) := do
  let ictx := Lean.Parser.mkInputContext text "lakefile.toml"
  match ← (Lake.Toml.loadToml ictx).toBaseIO with
  | .error _ => return .error none
  | .ok t =>
    match t.items.mapM fun (k, v) => (ofLake.keyText k, ·) <$> ofLake ictx.inputString v with
    | some kvs => return .ok kvs
    | none => return .error (some "a value IDEiL's reader refuses on purpose")

/-- The deepest nesting of brackets and braces in the TOML document `text`, outside its strings and
comments (a table header's brackets count too, one or two deep). A string is skipped from its
opening quote to its closing one (`"…"` with its escapes, `'…'`, `"""…"""`, `'''…'''`), a comment
from `#` to the end of its line. For a text that Lake accepts this is how deep its arrays and inline
tables nest; it is written apart from the reader, so that the reader's refusal can be checked. -/
def nesting (text : String) : Nat := Id.run do
  let cs := text.toList.toArray
  let mut i := 0
  let mut depth : Nat := 0
  let mut most := 0
  -- each step moves past at least one character
  for _ in [0:cs.size] do
    if h : i < cs.size then
      let c := cs[i]
      let three := cs[i + 1]? == some c && cs[i + 2]? == some c
      if c == '#' then
        while h : i < cs.size do
          if cs[i] == '\n' then break else i := i + 1
      else if (c == '"' || c == '\'') && three then
        i := i + 3
        while h : i < cs.size do
          if cs[i] == c && cs[i + 1]? == some c && cs[i + 2]? == some c then
            i := i + 3
            break
          i := i + (if c == '"' && cs[i]? == some '\\' then 2 else 1)
      else if c == '"' || c == '\'' then
        i := i + 1
        while h : i < cs.size do
          if cs[i] == c then
            i := i + 1
            break
          i := i + (if c == '"' && cs[i]? == some '\\' then 2 else 1)
      else
        if c == '[' || c == '{' then
          depth := depth + 1
          most := max most depth
        else if c == ']' || c == '}' then depth := depth - 1
        i := i + 1
  return most

/-- Whether `text` nests arrays or inline tables deeper than the reader reads (`nesting`). -/
def tooDeep (text : String) : Bool := nesting text > Ideil.Lang.Toml.maxDepth

-- brackets in strings and comments are no nesting; real ones are
#guard nesting ("a = \"" ++ String.ofList (List.replicate 70 '[') ++ "\" # [[[\n") == 0
#guard nesting ("a = '''\n" ++ String.ofList (List.replicate 70 '{') ++ "'''\nb = [[1]]\n") == 2
#guard nesting "a = \"\\\"[\" # x\nb = [{ c = [1] }]\n" == 3
#guard !tooDeep ("a = \"" ++ String.ofList (List.replicate 70 '[') ++ "\"\n")

/-- Real forms of `lakefile.toml` (a package, its default targets, libraries with `roots`, `globs`
and options, an executable) and hostile ones (strings with `#`, `[`, `=` and escapes, quoted and
dotted keys, multi-line strings that hold table headers, inline tables, a table of an array). -/
def seeds : Array String := #[
  "name = \"lakeproj\"\ndefaultTargets = [\"Lakeproj\"]\n\n# a comment\n[[lean_lib]]\n\
    name = \"Lakeproj\"\nroots = [\"Lakeproj.A\", \"Lakeproj.B\"]\n",
  "name = \"cli\"\ndefaultTargets = [\"Cli\"]\ntestDriver = \"CliTest\"\n\n[leanOptions]\n\
    experimental.module = true\n\n[[lean_lib]]\nname = \"Cli\"\n\n[[lean_lib]]\n\
    name = \"CliTest\"\nglobs = [\"CliTest.+\"]",
  "name = \"p\"\nversion = \"0.1.0\"\ndefaultTargets = [\"A\", \"main\"]\n\
    precompileModules = true\n[[require]]\nname = \"mathlib\"\ngit = \"https://example.invalid/mathlib4.git\"\n\
    rev = \"v4.36.0\"\n\
    [[lean_lib]]\nname = \"A\"\nglobs = [\"A.*\"]\nleanOptions = { autoImplicit = false }\n\
    [[lean_exe]]\nname = \"main\"\nroot = \"Main\"\n",
  "name = 'p'\n'defaultTargets' = ['A']\n[[ lean_lib ]]\n\"name\" = \"A\"  # the library\n\
    roots = [ 'A' , \"A.B\" , ]\n",
  "name = \"p\"\ndefaultTargets = [\"A\"]\ndescription = \"\"\"\n[[lean_lib]]\nname = \"Ghost\"\n\
    \"\"\"\n[[lean_lib]]\nname = \"A\"\nmoreLeanArgs = [\"-DmaxHeartbeats=0\", \"#[\", '[\"]']\n",
  "name = \"p\"\ndefaultTargets = [\"A\\u002EB\"]\n[[lean_lib]]\nname = \"A.B\"\n\
    roots = [\"A\\u002EB\", \"A.C\"]\n",
  "name = \"p\"\ndefaultTargets = [\"A\"]\nlean_lib = [{ name = \"A\", roots = [\"A\"] }]\n",
  "name = \"p\"\ndefaultTargets = [\"A\"]\n[[lean_lib]]\nname = \"A\"\n[lean_lib.leanOptions]\n\
    autoImplicit = false\n",
  "name = \"p\"\r\ndefaultTargets = [\r\n  \"A\", # first\r\n  \"B\",\r\n]\r\n[[lean_lib]]\r\n\
    name = \"A\"\r\n[[lean_lib]]\r\nname = \"B\"\r\nsrcDir = \"src\"\r\n",
  "name = \"p\"\ndefaultTargets = [\"A\"]\nmsg = '''\nC:\\path\\ [x] # no comment\n'''\n\
    tail = \"\"\"line \\\n    joined\"\"\"\n[[lean_lib]]\nname = \"A\"\nneeds = [\"B\"]\n"]

/-- The tokens of the random text. -/
def tomlToks : Array String := #[
  "name", "defaultTargets", "lean_lib", "lean_exe", "roots", "globs", "root", "srcDir", "needs",
  "a", "b-c", "A.B", "0", "1", "1_0", "01", "1.5", "true", "false", "nan", " = ", "=", " ", "\t",
  "\n", "\r\n", "\r", "#", "# c\n", ".", " . ", ",", "[", "]", "[[", "]]", "{", "}", "\"", "'",
  "\"\"\"", "'''", "\\", "\\n", "\\t", "\\u0041", "\\U0001F600", "\\uD800", "\\x", "\\ \n", "é",
  "\"x\"", "'y'", "\"a.b\"", "\"A.*\"", "[\"A\"]", "{ x = 1 }", "\x01", "\x7F"]

/-- The pieces of a basic string's text: plain characters, characters that would be syntax
outside a string, and escapes (some of them invalid). -/
def basicPieces : Array String := #[
  "a", "Z", " ", "#", "[", "]", "[[", "=", ".", ",", "{", "}", "'", "é", "\\\\", "\\\"", "\\n",
  "\\t", "\\b", "\\f", "\\r", "\\u00E9", "\\u002E", "\\U0001F600", "\\uD800", "\\x41", "\\e",
  "\\ ", "\\u12", "\n", "\t", "\x01"]

/-- The pieces of a literal string's text. -/
def literalPieces : Array String :=
  #["a", " ", "#", "[", "=", ".", "\\", "\\n", "\"", "é", "\t", "\n"]

/-- The pieces of a multi-line string's text, for the delimiter `q`: line breaks, runs of the
delimiter, and for a basic one the `\` at a line's end. -/
def mlPieces (q : String) : Array String :=
  #["a", " ", "\n", "\r\n", "#", "[x]", "= 1", q, q ++ q, "é"] ++
    (if q == "\"" then #["\\\n", "\\  \n  ", "\\\"", "\\u0041"] else #["\\"])

/-- A text of up to `n` pieces of `ps`. -/
def piecesGen (ps : Array String) (n : Nat) : Gen String := do
  let mut s := ""
  for _ in [0:(← Gen.below (n + 1))] do
    s := s ++ (← Gen.pick ps)
  return s

/-- A simple key: bare, a basic string or a literal string. -/
def simpleKeyGen : Gen String := do
  match ← Gen.below 6 with
  | 0 => return "\"" ++ (← piecesGen basicPieces 3) ++ "\""
  | 1 => return "'" ++ (← piecesGen literalPieces 3) ++ "'"
  | _ => Gen.pick #["a", "b", "c", "name", "roots", "lean_lib", "x-y", "_1", "1", "A"]

/-- A key of one to three simple keys joined by a dot, with or without spaces around it. -/
def keyGen : Gen String := do
  let mut k ← simpleKeyGen
  for _ in [0:(← Gen.below 3)] do
    k := k ++ (← Gen.pick #[".", " . ", "\t.", ". "]) ++ (← simpleKeyGen)
  return k

/-- The text between two elements of an array: spaces, a line break, a comment. -/
def sepGen : Gen String := Gen.pick #["", " ", "\n", " # c\n", "\n  ", "\r\n", "\t"]

/-- A value with at most `depth` arrays and inline tables in one another. -/
partial def valueGen (depth : Nat) : Gen String := do
  match ← Gen.below (if depth == 0 then 7 else 9) with
  | 0 => return "\"" ++ (← piecesGen basicPieces 6) ++ "\""
  | 1 => return "'" ++ (← piecesGen literalPieces 6) ++ "'"
  | 2 => return "\"\"\"" ++ (← Gen.pick #["", "\n", "\r\n"]) ++ (← piecesGen (mlPieces "\"") 6) ++
      "\"\"\""
  | 3 => return "'''" ++ (← Gen.pick #["", "\n"]) ++ (← piecesGen (mlPieces "'") 6) ++ "'''"
  | 4 => Gen.pick #["0", "7", "42", "1_000", "-1", "+3", "0x1F", "1.5", "1e3", "inf", "007"]
  | 5 => Gen.pick #["true", "false"]
  | 6 => Gen.pick #["1979-05-27", "07:32:00", "1979-05-27T07:32:00Z"]
  | 7 =>
    let mut s := "[" ++ (← sepGen)
    let n ← Gen.below 4
    for i in [0:n] do
      s := s ++ (← valueGen (depth - 1)) ++ (← sepGen)
      if i + 1 < n || (← Gen.below 2) == 0 then s := s ++ "," ++ (← sepGen)
    return s ++ "]"
  | _ =>
    let mut s := "{" ++ (← Gen.pick #["", " ", "\n "])
    let n ← Gen.below 3
    for i in [0:n] do
      s := s ++ (← keyGen) ++ " = " ++ (← valueGen (depth - 1)) ++ (← Gen.pick #["", " "])
      if i + 1 < n then s := s ++ (← Gen.pick #[", ", ",", ",\n"])
    return s ++ "}"

/-- A document of up to ten lines: pairs, table headers, array tables, comments, blank lines, with
line feeds or carriage returns and line feeds. -/
def docGen : Gen ByteArray := do
  let nl ← Gen.pick #["\n", "\r\n"]
  let mut s := ""
  for _ in [0:(← Gen.below 10) + 1] do
    let line ← match ← Gen.below 8 with
      | 0 => pure ("[" ++ (← Gen.pick #["", " "]) ++ (← keyGen) ++ "]")
      | 1 => pure ("[[" ++ (← Gen.pick #["", " "]) ++ (← keyGen) ++ "]]")
      | 2 => pure "# a [comment] = \"x\""
      | 3 => pure ""
      | _ => pure ((← keyGen) ++ (← Gen.pick #[" = ", "=", " =\t"]) ++ (← valueGen 2) ++
          (← Gen.pick #["", " # c", " "]))
    s := s ++ line ++ nl
  return s.toUTF8

/-- IDEiL's reader of a `lakefile.toml` against Lake's (the module doc). -/
def target : Target :=
  { name := "lakefile-toml"
    doc := "Toml.read?: the table Lake builds, or none where Lake refuses (or a number IDEiL \
      refuses on purpose); parseToml: the default targets of Lake's table"
    gen := do
      match ← Gen.below 8 with
      | 0 => Gen.mutate (← Gen.pick seeds).toUTF8
      | 1 => return (← Gen.pick seeds).toUTF8
      | 2 => Gen.tokens tomlToks 40
      | 3 => Gen.mutate (← docGen)
      | _ => docGen
    check := fun b => do
      let some text := String.fromUTF8? b | return none
      let mine := Ideil.Lang.Toml.read? text
      let defaults := Ideil.Project.DefaultTarget.parseToml text
      match mine, ← lakeRead text with
      | some t, .ok u =>
        let lakes := Ideil.Project.DefaultTarget.parseRoot u
        return expect (same (.table t) (.table u) && defaults == lakes) fun _ =>
          s!"IDEiL read {repr t} ({repr defaults}), Lake {repr u} ({repr lakes})"
      | some t, .error none => return some s!"IDEiL read {repr t}; Lake refuses the text"
      | some _, .error (some why) => return some s!"IDEiL read a text that holds {why}"
      | none, .ok u =>
        return expect (tooDeep text && defaults.isNone) fun _ =>
          s!"IDEiL refused a text Lake reads as {repr u} (default targets {repr defaults})"
      | none, .error _ =>
        return expect defaults.isNone fun _ =>
          s!"parseToml read {repr defaults} from a text that both refuse"
    weight := 2
    reaches := some fun b => (String.fromUTF8? b).any (Ideil.Lang.Toml.read? · |>.isSome)
    minReachPct := 20 }

/-- This module's targets. -/
def targets : List Target := [target]

end LeanTests.Fuzz.LakefileToml
