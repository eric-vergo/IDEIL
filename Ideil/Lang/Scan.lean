import Ideil.Lang.Lang
import Ideil.Lang.Lex
import Ideil.Lang.MarkdownLex
import Ideil.Lang.TomlLex
import Ideil.Lang.JsonLex
import Ideil.Lang.YamlLex
import Ideil.Lang.ShellLex
import Ideil.Lang.PythonLex

/-!
# Per-language line scanning (round 4 C1)

`scanLine lang st line` dispatches to the language's scanner with its carried state.
`Cache` mirrors `Lex.LexCache` (the start state of every line) for any language.
-/

namespace Ideil.Lang.Scan

inductive LineState where
  | lean (st : Lex.State)
  | markdown (st : MarkdownLex.State)
  | toml (st : TomlLex.State)
  | yaml (st : YamlLex.State)
  | python (st : PythonLex.State)
  | shell | json | text
deriving BEq, DecidableEq, Repr, Inhabited

def initState : Lang → LineState
  | .lean => .lean .normal
  | .markdown => .markdown .text
  | .toml => .toml .normal
  | .yaml => .yaml .normal
  | .python => .python .normal
  | .shell => .shell
  | .json => .json
  | .text => .text

/-- Scan one line of `lang` starting in `st` (a state of another language starts fresh). -/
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

/-- `starts[i]` is the scanner state at the start of line `i`; `starts.size = lines.size + 1`. -/
structure Cache where
  starts : Array LineState := #[.lean .normal]
deriving BEq, Repr, Inhabited

def Cache.build (lang : Lang) (lines : Array String) : Cache := Id.run do
  let mut starts : Array LineState := Array.mkEmpty (lines.size + 1)
  let mut st := initState lang
  starts := starts.push st
  for l in lines do
    st := (scanLine lang st l).2
    starts := starts.push st
  return { starts }

/-- Splice for `k` lines inserted after line `ln` (see `Lex.LexCache.insertLines`). -/
def Cache.insertLines (c : Cache) (ln k : Nat) : Cache := Id.run do
  let p := min (ln + 1) c.starts.size
  let fill := c.starts.getD ln (c.starts.getD 0 default)
  let mut s := c.starts.extract 0 p
  for _ in [0:k] do s := s.push fill
  return { starts := s ++ c.starts.extract p c.starts.size }

/-- Splice for `k` lines deleted starting at line `ln`. -/
def Cache.deleteLines (c : Cache) (ln k : Nat) : Cache :=
  let p := min (ln + 1) c.starts.size
  { starts := c.starts.extract 0 p ++ c.starts.extract (p + k) c.starts.size }

end Ideil.Lang.Scan
