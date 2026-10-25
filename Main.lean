import Ideil
import Ideil.UI.App

def main (args : List String) : IO UInt32 := do
  match args with
  | [path] => Ideil.UI.run path
  | _ =>
    IO.eprintln s!"IDEIL {Ideil.version}\nusage: ideil <file.lean>"
    return 2
