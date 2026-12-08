/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.NativeView
import LeanTests.Support.Check
import LeanTests.LinkPace

/-!
# The native view, driven through AppKit (`ideil-native-test`)

The program opens the native window hidden (a background instance, `IDEIL_GUI_BACKGROUND=1`:
transparent, off every screen, the app never active),
posts real `NSEvent`s to it (`inject`), lets AppKit dispatch them to the view
(`NativeView.poll`), and checks the words that the view packed:

1. keys: a press of every key of the map gives its key number (GLFW's numbering); the modifiers
   give bits 24 to 27; a repeat gives a word only for a key that repeats; a modifier key gives a
   press when it goes down, also the right one while the left is held, and again after the focus
   went and came back; each word decodes (`Keys.decodeEvents`) to the event that the word's model
   states;
2. text: committed text gives its code points with bit 30, none with Command, Return no text, none
   in AppKit's function-key range U+F700..U+F7FF, while the same block of every other plane is
   text (🟢 and 🟰 among them); the
   grave dead key and E compose `è` in AppKit's text input (on a US or ABC layout; on another the
   composed text is posted), which gives the toggle and a plain `e` (`Keys.undoDeadGrave`);
3. mouse: presses and releases of the three buttons, drags, motion and both wheels give the words
   of `IdeilGui.Mouse` in canvas pixels, and `Mouse.decode` reads them back;
4. the window: its size in device pixels after a resize, the minimum size, the focus, a close
   request, and a subview over the view that takes its own clicks, as a web view's host does;
5. the arrival stamps: the uptime clock of AppKit's event times turns into the trace clock within
   1 µs; each event's time lies between its post and the poll that drained it; the time from
   arrival to the poll is printed (`docs/measurements/native-view.md`);
6. images: ImageIO's decoder gives, for each test image of the repository, the size and the
   fingerprint of the RGBA bytes that stb_image (the decoder IDEiL's images were checked against)
   gives for it; the JPEGs give their known mid-grey; it refuses an image whose header names more
   pixels than its cap (`IDEIL_R_MAX_PIXELS`);
7. the display link's refreshes, driven without a link (`LeanTests/LinkPace.lean`): the pause,
   a frame's wait between a tick's decision to stop and its stop flag, the phase, the cap of a wait,
   the close.

It prints `FAIL: …` lines and a count, and exits with 1 on a failure. Run it from the checkout:
`.lake/build/bin/ideil-native-test`.
-/

namespace NativeViewTest

open Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Result count failIndented)

/-- Posts one test event to the hidden window (the lines of `c/ideil_native_inject.m`, a test
object). The result is `false` when the line is not known, or when the window is not the hidden
one. -/
@[extern "ideil_native_inject"] opaque inject (line : @& String) : IO Bool

/-- Posts the lines, dispatches them, and returns the key words and the mouse words. -/
def drive (lines : List String) : IO (Array UInt32 × Array UInt32) := do
  for l in lines do
    unless ← inject l do throw (IO.userError s!"inject refused: {l}")
  NativeView.poll
  return (← NativeView.keyWords, ← NativeView.mouseWords)

/-- Commits the code points `cps` as an input method does (the view's `insertText:` without a
replacement range), 32 to a call, and returns the key words that the view packed. -/
def commitWords (cps : List Nat) : IO (Array UInt32) := do
  let lines := (List.range ((cps.length + 31) / 32)).map fun i =>
    "commit -1 0 " ++ String.ofList (((cps.drop (32 * i)).take 32).map Char.ofNat)
  return (← drive lines).1

/-- The words `a` are exactly `b`. -/
def same (a b : Array UInt32) : Bool := a == b

/-- The key words of `w` (the text words left out: the text that a key without characters brings
comes from the input source in use, and is checked with explicit characters below). -/
def keysOf (w : Array UInt32) : Array UInt32 := w.filter (· &&& 0x40000000 == 0)

/-- The modifier bits of a key word from the inject lines' bits (1 Shift, 2 Control, 4 Option,
8 Command). -/
def keyMods (m : Nat) : UInt32 :=
  (if m &&& 10 != 0 then 0x1000000 else 0) ||| (if m &&& 1 != 0 then 0x2000000 else 0) |||
    (if m &&& 4 != 0 then 0x4000000 else 0) ||| (if m &&& 8 != 0 then 0x8000000 else 0)

/-- The modifiers that `Keys.decodeEvents` gives for the inject lines' bits. -/
def evMods (m : Nat) : Mods :=
  { ctrl := m &&& 10 != 0, shift := m &&& 1 != 0, alt := m &&& 4 != 0, cmd := m &&& 8 != 0 }

/-- The key and text checks. -/
def keys (ck : String → Bool → String → IO Unit) : IO Unit := do
  for (mac, g) in NativeKeys.table do
    let (w, _) ← drive [s!"key {mac} 0 0"]
    -- AppKit keeps the context-menu key (110) from `keyDown:`: the view never sees it
    let want := if mac == 110 then #[] else #[g.toUInt32]
    ck s!"key: macOS {mac} gives GLFW {g}" (same (keysOf w) want) s!"{w}"
  for m in [1, 2, 4, 8, 3, 13] do
    let (w, _) ← drive [s!"key 123 {m} 0"]
    let want := 263 ||| keyMods m
    ck s!"key: Left with mods {m} packs its bits" (same w #[want]) s!"{w} ≠ {want}"
    let ev := Keys.decodeEvents w
    ck s!"key: Left with mods {m} decodes to its event"
      (ev == #[.key .left (evMods m)]) s!"{repr ev}"
  for (mac, g) in NativeKeys.table do
    let (w, _) ← drive [s!"key {mac} 0 1"]
    let want := if NativeKeys.repeats g then #[g.toUInt32] else #[]
    ck s!"key: a repeat of macOS {mac}" (same (keysOf w) want) s!"{w}"
  let (w, _) ← drive ["flags 56 1", "flags 56 0", "flags 55 8", "flags 55 0"]
  ck "key: Shift and Command press as keys when they go down"
    (same w #[340 ||| keyMods 1, 343 ||| keyMods 8]) s!"{w}"
  let (w, _) ← drive ["flags 56 1", "flags 60 1", "flags 60 1", "flags 56 0"]
  ck "key: a right Shift goes down while the left is held"
    (same w #[340 ||| keyMods 1, 344 ||| keyMods 1]) s!"{w}"
  -- each its own poll: a `focus` line acts at once, a posted event when the poll dispatches it
  let (w1, _) ← drive ["flags 55 8"]
  let _ ← drive ["focus 0"]
  let _ ← drive ["focus 1"]
  let (w2, _) ← drive ["flags 55 8", "flags 55 0"]
  ck "key: after the focus went and came back, Command goes down again"
    (same (w1 ++ w2) #[343 ||| keyMods 8, 343 ||| keyMods 8]) s!"{w1} {w2}"
  let (w, _) ← drive ["keyup 0 0"]
  ck "key: a release gives no word" (w.isEmpty) s!"{w}"
  let (w, _) ← drive ["key 0 0 0 a", "key 0 1 0 A", "key 14 0 0 é"]
  ck "text: committed text gives its code points with bit 30"
    (same w #[65, 0x40000000 ||| 0x61, 65 ||| keyMods 1, 0x40000000 ||| 0x41 ||| keyMods 1,
      69, 0x40000000 ||| 0xE9]) s!"{w}"
  let ev := Keys.decodeEvents w
  ck "text: the words decode to the typed characters"
    ((ev.filterMap fun | .key (.char c) _ => some c | _ => none) == #['a', 'A', 'é'])
    s!"{repr ev}"
  let (w, _) ← drive ["key 0 8 0 a"]
  ck "text: no text with Command, the key word alone" (same w #[65 ||| keyMods 8]) s!"{w}"
  let (w, _) ← drive ["key 36 0 0 \r"]
  ck "text: Return is a key word, not text" (same w #[257]) s!"{w}"
  -- the Character Viewer inserts its symbol without a key event (a posted key event with such
  -- characters gets the layout's letter from AppKit, so the view's insertText: is called directly)
  let (w, _) ← drive ["commit -1 0 🟢🟰"]
  ck "text: 🟢 and 🟰 (U+1F7E2, U+1F7F0) inserted give their code points"
    (same w #[0x4001F7E2, 0x4001F7F0]) s!"{w}"
  -- AppKit's function-key code points are U+F700..U+F7FF only: the same low bits in another plane
  -- (U+1F7E2 🟢, U+1F7F0 🟰, the private use planes) are text
  for p in [0:17] do
    let block := (List.range 256).map (p * 0x10000 + 0xF700 + ·)
    let w ← commitWords block
    let want := if p == 0 then #[] else block.toArray.map (·.toUInt32 ||| 0x40000000)
    ck s!"text: the block U+{Nat.toDigits 16 (p * 0x10000 + 0xF700) |> String.ofList |>.toUpper} \
      {if p == 0 then "is AppKit's function keys: no text" else "is text"}" (same w want)
      s!"{w.size} words, first {w.toList.take 4}"
  let w ← commitWords [0xF6FF, 0xF800]
  ck "text: the code points beside AppKit's function keys are text"
    (same w #[0x4000F6FF, 0x4000F800]) s!"{w}"
  -- the dead key composes in AppKit's text input from the layout: on a US or ABC layout the E
  -- after Option-` brings `è`; on another layout the composed text is posted as it would come
  let us := ["com.apple.keylayout.US", "com.apple.keylayout.ABC"].contains (← NativeView.layout)
  unless us do
    IO.println s!"native view: layout {← NativeView.layout}: the grave dead key's è posted"
  let (w, _) ← drive ["key 50 4 0", if us then "key 14 0 0" else "key 14 0 0 è"]
  let (_, evs) := Keys.undoDeadGrave none 0 (Keys.decodeEvents w)
  ck "text: Option-` then E gives the toggle and a plain e"
    (same w #[96 ||| keyMods 4, 69, 0x40000000 ||| 0xE8] &&
      evs == #[.key (.char '`') { alt := true }, .key (.char 'e') {}]) s!"{w} {repr evs}"

/-- The mouse checks; `s` is the backing scale in percent. -/
def mouse (ck : String → Bool → String → IO Unit) (s : Nat) : IO Unit := do
  let px (v : Nat) : UInt32 := (v * s / 100).toUInt32
  let (_, m) ← drive ["move 30 40 0 0"]
  ck "mouse: a move gives a motion word" (same m #[5 ||| 24, px 30, px 40]) s!"{m}"
  let (_, m) ← drive ["down 10 20 0 0", "up 10 20 0 0", "down 11 21 1 1", "up 11 21 1 1",
    "down 12 22 2 2", "up 12 22 2 2"]
  ck "mouse: press and release of each button, with modifiers"
    (same m #[0, px 10, px 20, 1, px 10, px 20, 8 ||| 32, px 11, px 21, 9 ||| 32, px 11, px 21,
      16 ||| 64, px 12, px 22, 17 ||| 64, px 12, px 22]) s!"{m}"
  let dec := Mouse.decode 1 1 m
  ck "mouse: the words decode to six events at their pixels"
    (dec.size == 6 && dec[0]!.kind == .press && dec[0]!.button == .left &&
      dec[2]!.button == .right && dec[2]!.mods.shift && dec[4]!.button == .middle &&
      dec[4]!.mods.ctrl && dec[1]!.kind == .release && dec[0]!.col == (px 10).toNat) s!"{repr dec}"
  let (_, m) ← drive ["down 50 50 0 0"]
  let (_, m2) ← drive ["drag 60 70 0 0"]
  let (_, m3) ← drive ["up 60 70 0 0"]
  ck "mouse: a drag gives a button drag and a motion word"
    (same m #[0, px 50, px 50] && same m2 #[2, px 60, px 70, 5 ||| 24, px 60, px 70] &&
      same m3 #[1, px 60, px 70]) s!"{m} {m2} {m3}"
  ck "mouse: the decoder keeps the drag and drops its motion"
    ((Mouse.decode 1 1 m2).map (·.kind) == #[.drag]) ""
  -- a wheel word: kind, button 3 (bits 3-4), the size in hundredths of a step (bits 8-23)
  let wheel (k h : Nat) : UInt32 := (k + 24 + h * 256).toUInt32
  let (_, m) ← drive ["wheel 60 70 0 -1 l 0"]
  ck "mouse: a wheel notch is one step down" (same m #[wheel 4 100, px 60, px 70]) s!"{m}"
  let (_, m) ← drive ["wheel 60 70 0 30 p 1"]
  ck "mouse: precise points are 0.1 x points, with the phase"
    (same m #[wheel 3 300, px 60, px 70]) s!"{m}"
  let (_, m) ← drive ["wheel 60 70 20 10 p 2"]
  ck "mouse: both axes make a pair"
    (same m #[wheel 3 100, px 60, px 70, wheel 6 200 ||| Mouse.pairBit, px 60, px 70]) s!"{m}"
  ck "mouse: a pair decodes to its larger axis"
    ((Mouse.decode 1 1 m).map (fun e => (e.kind, e.amount, e.cross)) ==
      #[(.wheelLeft, 200, 100)]) ""
  let _ ← drive ["host 0 0 100 100"]
  let (_, m) ← drive ["down 50 50 0 0", "up 50 50 0 0"]
  let (_, m2) ← drive ["down 150 150 0 0", "up 150 150 0 0"]
  ck "window: a hosted subview takes its own clicks, the view the rest"
    (m.isEmpty && same m2 #[0, px 150, px 150, 1, px 150, px 150]) s!"{m} {m2}"

/-- The window checks: resize, minimum size, focus, a close request. -/
def window (ck : String → Bool → String → IO Unit) : IO Unit := do
  let st ← NativeView.state
  let s := st.scalePct
  NativeView.setSize 900 700
  NativeView.poll
  let st2 ← NativeView.state
  ck "window: a resize to 900 x 700 points is that many device pixels"
    (st2.width == 900 * s / 100 && st2.height == 700 * s / 100 && st2.resizes > st.resizes)
    s!"{repr st2}"
  NativeView.setSize 100 100
  let st3 ← NativeView.state
  ck "window: the minimum size holds" (st3.width == 400 * s / 100 && st3.height == 300 * s / 100)
    s!"{repr st3}"
  let _ ← drive ["focus 1"]
  let f1 := (← NativeView.state).focused
  let _ ← drive ["focus 0"]
  let f0 := (← NativeView.state).focused
  ck "window: the focus follows the key window" (f1 && !f0) s!"{f1} {f0}"
  let _ ← drive ["close"]
  let c1 := (← NativeView.state).closeAsked
  let c2 := (← NativeView.state).closeAsked
  let open' := (← NativeView.state).width > 0
  ck "window: the close button asks once and the window stays" (c1 && !c2 && open')
    s!"{c1} {c2}"

/-- The arrival stamps of `n` key presses, each posted, polled and drained alone: each arrival lies
between its post and its drain. Returns the times from arrival to the drain (ns). -/
def stamps (ck : String → Bool → String → IO Unit) (n : Nat) : IO (Array Nat) := do
  let _ ← NativeView.stamps
  let mut lat : Array Nat := #[]
  let mut bad : Array String := #[]
  for _ in [0:n] do
    let t0 ← IO.monoNanosNow
    let _ ← inject "key 0 0 0 a"
    NativeView.poll
    let w ← NativeView.keyWords
    let st ← NativeView.stamps
    let t1 ← IO.monoNanosNow
    let a := (st[0]?.getD 0).toNat
    if w.size != 2 || a < t0 || a > t1 || st[1]? != some 2 then
      bad := bad.push s!"{t0} {a} {t1} {st}"
    lat := lat.push (t1 - a)
  ck s!"stamps: {n} arrivals each between their post and their drain" bad.isEmpty
    s!"{bad.toList.take 3}"
  return lat

/-- The clock of the arrival stamps: `n` times of the uptime clock turned into the trace clock,
each read between two reads of the trace clock, lie between them within 1 µs. A conversion that
reads the two clocks once each, one after the other, is off by the time its thread stops between
the reads, which is sometimes several µs. -/
def clock (ck : String → Bool → String → IO Unit) (n : Nat) : IO Unit := do
  let mut bad : Array String := #[]
  for _ in [0:n] do
    let t0 ← IO.monoNanosNow
    let a := (← NativeView.uptimeOnTrace).toNat
    let t1 ← IO.monoNanosNow
    if a + 1000 < t0 || a > t1 + 1000 then bad := bad.push s!"{t0} {a} {t1}"
  ck s!"clock: {n} uptime times on the trace clock between the reads around them"
    bad.isEmpty s!"{bad.size}: {bad.toList.take 3}"

/-- The 64-bit FNV-1a hash of `b`: the fingerprint of a decoded image's bytes. -/
def fnv (b : ByteArray) : UInt64 :=
  b.foldl (fun h x => (h ^^^ x.toUInt64) * 0x100000001b3) 0xcbf29ce484222325

/-- The test images of the repository with the width, the height and the `fnv` of the RGBA bytes
(rows from the top, straight alpha) that stb_image decodes them to, recorded from its decoder on
this tree. -/
def stbImages : List (String × Nat × Nat × UInt64) := [
  ("tests/fixtures/img/a.png", 2, 3, 9525755382168399707),
  ("tests/fixtures/img/alpha.png", 64, 48, 8284319024596533029),
  ("tests/fixtures/img/a.gif", 2, 3, 9525755382168399707),
  ("tests/fixtures/img/a.bmp", 2, 3, 9525755382168399707),
  ("tests/fixtures/math/katex-ref/Paths-1x.png", 900, 560, 5913062044943125254),
  ("tests/fixtures/pilean/Example/Figures/Example.divisorGraph.png", 143, 348,
    5529255870880662712),
  ("tests/fixtures/pilean/Example/Figures/Example.circleAnimation.gif", 240, 240,
    4762923606506348945),
  ("tests/fixtures/review/Review/diagram.png", 2, 3, 9525755382168399707),
  ("tests/gui/golden/half_tile.png", 1440, 900, 1436612185773935136)]

/-- The test images of the repository decoded by ImageIO: the sizes and bytes of `stbImages`, the
JPEGs' mid-grey, and the pixel cap. -/
def images (ck : String → Bool → String → IO Unit) : IO Unit := do
  for (f, w', h', fp) in stbImages do
    match ← NativeView.decodeImage (← IO.FS.readBinFile f) with
    | some (w, h, p) =>
      ck s!"image: {f} decodes to stb_image's bytes"
        (w.toNat == w' && h.toNat == h' && p.size == w' * h' * 4 && fnv p == fp)
        s!"{w}x{h} vs {w'}x{h'}, fingerprint {fnv p} vs {fp}"
    | none => ck s!"image: {f} decodes" false ""
  for f in ["tests/fixtures/img/a.jpg", "tests/fixtures/img/b.jpg"] do
    -- each fixture is one DC-only block of level 0: mid-grey
    match ← NativeView.decodeImage (← IO.FS.readBinFile f) with
    | some (w, h, p) =>
      let grey := (List.range 6).all fun i => p[4 * i]! == 128 && p[4 * i + 1]! == 128 &&
        p[4 * i + 2]! == 128 && p[4 * i + 3]! == 255
      ck s!"image: {f} is its mid-grey 2 x 3" (w == 2 && h == 3 && p.size == 24 && grey)
        s!"{w}x{h} {p.toList.take 8}"
    | none => ck s!"image: {f} decodes" false ""
  -- a valid PNG whose header names 8193 x 8193 pixels, one row and column over the cap of 2^26
  let a ← NativeView.decodeImage (← IO.FS.readBinFile "tests/fixtures/img/over-pixel-cap.png")
  ck "image: an image over the decoder's pixel cap is refused" a.isNone s!"{a.isSome}"

end NativeViewTest

open NativeViewTest LeanTests.Support in
/-- Opens the hidden window, runs the checks, prints the arrival-to-poll times and the count. -/
def main : IO UInt32 := do
  let r ← IO.mkRef ({} : Result)
  let ck (name : String) (ok : Bool) (detail : String) : IO Unit :=
    count r name ok fun _ => failIndented name detail
  unless ← IdeilGui.NativeView.open? 800 600 "IDEiL native view test" true do
    IO.eprintln "FAIL: the native window did not open"
    return 1
  IdeilGui.NativeView.poll
  let st ← IdeilGui.NativeView.state
  ck "window: the hidden window is on no screen" (!st.onScreen) s!"{repr st}"
  ck "window: open at 800 x 600 points in device pixels"
    (st.scalePct ≥ 100 && st.width == 800 * st.scalePct / 100 &&
      st.height == 600 * st.scalePct / 100)
    s!"{repr st}"
  keys ck
  mouse ck st.scalePct
  window ck
  clock ck 200000
  let lat ← stamps ck 200
  let sorted := lat.qsort (· < ·)
  let pct (q : Nat) : Nat := sorted[(sorted.size - 1) * q / 100]!
  IO.println s!"arrival to poll (ns, {sorted.size} key presses): median {pct 50} p95 {pct 95} \
    max {pct 100}"
  images ck
  LinkPaceTest.run ck
  IdeilGui.NativeView.close
  let res ← r.get
  IO.println s!"native view: {res.passed} passed, {res.failed} failed{← notComparableNote}"
  return if res.failed == 0 then 0 else 1
