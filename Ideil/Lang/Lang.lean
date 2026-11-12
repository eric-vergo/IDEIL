/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Per-type languages

`Lang.ofPath` picks a document's language from its file name (lowercased extension, a few
Lake basenames). Only `lean` has an engine; `lean` and `markdown` keep the `\alpha`
abbreviations. Pure, no imports beyond core.

## Main definitions

* `Lang`: the languages; `Lang.all`, `Lang.name`, `Lang.ofName?`, `Lang.ofPath`.
* `Lang.hasEngine`, `Lang.abbrevs`, `Lang.commentPrefix`: what each language supports.
* `Lang.isProjectConfig`: Lake's project files.
-/

namespace Ideil.Lang

/-- The language of a document, chosen from its file name; it decides the lexer, the commenting rule
and whether the Lean engine and the `\` abbreviations apply. -/
inductive Lang where
  /-- Lean 4 source. -/
  | lean
  /-- Markdown. -/
  | markdown
  /-- TOML. -/
  | toml
  /-- JSON. -/
  | json
  /-- YAML. -/
  | yaml
  /-- Shell scripts (`sh`, `bash`, `zsh`). -/
  | shell
  /-- Python. -/
  | python
  /-- Plain text: no highlighting. -/
  | text
deriving BEq, DecidableEq, Repr, Inhabited

namespace Lang

/-- Every language, in the order the editor lists them. -/
def all : Array Lang := #[.lean, .markdown, .toml, .json, .yaml, .shell, .python, .text]

/-- The display name of the language (as the status bar shows it). -/
def name : Lang → String
  | .lean => "Lean 4" | .markdown => "Markdown" | .toml => "TOML" | .json => "JSON"
  | .yaml => "YAML" | .shell => "Shell" | .python => "Python" | .text => "Plain Text"

/-- The language with display name `n`, the inverse of `name`. -/
def ofName? (n : String) : Option Lang := all.find? (·.name == n)

/-- The file name of a path (the last component). -/
private def baseName (p : System.FilePath) : String := p.fileName.getD p.toString

/-- The language of the file at `p`: by lowercased extension, with a few Lake file names
(`lakefile.lean`, `lakefile.toml`, `lake-manifest.json`, `lean-toolchain`) matched first; anything
unknown is `text`. -/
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

/-- Whether the language has a Lean engine behind it (only `lean`). -/
def hasEngine : Lang → Bool
  | .lean => true
  | _ => false

/-- Whether `\` starts a Unicode abbreviation in this language (`lean` and `markdown`). -/
def abbrevs : Lang → Bool
  | .lean | .markdown => true
  | _ => false

/-- The line-comment prefix of the language, `none` when it has no line comments. -/
def commentPrefix : Lang → Option String
  | .lean => some "--"
  | .toml | .yaml | .shell | .python => some "#"
  | _ => none

/-- Lake's project files: saving one changes the engine's search path. -/
def isProjectConfig (p : System.FilePath) : Bool :=
  #["lakefile.lean", "lakefile.toml", "lake-manifest.json", "lean-toolchain"].contains (baseName p)

end Lang

end Ideil.Lang
