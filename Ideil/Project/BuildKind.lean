/-!
# What a build run runs (round 4 B1)

No imports, so the UI core (`Ideil.UI.BuildPanel`) can name it without pulling in the runner.
-/

namespace Ideil.Project

/-- `lake build`, `lake exe vbp build --verbose`, or the same with `--serve` (a long-running
preview server; its `Run` lives in its own slot). -/
inductive BuildKind | lake | blueprint | blueprintServe
  deriving Repr, BEq, Inhabited

/-- A VersoBlueprint progress line: `Blueprint: starting …` / `Blueprint: finished … in Nms`. -/
def isBlueprintProgress (line : String) : Bool :=
  let l := line.trimAscii.toString
  if l.startsWith "Blueprint: starting" then true
  else if l.startsWith "Blueprint: finished" then
    let w := (l.splitOn " ").toArray
    w.size ≥ 4 && w[w.size - 2]! == "in" && w[w.size - 1]!.endsWith "ms" &&
      (w[w.size - 1]!.dropEnd 2).toString.toNat?.isSome
  else false

end Ideil.Project
