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
   multi-line array, no `defaultTargets`, an unknown target; and what a pattern matches.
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

/-- 1. `lakefile.toml` and the patterns. -/
def toml (check : Check) : IO Unit := do
  let pnt := "name = \"PrimeNumberTheoremAnd\"\ndefaultTargets = [\"PrimeNumberTheoremAnd\"]\n\
    allowNonModules = true\n\n[leanOptions]\nautoImplicit = false\n\n[[require]]\n\
    name = \"mathlib\"\ngit = \"https://example.invalid/mathlib4.git\"\n\n[[lean_lib]]\n\
    name = \"PrimeNumberTheoremAnd\"\n"
  check "lakefile.toml: a library without roots is its own root (PrimeNumberTheoremAnd)"
    (parseToml pnt == some #[.one "PrimeNumberTheoremAnd"]) s!"{repr (parseToml pnt)}"
  let multi := "name = \"p\"\ndefaultTargets = [\n  \"A\",\n  \"main\"\n]\n[[lean_lib]]\n\
    name = \"A\"\nroots = [\"A\", \"A.Extra\"]\nglobs = [\"A.Tactic.*\", \"A.Gen.+\"]\n\
    [[lean_exe]]\nname = \"main\"\nroot = \"Main\"\n[[lean_lib]]\nname = \"Other\"\n"
  check "lakefile.toml: roots, globs (.* and .+), an executable's root, a multi-line array"
    (parseToml multi == some #[.one "A", .one "A.Extra", .sub "A.Tactic" true,
      .sub "A.Gen" false, .one "Main"]) s!"{repr (parseToml multi)}"
  check "lakefile.toml: no defaultTargets, or an unknown one: not known"
    ((parseToml "name = \"p\"\n[[lean_lib]]\nname = \"A\"\n").isNone &&
     (parseToml "name = \"p\"\ndefaultTargets = [\"B\"]\n[[lean_lib]]\nname = \"A\"\n").isNone) ""
  check "patterns: one, below (without and with the module itself)"
    ((Pat.one "A").matches "A" && !(Pat.one "A").matches "A.B" &&
     (Pat.sub "A" false).matches "A.B.C" && !(Pat.sub "A" false).matches "A" &&
     (Pat.sub "A" true).matches "A" && !(Pat.sub "A" true).matches "AB") ""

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
      "def e (x : Nat) : IO Unit := throwError \"bad {f \"]\"}\"")]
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
    ("the command attribute", "lean_lib B\nattribute [default_target] B\n")]
  for (what, more) in cases do
    check s!"read in part: {what}" (read (base ++ more) == a) s!"{repr (parseLean (base ++ more))}"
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

/-- Every check of the module. -/
def run (check : Check) : IO Unit := do
  toml check
  forms check
  text check
  unknown check
  partial_ check
  own check
  says check

end LeanTests.LakefileDefaults
