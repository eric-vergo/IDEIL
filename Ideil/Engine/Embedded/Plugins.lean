/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Rt.IO
import Ideil.Rt.SharedRuntime

/-!
# Embedded engine: the plugin libraries of Lake

`lake setup-file` lists the shared libraries of the precompiled imports of a file under `plugins`
(Lake 5). A chapter of a Verso blueprint lists 14, and a Mathlib file lists none. The file worker of
Lean gives them to the import, which loads each with `Lean.loadPlugin` before it reads the `.olean`
files. The compiled code of those packages then runs natively, not through the interpreter.

A plugin is linked against the shared Lean runtime of the toolchain (`@rpath/libleanshared.dylib`,
through `libLake_shared.dylib`). A process that carries the runtime statically, as a Lake executable
does on macOS, cannot host it. `dlopen` fails (there is no `libleanshared.dylib` on the search
path). If `dlopen` found one, the plugin runs on a second copy of the runtime, with its own
allocator, task manager and extension registry.

Thus, the import gets the plugins only when the process runs on the shared runtime. That is,
`hostsPlugins` is true: the image that holds the runtime is `libleanshared.dylib`, as in the
shared-runtime worker `ideil-engine-rt` (`Ideil.Engine.SharedRuntime`). If not, the plugins are left
out (`pluginsLeftOut` counts them), and the file is elaborated without them, with its precompiled
packages interpreted. `linksSharedLean` reads the Mach-O load commands of an executable, for a
worker program that the supervisor must run (`IDEIL_WORKER_EXE`).

Lean never unloads a plugin and refuses to load one two times. Thus, each plugin goes to the first
import of the process only (`takePlugins`).

A native library that a check runs is one of its inputs. The process keeps the stamp of each library
that it loads, taken before the load (`loadedLibs`). `Embedded.inputs` compares it with the file on
disk: a library rebuilt after the load is code that the process does not run.

## Main definitions

* `machOLinksSharedLean`: a Mach-O header names `libleanshared.dylib` in its libraries.
* `linksSharedLean`: the same for an executable file.
* `hostsPlugins`: this process runs on the shared runtime.
* `takePlugins`: the plugins that an import of this process gets.
* `loadedLibs`, `noteLoaded`: the native libraries that this process loaded, with their stamps.

## References

* `docs/design/engine-worker.md`: the measurements with and without plugins.
* `Lean.Server.FileWorker.setupImports` and `Lean.importModules` in the toolchain: how the server
  gives and loads them.
-/

namespace Ideil.Engine.Embedded

/-- The little-endian 32-bit word of `b` at `i` (`0` past the end). -/
def u32le (b : ByteArray) (i : Nat) : Nat :=
  let byte (k : Nat) : Nat := (b[i + k]?.getD 0).toNat
  byte 0 ||| (byte 1 <<< 8) ||| (byte 2 <<< 16) ||| (byte 3 <<< 24)

/-- The NUL-terminated string of `b` from `i` (at most to `stop`). -/
def cStringAt (b : ByteArray) (i stop : Nat) : String := Id.run do
  let mut out : ByteArray := .empty
  for j in [i:min stop b.size] do
    let c := b[j]?.getD 0
    if c == 0 then break
    out := out.push c
  return String.fromUTF8? out |>.getD ""

/-- True if the 64-bit Mach-O image whose first bytes are `b` loads `libleanshared.dylib`. That is,
it has a load, weak-load or re-export command whose library file name is that. The result is `false`
for all other input (a different format, a universal file, a header that is cut short). -/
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

/-- True if the executable `exe` links the shared Lean runtime (`machOLinksSharedLean` of its first
64 KiB). The result is `false` when it cannot be read. -/
def linksSharedLean (exe : System.FilePath) : IO Bool := do
  match ← Ideil.Rt.IO.readUser exe 65536 (truncate := true) with
  | .ok b _ => return machOLinksSharedLean b
  | _ => return false

private builtin_initialize hostsRef : IO.Ref (Option Bool) ← IO.mkRef none

/-- True if this process can load the plugins of Lake. That is, it runs on the shared Lean runtime
(`Ideil.Rt.runtimeIsShared`, asked one time). -/
def hostsPlugins : IO Bool := do
  if let some h ← hostsRef.get then return h
  let h ← Ideil.Rt.runtimeIsShared
  hostsRef.set (some h)
  return h

/-- The modification time (ns after the Unix epoch), the size and the change time (ns, `ctime`) of a
file. The result is `none` when it cannot be read. -/
def fileTimes (p : System.FilePath) : IO (Option (Nat × Nat × Nat)) := do
  try
    let s ← Ideil.Rt.IO.stat p
    let ns (sec nsec : Nat) : Nat := sec * 1000000000 + nsec
    return some (ns s.mtimeSec s.mtimeNsec, s.size, ns s.ctimeSec s.ctimeNsec)
  catch _ => return none

/-- True if a file with these times (`fileTimes`) can have been written, or put in its place, at
`since` or later. A volume that keeps whole seconds only (Mac OS Extended, or every second one of
them on FAT) gives a time from before the write. So a time without a fraction of a second counts for
the two seconds after it. -/
def writtenSince (since mtimeNs ctimeNs : Nat) : Bool :=
  let last := max mtimeNs ctimeNs
  last ≥ since || (last % 1000000000 == 0 && last + 2000000000 > since)

/-- The modification time (ns after the Unix epoch) and the size of a file. The result is `none`
when it cannot be read. -/
def fileStamp (p : System.FilePath) : IO (Option (Nat × Nat)) :=
  return (← fileTimes p).map fun (mtimeNs, size, _) => (mtimeNs, size)

/-- The native libraries that this process loaded (the `dynlibs` and the plugins of Lake), each with
its stamp (`fileStamp`) as it was before the load. A process loads a library one time and never
again, so a different stamp on disk is code that the process does not run. -/
builtin_initialize loadedLibs : IO.Ref (Array (System.FilePath × Option (Nat × Nat))) ←
  IO.mkRef #[]

/-- Records that this process loaded the library `p`, whose stamp before the load was `stamp`. The
first record of a library stays: a later load of the same file gives the code loaded first. -/
def noteLoaded (p : System.FilePath) (stamp : Option (Nat × Nat)) : IO Unit :=
  loadedLibs.modify fun ls => if ls.any (·.1 == p) then ls else ls.push (p, stamp)

/-- The plugins that this process gave to an import. -/
builtin_initialize loadedPlugins : IO.Ref (Array System.FilePath) ← IO.mkRef #[]

/-- How many plugins this process left out because it cannot host them (`hostsPlugins`). -/
builtin_initialize pluginsLeftOut : IO.Ref Nat ← IO.mkRef 0

/-- The plugins of `ps` that an import of this process gets. The result is none when the process
cannot host them (they are counted in `pluginsLeftOut`). If not, it is the plugins that no earlier
import loaded, which count as loaded from then on, each with its stamp now (`noteLoaded`): the
import loads them after this. -/
def takePlugins (ps : Array System.FilePath) : IO (Array System.FilePath) := do
  if ps.isEmpty then return #[]
  unless ← hostsPlugins do
    pluginsLeftOut.set ps.size
    return #[]
  let fresh ← loadedPlugins.modifyGet fun done =>
    let fresh := ps.filter (!done.contains ·)
    (fresh, done ++ fresh)
  for p in fresh do noteLoaded p (← fileStamp p)
  return fresh

end Ideil.Engine.Embedded
