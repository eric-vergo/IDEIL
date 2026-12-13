/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge

/-!
# Engine choice at launch

What both mains (`Main.lean`, `IdeilGui/Main.lean`) decide before the bridge exists. Thus the
terminal and the window open the same file with the same engine and message:

- `EngineBridge.guardEngine` for the message of the first tab (line count, `#eval`). The bridge
  applies the same guards for each tab (`EngineBridge.kindFor`), so the name given on stays the
  requested one.
- A single path that exists but that IDEiL cannot read as text opens with no engine.
- The foreign-toolchain rule (a Lake workspace set to a different Lean) is not a launch decision.
  The bridge applies it when it selects the engine of each tab (`EngineBridge.kindFor`), the same
  for both mains.

## References

* `docs/design/engine-worker.md`: why the supervised engine is the default.
-/

namespace Ideil.UI.Launch

/-- True if the path exists but IDEiL cannot read it as text (a directory, bytes that are not
UTF-8). Such a file opens read-only and empty, and gets no engine. Thus in a Lake workspace, a
failed `lake setup-file` cannot replace the "Cannot open" message. -/
def unreadable (path : String) : IO Bool := do
  let p : System.FilePath := path
  if !(← p.pathExists) then return false
  if ← p.isDir then return true
  try discard <| Ideil.Rt.IO.readFile p; return false catch _ => return true

/-- The engine that both shells use when neither `--engine` nor `IDEIL_ENGINE` says something
different: the embedded engine in a supervised worker process. -/
def defaultEngine : String := "supervised"

/-- The requested engine: the flag, else `IDEIL_ENGINE` (an empty value counts as unset), else
`defaultEngine`. -/
def requested (flag? : Option String) : IO String := do
  if let some f := flag? then return f
  match ← IO.getEnv "IDEIL_ENGINE" with
  | some e => return if e.isEmpty then defaultEngine else e
  | none => return defaultEngine

/-- `(engine name for the bridge, start message)` for `requested` (flag, else `IDEIL_ENGINE`, else
`defaultEngine`, see `requested`) on `paths`. -/
def chooseEngine (requested : String) (paths : List String) (gui : Bool := false) :
    IO (String × String) := do
  if paths.isEmpty then return (requested, "")  -- the Welcome tab (no file to guard)
  let path := paths.headD ""
  let (_, startMsg) ← EngineBridge.guardEngine requested path gui
  let name ← if paths.length == 1 && (← unreadable path) then pure "off" else pure requested
  return (name, startMsg)

/-- The first argument that is a directory that exists is the workspace folder (the root,
`Tree.rootOfDir`). The others are files, one tab for each. -/
def splitArgs (args : List String) : IO (Option System.FilePath × List String) := do
  let mut root? : Option System.FilePath := none
  let mut files : Array String := #[]
  for a in args do
    if root?.isNone && (← (System.FilePath.mk a).isDir) then root? := some a
    else files := files.push a
  return (root?, files.toList)

/-- The editor font of the GUI from `IDEIL_GUI_FONT` (`env`) when that names a font file
(`isFile`), else the default (`""`: Menlo). It also gives the message for the status bar and
stderr when the file is not there. -/
def guiFont (env : String) (isFile : Bool) : String × String :=
  if env.isEmpty || isFile then (env, "") else
    ("", s!"IDEIL_GUI_FONT: no font file at {env}; using Menlo")

/-- The pid in the name of one of IDEiL's own files for each process in `$TMPDIR`. These are
`ideil-gui-targets-<pid>.txt`, `ideil-gui-geometry-<pid>.txt`, `ideil-gui-stderr-<pid>.log` and
`ideil-stderr-<pid>.log`. A log can also be `…-<pid>-<k>.log`, the new name taken when the first
name was in use. It is `none` for each other name, so IDEiL never touches other files. -/
def processFilePid? (name : String) : Option Nat := do
  let forms := [("ideil-gui-targets-", ".txt"), ("ideil-gui-geometry-", ".txt"),
    ("ideil-gui-stderr-", ".log"), ("ideil-stderr-", ".log")]
  let (pre, suf) ← forms.find? fun (p, x) => name.startsWith p && name.endsWith x
  let mid := ((name.drop pre.length).dropEnd suf.length).toString
  let mid := match mid.splitOn "-", suf with
    | [p, k], ".log" => if !k.isEmpty && k.all Char.isDigit then p else mid
    | _, _ => mid
  if mid.isEmpty || !mid.all Char.isDigit then none else mid.toNat?

/-- The age that a file of a process must have before `cleanStale` removes it, in seconds (a day).
-/
def staleAgeS : Nat := 86400

/-- At start, removes the old files of IDEiL for each process in `$TMPDIR` (`processFilePid?`). A
file is removed when it is older than `staleAgeS` and its process is gone (a killed app leaves
them): the process probe (`Rt.IO.probeProcess`) says that no process has its id, or that a process
of another user has it (the per-user temporary folder holds this user's files, so their process is
gone). A file whose probe failed is kept. It ignores errors. -/
def cleanStale : IO Unit := do
  let dir : System.FilePath := ((← IO.getEnv "TMPDIR").filter (!·.isEmpty)).getD "/tmp"
  -- the wall clock as the file system sees it: a fresh directory's modification time
  let nowS ← try
      let d ← Ideil.Rt.IO.createTempDir
      let t ← Ideil.Rt.IO.mtime? d
      Ideil.Rt.IO.removeAll d
      pure ((t.map (·.1)).getD 0)
    catch _ => pure 0
  if nowS == 0 then return
  let names ← try Ideil.Rt.IO.listDir dir catch _ => return
  for n in names do
    let some pid := processFilePid? n | continue
    let p := dir / n
    let some (secs, _) ← (try Ideil.Rt.IO.mtime? p catch _ => pure none) | continue
    if secs + staleAgeS > nowS then continue
    let answer ← try pure (some (← Ideil.Rt.IO.probeProcess pid)) catch _ => pure none
    unless answer == some .gone || answer == some .otherUser do continue
    try Ideil.Rt.IO.remove p catch _ => pure ()

end Ideil.UI.Launch
