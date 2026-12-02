/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Languages for each file type

`Lang.ofPath` selects the language of a document from its file name (the lowercase extension, and
some Lake base names). Only `lean` has an engine. `lean` and `markdown` keep the `\alpha`
abbreviations. The module is pure and imports nothing other than core.

## Main definitions

* `Lang`: the languages, with `Lang.all`, `Lang.name`, `Lang.ofName?` and `Lang.ofPath`.
* `Lang.hasEngine`, `Lang.abbrevs`, `Lang.commentPrefix`: what each language supports.
* `Lang.isProjectConfig`: the project files of Lake.
-/

namespace Ideil.Lang

/-- The language of a document, selected from its file name. It sets the lexer and the comment rule.
It also sets if the Lean engine and the `\` abbreviations apply. -/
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

/-- The name of the language that the status bar shows. -/
def name : Lang → String
  | .lean => "Lean 4" | .markdown => "Markdown" | .toml => "TOML" | .json => "JSON"
  | .yaml => "YAML" | .shell => "Shell" | .python => "Python" | .text => "Plain Text"

/-- The language whose shown name is `n`, the inverse of `name`. -/
def ofName? (n : String) : Option Lang := all.find? (·.name == n)

/-- The file name of a path (the last component). -/
private def baseName (p : System.FilePath) : String := p.fileName.getD p.toString

/-- The language of the file at `p`, from the lowercase extension. Some Lake file names
(`lakefile.lean`, `lakefile.toml`, `lake-manifest.json`, `lean-toolchain`) are matched first. An
unknown file is `text`. -/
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

/-- True if the language has a Lean engine (only `lean`). -/
def hasEngine : Lang → Bool
  | .lean => true
  | _ => false

/-- True if `\` starts a Unicode abbreviation in this language (`lean` and `markdown`). -/
def abbrevs : Lang → Bool
  | .lean | .markdown => true
  | _ => false

/-- The line-comment prefix of the language, `none` when it has no line comments. -/
def commentPrefix : Lang → Option String
  | .lean => some "--"
  | .toml | .yaml | .shell | .python => some "#"
  | _ => none

/-- True if `p` is a project file of Lake (`lakefile.lean`, `lakefile.toml`, `lake-manifest.json`,
`lean-toolchain`). When you save one of them, the search path of the engine changes. -/
def isProjectConfig (p : System.FilePath) : Bool :=
  #["lakefile.lean", "lakefile.toml", "lake-manifest.json", "lean-toolchain"].contains (baseName p)

end Lang

end Ideil.Lang
