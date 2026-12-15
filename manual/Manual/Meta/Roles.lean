/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic), GPT-6.3 Astra (OpenAI)
-/
module
public import VersoManual
public meta import VersoManual
public import Manual.Meta.Checks
public meta import Manual.Meta.Checks

/-!
# Checked names of files, variables and C functions

This module has three roles for names in the prose of the manual that are not Lean declarations.
When the page is built, each role checks its name against the repository. Thus a renamed file,
variable or C function makes the docs build fail, and no stale name stays on the page:

* `{file}` with a path in backticks: a path that git tracks (a file, or a directory with tracked
  files), relative to the root of the repository. A Lean, C or Objective-C file is linked into the
  source of IDEiL in the same way as the locations of the API reference
  (`ideil:source/<path>:1:1`). The web tabs of IDEiL open it read-only. In an ordinary browser, it
  is plain text.
* `{env}` with an `IDEIL_*` variable in backticks: a variable of the registry. The registry is the
  rows of kind `env` in the section "Settings and environment" of `docs/FEATURES.md`. The feature
  gate and the Environment Variables chapter of the User Guide already check these rows. The role
  links the variable to that chapter.
* `{cfun}` with the name of a C function in backticks: a function named in the purity ledger
  (`docs/PURITY.md`, the last cell of a row). `scripts/purity-check.sh` keeps this cell equal to
  the definitions of the file. The role links the name to the line of its definition in that file.

## Implementation notes

The checks read the repository at elaboration time. `repoRoot` finds it from the working directory
(`manual/` under `scripts/docs-build.sh`, the root of the repository in an editor). `{file}` reads
`git ls-files -z` once per module that uses the role. A path must be committed or staged.
Lake elaborates a page again only when its source or imports change. Thus `scripts/docs-build.sh`
keeps a stamp of what these roles read (the registries, the tracked paths, the C sources). When the
stamp changes, it makes Lake elaborate again the pages that use these roles.
-/

open Verso Genre Manual Doc Elab ArgParse
open Lean (Json quote mkNullNode)

public section

namespace IdeilManual

/-- The repository root, relative to the working directory. It is `..` when the manual is built
in `manual/`, and `.` when a file is elaborated from the repository root. A directory is the root
if it contains `Ideil.lean` and `manual/lakefile.lean`. If neither directory contains them, the
function gives an error. -/
meta def repoRoot : IO System.FilePath := do
  for d in ["..", "."] do
    let p : System.FilePath := d
    if (← (p / "Ideil.lean").pathExists) && (← (p / "manual" / "lakefile.lean").pathExists) then
      return p
  throw <| IO.userError "cannot find IDEiL's repository root from the working directory \
    (looked for Ideil.lean and manual/lakefile.lean in .. and .)"

/-- The text of a role's argument (its plain text and code pieces), without spaces at the two
ends. -/
meta def roleArg (args : Array Lean.Syntax) : DocElabM String := do
  return (inlineToString (← Lean.getEnv) (mkNullNode args)).trimAscii.toString

/-- Index the NUL-separated output of `git ls-files -z`. Include each parent directory as
a complete path so a lookup cannot match a partial name. -/
meta def trackedPaths (listing : String) : Std.HashSet String := Id.run do
  let mut paths := {}
  for path in listing.splitOn "\x00" do
    if path.isEmpty then continue
    let mut parent := ""
    for part in path.splitOn "/" do
      parent := if parent.isEmpty then part else parent ++ "/" ++ part
      paths := paths.insert parent
  return paths

/-- Read the index with literal file names, including tabs and newlines. Propagate Git errors. -/
private meta def readTrackedPaths (root : System.FilePath) : IO (Std.HashSet String) := do
  let out ← IO.Process.output
    { cmd := "git", args := #["-C", root.toString, "ls-files", "-z"] }
  unless out.exitCode == 0 do
    throw <| IO.userError s!"git ls-files failed in {root}: {out.stderr.trimAscii}"
  return trackedPaths out.stdout

/-- Check a file or directory against the current Git index without retaining a snapshot. -/
meta def gitTracks (root : System.FilePath) (path : String) : IO Bool := do
  return (← readTrackedPaths root).contains path

/-- Validate the relative path before asking whether Git tracks it. -/
private meta def checkFile {m : Type → Type} [Monad m] (path : String) (tracks : String → m Bool) :
    m (Option String) := do
  if path.isEmpty then return some "an empty path"
  if path.startsWith "/" || path.startsWith "~" || (path.splitOn "/").contains ".." then
    return some s!"`{path}` is not a path relative to the repository root"
  let p := if path.endsWith "/" then (path.dropEnd 1).toString else path
  unless ← tracks p do
    return some s!"`{path}` is not tracked by git in this repository (renamed, deleted, or not \
      yet added?)"
  return none

/-- Why `path` cannot be a `{file}`, or `none` when Git currently tracks it. -/
meta def fileProblem (root : System.FilePath) (path : String) : IO (Option String) :=
  checkFile path (gitTracks root)

/-- A module's snapshot. Lean does not export it to importers or share it across builds. -/
private meta initialize trackedExt :
    Lean.EnvExtension (Option (Except IO.Error (Std.HashSet String))) ←
  Lean.registerEnvExtension (pure none)

/-- Get the tracked names on the first file role in this module. -/
private meta def moduleTracks (path : String) : DocElabM Bool := do
  let result ← match trackedExt.getState (← Lean.getEnv) with
    | some result => pure result
    | none => do
      let root ← repoRoot
      let result ← (readTrackedPaths root).toBaseIO
      Lean.modifyEnv fun env => trackedExt.setState env (some result)
      pure result
  match result with
  | .ok paths => return paths.contains path
  | .error err => throwError "{err}"

/-- A path of the repository that git tracks: `{file}` with the path in backticks. The role makes
sure that git tracks the path. A Lean, C or Objective-C file links to its source. -/
@[role]
meta def file : RoleExpanderOf Unit
  | (), args => do
    let path ← roleArg args
    if let some why ← checkFile path moduleTracks then throwError "{why}"
    if opensAsSource path then
      ``(Inline.other (Inline.srcLink $(quote path) 1) #[Inline.code $(quote path)])
    else
      ``(Inline.code $(quote path))

/-- An `IDEIL_*` environment variable of the registry: `{env}` with the name in backticks. The
role links the name to the Environment Variables chapter of the User Guide. -/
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

/-- A C function of the purity ledger: `{cfun}` with the name in backticks. The role links the
name to its definition in the file that the ledger names. -/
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
