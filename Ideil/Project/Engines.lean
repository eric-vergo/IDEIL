/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Engine
import Ideil.Project.Setup
import Ideil.Engine.SrcPath

/-!
# Project-aware engine creation

Shared by the UI (`Ideil.UI.EngineBridge.createEngine`) and the `ideil-engine`
CLI so both resolve a Lake package's imports the same way:

* **external**: `lean --server` runs with `cwd :=` the workspace root; when the
  project's `lean-toolchain` is not IDEiL's 4.35.0 it is spawned from that
  toolchain by full path (`Ideil.Project.toolchainBin?`). The server's file
  worker then runs `lake setup-file` itself.
* **embedded**: `Ideil.Project.searchPath` (Lake subprocess, cached) gives the
  `.olean` roots, passed as `Embedded.create (searchPath := …)`; the sysroot
  stays on the path. Lake's `LEAN_SRC_PATH` (or the root and `.lake/packages/*`)
  becomes `srcRoots` for go-to-definition (`Ideil.Engine.SrcPath`).

The workspace is `engineWorkspace?`'s (a path package of an enclosing workspace uses that
workspace), and a workspace whose dependencies are not downloaded runs no Lake (the warning says
so; Build fetches them).

A file outside any workspace gets the plain behaviour (external: the file's directory and
IDEiL's own toolchain's `lean`, `Ideil.Rt.sysroot`, not elan's default channel; embedded: the
sysroot only).

## Main definitions

* `createExternal`, `createEmbedded`, `createSupervised`: the three engine kinds, each with the
  `ProjectInfo` the UI shows.
-/

namespace Ideil.Project

/-- What the UI shows about the project (status bar / message line). -/
structure ProjectInfo where
  /-- The workspace of the file (`none` for a file outside any Lake project). -/
  ws? : Option Workspace := none
  /-- Toolchain tag for the status bar when it is not IDEiL's, e.g. `v4.36.0`. -/
  toolchainTag? : Option String := none
  /-- One-line problem for the message line (not built, setup failed, …). -/
  warning? : Option String := none
  deriving Inhabited

/-- The directory of `file` (made absolute; the current directory when it has no parent). -/
def fileDir (file : System.FilePath) : IO System.FilePath := do
  let abs ← absolutize file
  return abs.parent.getD (← IO.currentDir)

/-- An engine that runs `lean --server` for `file` in its project (see the module doc), with the
project's info. `goalTimeoutMs` is the time bound of one goal request, in milliseconds. -/
def createExternal (file : System.FilePath) (goalTimeoutMs : Nat := 5000) :
    IO (Engine.Engine × ProjectInfo) := do
  match ← engineWorkspace? file with
  | none =>
    -- a loose file: IDEiL's own toolchain by full path, never elan's default channel (which
    -- can mean the network); `lean` from PATH only when that toolchain is not found
    let (lean, warning?) ← match ← Ideil.Rt.findSysroot with
      | .ok r => pure ((r / "bin" / "lean").toString, none)
      | .error why => pure ("lean", some (Ideil.Rt.sysrootMissing why))
    return (← Engine.External.create (cwd := some (← fileDir file))
      (goalTimeoutMs := goalTimeoutMs) (leanCmd := lean), { warning? })
  | some ws =>
    let installed ← toolchainBin? ws
    -- IDEiL's own toolchain: `lean` from PATH, as outside a project (with elan
    -- the proxy honours `lean-toolchain` because cwd is the root; scripts/env.sh
    -- puts the real 4.35.0 bin first). Another toolchain: its binary by full
    -- path, so neither PATH order nor elan's default can pick the wrong one.
    let lean : String ← match ws.foreignToolchain?, installed with
      | some _, some bin => pure (bin / "lean").toString
      | some _, none => pure ((← Ideil.Rt.sysroot) / "bin" / "lean").toString
      | none, _ => pure "lean"
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    let warning? := match ws.toolchain?, installed with
      | some t, none => some s!"toolchain {t} not installed; using {ideilToolchain}"
      | _, _ => none
    -- The server's `lake setup-file` would download missing packages: with any
    -- missing it runs where no lakefile is (`/`: plain `lean`, the imports report themselves)
    let miss ← missingDeps ws
    let cwd : System.FilePath := if miss.isEmpty then ws.root else "/"
    let warning? := if miss.isEmpty then warning? else some (missingDepsMessage ws miss)
    let eng ← Engine.External.create (cwd := some cwd) (goalTimeoutMs := goalTimeoutMs)
      (leanCmd := lean)
    return (eng, { ws? := some ws, toolchainTag? := tag, warning? })

/-- An engine that runs Lean inside this process for `file`, with the project's `.olean` roots on
its search path, and the project's info. `goalTimeoutMs` as in `createExternal`; `skipKernelTC`
turns off the kernel typechecking of the declarations. -/
def createEmbedded (file : System.FilePath) (goalTimeoutMs : Nat := 5000)
    (skipKernelTC : Bool := false) : IO (Engine.Engine × ProjectInfo) := do
  match ← engineWorkspace? file with
  | none => return (← Engine.Embedded.create goalTimeoutMs skipKernelTC, {})
  | some ws =>
    let r ← searchPath ws file
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    -- oleans of another toolchain cannot be imported by this process
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    -- go-to-definition sources: Lake's `LEAN_SRC_PATH`, else root + `.lake/packages/*`
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    let eng ← Engine.Embedded.create goalTimeoutMs skipKernelTC (searchPath := r.searchPath)
      (dynlibs := r.dynlibs) (srcRoots := srcRoots)
    return (eng, { ws? := some ws, toolchainTag? := tag, warning? })

/-- The embedded engine in an `ideil-engine --serve` worker (`Engine.Supervised`). The
project is resolved here as in `createEmbedded`; the worker gets the result as
arguments, so it never runs Lake itself. `interp`: the worker shows `#eval` results through
`Ideil.Rt.Interp` (the editor's setting; the CLI passes `false`). Throws when the worker
executable is missing (`Supervised.findWorker`). -/
def createSupervised (file : System.FilePath) (goalTimeoutMs : Nat := 5000)
    (skipKernelTC : Bool := false) (interp : Bool := true) :
    IO (Engine.Engine × ProjectInfo) := do
  let exe ← Engine.Supervised.findWorker
  let base : Engine.Worker.Args := { skipKernelTC, interp, goalTimeoutMs }
  match ← engineWorkspace? file with
  | none =>
    return (← Engine.Supervised.create exe base.toList goalTimeoutMs, {})
  | some ws =>
    let r ← searchPath ws file
    let tag := ws.foreignToolchain?.map Workspace.shortToolchain
    let warning? := match ws.foreignToolchain? with
      | some t =>
        some s!"project toolchain {t} differs from {ideilToolchain}: use --engine external"
      | none => r.warning?
    let srcRoots ← Engine.SrcPath.projectRoots ws.root r.srcPath
    let args : Engine.Worker.Args :=
      { base with searchPath := r.searchPath, dynlibs := r.dynlibs, srcRoots }
    let eng ← Engine.Supervised.create exe args.toList goalTimeoutMs
    return (eng, { ws? := some ws, toolchainTag? := tag, warning? })

end Ideil.Project
