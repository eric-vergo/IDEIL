/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.Serve

/-!
# Server probe

Starts IDEiL's static server on the directory given as the first argument and keeps it running
for the number of seconds given as the second. Run: `lake exe serve-probe <root> <secs>`.
-/

def main (args : List String) : IO Unit := do
  let root := args.headD "."
  let secs := (args.getD 1 "5").toNat!
  let s ← Ideil.Project.Serve.listen root
  IO.println s.url
  (← IO.getStdout).flush
  IO.sleep (secs * 1000).toUInt32
  s.stop
