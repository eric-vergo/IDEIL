import Ideil

def main (_args : List String) : IO UInt32 := do
  IO.println s!"ideil-engine {Ideil.version}: scaffold"
  return 0
