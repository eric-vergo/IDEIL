/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.Core.Buffer

/-!
# Checks of the manual's checked roles and excerpts

`scripts/docs-build.sh` elaborates this file with `lake env lean` (in `manual/`, after the manual's
build) and passes only when the elaboration reports exactly one error for each `expect:` line
below, containing its text, and no other error. The `#guard`s check the pure parts
(`Manual.Meta.Checks`); the document at the end uses each element with a name that does not exist,
as a rename would leave it:

expect: `c/ideil_no_such_file.c` is not tracked by git
expect: `IDEIL_NO_SUCH_VARIABLE` is not an environment variable of the registry
expect: `ideil_no_such_function` is not a function of the purity ledger
expect: Unknown constant `Ideil.Core.NoSuchDeclaration`
expect: Unknown constant `Ideil.Core.NoSuchSignature`
expect: no field or constructor noSuchField (it has lines, cursor, goalCol)
-/

open Verso.Genre Manual
open IdeilManual SubVerso.Highlighting

/-- Highlighted code made of `s`'s words as tokens (a doc comment when it opens one) and its
spaces and line breaks as text. -/
def hlOf (s : String) : Highlighted := Id.run do
  let mut out : Array Highlighted := #[]
  let mut word := ""
  for c in s.toList do
    if c == ' ' || c == '\n' then
      unless word.isEmpty do out := out.push (tok word); word := ""
      out := out.push (.text (String.singleton c))
    else word := word.push c
  unless word.isEmpty do out := out.push (tok word)
  return .seq out
where
  /-- One word as a token. -/
  tok (w : String) : Highlighted :=
    .token ⟨if w.startsWith "/--" then .docComment else .unknown, w⟩

-- the registries
#guard envRegistry "## Settings and environment\n| `IDEIL_A` | env | x |\n\
  | `b` | config | x |\n## Pending\n| `IDEIL_C` | env | x |\n" == #["IDEIL_A"]
#guard ledgerFunctions "| `x.c` | code | f, g |\n<!-- ledger:begin -->\n\
  | Path | Kind | Functions |\n|---|---|---|\n| `c/a.c` | code | f, g |\n<!-- ledger:end -->\n" ==
  #[("c/a.c", "f"), ("c/a.c", "g")]
#guard cDefinitionLine "static int f(void);\n// f(\nint f(void) {\n" "f" == some 3
#guard cDefinitionLine "int ff(void) {\n" "f" == none

-- the source check: the command's text must hold the file's text at the declaration's range
#guard matchesSource "\n\ndef a := 1\n" "x\ndef a := 1\ny" ⟨2, 0⟩ ⟨2, 10⟩
#guard !matchesSource "\n\ndef a := 2\n" "x\ndef a := 1\ny" ⟨2, 0⟩ ⟨2, 10⟩

-- the signature and the fields elision
#guard (signatureOf (hlOf "/--doc-/\n@[ inline ]\ndef f ( x := 1 ) : Nat := x")).toString ==
  "def f ( x := 1 ) : Nat"
#guard ((keepFields (hlOf "structure S where\n  a : Nat\n  b : Nat\n  c : Nat\nderiving Repr")
  #["b"]).toOption.map (·.toString)) == some "structure S where\n  …\n  b : Nat\n  …\nderiving Repr"
#guard (keepFields (hlOf "structure S where\n  a : Nat\n") #["z"]).toOption.isNone
#guard (withoutDocstring (hlOf "\n\n/--doc-/\ndef f := 1")).toString == "def f := 1"

#doc (Manual) "Broken roles" =>

{file}`c/ideil_no_such_file.c`

{env}`IDEIL_NO_SUCH_VARIABLE`

{cfun}`ideil_no_such_function`

{declSource Ideil.Core.NoSuchDeclaration}

{declSig Ideil.Core.NoSuchSignature}

{declSource Ideil.Core.Buffer (fields := "lines noSuchField")}
