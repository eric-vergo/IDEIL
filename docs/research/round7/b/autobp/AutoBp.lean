/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Lean

/-!
# An out-of-tree auto-blueprint extractor

Throwaway research code, not product code. An out-of-tree "auto-blueprint"
extractor. It imports a project's compiled modules (found through LEAN_PATH, nothing written into
the project), and prints one JSON object: every declaration of the project's own modules with its
kind, module, source range, docstring and sorry status, and the dependency edges between them
(constants used in the type and in the body). Question it answers: can the graph and the API
data come out of the `.olean` files alone, how long does it take on a Mathlib project, and what
is lost.

Run: LEAN_PATH=<project and package lib dirs> lean --run AutoBp.lean <RootModule> <prefix>
-/
open Lean

/-- The constants a declaration's type and value mention. -/
def usedConsts (ci : ConstantInfo) : NameSet :=
  let s := ci.type.getUsedConstantsAsSet
  match ci.value? (allowOpaque := true) with
  | some v => v.getUsedConstants.foldl (·.insert ·) s
  | none => s

/-- A declaration kind as a short word. -/
def kindOf : ConstantInfo → String
  | .thmInfo _ => "theorem" | .defnInfo _ => "def" | .axiomInfo _ => "axiom"
  | .opaqueInfo _ => "opaque" | .inductInfo _ => "inductive" | .ctorInfo _ => "ctor"
  | .recInfo _ => "rec" | .quotInfo _ => "quot"

unsafe def main (args : List String) : IO Unit := do
  let root := args[0]!.toName
  let pfx := args[1]!.toName
  initSearchPath (← findSysroot)
  enableInitializersExecution
  let t0 ← IO.monoMsNow
  let env ← importModules #[{ module := root }] {} (loadExts := true)
  let t1 ← IO.monoMsNow
  let own : Array Name := env.header.moduleNames.filter (pfx.isPrefixOf ·)
  let ownIdx : Std.HashSet Nat := own.foldl (init := {}) fun s m =>
    match env.getModuleIdx? m with | some i => s.insert i.toNat | none => s
  let mut nodes : Array Json := #[]
  let mut edges := 0
  let mut sorries := 0
  let mut hidden := 0
  let mut decls : NameSet := {}
  for (n, _) in env.constants.map₁.toList do
    if let some i := env.getModuleIdxFor? n then
      if ownIdx.contains i.toNat && !n.isInternalDetail then decls := decls.insert n
  for n in decls.toArray do
    let some ci := env.find? n | continue
    let used := usedConsts ci
    let deps := used.toArray.filter decls.contains
    let hasSorry := used.contains ``sorryAx
    if hasSorry then sorries := sorries + 1
    if ci.value? (allowOpaque := true) |>.isNone then
      if ci matches .thmInfo _ | .defnInfo _ then hidden := hidden + 1
    edges := edges + deps.size
    let mod := (env.getModuleIdxFor? n).map (fun i => env.header.moduleNames[i.toNat]!)
    let rng ← (findDeclarationRanges? n : CoreM _).run' { fileName := "", fileMap := default }
        { env } |>.toIO (fun _ => IO.userError "ranges")
    let doc ← (findDocString? env n : IO _)
    nodes := nodes.push <| Json.mkObj [
      ("name", toJson n.toString), ("kind", toJson (kindOf ci)),
      ("module", toJson (mod.map (·.toString))),
      ("line", toJson (rng.map (·.range.pos.line))), ("sorry", toJson hasSorry),
      ("doc", toJson (doc.map (·.take 80 |>.toString))),
      ("deps", toJson (deps.map (·.toString)))]
  let t2 ← IO.monoMsNow
  IO.eprintln s!"modules in env: {env.header.moduleNames.size}, own: {own.size}, constants: \
    {env.constants.map₁.size}, own decls: {decls.size}, edges: {edges}, with sorry: {sorries}, \
    no body visible: {hidden}; import {t1 - t0} ms, extract {t2 - t1} ms"
  IO.println (Json.arr nodes).compress
