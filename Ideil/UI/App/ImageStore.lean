/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Image

/-!
# The bytes of the open image tabs

The GUI draws the picture of an image tab from the bytes that the probe of the shell read and hashed
(`App.Files.probeImage`). It never reads the file a second time. The bytes go through these steps:

1. The probe puts the bytes here under their key (`ImageInfo.textureKey`: the SHA-256 and the
   extension of the format).
2. The backend of the GUI gives them to its texture cache the first time it draws that key
   (`c/ideil_gui_image.c`).
3. The tick of the shell keeps only the keys that an open tab or a running probe still names
   (`retain`).

Thus the picture, the header, the source record and the verdict of the manifest are about the same
bytes.

The store holds one entry for each key, so two tabs of one picture share the entry. Its memory is
the sizes of the files (each at most `ImageSource.maxInput`) for the open tabs.
-/

namespace Ideil.UI.ImageStore

/-- One entry: the key, the probe that read the bytes, the bytes. -/
structure Entry where
  /-- `ImageInfo.textureKey` of the tab. -/
  key : String
  /-- The probe that put the entry (kept until the answer of that probe arrives). -/
  probe : Nat
  /-- The file's bytes as the probe read and hashed them. -/
  bytes : ByteArray

/-- The entries, at most one for each key. The tasks of the probes and the tick of the shell write
them, and the main thread of the GUI reads them. Each access is one atomic `IO.Ref` operation. -/
initialize store : IO.Ref (Array Entry) ← IO.mkRef #[]

/-- Keeps `bytes` under `key`, read by probe `probe` (this replaces an entry of that key). -/
def put (key : String) (probe : Nat) (bytes : ByteArray) : IO Unit :=
  store.modify fun a => (a.filter (·.key != key)).push { key, probe, bytes }

/-- The bytes kept under `key`. -/
def find? (key : String) : IO (Option ByteArray) := do
  return ((← store.get).find? (·.key == key)).map (·.bytes)

/-- Keeps only the entries whose key is in `keys` or whose probe is in `probes`. The time is linear
in the entries times the open image tabs. -/
def retain (keys : Array String) (probes : Array Nat) : IO Unit := do
  if (← store.get).isEmpty then return
  store.modify (·.filter fun e => keys.contains e.key || probes.contains e.probe)

/-- The keys kept (the tests). -/
def keys : IO (Array String) := return (← store.get).map (·.key)

end Ideil.UI.ImageStore
