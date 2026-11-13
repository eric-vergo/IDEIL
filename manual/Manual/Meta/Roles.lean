/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
module
public import VersoManual
public meta import VersoManual
public import Manual.Meta.Checks
public meta import Manual.Meta.Checks

/-!
# Checked names of files, variables and C functions

Three roles for names in the manual's prose that are not Lean declarations, each checked against
the repository when the page is built, so that a renamed file, variable or C function fails the
docs build instead of leaving a stale name on the page:

* `{file}` with a path in backticks: a path tracked by git (a file, or a directory with tracked
  files), relative to the repository root. A Lean, C or Objective-C file is linked into IDEiL's
  own source the way the API reference's locations are (`ideil:source/<path>:1:1`, opened
  read-only by IDEiL's web tabs; the plain text in an ordinary browser).
* `{env}` with an `IDEIL_*` variable in backticks: a variable of the registry, the rows of kind
  `env` in the section "Settings and environment" of `docs/FEATURES.md` (the rows the feature gate
  and the User Guide's Environment Variables chapter already check). Linked to that chapter.
* `{cfun}` with a C function's name in backticks: a function named in the purity ledger
  (`docs/PURITY.md`, the last cell of a row, which `scripts/purity-check.sh` keeps equal to the
  file's definitions), linked to the line of its definition in that file.

## Implementation notes

The checks read the repository at elaboration time: `repoRoot` finds it from the working
directory (`manual/` under `scripts/docs-build.sh`, the repository root in an editor). `{file}`
asks `git ls-files` with a literal pathspec, so a path counts only once it is committed or staged.
Lake re-elaborates a page only when its source or imports change, so `scripts/docs-build.sh` keeps a
stamp of what these roles read (the registries, the tracked paths, the C sources) and makes Lake
elaborate the pages that use them again when it changes.
-/

open Verso Genre Manual Doc Elab ArgParse
open Lean (Json quote mkNullNode)

public section

namespace IdeilManual

/-- The repository root, from the working directory: `..` when the manual is built in `manual/`,
`.` when a file is elaborated from the repository root. A directory counts when it holds
`Ideil.lean` and `manual/lakefile.lean`. -/
meta def repoRoot : IO System.FilePath := do
  for d in ["..", "."] do
    let p : System.FilePath := d
    if (← (p / "Ideil.lean").pathExists) && (← (p / "manual" / "lakefile.lean").pathExists) then
      return p
  throw <| IO.userError "cannot find IDEiL's repository root from the working directory \
    (looked for Ideil.lean and manual/lakefile.lean in .. and .)"

/-- The text of a role's argument, trimmed (its plain text and code pieces). -/
meta def roleArg (args : Array Lean.Syntax) : DocElabM String := do
  return (inlineToString (← Lean.getEnv) (mkNullNode args)).trimAscii.toString

/-- Whether git tracks `path` in the repository at `root`: the path itself, or a directory with
tracked files under it. The pathspec is literal (`:(literal)`), so `*` and `?` are not patterns.
An error when git cannot run there. -/
meta def gitTracks (root : System.FilePath) (path : String) : IO Bool := do
  let out ← IO.Process.output
    { cmd := "git", args := #["-C", root.toString, "ls-files", "--", s!":(literal){path}"] }
  unless out.exitCode == 0 do
    throw <| IO.userError s!"git ls-files failed in {root}: {out.stderr.trimAscii}"
  return !out.stdout.trimAscii.isEmpty

/-- Why `path` cannot be a `{file}`, or `none` when it is a tracked path of the repository. -/
meta def fileProblem (root : System.FilePath) (path : String) : IO (Option String) := do
  if path.isEmpty then return some "an empty path"
  if path.startsWith "/" || path.startsWith "~" || (path.splitOn "/").contains ".." then
    return some s!"`{path}` is not a path relative to the repository root"
  let p := if path.endsWith "/" then (path.dropEnd 1).toString else path
  unless ← gitTracks root p do
    return some s!"`{path}` is not tracked by git in this repository (renamed, deleted, or not \
      yet added?)"
  return none

/-- A path of the repository, checked to be tracked by git: `{file}` with the path in backticks.
A Lean, C or Objective-C file links to its source. -/
@[role]
meta def file : RoleExpanderOf Unit
  | (), args => do
    let path ← roleArg args
    if let some why ← fileProblem (← repoRoot) path then throwError "{why}"
    if opensAsSource path then
      ``(Inline.other (Inline.srcLink $(quote path) 1) #[Inline.code $(quote path)])
    else
      ``(Inline.code $(quote path))

/-- An `IDEIL_*` environment variable of the registry: `{env}` with the name in backticks. Linked
to the User Guide's Environment Variables chapter. -/
@[role]
meta def env : RoleExpanderOf Unit
  | (), args => do
    let name ← roleArg args
    let features ← IO.FS.readFile ((← repoRoot) / "docs" / "FEATURES.md")
    unless (envRegistry features).contains name do
      throwError "`{name}` is not an environment variable of the registry (a row of kind env in \
        docs/FEATURES.md, section \"Settings and environment\"): renamed, removed, or a typo?"
    ``(Inline.other (Verso.Genre.Manual.Inline.ref "environment" none none)
        #[Inline.code $(quote name)])

/-- A C function of the purity ledger: `{cfun}` with the name in backticks. Linked to its
definition in the file the ledger names. -/
@[role]
meta def cfun : RoleExpanderOf Unit
  | (), args => do
    let name ← roleArg args
    let root ← repoRoot
    let rows := ledgerFunctions (← IO.FS.readFile (root / "docs" / "PURITY.md"))
    let files := rows.filter (fun (p, f) => f == name && cSource p) |>.map (·.1)
    let some (path : String) := files[0]?
      | throwError "`{name}` is not a function of the purity ledger (docs/PURITY.md, the last \
          cell of a C or Objective-C file's row): renamed, removed, or a typo?"
    unless files.size == 1 do
      throwError "`{name}` is in the purity ledger for several files ({", ".intercalate
        files.toList}); name the file with `\{file}` instead"
    let some line := cDefinitionLine (← IO.FS.readFile (root / path)) name
      | throwError "the purity ledger lists `{name}` for {path}, but the file has no definition \
          of it"
    ``(Inline.other (Inline.srcLink $(quote path) $(quote line)) #[Inline.code $(quote name)])

end IdeilManual
