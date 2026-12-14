/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.DefaultTarget
import Ideil.Project.Setup
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The default targets that IDEiL reads from a lakefile

Run from the stub suite (`ideil-gui-test`, unit `LakefileDefaults.run`), from the top folder of
the checkout (it reads IDEiL's own lakefiles).

1. **`lakefile.toml`** (`toml`): PrimeNumberTheoremAnd's form, `roots`, `globs`, `root`, a
   multi-line array, no `defaultTargets`, an unknown target; and what a pattern matches. As Lake
   reads TOML (`tomlStrings`): IDEiL's own fixtures; literal strings and quoted keys, escapes, a
   `#`, a bracket or `=` inside a string, a multi-line string that holds a table, an array of inline
   tables, a library's sub-table, CRLF line ends, keys that Lake does not read for a kind of target;
   a key given twice, an invalid escape, a name in `«»`, a float, two values on a line: no answer.
   The fuzz target `lakefile-toml` (`LeanTests/Fuzz/LakefileToml.lean`) holds the reader to Lake's
   own on random documents.
2. **The forms of a `lakefile.lean`** (`forms`): a `where` block, a structure instance, no block,
   several attributes, fields after `;`, `Glob.` and `Lake.Glob.` terms.
3. **Text that is not code** (`text`): a `--` or a bracket in a string literal, in an interpolated
   string, in a raw string, in a character literal, in a comment and in a documentation comment
   changes nothing; a default target written in a comment or in a string is none. Three files
   that the line reader read wrongly are among them: an array of `"--flag"` strings before the
   targets, a `"["` before the targets, and a `"["` between two default targets.
4. **Not read** (`unknown`): a comment or a string that does not close, a string after an
   identifier that can be an interpolated one with another end, a structure instance with `with`,
   a package with a `srcDir`: no answer.
5. **Read in part** (`partial`): a default `target`, a default library in a `meta if`, a command
   that runs code, a library with a `srcDir` or with roots that are no literal, the command
   `attribute`: the targets that were read, marked as not all of them.
6. **IDEiL's own lakefiles** (`own`): the root's, the manual's, the proofs', the generator's and
   a fixture's.
7. **What the product says** (`says`): a project whose lakefile has a `"["` between two default
   targets: a module of the second target is built by Build (F7); a module of no default target is
   outside it; with a default `target` in the file, there is no statement about the default target.
-/

namespace LeanTests.LakefileDefaults

open LeanTests.Support (Check withTempDir)
open Ideil.Project Ideil.Project.DefaultTarget

/-- The answer for `text` as patterns and completeness, for a comparison. -/
def read (text : String) : Option (Array Pat × Bool) :=
  (parseLean text).map fun d => (d.pats, d.complete)

/-- The answer for the `lakefile.toml` `text` as patterns and completeness. -/
def readToml (text : String) : Option (Array Pat × Bool) :=
  (parseToml text).map fun d => (d.pats, d.complete)

/-- 1. `lakefile.toml` and the patterns. -/
def toml (check : Check) : IO Unit := do
  let pnt := "name = \"PrimeNumberTheoremAnd\"\ndefaultTargets = [\"PrimeNumberTheoremAnd\"]\n\
    allowNonModules = true\n\n[leanOptions]\nautoImplicit = false\n\n[[require]]\n\
    name = \"mathlib\"\ngit = \"https://example.invalid/mathlib4.git\"\n\n[[lean_lib]]\n\
    name = \"PrimeNumberTheoremAnd\"\n"
  check "lakefile.toml: a library without roots is its own root (PrimeNumberTheoremAnd)"
    (readToml pnt == some (#[.one "PrimeNumberTheoremAnd"], true)) s!"{repr (parseToml pnt)}"
  let multi := "name = \"p\"\ndefaultTargets = [\n  \"A\",\n  \"R\",\n  \"main\"\n]\n\
    [[lean_lib]]\nname = \"A\"\nroots = [\"A\", \"A.Extra\"]\n\
    globs = [\"A.Tactic.*\", \"A.Gen.+\"]\n\
    [[lean_lib]]\nname = \"R\"\nroots = [\"R\", \"R.Extra\"]\n\
    [[lean_exe]]\nname = \"main\"\nroot = \"Main\"\n[[lean_lib]]\nname = \"Other\"\n"
  check "lakefile.toml: a library's globs (.* and .+) and not its roots, a library's roots, an \
      executable's root, a multi-line array"
    (readToml multi == some (#[.sub "A.Tactic" true, .sub "A.Gen" false, .one "R",
      .one "R.Extra", .one "Main"], true)) s!"{repr (parseToml multi)}"
  check "lakefile.toml: no defaultTargets, or an unknown one: not known"
    ((parseToml "name = \"p\"\n[[lean_lib]]\nname = \"A\"\n").isNone &&
     (parseToml "name = \"p\"\ndefaultTargets = [\"B\"]\n[[lean_lib]]\nname = \"A\"\n").isNone) ""
  let lib (more : String) : String :=
    "name = \"p\"\ndefaultTargets = [\"A\", \"B\"]\n[[lean_lib]]\nname = \"A\"\n" ++ more ++
    "[[lean_lib]]\nname = \"B\"\n[[lean_lib]]\nname = \"Other\"\n"
  check "lakefile.toml: a default library with `needs` is read, and the answer is not complete"
    (readToml (lib "needs = [\"Other\"]\n") == some (#[.one "A", .one "B"], false))
    s!"{repr (parseToml (lib "needs = [\"Other\"]\n"))}"
  check "lakefile.toml: a default library with a srcDir is not read; the answer is not complete"
    (readToml (lib "srcDir = \"src\"\n") == some (#[.one "B"], false) &&
     (parseToml "name = \"p\"\ndefaultTargets = [\"A\"]\n[[lean_lib]]\nname = \"A\"\n\
       srcDir = \"src\"\n").isNone) s!"{repr (parseToml (lib "srcDir = \"src\"\n"))}"
  check "lakefile.toml: a package with a srcDir: not known"
    (parseToml ("srcDir = \"src\"\n" ++ lib "")).isNone ""
  check "lakefile.toml: an option of a default library, and a `#` in a string, change nothing"
    (readToml (lib "leanOptions = { x = \"a#b\" } # [\n") == some (#[.one "A", .one "B"], true))
    s!"{repr (parseToml (lib "leanOptions = { x = \"a#b\" } # [\n"))}"
  check "patterns: one, below (without and with the module itself)"
    ((Pat.one "A").matches "A" && !(Pat.one "A").matches "A.B" &&
     (Pat.sub "A" false).matches "A.B.C" && !(Pat.sub "A" false).matches "A" &&
     (Pat.sub "A" true).matches "A" && !(Pat.sub "A" true).matches "AB") ""

/-- 1b. TOML as Lake reads it (`Ideil.Lang.Toml.read?`): IDEiL's own fixtures, and files whose
strings, keys and comments a line reader takes for something else. -/
def tomlStrings (check : Check) : IO Unit := do
  -- IDEiL's own lakefile.toml fixtures, read from the checkout
  let fixture (dir : String) : IO (Option (Array Pat × Bool)) := do
    return readToml (← IO.FS.readFile ("tests" / "fixtures" / dir / "lakefile.toml"))
  check "lakefile.toml: IDEiL's fixtures (lakeproj, beam436, autobp, review)"
    ((← fixture "lakeproj") == some (#[.one "Lakeproj.A", .one "Lakeproj.B", .one "Lakeproj.Bad",
        .one "Lakeproj.ModTarget", .one "Lakeproj.ModForms"], true) &&
     (← fixture "beam436") == some (#[.one "Beam436"], true) &&
     (← fixture "autobp") == some (#[.sub "AutoBpFix" true], true) &&
     (← fixture "review") == some (#[.one "Review"], true)) ""
  let lib := "[[lean_lib]]\nname = \"A\"\n"
  -- literal strings and quoted keys: a line reader kept the quotes of 'A' in the name
  check "lakefile.toml: literal strings and quoted keys are read as Lake reads them"
    (readToml "name = 'p'\n'defaultTargets' = ['A']\n[[lean_lib]]\n\"name\" = 'A'\n" ==
      some (#[.one "A"], true) &&
     readToml "\"defaultTargets\" = [\"A\"]\n[[ lean_lib ]]\nname = \"A\"\n\"roots\" = ['A.B']\n" ==
      some (#[.one "A.B"], true)) ""
  -- escapes are decoded: `.` is a dot, `B` a B
  check "lakefile.toml: escapes in names and modules are decoded"
    (readToml "defaultTargets = [\"A\\u0042\"]\n[[lean_lib]]\nname = \"AB\"\n\
       roots = [\"A\\u002EB\"]\n" == some (#[.one "A.B"], true)) ""
  -- a `#`, a `]`, a `=` inside a string is the string's
  check "lakefile.toml: a #, a bracket and = inside strings change nothing"
    (readToml ("name = \"p # [x] = 1\"\ndefaultTargets = [\"A\"] # [\"B\"]\n\
       moreLinkArgs = [\"]\", \"#[\", '[\"]', \"=\"]\n" ++ lib) == some (#[.one "A"], true)) ""
  -- a multi-line string holds what looks like a table header and a key
  let ml (q : String) : String :=
    s!"description = {q}\ndefaultTargets = [\"Ghost\"]\n[[lean_lib]]\nname = \"Ghost\"\n{q}\n\
      defaultTargets = [\"A\"]\n" ++ lib
  check "lakefile.toml: a multi-line string that holds a table and a key is one string"
    (readToml (ml "\"\"\"") == some (#[.one "A"], true) &&
     readToml (ml "'''") == some (#[.one "A"], true)) ""
  -- the forms of a table: an array of inline tables, a library's sub-table, CRLF line ends
  check "lakefile.toml: an array of inline tables, a library's sub-table, CRLF line ends"
    (readToml "defaultTargets = [\"A\"]\nlean_lib = [{ name = \"A\", roots = [\"A\"] }]\n" ==
      some (#[.one "A"], true) &&
     readToml ("defaultTargets = [\"A\"]\n" ++ lib ++ "[lean_lib.leanOptions]\nx = false\n") ==
      some (#[.one "A"], true) &&
     readToml "defaultTargets = [\r\n  \"A\", # the library\r\n]\r\n[[lean_lib]]\r\n\
       name = \"A\"\r\n" ==
      some (#[.one "A"], true)) ""
  -- what Lake does not read for a kind of target changes no module, and is not all known
  check "lakefile.toml: a library's root and an executable's globs are no patterns (not complete)"
    (readToml ("defaultTargets = [\"A\", \"t\"]\n" ++ lib ++ "root = \"B\"\n[[lean_exe]]\n\
       name = \"t\"\nglobs = [\"X.*\"]\nroot = \"Tool\"\n") ==
      some (#[.one "A", .one "Tool"], false)) ""
  -- what Lake refuses, and what the reader does not read with confidence: no answer
  check "lakefile.toml: a key given twice, an invalid escape, a name in «», a float: not known"
    ((readToml ("defaultTargets = [\"A\"]\n" ++ lib ++ "name = \"B\"\n")).isNone &&
     (readToml ("defaultTargets = [\"A\\q\"]\n" ++ lib)).isNone &&
     (readToml "defaultTargets = [\"«A»\"]\n[[lean_lib]]\nname = \"«A»\"\n").isNone &&
     (readToml ("defaultTargets = [\"A\"]\nversion = 1.5\n" ++ lib)).isNone &&
     (readToml ("defaultTargets = [\"A\"]\n" ++ lib ++ lib)).isNone &&
     (readToml ("defaultTargets = [\"A\"] [\"B\"]\n" ++ lib)).isNone) ""

/-- The root table that the TOML reader gives for `text`, or `none`. -/
def tomlRoot (text : String) : Option (Array (String × Ideil.Lang.Toml.Value)) :=
  Ideil.Lang.Toml.read? text

/-- `s` repeated `n` times. -/
def rep (s : String) (n : Nat) : String := String.join (List.replicate n s)

/-- What the TOML reader reads and refuses at its limits: arrays and inline tables nested as deep as
it reads (64) and one deeper; a bracket inside a string or a comment is no nesting; a key of as many
parts as it reads (64), in a pair, a header and an inline table, and one part more; as many keys as
it reads (10,000, the pairs of inline tables counted) and one more. A library with `globs` builds
its globs and not its `roots`, as Lake builds it. -/
def tomlLimits (check : Check) : IO Unit := do
  let arrays (n : Nat) := "a = " ++ rep "[" n ++ "1" ++ rep "]" n ++ "\n"
  let tables (n : Nat) := "a = " ++ rep "{ b = " n ++ "1" ++ rep " }" n ++ "\n"
  check "TOML limits: 64 nested arrays and 64 nested inline tables are read"
    ((tomlRoot (arrays 64)).isSome && (tomlRoot (tables 64)).isSome)
    s!"{(tomlRoot (arrays 64)).isSome} {(tomlRoot (tables 64)).isSome}"
  check "TOML limits: 65 nested arrays, 65 nested inline tables, 65 nested empty arrays: no answer"
    ((tomlRoot (arrays 65)).isNone && (tomlRoot (tables 65)).isNone &&
      (tomlRoot ("a = " ++ rep "[" 65 ++ rep "]" 65 ++ "\n")).isNone) ""
  check "TOML limits: brackets in a string and a comment are no nesting"
    ((tomlRoot ("a = [\"" ++ rep "[{" 100 ++ "\"] # " ++ rep "[" 100 ++ "\n")).isSome) ""
  let key (n : Nat) := ".".intercalate ((List.range n).map fun i => s!"k{i}")
  check "TOML limits: a key of 64 parts is read in a pair, a header and an inline table"
    ((tomlRoot (key 64 ++ " = 1\n")).isSome && (tomlRoot ("[" ++ key 64 ++ "]\n")).isSome &&
      (tomlRoot ("a = { " ++ key 64 ++ " = 1 }\n")).isSome) ""
  check "TOML limits: a key of 65 parts is no answer in a pair, a header and an inline table"
    ((tomlRoot (key 65 ++ " = 1\n")).isNone && (tomlRoot ("[" ++ key 65 ++ "]\n")).isNone &&
      (tomlRoot ("a = { " ++ key 65 ++ " = 1 }\n")).isNone) ""
  let pairs (n : Nat) := String.join ((List.range n).map fun i => s!"k{i} = 1\n")
  check "TOML limits: 10,000 keys are read; 10,001 are no answer"
    ((tomlRoot (pairs 10000)).isSome && (tomlRoot (pairs 10001)).isNone &&
      (tomlRoot (pairs 9999 ++ "t = { x = 1 }\n")).isNone) ""
  check "lakefile.toml: a library with globs builds its globs, not its roots (complete)"
    (readToml "name = 'p'\ndefaultTargets = ['L']\n[[lean_lib]]\nname = 'L'\nroots = ['A']\n\
      globs = ['B.+']\n" == some (#[.sub "B" false], true))
    s!"{repr (parseToml "name = 'p'\ndefaultTargets = ['L']\n[[lean_lib]]\nname = 'L'\n\
      roots = ['A']\nglobs = ['B.+']\n")}"

/-- The package name of a `lakefile.toml` as Lake reads it (`parsePackageName`): a literal string, a
quoted key, `=` and an escape in the string, a key that starts with `name`, a multi-line string
that holds a `name` line; a key given twice: none. The start of a file longer than the probe
(`lakefileProbeBytes`) gives the name; a start that ends in a string that does not close, none. -/
def packageName (check : Check) : IO Unit := do
  let name (t : String) := parsePackageName "lakefile.toml" t
  check "package name: a literal string, a quoted key, `=` and an escape in the string"
    (name "name = 'lit'\n" == some "lit" && name "\"name\" = \"quoted\"\n" == some "quoted" &&
      name "name = \"a=b\"\n" == some "a=b" && name "name = \"p\\u0041\"\n" == some "pA")
    s!"{name "name = 'lit'\n"} {name "\"name\" = \"quoted\"\n"}"
  check "package name: a key that starts with `name`, a multi-line string with a `name` line"
    (name "nameless = 1\nname = \"p\"\n" == some "p" &&
      name "doc = \"\"\"\nname = \"ghost\"\n\"\"\"\nname = \"real\"\n" == some "real") ""
  check "package name: a key given twice, no name, a name that is no string: none"
    ((name "name = \"p\"\nname = \"q\"\n").isNone && (name "version = \"1\"\n").isNone &&
      (name "name = 1\n").isNone) ""
  -- a start of exactly the probe's size, cut inside a string: `head`, then `z = "uuu…`
  let probeCut (head : String) : String :=
    let pad := String.join ((List.range ((lakefileProbeBytes - head.utf8ByteSize) / 16)).map
      fun i => s!"x{i} = \"v\"\n")
    let start := head ++ pad
    start ++ "z = \"" ++ String.ofList (List.replicate (lakefileProbeBytes - start.utf8ByteSize - 5)
      'u')
  let cut := probeCut "name = \"big\"\n[[lean_lib]]\nname = \"A\"\n"
  check "package name: the start of a file longer than the probe, cut in a string, gives its name"
    (cut.utf8ByteSize == lakefileProbeBytes && (Ideil.Lang.Toml.read? cut).isNone &&
      name cut == some "big") s!"{name cut} {cut.utf8ByteSize}"
  let open_ := probeCut "name = \"big\"\ndoc = \"\"\"\n"
  check "package name: a start whose lines end in a string that does not close: none"
    (open_.utf8ByteSize == lakefileProbeBytes && (name open_).isNone) s!"{name open_}"
  check "package name: a lakefile.lean's package line"
    (parsePackageName "lakefile.lean" "import Lake\nopen Lake DSL\npackage «my-pkg» where\n" ==
      some "my-pkg") ""

/-- The lines as one text. -/
def lines (ls : List String) : String := "\n".intercalate ls ++ "\n"

/-- 2. The forms of a `lakefile.lean`. -/
def forms (check : Check) : IO Unit := do
  let lf := lines ["import Lake", "open Lake DSL", "", "package «p» where", "  leanOptions := #[]",
    "", "require mathlib from git \"x\"", "", "@[default_target]", "lean_lib «P» where",
    "  -- the roots", "  roots := #[`P, `P.Main]",
    "  globs := #[.submodules `P.Gen, .andSubmodules `P.T]", "", "lean_lib Q where",
    "  roots := #[`Q]", "", "@[default_target] lean_exe tool where", "  root := `Tool.Main"]
  check "lakefile.lean: @[default_target] libraries and executables, roots, globs, root"
    (read lf == some (#[.one "P", .one "P.Main", .sub "P.Gen" false, .sub "P.T" true,
      .one "Tool.Main"], true)) s!"{repr (parseLean lf)}"
  check "lakefile.lean: a library without a where block is its own root; none marked: none"
    (read "package p\n@[default_target]\nlean_lib Foo\n" == some (#[.one "Foo"], true) &&
     (parseLean "package p\nlean_lib Foo\n").isNone) ""
  let brace := lines ["package p", "@[default_target]", "lean_lib A {", "  roots := #[`A, `A.B],",
    "  globs := #[Glob.one `A, (Lake.Glob.submodules `A.C)]", "}",
    "@[default_target] lean_exe t { root := `T }", "@[default_target]", "lean_lib E {}"]
  check "lakefile.lean: a structure instance, Glob. and Lake.Glob. terms, parentheses"
    (read brace == some (#[.one "A", .one "A.B", .one "A", .sub "A.C" false, .one "T",
      .one "E"], true)) s!"{repr (parseLean brace)}"
  let attrs := lines ["package p", "@[test_driver]", "@[default_target]", "lean_lib A",
    "@[default_target, test_driver]", "lean_lib B where", "  roots := #[`B]; globs := #[`B.+x]",
    "@[defaultTarget] lean_exe c where root := `C"]
  check "lakefile.lean: several attributes, the old attribute name, one line; a glob that is \
      no literal makes its target not read"
    (read attrs == some (#[.one "A", .one "C"], false)) s!"{repr (parseLean attrs)}"
  let semi := lines ["package p", "@[default_target]", "lean_lib B where",
    "  roots := #[`B]; globs := #[`B.X]", "  moreLeanArgs :=", "    #[\"-DautoImplicit=false\"]",
    "  root := `Last", "lean_lib C"]
  check "lakefile.lean: fields after `;`, a value on the next line, the block's end"
    (read semi == some (#[.one "B", .one "B.X", .one "Last"], true)) s!"{repr (parseLean semi)}"

/-- A lakefile with `noise` before its two default targets and `between` between them. -/
def twoTargets (noise between : String) : String :=
  lines ["import Lake", "open Lake DSL", "package demo", noise, "@[default_target]",
    "lean_lib First", between, "@[default_target]", "lean_lib Second where",
    "  globs := #[.andSubmodules `Second]"]

/-- 3. Text that is not code. -/
def text (check : Check) : IO Unit := do
  let both : Option (Array Pat × Bool) := some (#[.one "First", .sub "Second" true], true)
  let flags := lines ["import Lake", "open Lake DSL", "package demo where",
    "  moreLinkArgs := #[\"--flag\", \"-lfoo\"]", "@[default_target]", "lean_lib Demo where",
    "  roots := #[`Demo]", "@[default_target]", "lean_exe demo where", "  root := `Main"]
  check "text: an array of \"--flag\" strings before the targets"
    (read flags == some (#[.one "Demo", .one "Main"], true)) s!"{repr (parseLean flags)}"
  let opening := lines ["import Lake", "open Lake DSL", "package demo",
    "def opening : String := \"[\"", "@[default_target]", "lean_lib Demo where",
    "  roots := #[`Demo]"]
  check "text: a \"[\" before the targets"
    (read opening == some (#[.one "Demo"], true)) s!"{repr (parseLean opening)}"
  let cut := "/-- Splits at the first `[` of a line. -/\n" ++
    "def cut (s : String) : String := (s.splitOn \"[\").headD \"\""
  check "text: a bracket in a string between two default targets: both are read"
    (read (twoTargets "" cut) == both) s!"{repr (parseLean (twoTargets "" cut))}"
  let cases : Array (String × String) := #[
    ("a line comment with brackets and a quote", "-- [ ( { \" ⟨"),
    ("a nested block comment", "/- [ /- ( -/ \" -- -/"),
    ("a documentation comment with a target in it",
      "/-- @[default_target]\nlean_lib Ghost -/\ndef d := 1"),
    ("a module documentation comment", "/-! # [ -/"),
    ("a string with an escaped quote", "def s := \"\\\"[ -- \\\\\""),
    ("a string with a target in it", "def s := \"\n@[default_target]\nlean_lib Ghost\n\""),
    ("an interpolated string with a string in its hole",
      "def s (x : Nat) := s!\"[{x}] -- {\"]\".length} \\{ (\""),
    ("an interpolated string in a hole of another",
      "def s (x : Nat) := s!\"a{s!\"[{x + \"(\".length}\"}--\""),
    ("a raw string", "def s := r\"[ \\\""),
    ("a raw string with hashes", "def s := r##\"[ \" \"# -- \"##"),
    ("character literals", "def c := ['[', '\"', '\\'', '\\\\', '\\n', '\\x5b', '\\u{5b}']"),
    ("a name with a bracket", "def «a [ b» := 1"),
    ("an error message with a hole", "def e : IO Unit := throw (IO.userError s!\"no {1}\")"),
    ("a message after an identifier whose two readings end at one place",
      "def e (x : Nat) : IO Unit := throwError \"bad [ {x} --\"")]
  for (what, noise) in cases do
    check s!"text: {what}, before the targets" (read (twoTargets noise "") == both)
      s!"{repr (parseLean (twoTargets noise ""))}"
    check s!"text: {what}, between the targets" (read (twoTargets "" noise) == both)
      s!"{repr (parseLean (twoTargets "" noise))}"

/-- 4. Files that are not read. -/
def unknown (check : Check) : IO Unit := do
  let cases : Array (String × String) := #[
    ("a block comment that does not close", "/- [ /- -/"),
    ("a string that does not close", "def s := \"abc"),
    ("a name that does not close", "def «a := 1"),
    ("a quote that starts no character literal", "def c := 'ab'"),
    ("a bracket that another one closes", "def x := (1]"),
    ("a bracket that stays open", "def x := #[1"),
    ("a string after an identifier that can end at another place",
      "def e (x : Nat) : IO Unit := throwError \"bad {f \"]\"}\""),
    ("such a string whose other reading has matching brackets",
      "def e (x : Nat) : IO Unit := throwError \"bad {f \"x\"}\""),
    ("such a string after a closing parenthesis",
      "def e (x : Nat) : IO Unit := (throwError) \"bad {f \"x\"}\""),
    ("such a string after a closing bracket",
      "def e (x : Array (String → Nat)) : Nat := x[0] \"bad {f \"x\"}\""),
    ("a string with an open brace after a name with `!` that is not s!, m! or f!",
      "def f : String := panic!\"{\"\n@[default_target] lean_lib Hidden\ndef g := \"}\""),
    ("the same after assert!",
      "def f (n : Nat) : Nat := assert!\"{\" != \"\"; n\n@[default_target] lean_lib Hidden\n\
        def g := \"}\"")]
  for (what, noise) in cases do
    check s!"not read: {what}" (parseLean (twoTargets noise "")).isNone
      s!"{repr (parseLean (twoTargets noise ""))}"
  let withForm := "package p\n@[default_target]\nlean_lib A { base with roots := #[`B] }\n"
  check "not read: a structure instance with `with`" (parseLean withForm).isNone
    s!"{repr (parseLean withForm)}"
  let src := "package p where\n  srcDir := \"src\"\n@[default_target]\nlean_lib A\n"
  check "not read: a package with a srcDir" (parseLean src).isNone s!"{repr (parseLean src)}"
  let odd := "package p\n@[default_target]\nlean_lib A where\n  roots := #[`A]\n«x» y\n"
  check "not read: a line at the fields' column that is no field and no command"
    (parseLean odd).isNone s!"{repr (parseLean odd)}"

/-- 5. Files that are read in part. -/
def partial_ (check : Check) : IO Unit := do
  let a : Option (Array Pat × Bool) := some (#[.one "A"], false)
  let base := "package p\n@[default_target]\nlean_lib A\n"
  let cases : Array (String × String) := #[
    ("a default target of another kind",
      "@[default_target]\ntarget art pkg : System.FilePath := do\n  return .nil\n"),
    ("a default library in a meta if",
      "meta if true then\n  @[default_target]\n  lean_lib B\n"),
    ("a default library after `then` at the start of a line",
      "meta if true then\n@[default_target]\nlean_lib B\n"),
    ("default libraries after the `then do` of a meta if",
      "meta if true then do\n  lean_lib X\n@[default_target]\nlean_lib B\n"),
    ("a command that runs code", "#eval IO.println \"x\"\n"),
    ("a command that defines syntax", "macro \"more\" : command => `(lean_lib M)\n"),
    ("a default library with a srcDir",
      "@[default_target]\nlean_lib B where\n  srcDir := \"src\"\n"),
    ("a default library whose roots are no literal",
      "def rs : Array Lean.Name := #[`B]\n@[default_target]\nlean_lib B where\n  roots := rs\n"),
    ("the command attribute", "lean_lib B\nattribute [default_target] B\n"),
    ("the attribute with `local`", "@[local default_target]\nlean_lib B\n"),
    ("a default library with a field in guillemets that is no literal",
      "@[default_target]\nlean_lib B where\n  «roots» := rs\n"),
    ("a package that makes each build depend on other targets",
      "package q where\n  extraDepTargets := #[`X]\n")]
  for (what, more) in cases do
    check s!"read in part: {what}" (read (base ++ more) == a) s!"{repr (parseLean (base ++ more))}"
  let needs := lines ["package p", "lean_lib Other", "@[default_target]", "lean_lib B where",
    "  needs := #[Other]"]
  check "read in part: a default library with `needs` is read, and the answer is not complete"
    (read needs == some (#[.one "B"], false)) s!"{repr (parseLean needs)}"
  let facets := "package p\n@[default_target]\nlean_lib B where\n  defaultFacets := #[`x]\n"
  check "read in part: a default library with a field that is not a plain one"
    (read facets == some (#[.one "B"], false)) s!"{repr (parseLean facets)}"
  let guil := lines ["package p", "@[default_target]", "lean_lib A", "@[«default_target»]",
    "lean_lib B where", "  «roots» := #[`B.X]", "@[Lake.DSL.default_target]", "lean_lib C", "@[",
    " default_target", " ] lean_lib D"]
  check "forms: the attribute and a field in guillemets, the attribute's namespace, over lines"
    (read guil == some (#[.one "A", .one "B.X", .one "C", .one "D"], true))
    s!"{repr (parseLean guil)}"
  check "read in part: only targets that are not read give no answer"
    (parseLean "package p\n@[default_target]\ntarget t pkg : Unit := pure (pure ())\n").isNone ""

/-- 6. IDEiL's own lakefiles. -/
def own (check : Check) : IO Unit := do
  let rd (f : String) : IO (Option (Array Pat × Bool)) := do
    return read (← try Ideil.Rt.IO.readFile f catch _ => pure "")
  let root ← rd "lakefile.lean"
  check "own: IDEiL's lakefile (the library, the editor, the engine; its other default targets \
      are of another kind)"
    (root == some (#[.one "Ideil", .one "Main", .one "EngineProductMain"], false))
    s!"{repr root}"
  let manual ← rd "manual/lakefile.lean"
  check "own: the manual's lakefile" (manual == some (#[.one "Main"], true)) s!"{repr manual}"
  let proofs ← rd "proofs/lakefile.lean"
  check "own: the proofs' lakefile (an empty roots array and a glob)"
    (proofs == some (#[.sub "IdeilProofs" false], true)) s!"{repr proofs}"
  let generator ← rd "generator/lakefile.lean"
  check "own: the generator's lakefile (its one default target is of another kind)"
    generator.isNone s!"{repr generator}"
  let old ← rd "tests/fixtures/oldtc48/lakefile.lean"
  check "own: a fixture's lakefile" (old == some (#[.one "Oldtc48"], true)) s!"{repr old}"

/-- 7. What the product says about a module that is not built. -/
def says (check : Check) : IO Unit := withTempDir fun tmp => do
  let root := (← IO.FS.realPath tmp) / "proj"
  IO.FS.createDirAll (root / "Second")
  let cut := "/-- Splits at the first `[` of a line. -/\n" ++
    "def cut (s : String) : String := (s.splitOn \"[\").headD \"\""
  IO.FS.writeFile (root / "First.lean") "def first := 1\n"
  IO.FS.writeFile (root / "Second.lean") "import Second.X\n"
  IO.FS.writeFile (root / "Second" / "X.lean") "def x := 1\n"
  IO.FS.writeFile (root / "Other.lean") "def o := 1\n"
  let ws : Workspace :=
    { root, lakefile := root / "lakefile.lean", name := "demo", toolchain? := none }
  let say (m : String) : IO String := do return notBuiltMessage (some m) (← inDefault? ws m)
  IO.FS.writeFile ws.lakefile (twoTargets "" cut)
  let x ← say "Second.X"
  check "says: a module of the second default target, after a bracket in a string: Build (F7)"
    (x == "imports not built: Second.X; run build (F7)") x
  let o ← say "Other"
  check "says: a module of no default target, all targets read: outside the default target"
    (o == "imports not built: Other is outside the default target; run lake build Other") o
  IO.FS.writeFile ws.lakefile (twoTargets "" cut ++
    "@[default_target]\ntarget art pkg : System.FilePath := do\n  return .nil\n")
  let x ← say "Second.X"
  let o ← say "Other"
  check "says: with a default target of another kind: Build (F7) for what was read, and no \
      statement about the default target for the rest"
    (x == "imports not built: Second.X; run build (F7)" &&
     o == "imports not built: Other; run lake build Other") s!"{x} / {o}"
  IO.FS.writeFile ws.lakefile (twoTargets "/- [" "")
  let x ← say "Second.X"
  check "says: a lakefile that is not read: the explicit command, no statement"
    (x == "imports not built: Second.X; run lake build Second.X") x
  -- a lakefile.toml with literal strings: a line reader took the library to be `'Second'`, so it
  -- said that Second.X was outside the default target
  let wsToml : Workspace := { ws with lakefile := root / "lakefile.toml" }
  IO.FS.writeFile wsToml.lakefile
    "name = 'demo'\ndefaultTargets = ['Second']\n[[lean_lib]]\nname = 'Second' # [x]\n"
  let sayToml (m : String) : IO String := do
    return notBuiltMessage (some m) (← inDefault? wsToml m)
  let x ← sayToml "Second.X"
  let o ← sayToml "Other"
  check "says: a lakefile.toml with literal strings: its default library's module is built by \
      Build (F7), another module is outside the default target"
    (x == "imports not built: Second.X; run build (F7)" &&
     o == "imports not built: Other is outside the default target; run lake build Other")
    s!"{x} / {o}"

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  toml check
  tomlStrings check
  tomlLimits check
  packageName check
  forms check
  text check
  unknown check
  partial_ check
  own check
  says check

end LeanTests.LakefileDefaults
