/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Project.WorkspaceSymbols
import LeanTests.Support.Check

/-!
# Go to Symbol in Workspace: the index on a real project

Run from `LeanTests/Engine.lean`'s `main`.

`ideil-engine-test --workspace-symbols ROOT [--want QUERY NAME FILE]… [QUERY]…` (`probe`): loads
the index of the built workspace at `ROOT` (`Ideil.Project.WorkspaceSymbols`) and prints the load
time, the numbers of modules, declarations, skipped and unbuilt modules; then for each query its
time and its first hits. `--want QUERY NAME FILE` checks that `NAME` is among the query's hits, in
a file whose path ends with `FILE`. The exit code is 1 when a check failed.
-/

namespace LeanTests.WorkspaceSymbolsEngine

open Ideil.Project

/-- The probe (module docstring). -/
partial def probe (args : List String) : IO UInt32 := do
  let root :: rest := args | IO.eprintln "workspace-symbols: ROOT [queries]"; return 2
  let root : System.FilePath := root
  let t0 ← IO.monoMsNow
  let (ix, _) ← WorkspaceSymbols.get root
  let ms := (← IO.monoMsNow) - t0
  IO.println s!"load {ms} ms: {ix.files.size} modules, {ix.size} declarations, \
    {ix.skipped} skipped, {ix.unbuilt.size} unbuilt"
  let t1 ← IO.monoMsNow
  let (ix2, readAgain) ← WorkspaceSymbols.get root (refresh := true)
  IO.println s!"refresh {(← IO.monoMsNow) - t1} ms: {ix2.read} files read again \
    (changed: {readAgain})"
  let failed ← IO.mkRef 0
  let rec go : List String → IO Unit
    | "--want" :: q :: name :: file :: more => do
      let t ← IO.monoMsNow
      let hs := WorkspaceSymbols.query ix q
      let dt := (← IO.monoMsNow) - t
      let ok := hs.any fun h => h.name == name && h.path.toString.endsWith file
      if !ok then failed.modify (· + 1)
      IO.println s!"{if ok then "PASS" else "FAIL"} {q} ({dt} ms, {hs.size} hits): {name} in {file}"
      go more
    | q :: more => do
      let t ← IO.monoMsNow
      let hs := WorkspaceSymbols.query ix q
      let dt := (← IO.monoMsNow) - t
      IO.println s!"query {q}: {dt} ms, {hs.size} hits"
      for h in hs.extract 0 5 do
        IO.println s!"  {h.name}  {h.path}:{h.line + 1}"
      go more
    | [] => pure ()
  go rest
  return if (← failed.get) == 0 then 0 else 1

end LeanTests.WorkspaceSymbolsEngine
