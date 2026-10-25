import IdeilNative.Arm64

/-! # IdeilNative.MachO: relocatable Mach-O 64 writer for arm64 (WP-12)

One `MH_OBJECT` with four load commands:
- `LC_SEGMENT_64` (unnamed, as in every relocatable object) holding one section
  `__TEXT,__text` (`S_REGULAR | S_ATTR_PURE_INSTRUCTIONS | S_ATTR_SOME_INSTRUCTIONS`, 4-byte
  alignment) and its relocation entries;
- `LC_BUILD_VERSION` (platform macOS, minos 11.0), so `ld` does not warn about a missing
  platform;
- `LC_SYMTAB`: defined external symbols (`N_SECT | N_EXT`, section 1) sorted by name, then
  undefined external symbols (`N_UNDF | N_EXT`) sorted by name;
- `LC_DYSYMTAB` describing those two groups (no locals, no indirect symbols).

Every `bl` to an undefined symbol gets an `ARM64_RELOC_BRANCH26` (pc-relative, 4 bytes,
extern) against that symbol's index; calls inside the object are already resolved. File layout: header, load commands, `__text`, relocations, symbol table
(8-aligned), string table (8-padded). -/

namespace IdeilNative.MachO
open IdeilNative.Arm64

def pushU32 (b : ByteArray) (v : Nat) : ByteArray :=
  b.push (v % 256).toUInt8 |>.push ((v >>> 8) % 256).toUInt8
    |>.push ((v >>> 16) % 256).toUInt8 |>.push ((v >>> 24) % 256).toUInt8

def pushU64 (b : ByteArray) (v : Nat) : ByteArray :=
  pushU32 (pushU32 b (v % 2 ^ 32)) (v >>> 32)

def pushName16 (b : ByteArray) (s : String) : ByteArray := Id.run do
  let bs := s.toUTF8
  let mut b := b
  for i in [0:16] do b := b.push (if h : i < bs.size then bs[i] else 0)
  pure b

def pad (b : ByteArray) (align : Nat) : ByteArray := Id.run do
  let mut b := b
  while b.size % align != 0 do b := b.push 0
  pure b

def MH_MAGIC_64 := 0xFEEDFACF
def CPU_TYPE_ARM64 := 0x0100000C
def MH_OBJECT := 1
def LC_SEGMENT_64 := 0x19
def LC_SYMTAB := 0x2
def LC_DYSYMTAB := 0xB
def LC_BUILD_VERSION := 0x32
def ARM64_RELOC_BRANCH26 := 2

def write (t : Text) : ByteArray := Id.run do
  -- symbols: defined (sorted) then undefined (sorted)
  let defs := t.syms.qsort (fun a b => a.1 < b.1)
  let defNames := defs.map (·.1)
  let undefs := (t.relocs.foldl (fun (acc : Array String) (_, s) =>
    if defNames.contains s || acc.contains s then acc else acc.push s) #[]).qsort (· < ·)
  let allNames := defNames ++ undefs
  let symIndex (s : String) : Nat := (allNames.findIdx? (· == s)).getD 0
  -- string table: index 0 is the empty name
  let mut strtab := ByteArray.empty.push 0
  let mut strx : Array Nat := #[]
  for n in allNames do
    strx := strx.push strtab.size
    strtab := strtab ++ n.toUTF8 |>.push 0
  strtab := pad strtab 8
  -- layout
  let sizeofcmds := (72 + 80) + 24 + 24 + 80
  let textOff := 32 + sizeofcmds
  let textSize := t.bytes.size
  let relOff := textOff + textSize
  let nreloc := t.relocs.size
  let symOff := (relOff + 8 * nreloc + 7) / 8 * 8
  let nsyms := allNames.size
  let strOff := symOff + 16 * nsyms
  -- mach_header_64
  let mut b := ByteArray.empty
  for v in [MH_MAGIC_64, CPU_TYPE_ARM64, 0, MH_OBJECT, 4, sizeofcmds, 0, 0] do b := pushU32 b v
  -- LC_SEGMENT_64 + section_64
  b := pushU32 (pushU32 b LC_SEGMENT_64) (72 + 80)
  b := pushName16 b ""
  b := pushU64 (pushU64 b 0) textSize          -- vmaddr, vmsize
  b := pushU64 (pushU64 b textOff) textSize    -- fileoff, filesize
  for v in [7, 7, 1, 0] do b := pushU32 b v     -- maxprot, initprot, nsects, flags
  b := pushName16 (pushName16 b "__text") "__TEXT"
  b := pushU64 (pushU64 b 0) textSize          -- addr, size
  for v in [textOff, 2, relOff, nreloc, 0x80000400, 0, 0, 0] do b := pushU32 b v
  -- LC_BUILD_VERSION: platform macOS, minos 11.0, sdk 0, ntools 0
  for v in [LC_BUILD_VERSION, 24, 1, 0x000B0000, 0, 0] do b := pushU32 b v
  -- LC_SYMTAB
  for v in [LC_SYMTAB, 24, symOff, nsyms, strOff, strtab.size] do b := pushU32 b v
  -- LC_DYSYMTAB
  for v in [LC_DYSYMTAB, 80, 0, 0, 0, defs.size, defs.size, undefs.size] do b := pushU32 b v
  for _ in [0:12] do b := pushU32 b 0
  -- __text
  b := b ++ t.bytes
  -- relocations, highest address first (the order llvm-mc writes them)
  for (off, s) in t.relocs.reverse do
    b := pushU32 b off
    b := pushU32 b (symIndex s ||| (1 <<< 24) ||| (2 <<< 25) ||| (1 <<< 27) ||| (ARM64_RELOC_BRANCH26 <<< 28))
  b := pad b 8
  -- nlist_64
  for i in [0:allNames.size] do
    let isDef := i < defs.size
    b := pushU32 b strx[i]!
    b := b.push (if isDef then 0x0F else 0x01)   -- N_SECT|N_EXT or N_UNDF|N_EXT
    b := b.push (if isDef then 1 else 0)          -- n_sect
    b := b.push 0 |>.push 0                       -- n_desc
    b := pushU64 b (if isDef then defs[i]!.2 else 0)
  b := b ++ strtab
  pure b

end IdeilNative.MachO
