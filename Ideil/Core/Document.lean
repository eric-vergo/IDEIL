import Ideil.Core.Buffer
import Ideil.Rt.IO

/-!
# Documents on disk

Loading strips one final `\n` (remembered in `finalNewline`) so a file of
N newline-terminated lines shows N lines. Saving adds it back.
See `docs/decisions/WP-01-final-newline.md`.
-/

namespace Ideil.Core

structure Document where
  path : System.FilePath
  /-- Name shown in the status bar (path relative to the cwd when inside it). -/
  displayName : String := path.toString
  /-- Whether the file ends in `\n` (new files default to `true`). -/
  finalNewline : Bool := true
  /-- Whether the file existed when loaded. -/
  existed : Bool := false
  dirty : Bool := false
deriving Inhabited

namespace Document

/-- Split file text into buffer + whether it ended with a newline. -/
def parse (text : String) : Buffer × Bool :=
  if text.endsWith "\n" then
    let b := Buffer.ofString text
    (Buffer.ofLines b.lines.pop, true)
  else
    (Buffer.ofString text, text.isEmpty)

/-- Inverse of `parse`. -/
def serialize (b : Buffer) (finalNewline : Bool) : String :=
  let s := b.toString
  if finalNewline then s ++ "\n" else s

/-- `path` relative to `cwd` if it lies inside it, else unchanged. -/
def relativeName (cwd path : System.FilePath) : String :=
  let pre := cwd.toString ++ "/"
  let p := path.toString
  if p.startsWith pre then String.ofList (p.toList.drop pre.length) else p

/-- Load `path`; a missing file yields an empty buffer. -/
def load (path : System.FilePath) : IO (Document × Buffer) := do
  let displayName := relativeName (← IO.currentDir) path
  if ← Ideil.Rt.IO.fileExists path then
    let text ← Ideil.Rt.IO.readFile path
    let (b, nl) := parse text
    return ({ path, displayName, finalNewline := nl, existed := true }, b)
  else
    return ({ path, displayName }, {})

/-- Write the buffer; creates the file if needed. -/
def save (d : Document) (b : Buffer) : IO Document := do
  Ideil.Rt.IO.writeFile d.path (serialize b d.finalNewline)
  return { d with existed := true, dirty := false }

end Document

end Ideil.Core
