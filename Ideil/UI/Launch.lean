import Ideil.UI.EngineBridge

/-!
# Engine choice at launch (WP2-P8)

What both mains (`Main.lean`, `IdeilGui/Main.lean`) decide before the bridge exists, so the
terminal and the window open the same file with the same engine and message:

- `EngineBridge.guardEngine` for the first tab's message (line count, `#eval`); the bridge
  applies the same guards per tab (`EngineBridge.kindFor`), so the name handed on stays the
  requested one;
- a single path that exists but cannot be read as text opens with no engine (QA1-14, QA2-02);
- the foreign-toolchain rule (a Lake workspace pinned to another Lean) is not a launch
  decision: the bridge applies it when it creates each tab's engine (`Project.Engines`), for
  both mains alike.
-/

namespace Ideil.UI.Launch

/-- A path that exists but cannot be read as text (a directory, non-UTF-8 bytes). It opens
read-only and empty (QA1-14) and gets no engine, so inside a Lake workspace a failing
`lake setup-file` cannot replace the "Cannot open" message (QA2-02). -/
def unreadable (path : String) : IO Bool := do
  let p : System.FilePath := path
  if !(← p.pathExists) then return false
  if ← p.isDir then return true
  try discard <| Ideil.Rt.IO.readFile p; return false catch _ => return true

/-- `(engine name for the bridge, start message)` for `requested` (flag, else
`IDEIL_ENGINE`, else `embedded`) on `paths`. -/
def chooseEngine (requested : String) (paths : List String) : IO (String × String) := do
  let path := paths.headD ""
  let (_, startMsg) ← EngineBridge.guardEngine requested path
  let name ← if paths.length == 1 && (← unreadable path) then pure "off" else pure requested
  return (name, startMsg)

end Ideil.UI.Launch
