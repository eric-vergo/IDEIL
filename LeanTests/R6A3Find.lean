import Ideil.Core.Regex

/-! Round 6 A3: find whole word / regex, project search, web targets, external links, progress
coalescing (stub). Run from `LeanTests/Gui.lean`'s `main`. -/

namespace R6A3Find

abbrev Check := String → Bool → String → IO Unit

def run (_check : Check) : IO Unit := pure ()

end R6A3Find
