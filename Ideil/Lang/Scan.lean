/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Lang.Lang
import Ideil.Lang.Lex
import Ideil.Lang.MarkdownLex
import Ideil.Lang.TomlLex
import Ideil.Lang.JsonLex
import Ideil.Lang.YamlLex
import Ideil.Lang.ShellLex
import Ideil.Lang.PythonLex
import Ideil.Lang.Chars

/-!
# Line scanners for each language

`scanLine lang st line` sends the line to the scanner of the language, with its carried state.
`Cache` is the same as `Lex.LexCache` (the start state of each line), for all languages.
-/

namespace Ideil.Lang.Scan

/-- The scanner state that is carried from one line to the next. There is one case for each
language, and each case holds the lexer state of that language (nothing for the languages without
state). -/
inductive LineState where
  /-- Lean: the lexer state (inside a block comment, a string, ...). -/
  | lean (st : Lex.State)
  /-- Markdown: the Markdown lexer state (inside a fence, ...). -/
  | markdown (st : MarkdownLex.State)
  /-- TOML: the TOML lexer state. -/
  | toml (st : TomlLex.State)
  /-- YAML: the YAML lexer state. -/
  | yaml (st : YamlLex.State)
  /-- Python: the Python lexer state. -/
  | python (st : PythonLex.State)
  /-- Shell: no state is carried between lines. -/
  | shell
  /-- JSON: no state is carried between lines. -/
  | json
  /-- Plain text: no state. -/
  | text
deriving BEq, DecidableEq, Repr, Inhabited

/-- The state in which a document of the language starts, at line 0. -/
def initState : Lang → LineState
  | .lean => .lean .normal
  | .markdown => .markdown .text
  | .toml => .toml .normal
  | .yaml => .yaml .normal
  | .python => .python .normal
  | .shell => .shell
  | .json => .json
  | .text => .text

/-- Scans one line of `lang` that starts in `st`. A state of a different language starts again from
the start state. -/
def scanLine (lang : Lang) (st : LineState) (line : String) : Array Lex.Span × LineState :=
  match lang, st with
  | .lean, .lean s => let (sp, s) := Lex.scanLine s line; (sp, .lean s)
  | .lean, _ => let (sp, s) := Lex.scanLine .normal line; (sp, .lean s)
  | .markdown, .markdown s => let (sp, s) := MarkdownLex.scanLine s line; (sp, .markdown s)
  | .markdown, _ => let (sp, s) := MarkdownLex.scanLine .text line; (sp, .markdown s)
  | .toml, .toml s => let (sp, s) := TomlLex.scanLine s line; (sp, .toml s)
  | .toml, _ => let (sp, s) := TomlLex.scanLine .normal line; (sp, .toml s)
  | .yaml, .yaml s => let (sp, s) := YamlLex.scanLine s line; (sp, .yaml s)
  | .yaml, _ => let (sp, s) := YamlLex.scanLine .normal line; (sp, .yaml s)
  | .python, .python s => let (sp, s) := PythonLex.scanLine s line; (sp, .python s)
  | .python, _ => let (sp, s) := PythonLex.scanLine .normal line; (sp, .python s)
  | .shell, _ => ((ShellLex.scanLine .normal line).1, .shell)
  | .json, _ => ((JsonLex.scanLine .normal line).1, .json)
  | .text, _ => (#[], .text)

/-- The Lean lexer state: a Lean line's, or the inner state of a fenced `lean` block. -/
def LineState.leanState? : LineState → Option Lex.State
  | .lean st => some st
  | .markdown (.fence _ _ _ (some st)) => some st
  | _ => none

/-- `starts[i]` is the scanner state at the start of line `i`, and `starts.size = lines.size + 1`.
-/
structure Cache where
  /-- The start state of every line, plus the state after the last line. -/
  starts : Array LineState := #[.lean .normal]
deriving BEq, Repr, Inhabited

/-- The cache of `lines`, scanned from the start. -/
def Cache.build (lang : Lang) (lines : Array String) : Cache := Id.run do
  let mut starts : Array LineState := Array.mkEmpty (lines.size + 1)
  let mut st := initState lang
  starts := starts.push st
  for l in lines do
    st := (scanLine lang st l).2
    starts := starts.push st
  return { starts }

/-- Splice for `k` lines inserted after line `ln` (see `Lex.LexCache.insertLines`). -/
def Cache.insertLines (c : Cache) (ln k : Nat) : Cache :=
  { starts := Chars.insertAfter c.starts ln k (c.starts.getD ln (c.starts.getD 0 default)) }

/-- The splice for `k` lines deleted from line `ln`. -/
def Cache.deleteLines (c : Cache) (ln k : Nat) : Cache :=
  { starts := Chars.deleteAt c.starts ln k }

end Ideil.Lang.Scan
