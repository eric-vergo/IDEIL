/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Per-type languages (round 4 C1)

`Lang.ofPath` picks a document's language from its file name (lowercased extension, a few
Lake basenames). Only `lean` has an engine; `lean` and `markdown` keep the `\alpha`
abbreviations. Pure, no imports beyond core.
-/

namespace Ideil.Lang

inductive Lang where
  | lean | markdown | toml | json | yaml | shell | python | text
deriving BEq, DecidableEq, Repr, Inhabited

namespace Lang

def all : Array Lang := #[.lean, .markdown, .toml, .json, .yaml, .shell, .python, .text]

def name : Lang → String
  | .lean => "Lean 4" | .markdown => "Markdown" | .toml => "TOML" | .json => "JSON"
  | .yaml => "YAML" | .shell => "Shell" | .python => "Python" | .text => "Plain Text"

def ofName? (n : String) : Option Lang := all.find? (·.name == n)

/-- The file name of a path (the last component). -/
private def baseName (p : System.FilePath) : String := p.fileName.getD p.toString

def ofPath (p : System.FilePath) : Lang :=
  let b := (baseName p).toLower
  if b == "lakefile.lean" then .lean
  else if b == "lakefile.toml" then .toml
  else if b == "lake-manifest.json" then .json
  else if b == "lean-toolchain" then .text
  else match (System.FilePath.mk b).extension with
    | some "lean" => .lean
    | some "md" | some "markdown" => .markdown
    | some "toml" => .toml
    | some "json" => .json
    | some "yml" | some "yaml" => .yaml
    | some "sh" | some "bash" | some "zsh" => .shell
    | some "py" => .python
    | _ => .text

def hasEngine : Lang → Bool
  | .lean => true
  | _ => false

def abbrevs : Lang → Bool
  | .lean | .markdown => true
  | _ => false

def commentPrefix : Lang → Option String
  | .lean => some "--"
  | .toml | .yaml | .shell | .python => some "#"
  | _ => none

/-- Lake's project files: saving one changes the engine's search path. -/
def isProjectConfig (p : System.FilePath) : Bool :=
  #["lakefile.lean", "lakefile.toml", "lake-manifest.json", "lean-toolchain"].contains (baseName p)

end Lang

end Ideil.Lang
