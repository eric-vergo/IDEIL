/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# The key codes of the native view

The native view (`c/ideil_native_keys.m`) gets a key event from AppKit with the macOS virtual key
code (`NSEvent.keyCode`, the `kVK_` constants of the Carbon headers). The key words that
`IdeilGui.Keys.decodeEvents` reads carry a GLFW key code (the raylib `KeyboardKey` numbering) in
bits 0..15. This module holds the map from the first code to the second, and which keys repeat while
they are held. The view gets the map one time at start (`encode`) and does only a lookup. Thus the
key policy stays in Lean.

The rows are the table of the GLFW that raylib bundles (`glfwGetKeyScancode` for each GLFW key,
recorded in `tests/fixtures/keys/glfw-cocoa-keycodes.txt`). Thus the native view packs the same key
word for a key as the GLFW hooks of `c/ideil_gui_keys.c`, and the theorems about the key words
(`decode_keyWord`, `decode_charWord`) stay true for both.

The module is pure, so the stub tests cover it (`LeanTests/NativeKeys.lean`).

## Main definitions

* `table`: the rows (macOS key code, GLFW key code).
* `repeats`: the GLFW key codes that give a key word for each auto-repeat of a held key.
* `encode`: the map as 128 little-endian 16-bit entries, with bit 15 set for a key that repeats.
* `lookup`: the GLFW key code of a macOS key code, as the view reads it from `encode`.
-/

namespace IdeilGui.NativeKeys

/-- The rows (macOS virtual key code, GLFW key code), in the order of the macOS code. A macOS
code that is not in the table gives no key word. Letters, digits and symbols are the keys of a US
layout at that position, as in GLFW: the character that a layout gives comes as text. -/
def table : List (Nat × Nat) := [
  (0, 65), (1, 83), (2, 68), (3, 70), (4, 72), (5, 71),
  (6, 90), (7, 88), (8, 67), (9, 86), (10, 161), (11, 66),
  (12, 81), (13, 87), (14, 69), (15, 82), (16, 89), (17, 84),
  (18, 49), (19, 50), (20, 51), (21, 52), (22, 54), (23, 53),
  (24, 61), (25, 57), (26, 55), (27, 45), (28, 56), (29, 48),
  (30, 93), (31, 79), (32, 85), (33, 91), (34, 73), (35, 80),
  (36, 257), (37, 76), (38, 74), (39, 39), (40, 75), (41, 59),
  (42, 92), (43, 44), (44, 47), (45, 78), (46, 77), (47, 46),
  (48, 258), (49, 32), (50, 96), (51, 259), (53, 256), (54, 347),
  (55, 343), (56, 340), (57, 280), (58, 342), (59, 341), (60, 344),
  (61, 346), (62, 345), (64, 306), (65, 330), (67, 332), (69, 334),
  (71, 282), (75, 331), (76, 335), (78, 333), (79, 307), (80, 308),
  (81, 336), (82, 320), (83, 321), (84, 322), (85, 323), (86, 324),
  (87, 325), (88, 326), (89, 327), (90, 309), (91, 328), (92, 329),
  (96, 294), (97, 295), (98, 296), (99, 292), (100, 297), (101, 298),
  (103, 300), (105, 283), (106, 305), (107, 303), (109, 299), (110, 348),
  (111, 301), (113, 304), (114, 260), (115, 268), (116, 266), (117, 261),
  (118, 293), (119, 269), (120, 291), (121, 267), (122, 290), (123, 263),
  (124, 262), (125, 264), (126, 265)]

/-- True for the GLFW key codes that give a key word for each auto-repeat of a held key: Backspace,
Delete, the four arrows, Page Up, Page Down, Enter and Tab (the `repeats` of
`c/ideil_gui_keys.c`). A held letter repeats as text, not as a key word. -/
def repeats (code : Nat) : Bool :=
  code == 259 || code == 261 || (262 ≤ code && code ≤ 265) || code == 266 || code == 267 ||
    code == 257 || code == 258

/-- The GLFW key code of a macOS key code (`none`: no key word). -/
def lookup (mac : Nat) : Option Nat := (table.find? (·.1 == mac)).map (·.2)

/-- The 16-bit entry of a macOS key code `mac < 128`: the GLFW key code, with bit 15 set when the
key repeats; 0 for a code that gives no key word. -/
def entry (mac : Nat) : Nat :=
  match lookup mac with
  | some k => if repeats k then k + 0x8000 else k
  | none => 0

/-- The map for the view: 128 entries (macOS key codes 0..127), each `entry` as two bytes, low byte
first. -/
def encode : ByteArray := Id.run do
  let mut out := ByteArray.emptyWithCapacity 256
  for mac in [0:128] do
    let e := entry mac
    out := (out.push (e % 256).toUInt8).push (e / 256).toUInt8
  return out

/-- The entry for macOS key code `mac` as the view reads it from `bytes` (`encode`): 0 when `mac`
is outside the map. -/
def decodeEntry (bytes : ByteArray) (mac : Nat) : Nat :=
  if mac < 128 && 2 * mac + 1 < bytes.size then
    bytes[2 * mac]!.toNat + 256 * bytes[2 * mac + 1]!.toNat
  else 0

end IdeilGui.NativeKeys
