/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Image

/-!
# The bytes of the open image tabs

The GUI draws an image tab's picture from the bytes the shell's probe read and hashed
(`App.Files.probeImage`), never from a second read of the file: the probe puts them here under
their key (`ImageInfo.textureKey`: the SHA-256 and the format's extension), the GUI's backend
hands them to its texture cache the first time it draws that key (`c/ideil_gui_image.c`), and
the shell's tick keeps only the keys an open tab or a running probe still names (`retain`). So
the picture, the header, the source record and the manifest's verdict are about the same bytes.

The store holds one entry per key, so two tabs of one picture share it. Its memory is the files'
sizes (each at most `ImageSource.maxInput`), for the tabs open.
-/

namespace Ideil.UI.ImageStore

/-- One entry: the key, the probe that read the bytes, the bytes. -/
structure Entry where
  /-- `ImageInfo.textureKey` of the tab. -/
  key : String
  /-- The probe that put it (kept while that probe's answer is on its way). -/
  probe : Nat
  /-- The file's bytes as the probe read and hashed them. -/
  bytes : ByteArray

/-- The entries, at most one per key. Written by the probes' tasks and the shell's tick, read by
the GUI's main thread; every access is one atomic `IO.Ref` operation. -/
initialize store : IO.Ref (Array Entry) ← IO.mkRef #[]

/-- Keep `bytes` under `key`, read by probe `probe` (an entry of that key is replaced). -/
def put (key : String) (probe : Nat) (bytes : ByteArray) : IO Unit :=
  store.modify fun a => (a.filter (·.key != key)).push { key, probe, bytes }

/-- The bytes kept under `key`. -/
def find? (key : String) : IO (Option ByteArray) := do
  return ((← store.get).find? (·.key == key)).map (·.bytes)

/-- Keep only the entries whose key is in `keys` or whose probe is in `probes`. Linear in the
entries times the open image tabs. -/
def retain (keys : Array String) (probes : Array Nat) : IO Unit := do
  if (← store.get).isEmpty then return
  store.modify (·.filter fun e => keys.contains e.key || probes.contains e.probe)

/-- The keys kept (the tests). -/
def keys : IO (Array String) := return (← store.get).map (·.key)

end Ideil.UI.ImageStore
