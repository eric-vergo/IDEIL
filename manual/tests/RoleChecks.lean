/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
import VersoManual
import Manual.Meta
import Ideil.Core.Buffer

/-!
# Checks of the manual's checked roles and excerpts

`scripts/docs-build.sh` elaborates this file with `lake env lean` (in `manual/`, after the manual's
build) and passes only when the elaboration reports exactly one error for each `expect:` line
below, containing its text, and no other error. The `#guard`s check the pure parts
(`Manual.Meta.Checks`), `staleOnRealData` the excerpt's staleness check on a real command; the
document at the end uses each element with a name that does not exist, as a rename would leave it:

expect: `c/ideil_no_such_file.c` is not tracked by git
expect: `Ideil.lean/` is not tracked by git
expect: `c/*.c` is not tracked by git
expect: `manual/../Ideil.lean` is not a path relative to the repository root
expect: `IDEIL_NO_SUCH_VARIABLE` is not an environment variable of the registry
expect: `ideil_no_such_function` is not a function of the purity ledger
expect: Unknown constant `Ideil.Core.NoSuchDeclaration`
expect: Unknown constant `Ideil.Core.NoSuchSignature`
expect: no field or constructor noSuchField (it has lines, cursor, goalCol, hint)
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

-- Git separates literal paths with NUL. Only full directory components count.
#guard Id.run do
  let paths := trackedPaths "a b/c/λ\n*.lean\x00a b/d?\x00"
  return paths.size == 6 && paths.contains "a b/c/" && !paths.contains "a b/d?/" &&
    paths.contains "a b" && paths.contains "a b/c" &&
    paths.contains "a b/c/λ\n*.lean" && paths.contains "a b/d?" &&
    !paths.contains "a" && !paths.contains "*.lean" && !paths.contains ""

-- the registries
#guard envRegistry "## Settings and environment\n| `IDEIL_A` | env | x |\n\
  | `b` | config | x |\n## Pending\n| `IDEIL_C` | env | x |\n" == #["IDEIL_A"]
#guard ledgerFunctions "| `x.c` | code | f, g |\n<!-- ledger:begin -->\n\
  | Path | Kind | Functions |\n|---|---|---|\n| `c/a.c` | code | f, g |\n<!-- ledger:end -->\n" ==
  #[("c/a.c", "f"), ("c/a.c", "g")]
#guard cDefinitionLine "static int f(void);\n// f(\nint f(void) {\n" "f" == some 3
#guard cDefinitionLine "int ff(void) {\n" "f" == none

-- the source check: the command's text is the file's text at the declaration's current range
#guard commandMatches "\n\ndef a := 1\n" "x\ndef a := 1\ny" ⟨2, 0⟩ ⟨2, 10⟩
#guard !commandMatches "\n\ndef a := 2\n" "x\ndef a := 1\ny" ⟨2, 0⟩ ⟨2, 10⟩
#guard commandMatches "\n-- a note\n\ndef a := 1" "-- a note\n\ndef a := 1" ⟨3, 0⟩ ⟨3, 10⟩
#guard !commandMatches "\nx := 0\ndef a := 1" "x := 0\ndef a := 1" ⟨2, 0⟩ ⟨2, 10⟩
#guard !commandMatches "\n\n" "\n\n\n" ⟨2, 0⟩ ⟨2, 0⟩
-- a declaration that grew at its end: the stale command still holds the old text at the old
-- range, but it is not the file's text at the range Lean records now
#guard !commandMatches "\n\nstructure S where\n  a : Nat"
  "structure S where\n  a : Nat\n  b : Nat\n" ⟨1, 0⟩ ⟨3, 9⟩
#guard commandMatches "\n\nstructure S where\n  a : Nat\n  b : Nat"
  "structure S where\n  a : Nat\n  b : Nat\n" ⟨1, 0⟩ ⟨3, 9⟩

-- the signature and the fields elision
#guard (signatureOf (hlOf "/--doc-/\n@[ inline ]\ndef f ( x := 1 ) : Nat := x")).toString ==
  "def f ( x := 1 ) : Nat"
#guard ((keepFields (hlOf "structure S where\n  a : Nat\n  b : Nat\n  c : Nat\nderiving Repr")
  #["b"]).toOption.map (·.toString)) == some "structure S where\n  …\n  b : Nat\n  …\nderiving Repr"
#guard (keepFields (hlOf "structure S where\n  a : Nat\n") #["z"]).toOption.isNone
#guard (withoutDocstring (hlOf "\n\n/--doc-/\ndef f := 1")).toString == "def f := 1"

/-- The excerpt's staleness check on real data: the highlighted command of `Ideil.Core.Buffer` (the
JSON the docs build wrote) is the file's text at the range Lean records now, and the same command
with its last line gone, as a JSON written before the structure grew at its end, is not. Throws
(an unexpected error of this file) when either does not hold. -/
def staleOnRealData : Lean.Meta.MetaM Unit := do
  let root ← repoRoot
  let f := highlightedFile root `Ideil.Core.Buffer
  unless ← f.pathExists do throwError "no highlighted source of Ideil.Core.Buffer"
  let text ← IO.FS.readFile f
  let m ← IO.ofExcept (Lean.Json.parse text >>= SubVerso.Module.Module.fromJson?)
  let some d := m.findDecl? `Ideil.Core.Buffer | throwError "no command defines Ideil.Core.Buffer"
  let some r ← Lean.findDeclarationRanges? `Ideil.Core.Buffer | throwError "no range"
  let src ← IO.FS.readFile (root / moduleSourcePath `Ideil.Core.Buffer)
  let code := d.code.toString
  let cut := "\n".intercalate (code.splitOn "\n").dropLast
  unless commandMatches code src r.range.pos r.range.endPos do
    throwError "the fresh command of Ideil.Core.Buffer does not match its file"
  if commandMatches cut src r.range.pos r.range.endPos then
    throwError "a command without its last line passes as fresh"

#eval staleOnRealData

#doc (Manual) "Broken roles" =>

{file}`tests/fixtures/web-site/It's ü dir/page é.html`

{file}`tests/fixtures/web-site/`

{file}`c/ideil_no_such_file.c`

{file}`Ideil.lean/`

{file}`c/*.c`

{file}`manual/../Ideil.lean`

{env}`IDEIL_NO_SUCH_VARIABLE`

{cfun}`ideil_no_such_function`

{declSource Ideil.Core.NoSuchDeclaration}

{declSig Ideil.Core.NoSuchSignature}

{declSource Ideil.Core.Buffer (fields := "lines noSuchField")}
