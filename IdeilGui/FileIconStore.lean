/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend
import Ideil.UI.FileIcons
import Ideil.Rt.IO

/-!
# The drawn file icons in the mask store

IDEiL's own file icons are drawn by PILean when the app is built (`ideil-art icons`, the Lake target
`ideil-art-icons`) into one file, `file-icons.bin` (`IdeilGui.Raylib.fileIconsPath`: next to the
app, or in the build folder). At start the shell reads it (`parse`), stores each bitmap in the
backend's mask store under its key (`Ideil.UI.FileIcon.key`, `Backend.memPut`), and tells the UI
(`UiMetrics.fileIcons`), whose `PxIcons.iconOp` then draws a `ChromeOp.bitmap` instead of the
Codicon glyph. The store evicts its least recently used masks past its budget, so before each frame
`ensure` puts back what was evicted: when the store's eviction count moved since the last look, it
asks for each icon and stores the missing ones again. A frame's own work is one count comparison.

The file is the build's own, but it is read as untrusted input: it is read as a control file (a
regular file, not a link, at most `maxFileBytes`: `Ideil.Rt.IO.readControl`), and `parse` checks every length
against the bytes that remain and caps the number of entries (`maxEntries`), a key's length
(`maxKey`, under the C store's 64-byte keys) and a bitmap's side (`maxSide`); a file that breaks a
rule stores nothing and the glyphs stay.
-/

namespace IdeilGui.FileIconStore

/-- The most entries a file may hold. -/
def maxEntries : Nat := 1024

/-- The longest key, in bytes. -/
def maxKey : Nat := 63

/-- The largest bitmap side, in pixels. -/
def maxSide : Nat := 256

/-- The largest store file read, in bytes (the set takes about 360 KB). -/
def maxFileBytes : Nat := 16777216

/-- One stored bitmap: its key, its size and its RGBA pixels. -/
structure Entry where
  /-- The mask store's key. -/
  key : String
  /-- Width in pixels. -/
  w : Nat
  /-- Height in pixels. -/
  h : Nat
  /-- Straight-alpha RGBA, row by row. -/
  px : ByteArray

/-- The big-endian 16-bit number at `i` (`none` past the end). -/
def be16? (b : ByteArray) (i : Nat) : Option Nat :=
  if h : i + 1 < b.size then some (b[i].toNat * 256 + b[i + 1].toNat) else none

/-- The entries of a store file (`IdeilArt.FileIcons.store` writes the format): `none` unless the
whole file follows it within the caps. -/
def parse (b : ByteArray) : Option (Array Entry) := do
  if b.size < 10 || b.extract 0 8 != "IDEILFI1".toUTF8 then none
  let n ← be16? b 8
  if n > maxEntries then none
  let mut pos := 10
  let mut out := #[]
  for _ in [0:n] do
    let kl ← be16? b pos
    if kl == 0 || kl > maxKey || pos + 2 + kl > b.size then none
    let key ← String.fromUTF8? (b.extract (pos + 2) (pos + 2 + kl))
    pos := pos + 2 + kl
    let w ← be16? b pos
    let h ← be16? b (pos + 2)
    if w == 0 || h == 0 || w > maxSide || h > maxSide then none
    let len := w * h * 4
    if pos + 4 + len > b.size then none
    out := out.push { key, w, h, px := b.extract (pos + 4) (pos + 4 + len) }
    pos := pos + 4 + len
  if pos != b.size then none
  return out

/-- The entries stored, and the store's eviction count when they were last known to be there. -/
initialize stored : IO.Ref (Array Entry × Nat) ← IO.mkRef (#[], 0)

/-- Store one entry: drawn at its pixel size, `w * 100 / 16` percent device pixels a point. -/
def put (b : Backend) (e : Entry) : IO Unit :=
  b.memPut e.key e.px e.w e.h (e.w * 100 / Ideil.UI.FileIcon.pt)

/-- Reads the file at `path` (`""`: none) and stores its icons; `true` when every entry was
stored. -/
def load (b : Backend) (path : String) : IO Bool := do
  if path.isEmpty then return false
  let bytes ← match ← Ideil.Rt.IO.readControl path maxFileBytes with
    | .ok b => pure b
    | _ => return false
  let some es := parse bytes | return false
  if es.isEmpty then return false
  for e in es do put b e
  let (_, _, ev, _) ← b.memStats
  stored.set (es, ev)
  return true

/-- Before a frame: when the store evicted masks since the last look, the icons it no longer holds
are stored again. -/
def ensure (b : Backend) : IO Unit := do
  let (es, ev0) ← stored.get
  if es.isEmpty then return
  let (_, _, ev, _) ← b.memStats
  if ev == ev0 then return
  for e in es do
    if !(← b.memHas e.key) then put b e
  let (_, _, ev', _) ← b.memStats
  stored.set (es, ev')

end IdeilGui.FileIconStore
