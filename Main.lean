import Ideil

def main (_args : List String) : IO UInt32 := do
  IO.println s!"IDEIL {Ideil.version}: scaffold"
  return 0
