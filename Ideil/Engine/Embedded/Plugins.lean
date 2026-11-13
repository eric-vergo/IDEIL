/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Rt.SharedRuntime

/-!
# Embedded engine: Lake's plugin libraries

`lake setup-file` lists the shared libraries of a file's precompiled imports under `plugins`
(Lake 5; a Verso blueprint chapter lists 14, a Mathlib file none), and Lean's file worker hands
them to the import, which loads each with `Lean.loadPlugin` before reading the `.olean` files. The
compiled code of those packages then runs natively instead of through the interpreter.

A plugin is linked against the toolchain's shared Lean runtime (`@rpath/libleanshared.dylib`,
through `libLake_shared.dylib`). A process that carries the runtime statically, as a Lake
executable does on macOS, cannot host it: `dlopen` fails (no `libleanshared.dylib` on the search
path), and if it found one the plugin would run on a second copy of the runtime, with its own
allocator, task manager and extension registry. The import is therefore given the plugins only
when the process runs on the shared runtime (`hostsPlugins`: the image holding the runtime is
`libleanshared.dylib`, as in the shared-runtime worker `ideil-engine-rt`,
`Ideil.Engine.SharedRuntime`); otherwise they are left out (`pluginsLeftOut` counts them) and the
file is elaborated as before, its precompiled packages interpreted. `linksSharedLean` reads an
executable's Mach-O load commands, for a worker program the supervisor is told to run
(`IDEIL_WORKER_EXE`).

Lean never unloads a plugin and refuses to load one twice, so each is handed to the first import
of the process only (`takePlugins`).

## Main definitions

* `machOLinksSharedLean`: whether a Mach-O header names `libleanshared.dylib` among its
  libraries.
* `linksSharedLean`: the same for an executable file.
* `hostsPlugins`: whether this process runs on the shared runtime.
* `takePlugins`: the plugins an import of this process is given.

## References

* `docs/decisions/WP7-EN7-worker-memory.md`: the measurements with and without plugins.
* `Lean.Server.FileWorker.setupImports` and `Lean.importModules` in the toolchain: how the
  server passes and loads them.
-/

namespace Ideil.Engine.Embedded

/-- The little-endian 32-bit word of `b` at `i` (`0` past the end). -/
def u32le (b : ByteArray) (i : Nat) : Nat :=
  (b.get! i).toNat ||| ((b.get! (i + 1)).toNat <<< 8) ||| ((b.get! (i + 2)).toNat <<< 16) |||
    ((b.get! (i + 3)).toNat <<< 24)

/-- The NUL-terminated string of `b` from `i` (at most to `stop`). -/
def cStringAt (b : ByteArray) (i stop : Nat) : String := Id.run do
  let mut out : ByteArray := .empty
  let mut j := i
  while j < stop && j < b.size && b.get! j != 0 do
    out := out.push (b.get! j)
    j := j + 1
  return String.fromUTF8? out |>.getD ""

/-- Whether the 64-bit Mach-O image whose first bytes are `b` loads `libleanshared.dylib` (a load,
weak-load or re-export command whose library's file name is that). `false` for anything else
(another format, a universal file, a header cut short). -/
def machOLinksSharedLean (b : ByteArray) : Bool := Id.run do
  if b.size < 32 || u32le b 0 != 0xfeedfacf then return false
  let ncmds := u32le b 16
  let stop := min b.size (32 + u32le b 20)
  let mut off := 32
  for _ in [0:ncmds] do
    if off + 12 > stop then return false
    let cmd := u32le b off
    let size := u32le b (off + 4)
    if size < 8 then return false
    -- LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB
    if cmd == 0xc || cmd == 0x80000018 || cmd == 0x8000001f then
      let name := cStringAt b (off + u32le b (off + 8)) (off + size)
      if (System.FilePath.mk name).fileName == some "libleanshared.dylib" then return true
    off := off + size
  return false

/-- Whether the executable `exe` links the shared Lean runtime (`machOLinksSharedLean` of its
first 64 KiB; `false` when it cannot be read). -/
def linksSharedLean (exe : System.FilePath) : IO Bool := do
  try
    let b ← Ideil.Rt.IO.withFd (Ideil.Rt.IO.Fd.openRead exe) (·.readSome 65536)
    return machOLinksSharedLean b
  catch _ => return false

private builtin_initialize hostsRef : IO.Ref (Option Bool) ← IO.mkRef none

/-- Whether this process can load Lake's plugins: it runs on the shared Lean runtime
(`Ideil.Rt.runtimeIsShared`; asked once). -/
def hostsPlugins : IO Bool := do
  if let some h ← hostsRef.get then return h
  let h ← Ideil.Rt.runtimeIsShared
  hostsRef.set (some h)
  return h

/-- The plugins this process has handed to an import. -/
builtin_initialize loadedPlugins : IO.Ref (Array System.FilePath) ← IO.mkRef #[]

/-- How many plugins this process left out because it cannot host them (`hostsPlugins`). -/
builtin_initialize pluginsLeftOut : IO.Ref Nat ← IO.mkRef 0

/-- The plugins of `ps` an import of this process is given: none when the process cannot host
them (counted in `pluginsLeftOut`), else those no earlier import loaded, which count as loaded
from now on. -/
def takePlugins (ps : Array System.FilePath) : IO (Array System.FilePath) := do
  if ps.isEmpty then return #[]
  unless ← hostsPlugins do
    pluginsLeftOut.set ps.size
    return #[]
  loadedPlugins.modifyGet fun done =>
    let fresh := ps.filter (!done.contains ·)
    (fresh, done ++ fresh)

end Ideil.Engine.Embedded
