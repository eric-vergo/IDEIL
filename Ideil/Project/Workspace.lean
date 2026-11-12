/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Util.Path
import Ideil.Rt.IO
import Ideil.Rt.Sysroot

/-!
# Lake workspace detection

`find? file` walks up from the file's directory to the nearest directory that
holds `lakefile.lean` or `lakefile.toml` and reads `lean-toolchain` there.

Lake itself is not linked: everything Lake-specific goes through the `lake`
subprocess (`Ideil.Project.Setup`, `Ideil.Project.Build`).

## Main definitions

* `Workspace`, `find?`: a Lake workspace and its detection.
* `toolchainBin?`, `binDir`: the `bin/` of the toolchain a workspace asks for.
* `parseToolchain`, `toolchainDir?`, `Workspace.toolchainProblem?`: a `lean-toolchain` that names
  no usable toolchain, and the one directory under `toolchains/` of one that does.
* `Workspace.blueprint?`: the workspace's Verso blueprint, if any.

## Toolchain

The IDE is built against `leanprover/lean4:v4.35.0`. `toolchainBin` resolves a
project's `lean-toolchain` to elan's toolchain directory
(`~/.elan/toolchains/<name with "/" → "--" and ":" → "---">/bin`), so the
external engine and `lake` run the project's own toolchain explicitly instead
of relying on elan's default. When that directory does not exist we fall back
to the toolchain this process runs on (`Ideil.Rt.sysroot`, never elan's lookup).

## References

* `docs/decisions/WP-05-lake-subprocess.md`: why Lake runs as a subprocess.
-/

namespace Ideil.Project

/-- The toolchain IDEiL is pinned to. -/
def ideilToolchain : String := "leanprover/lean4:v4.35.0"

/-- A Lake workspace: the directory holding a lakefile and what was read there. -/
structure Workspace where
  /-- Absolute directory holding the lakefile. -/
  root : System.FilePath
  /-- `lakefile.lean` or `lakefile.toml`. -/
  lakefile : System.FilePath
  /-- Package name from the lakefile (best effort; the directory name otherwise). -/
  name : String
  /-- Contents of `lean-toolchain`, trimmed (`none` if the file is missing). -/
  toolchain? : Option String
  deriving Repr, Inhabited, BEq

namespace Workspace

/-- The path of the workspace's `lake-manifest.json` (the file may not exist). -/
def manifest (w : Workspace) : System.FilePath := w.root / "lake-manifest.json"

/-- The project's toolchain differs from IDEiL's (shown in the status bar). -/
def foreignToolchain? (w : Workspace) : Option String :=
  match w.toolchain? with
  | some t => if t == ideilToolchain || t.isEmpty then none else some t
  | none => none

/-- Short form for the status bar: `leanprover/lean4:v4.36.0` → `v4.36.0`. -/
def shortToolchain (t : String) : String :=
  match t.splitOn ":" with
  | [_, v] => v
  | _ => t

end Workspace

/-- `p` as an absolute path (a relative one is taken from the current directory). -/
def absolutize (p : System.FilePath) : IO System.FilePath := do
  if p.isAbsolute then return p
  return (← IO.currentDir) / p

/-- Package name from a lakefile: `name = "x"` (TOML) or `package x` /
`package «x»` (Lean). -/
def parsePackageName (lakefile : System.FilePath) (text : String) : Option String := Id.run do
  let unq (s : String) : String :=
    ((s.trimAscii.toString.dropWhile (fun c => c == '"' || c == '«')).toString.takeWhile
      (fun c => c != '"' && c != '»' && c != ' ' && c != '\n')).toString
  for l in text.splitOn "\n" do
    let l := l.trimAscii.toString
    if lakefile.extension == some "toml" then
      if l.startsWith "name" then
        match l.splitOn "=" with
        | [_, v] => return some (unq v)
        | _ => pure ()
      -- the package name precedes the first table
      if l.startsWith "[" then return none
    else if l.startsWith "package " then
      return some (unq (l.drop 8).toString)
  return none

/-- Nearest enclosing Lake workspace of `file` (a directory: itself or an ancestor), or `none`. -/
partial def find? (file : System.FilePath) : IO (Option Workspace) := do
  let abs ← absolutize file
  let rec go (dir : System.FilePath) (fuel : Nat) : IO (Option Workspace) := do
    if fuel == 0 then return none
    for lf in ["lakefile.lean", "lakefile.toml"] do
      let p := dir / lf
      if ← p.pathExists then
        let text ← try IO.FS.readFile p catch _ => pure ""
        let tc := dir / "lean-toolchain"
        -- read lossily: a file of any bytes is a (malformed) toolchain, never an exception
        let toolchain? ← if ← tc.pathExists then do
            let b ← try Ideil.Rt.IO.readBytes tc catch _ => pure .empty
            pure (some (Ideil.Rt.IO.decodeLossy b).trimAscii.toString)
          else pure none
        let dirName := (dir.fileName.getD "")
        return some { root := dir, lakefile := p, toolchain?,
                      name := (parsePackageName p text).getD dirName }
    match dir.parent with
    | some d => if d == dir then return none else go d (fuel - 1)
    | none => return none
  -- a directory is searched from itself (a folder with its own lakefile is its root)
  let start ← if (← abs.isDir) then pure abs else pure (abs.parent.getD (← IO.currentDir))
  go start 64

/-- elan's home directory: `ELAN_HOME`, else `~/.elan`. -/
def elanHome : IO System.FilePath := do
  if let some h ← IO.getEnv "ELAN_HOME" then return h
  return (((← IO.getEnv "HOME").getD "") : System.FilePath) / ".elan"

/-- elan's directory name for a toolchain spec. -/
def elanDirName (t : String) : String :=
  (t.replace "/" "--").replace ":" "---"

/-- The toolchain a `lean-toolchain` file names (its text, trimmed), or why it names none: one
line of letters, digits and `._:/+-` (elan's forms: `leanprover/lean4:v4.35.0`, `v4.35.0`,
`stable`, `nightly-2026-01-01`, a linked name), not starting with `.`: such a name (`.`, `..`)
would make elan's directory for it a path out of `toolchains/` rather than a directory in it. -/
def parseToolchain (text : String) : Except String String :=
  let t := text.trimAscii.toString
  let ok (c : Char) := c.isAlphanum || "._:/+-".contains c
  if t.isEmpty then .error "lean-toolchain is empty"
  else if t.contains '\n' then .error "lean-toolchain has more than one line"
  else if t.length > 200 || !t.all ok then
    .error s!"lean-toolchain does not name a toolchain: `{(t.take 40).toString}`"
  else if t.startsWith "." then
    .error s!"lean-toolchain names a path, not a toolchain: `{(t.take 40).toString}`"
  else .ok t

/-- Whether `d` is one path component that stays where it is put: not empty, not `.` or `..`, no
`/` and no NUL. -/
def isOneComponent (d : String) : Bool :=
  !d.isEmpty && d != "." && d != ".." && !d.contains '/' && !d.contains '\u0000'

/-- The directory under elan's `toolchains/` for the text of a `lean-toolchain` file: `none`
unless `parseToolchain` accepts it and its `elanDirName` is one path component. -/
def toolchainDir? (text : String) : Option String :=
  match parseToolchain text with
  | .error _ => none
  | .ok t =>
    let d := elanDirName t
    if isOneComponent d then some d else none

/-- `bin/` of the toolchain the workspace asks for, if its `lean-toolchain` names one
(`toolchainDir?`) and it is installed. -/
def toolchainBin? (w : Workspace) : IO (Option System.FilePath) := do
  let some t := w.toolchain? | return none
  let some d := toolchainDir? t | return none
  let bin := (← elanHome) / "toolchains" / d / "bin"
  if ← (bin / "lean").pathExists then return some bin
  return none

/-- Why the workspace's toolchain cannot be used (`none`: it can: no `lean-toolchain`, IDEiL's
own, or installed under elan): the file is malformed, or names a toolchain that is not
installed. Builds and Lake lookups refuse to run on another toolchain than the project's (which
would rebuild every package with it). -/
def Workspace.toolchainProblem? (w : Workspace) : IO (Option String) := do
  let some text := w.toolchain? | return none
  match parseToolchain text with
  | .error why =>
    return some s!"cannot resolve the toolchain of {w.root}: {why}"
  | .ok t =>
    if t == ideilToolchain then return none
    if (← toolchainBin? w).isSome then return none
    return some s!"cannot resolve the toolchain `{t}` of {w.root}: not installed \
      (elan toolchain install {t})"

/-- `bin/` used for this workspace: the project's toolchain if installed, else ours. -/
def binDir (w? : Option Workspace) : IO System.FilePath := do
  if let some w := w? then
    if let some b ← toolchainBin? w then return b
  return (← Ideil.Rt.sysroot) / "bin"

/-! ## Verso blueprint -/

/-- A Verso blueprint in a workspace (`Workspace.blueprint?`). -/
structure BlueprintInfo where
  /-- The workspace root (`lake exe vbp build` runs there). -/
  root : System.FilePath
  /-- The marker that detected it: `BlueprintMain.lean` / `VbpMain.lean`, the `blueprint/`
  directory, or `lake-manifest.json` when only the manifest names `VersoBlueprint`. -/
  mainFile : System.FilePath
  /-- Where `vbp build` writes the site: `<root>/_out/site/html-multi`. -/
  outDir : System.FilePath
  deriving Repr, Inhabited, BEq

/-- Where `vbp build` writes the multi-page site. -/
def blueprintOutDir (root : System.FilePath) : System.FilePath :=
  root / "_out" / "site" / "html-multi"

/-- The workspace's Verso blueprint, if any: `BlueprintMain.lean` or `VbpMain.lean`
at the root, a `blueprint/` directory, or `"VersoBlueprint"` in `lake-manifest.json`. -/
def Workspace.blueprint? (w : Workspace) : IO (Option BlueprintInfo) := do
  let mk (m : System.FilePath) : BlueprintInfo :=
    { root := w.root, mainFile := m, outDir := blueprintOutDir w.root }
  for f in ["BlueprintMain.lean", "VbpMain.lean"] do
    if ← Ideil.Rt.IO.fileExists (w.root / f) then return some (mk (w.root / f))
  if ← Ideil.Rt.IO.isDir (w.root / "blueprint") then return some (mk (w.root / "blueprint"))
  if ← Ideil.Rt.IO.fileExists w.manifest then
    let text ← try Ideil.Rt.IO.readFile w.manifest catch _ => pure ""
    if (text.splitOn "\"VersoBlueprint\"").length > 1 then return some (mk w.manifest)
  return none

end Ideil.Project
