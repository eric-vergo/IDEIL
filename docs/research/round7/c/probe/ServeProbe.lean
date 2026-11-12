-- Research probe (agent C, round 7): start IDEiL's static server on a directory given as argv[0]
-- and keep it running for argv[1] seconds. Run: lake exe serve-probe <root> <secs>
import Ideil.Project.Serve
def main (args : List String) : IO Unit := do
  let root := args.headD "."
  let secs := (args.getD 1 "5").toNat!
  let s ← Ideil.Project.Serve.listen root
  IO.println s.url
  (← IO.getStdout).flush
  IO.sleep (secs * 1000).toUInt32
  s.stop
