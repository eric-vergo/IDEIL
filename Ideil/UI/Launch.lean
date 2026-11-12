/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.EngineBridge

/-!
# Engine choice at launch

What both mains (`Main.lean`, `IdeilGui/Main.lean`) decide before the bridge exists, so the
terminal and the window open the same file with the same engine and message:

- `EngineBridge.guardEngine` for the first tab's message (line count, `#eval`); the bridge
  applies the same guards per tab (`EngineBridge.kindFor`), so the name handed on stays the
  requested one;
- a single path that exists but cannot be read as text opens with no engine;
- the foreign-toolchain rule (a Lake workspace pinned to another Lean) is not a launch
  decision: the bridge applies it when it picks each tab's engine (`EngineBridge.kindFor`), for
  both mains alike.

## References

* `docs/decisions/WP3-E4b-supervised-default.md`: why the supervised engine is the default.
-/

namespace Ideil.UI.Launch

/-- A path that exists but cannot be read as text (a directory, non-UTF-8 bytes). It opens
read-only and empty and gets no engine, so inside a Lake workspace a failing
`lake setup-file` cannot replace the "Cannot open" message. -/
def unreadable (path : String) : IO Bool := do
  let p : System.FilePath := path
  if !(← p.pathExists) then return false
  if ← p.isDir then return true
  try discard <| Ideil.Rt.IO.readFile p; return false catch _ => return true

/-- The engine both shells use when neither `--engine` nor `IDEIL_ENGINE` says otherwise:
the embedded engine in a supervised worker process. -/
def defaultEngine : String := "supervised"

/-- The engine asked for: the flag, else `IDEIL_ENGINE` (an empty value counts as unset), else
`defaultEngine`. -/
def requested (flag? : Option String) : IO String := do
  if let some f := flag? then return f
  match ← IO.getEnv "IDEIL_ENGINE" with
  | some e => return if e.isEmpty then defaultEngine else e
  | none => return defaultEngine

/-- `(engine name for the bridge, start message)` for `requested` (flag, else
`IDEIL_ENGINE`, else `defaultEngine`, see `requested`) on `paths`. -/
def chooseEngine (requested : String) (paths : List String) (gui : Bool := false) :
    IO (String × String) := do
  if paths.isEmpty then return (requested, "")  -- the Welcome tab (no file to guard)
  let path := paths.headD ""
  let (_, startMsg) ← EngineBridge.guardEngine requested path gui
  let name ← if paths.length == 1 && (← unreadable path) then pure "off" else pure requested
  return (name, startMsg)

/-- The first argument that is an existing directory is the workspace folder (the root,
`Tree.rootOfDir`); the others are files, one tab each. -/
def splitArgs (args : List String) : IO (Option System.FilePath × List String) := do
  let mut root? : Option System.FilePath := none
  let mut files : Array String := #[]
  for a in args do
    if root?.isNone && (← (System.FilePath.mk a).isDir) then root? := some a
    else files := files.push a
  return (root?, files.toList)

/-- The GUI's editor font from `IDEIL_GUI_FONT` (`env`) when that names a
font file (`isFile`), else the default (`""`: Menlo); with the message for the status bar and
stderr when the file is not there. -/
def guiFont (env : String) (isFile : Bool) : String × String :=
  if env.isEmpty || isFile then (env, "") else
    ("", s!"IDEIL_GUI_FONT: no font file at {env}; using Menlo")

end Ideil.UI.Launch
