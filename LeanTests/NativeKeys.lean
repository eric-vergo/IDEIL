/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Keys
import IdeilGui.NativeKeys
import LeanTests.Support.Check

/-!
# The key map of the native view

Run from `LeanTests/Gui.lean`'s `main` (`docs/design/native-view.md`).

1. Every row of `IdeilGui.NativeKeys.table` is a row of GLFW's recorded map
   (`tests/fixtures/keys/glfw-cocoa-keycodes.txt`), and every row of that map is in the table: the
   native view packs GLFW's key number for every key.
2. No two macOS key codes give one GLFW key code, and at the level of editor keys only Return and
   the keypad's Enter give the same key (`.enter`).
3. The named keys give their editor keys, and a letter with Control or Command gives `.ctrl`.
4. `encode` round-trips: each of the 128 entries is the row's code (bit 15 for a key that repeats,
   exactly the keys of `repeats`), 0 for a code without a row; and the map the view decodes
   (`decodeEntry`) is GLFW's recorded map key for key, the context-menu key 110 as 348 among them,
   which a hidden instance cannot be sent.
5. The grave dead key: the words that the view packs for Option-` and then E with the composed `è`
   give the terminal toggle and a plain `e` after `Keys.undoDeadGrave`; a second Option-` brings a
   backtick that `decodeEvents` drops.
-/

namespace NativeKeys

open Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The rows of the recorded map of GLFW (comment lines start with `#`). -/
def fixtureRows (text : String) : List (Nat × Nat) :=
  (text.splitOn "\n").filterMap fun l =>
    match (l.trimAscii.toString.splitOn " ").filter (· ≠ "") with
    | [a, b] => if l.startsWith "#" then none else
        match a.toNat?, b.toNat? with
        | some m, some g => some (m, g)
        | _, _ => none
    | _ => none

/-- The editor key of macOS key code `mac` through the table (`ctrl`: Control or Command held). -/
def editorKey (mac : Nat) (ctrl : Bool) : Option Key :=
  (NativeKeys.lookup mac).bind (Keys.ofKeyCode · ctrl)

/-- The named keys of the Carbon key codes and the editor key each must give without modifiers. -/
def named : List (Nat × Key) :=
  [(53, .esc), (36, .enter), (76, .enter), (48, .tab), (51, .backspace), (117, .delete),
   (123, .left), (124, .right), (125, .down), (126, .up), (116, .pageUp), (121, .pageDown),
   (115, .home), (119, .endKey), (114, .insert), (122, .fn 1), (120, .fn 2), (99, .fn 3),
   (118, .fn 4), (96, .fn 5), (97, .fn 6), (98, .fn 7), (100, .fn 8), (101, .fn 9),
   (109, .fn 10), (103, .fn 11), (111, .fn 12)]

/-- The letters in the order of their Carbon key codes (`kVK_ANSI_A` = 0 …). -/
def letters : List (Nat × Char) :=
  [(0, 'a'), (1, 's'), (2, 'd'), (3, 'f'), (4, 'h'), (5, 'g'), (6, 'z'), (7, 'x'), (8, 'c'),
   (9, 'v'), (11, 'b'), (12, 'q'), (13, 'w'), (14, 'e'), (15, 'r'), (16, 'y'), (17, 't'),
   (31, 'o'), (32, 'u'), (34, 'i'), (35, 'p'), (37, 'l'), (38, 'j'), (40, 'k'), (45, 'n'),
   (46, 'm')]

/-- The modifier bits of a key word, as the view packs them: 24 Control or Command, 25 Shift,
26 Option, 27 Command. -/
def mods (ctrl shift alt cmd : Bool) : UInt32 :=
  (if ctrl || cmd then 0x1000000 else 0) ||| (if shift then 0x2000000 else 0) |||
    (if alt then 0x4000000 else 0) ||| (if cmd then 0x8000000 else 0)

/-- The checks of the module (`fixture`: the text of the recorded map). -/
def checks (check : Check) (fixture : String) : IO Unit := do
  let fx := fixtureRows fixture
  let t := NativeKeys.table
  check "native keys: the recorded map of GLFW has rows" (fx.length > 100) s!"{fx.length} rows"
  for (m, g) in t do
    check s!"native keys: row {m} → {g} is GLFW's" (fx.contains (m, g)) ""
  for (m, g) in fx do
    check s!"native keys: GLFW's row {m} → {g} is in the table" (t.contains (m, g)) ""
  let codes := t.map (·.2)
  check "native keys: no two macOS codes give one GLFW code"
    (codes.eraseDups.length == codes.length)
    s!"{codes.length} rows, {codes.eraseDups.length} codes"
  check "native keys: macOS codes are distinct and below 128"
    ((t.map (·.1)).eraseDups.length == t.length && t.all (·.1 < 128)) ""
  for ctrl in [false, true] do
    let keyed := t.filterMap fun (m, _) => (editorKey m ctrl).map (m, ·)
    let shared := keyed.filter fun (m, k) => keyed.any fun (m', k') => m' != m && k' == k
    check s!"native keys: only Return and keypad Enter share an editor key (ctrl {ctrl})"
      (shared.map (·.1) == [36, 76]) s!"{repr shared}"
  for (m, k) in named do
    check s!"native keys: macOS {m} gives {repr k}" (editorKey m false == some k)
      s!"{repr (editorKey m false)}"
  for (m, c) in letters do
    check s!"native keys: macOS {m} with Control gives Ctrl-{c}"
      (editorKey m true == some (.ctrl c) && editorKey m false == none) ""
  let enc := NativeKeys.encode
  check "native keys: the map is 128 two-byte entries" (enc.size == 256) s!"{enc.size}"
  for m in [0:128] do
    let e := NativeKeys.decodeEntry enc m
    let want := match NativeKeys.lookup m with
      | some g => g + (if NativeKeys.repeats g then 0x8000 else 0)
      | none => 0
    check s!"native keys: entry {m} round-trips" (e == want) s!"{e} ≠ {want}"
  -- the map the view reads, pinned to GLFW's recorded rows through the view's own decoder: every
  -- key of the map, the context-menu key (110) among them, which no hidden run can deliver
  let decoded (m : Nat) : Nat := NativeKeys.decodeEntry enc m % 0x8000
  let wrong := (List.range 128).filter fun m =>
    decoded m != ((fx.find? (·.1 == m)).map (·.2)).getD 0
  check "native keys: the view's decoded map is GLFW's recorded map, key for key"
    wrong.isEmpty s!"{wrong.map fun m => (m, decoded m)}"
  check "native keys: the view decodes macOS 110 (the context-menu key) as GLFW 348"
    (decoded 110 == 348 && fx.contains (110, 348)) s!"{decoded 110}"
  let rep := t.filter fun (_, g) => NativeKeys.repeats g
  check "native keys: the repeating keys are Backspace, Delete, the arrows, the pages, Return, Tab"
    ((rep.map (·.1)).mergeSort == [36, 48, 51, 116, 117, 121, 123, 124, 125, 126]) s!"{rep}"
  -- the grave dead key on a US layout: Option-` (a key word, no text), then E brings `è`
  let grave := (NativeKeys.lookup 50).getD 0
  let e := (NativeKeys.lookup 14).getD 0
  let words : Array UInt32 :=
    #[grave.toUInt32 ||| mods false false true false, e.toUInt32, 0xE8 ||| 0x40000000]
  let (since, evs) := Keys.undoDeadGrave none 0 (Keys.decodeEvents words)
  check "native keys: Option-` then è is the terminal toggle and a plain e"
    (since.isNone && evs == #[.key (.char '`') { alt := true }, .key (.char 'e') {}]) s!"{repr evs}"
  let twice : Array UInt32 := #[grave.toUInt32 ||| mods false false true false, 0x60 ||| 0x40000000]
  check "native keys: a second Option-` drops the backtick it composes"
    (Keys.decodeEvents twice == #[.key (.char '`') { alt := true }])
    s!"{repr (Keys.decodeEvents twice)}"

/-- Runs the checks on the recorded map of the checkout. -/
def run (check : Check) : IO Unit := do
  let p : System.FilePath := "tests" / "fixtures" / "keys" / "glfw-cocoa-keycodes.txt"
  let text ← if ← p.pathExists then IO.FS.readFile p else pure ""
  checks check text

end NativeKeys
