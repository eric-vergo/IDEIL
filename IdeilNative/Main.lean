import Lean
import IdeilNative

/-! `ideil-native`: lower the corpus's IR to arm64 and write `corpus.o` (Mach-O) and
`corpus.s` (its llvm-mc twin), plus the
same code split into `roots.o`/`roots.s` and `helpers.o`/`helpers.s`.

Usage: `ideil-native [outDir] [module]` (defaults `native-test/out`, `Corpus`). The module's
olean is found on Lake's build path `.lake/build/lib/lean`. Lowered functions: `Corpus.f1` ..
`Corpus.f20` plus every function of the module they call (transitively); each `Corpus.x.y`
becomes the global symbol `_n_x_y`. -/

open Lean IdeilNative

def symName (modName : Name) (n : Name) : String :=
  let s := n.toString
  let pre := modName.toString ++ "."
  "_n_" ++ ((if s.startsWith pre then (s.drop pre.length).toString else s).replace "." "_")

def main (args : List String) : IO UInt32 := do
  let outDir : System.FilePath := args.getD 0 "native-test/out"
  let modName : Name := (args.getD 1 "Corpus").toName
  initSearchPath (← findSysroot) [".lake/build/lib/lean"]
  let t0 ← IO.monoMsNow
  let env ← importModules #[{ module := modName }] {}
  let t1 ← IO.monoMsNow
  let roots := (List.range 20).map fun i => modName ++ Name.mkSimple s!"f{i+1}"
  -- transitive closure over calls into the same module
  let inModule (n : Name) : Bool := modName.isPrefixOf n && (IR.findEnvDecl env n).isSome
  let mut todo := roots.toArray
  let mut seen : Array Name := #[]
  while h : todo.size > 0 do
    let n := todo.back
    todo := todo.pop
    if seen.contains n then continue
    seen := seen.push n
    if let some d := IR.findEnvDecl env n then
      for c in Lower.callees d do
        if inModule c && !seen.contains c then todo := todo.push c
  let order := roots.toArray ++ (seen.filter (!roots.contains ·)).qsort (·.toString < ·.toString)
  let symOf (n : Name) : Option String := if order.contains n then some (symName modName n) else none
  let mut codes := #[]
  let mut failed := 0
  for n in order do
    match IR.findEnvDecl env n with
    | none => IO.println s!"{n}: no IR decl"; failed := failed + 1
    | some d =>
      match Lower.lowerDecl symOf d with
      | .error e => IO.println s!"lower error: {e}"; failed := failed + 1
      | .ok f =>
        match Arm64.selectFn f with
        | .error e => IO.println s!"isel error: {e}"; failed := failed + 1
        | .ok c =>
          IO.println s!"lowered {n} -> {f.sym}: {f.params.size} params, {f.blocks.size} blocks, {f.nregs} vregs, {c.insts.filter (·.size > 0) |>.size} instructions"
          codes := codes.push c
  -- the typed rejection path, on decls of the same module that are outside the subset
  for n in [modName ++ `f1._boxed, modName ++ `f14._boxed] do
    if let some d := IR.findEnvDecl env n then
      match Lower.lowerDecl symOf d with
      | .error e => IO.println s!"rejected (expected): {e}"
      | .ok _ => IO.println s!"{n}: unexpectedly lowered"; failed := failed + 1
  IO.FS.createDirAll outDir
  let emitObj (base : String) (cs : Array Arm64.FnCode) : IO Arm64.Text := do
    let text ← match Arm64.assemble cs with
      | .ok t => pure t
      | .error e => throw <| IO.userError s!"assemble {base}: {e}"
    IO.FS.writeBinFile (outDir / s!"{base}.o") (MachO.write text)
    IO.FS.writeFile (outDir / s!"{base}.s") text.asm
    pure text
  let text ← emitObj "corpus" codes
  -- the same code as two objects: roots (f1..f20) and their helpers, so that every
  -- root -> helper call goes through an ARM64_RELOC_BRANCH26 resolved by `ld`
  let rootSyms := roots.map (symName modName)
  let split ← emitObj "roots" (codes.filter (rootSyms.contains ·.sym))
  let _ ← emitObj "helpers" (codes.filter (!rootSyms.contains ·.sym))
  let t2 ← IO.monoMsNow
  IO.println s!"ideil-native: {codes.size} functions, {text.bytes.size} bytes of __text, {text.relocs.size} relocations (roots.o + helpers.o split: {split.relocs.size}); import {t1 - t0} ms, lower+encode+write {t2 - t1} ms"
  pure (if failed == 0 then 0 else 1)
