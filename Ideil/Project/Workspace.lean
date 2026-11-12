/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean.Util.Path
import Ideil.Rt.IO

/-!
# Lake workspace detection (WP-05)

`find? file` walks up from the file's directory to the nearest directory that
holds `lakefile.lean` or `lakefile.toml` and reads `lean-toolchain` there.

Lake itself is not linked: everything Lake-specific goes through the `lake`
subprocess (`Ideil.Project.Setup`, `Ideil.Project.Build`); see
`docs/decisions/WP-05-lake-subprocess.md`.

## Toolchain

The IDE is built against `leanprover/lean4:v4.35.0`. `toolchainBin` resolves a
project's `lean-toolchain` to elan's toolchain directory
(`~/.elan/toolchains/<name with "/" → "--" and ":" → "---">/bin`), so the
external engine and `lake` run the project's own toolchain explicitly instead
of relying on elan's default. When that directory does not exist we fall back
to the toolchain this process runs on (`Lean.findSysroot`).
-/

namespace Ideil.Project

/-- The toolchain IDEiL is pinned to. -/
def ideilToolchain : String := "leanprover/lean4:v4.35.0"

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
        let toolchain? ← if ← tc.pathExists then
            pure (some (← IO.FS.readFile tc).trimAscii.toString)
          else pure none
        let dirName := (dir.fileName.getD "")
        return some { root := dir, lakefile := p, toolchain?,
                      name := (parsePackageName p text).getD dirName }
    match dir.parent with
    | some d => if d == dir then return none else go d (fuel - 1)
    | none => return none
  -- WP4-W1: a directory is searched from itself (a folder with its own lakefile is its root)
  let start ← if (← abs.isDir) then pure abs else pure (abs.parent.getD (← IO.currentDir))
  go start 64

def elanHome : IO System.FilePath := do
  if let some h ← IO.getEnv "ELAN_HOME" then return h
  return (((← IO.getEnv "HOME").getD "") : System.FilePath) / ".elan"

/-- elan's directory name for a toolchain spec. -/
def elanDirName (t : String) : String :=
  (t.replace "/" "--").replace ":" "---"

/-- `bin/` of the toolchain the workspace asks for, if installed. -/
def toolchainBin? (w : Workspace) : IO (Option System.FilePath) := do
  let some t := w.toolchain? | return none
  let bin := (← elanHome) / "toolchains" / elanDirName t / "bin"
  if ← (bin / "lean").pathExists then return some bin
  return none

/-- `bin/` used for this workspace: the project's toolchain if installed, else ours. -/
def binDir (w? : Option Workspace) : IO System.FilePath := do
  if let some w := w? then
    if let some b ← toolchainBin? w then return b
  return (← Lean.findSysroot) / "bin"

/-! ## Verso blueprint (round 4 B1) -/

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
def blueprintOutDir (root : System.FilePath) : System.FilePath := root / "_out" / "site" / "html-multi"

/-- Round 4 B1: the workspace's Verso blueprint, if any: `BlueprintMain.lean` or `VbpMain.lean`
at the root, a `blueprint/` directory, or `"VersoBlueprint"` in `lake-manifest.json`. -/
def Workspace.blueprint? (w : Workspace) : IO (Option BlueprintInfo) := do
  let mk (m : System.FilePath) : BlueprintInfo := { root := w.root, mainFile := m, outDir := blueprintOutDir w.root }
  for f in ["BlueprintMain.lean", "VbpMain.lean"] do
    if ← Ideil.Rt.IO.fileExists (w.root / f) then return some (mk (w.root / f))
  if ← Ideil.Rt.IO.isDir (w.root / "blueprint") then return some (mk (w.root / "blueprint"))
  if ← Ideil.Rt.IO.fileExists w.manifest then
    let text ← try Ideil.Rt.IO.readFile w.manifest catch _ => pure ""
    if (text.splitOn "\"VersoBlueprint\"").length > 1 then return some (mk w.manifest)
  return none

end Ideil.Project
