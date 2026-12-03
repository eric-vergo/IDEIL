/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Compose
import IdeilGui.Script
import Ideil.UI.Composition
import Ideil.UI.Draw.Frame
import LeanTests.PixelChrome
import LeanTests.Support.Check
import LeanTests.Support.TempDir

/-!
# The input method's composition

A stub-suite unit (`docs/design/native-view.md`, "Marked text").

1. The decoder of the view's messages (`IdeilGui.Compose.decode`): a composition among key and
   character words, the last one of a frame, a selection cut to the text, a message cut short, the
   word that withdraws a key that the input method took (and the Alt-` toggle, which stays), the
   Return that commits a composition.
2. The frame (`Ideil.UI.Composition`): the text at the caret with the line moved right, the
   underlines (thick under the selected part), the caret at the end of the selected part, the
   document unchanged; no composition where the editor does not have the caret; a row cut at the
   right edge of the text area.
3. The candidate window's rectangle: on the caret's row, from the selected part to the caret, one
   line high; the caret's cell without a composition.
4. The reducer keeps the event, and the script steps `compose` and `compose-over` make it.
5. A replacement (macOS press-and-hold: `e` held, `é` chosen): the erase message decodes to the
   replacement before the text, a taken key's word is withdrawn when the view's words follow it,
   the editor shows `é`, not `eé`, and one undo step takes the replacement back (a typed Backspace
   and typed text stay two). A composition over the text before the caret is shown in its place,
   and the text stays when the composition ends without a commit. The text before the caret that
   the view gets for the input method's questions. The candidate window at the terminal's cursor.
6. The replacement in the editor deletes exactly its code points before the caret (not to an indent
   stop, not the selection, not past the line's start, two code points of one glyph), in one undo
   step; the quick pick's query takes Backspace keys. A composition over the text before the caret
   hides the cells that the editor draws for it (a tab, a concealed formula, a wide glyph).
7. One predicate decides where the editor takes the text (`State.editorTakesText`): a replacement
   while a chord is pending cancels the chord and keeps the committed text, and on a sample of
   states the input method reads the text before the caret only where the editor takes it.
8. The GUI's loop gives the view Lean's text before the caret after each step with typed text,
   also when the editor dropped the text (a key that ends a chord unbound) and the text did not
   change; steps without input give the view nothing.
9. The GUI counts a move of the caret that came after the last event (a reload by the disk poll)
   before it gives the view its text; with no place for the candidate window
   (the caret out of the view), a move gives the view the empty text and the lower count at once.
-/

namespace InlineCompose

open Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

/-- The words of a composition as the view packs them (`c/ideil_native_mark.m`). -/
def markWords (t : String) (a l : Nat) : Array UInt32 :=
  #[Compose.markWord t.length] ++ (t.toList.map (·.toNat.toUInt32)).toArray ++
    #[a.toUInt32, l.toUInt32]

/-- A character word (bit 30). -/
def charWord (c : Char) : UInt32 := c.toNat.toUInt32 ||| Keys.charBit

/-- The cell text of row `r` of `scr` (continuation cells left out). -/
def rowText (scr : Screen) (r : Nat) : String :=
  String.ofList ((scr.cells.getD r #[]).toList.filter (!·.cont) |>.map (·.ch))

/-- Checks of the decoder. -/
def decoder (check : Check) : IO Unit := do
  check "compose: a composition decodes to its event"
    (Compose.decode (markWords "かなカナ" 2 2) == #[.compose { text := "かなカナ", start := 2, len := 2 }])
    s!"{reprStr (Compose.decode (markWords "かなカナ" 2 2))}"
  check "compose: the key and character words around it decode as before, the composition last"
    (Compose.decode (#[charWord 'a'] ++ markWords "x" 1 0 ++ #[charWord 'b']) ==
      #[.key (.char 'a') {}, .key (.char 'b') {}, .compose { text := "x", start := 1 }]) ""
  check "compose: only the last composition of a frame counts"
    (Compose.decode (markWords "ab" 0 1 ++ markWords "" 0 0) == #[.compose {}]) ""
  check "compose: the selection is cut to the text"
    (Compose.decode (markWords "ab" 9 9) == #[.compose { text := "ab", start := 2, len := 0 }]) ""
  check "compose: a message cut short gives nothing"
    (Compose.decode #[Compose.markWord 3, 'a'.toNat.toUInt32] == #[]) ""
  -- Return while text is marked: its word, the composition's end, the committed text, then the
  -- withdrawal (the input method took the key)
  check "compose: a key the input method took does not reach the key map"
    (Compose.decode (#[257] ++ markWords "" 0 0 ++ #[charWord 'か', Compose.takenWord]) ==
      #[.key (.char 'か') {}, .compose {}]) ""
  check "compose: a key the input method gave back stays"
    (Compose.decode (#[257] ++ markWords "" 0 0 ++ #[charWord '´']) ==
      #[.key .enter {}, .key (.char '´') {}, .compose {}]) ""
  -- the grave dead key's second press: Alt-` is the terminal toggle on every press
  check "compose: Alt-` stays when the input method takes it"
    (Compose.decode (#[96 ||| Keys.altBit] ++ markWords "" 0 0 ++
        #[charWord '`', Compose.takenWord]) ==
      #[.key (.char '`') { alt := true }, .compose {}]) ""
  check "compose: a withdrawal without a key word changes nothing"
    (Compose.decode #[charWord 'a', Compose.takenWord] == #[.key (.char 'a') {}]) ""
  check "compose: the header has bit 31, and no key or character word has it"
    (Compose.markWord 5 == 0x80000005 && Compose.takenWord &&& Compose.msgBit != 0 &&
      Keys.charBit &&& Compose.msgBit == 0) ""
  check "compose: the header counts the code points before the caret that it takes the place of"
    (Compose.decode #[Compose.markWord 1 2, 0x65, 1, 0] ==
        #[.compose { text := "e", start := 1, replaces := 2 }] &&
      Compose.markWord 1 2 == 0x80020001 &&
      Compose.markWord 0xFFFF 0x1FFF &&& (Compose.eraseBit ||| Keys.charBit) == 0) ""

/-- The state of the tests: one document `def a := 1` / `def b := 2` in the pixel chrome, the
caret at 1:1, with the composition `c`. -/
def withComposition (c : Composition) : State :=
  { PixelChrome.guiDocs 1440 900 #["/w/a.lean"] with composition := c }

/-- Checks of the frame and of the candidate window's rectangle. -/
def frames (check : Check) : IO Unit := do
  let s0 := withComposition {}
  let l := layout s0
  let some (row, col) := editorCaret? s0 l
    | check "compose: the editor has a caret" false ""
  let base := render s0 s0.cols s0.rows
  let c : Composition := { text := "かなカナ", start := 2, len := 2 }
  let s := withComposition c
  let scr := Composition.apply s l (render s s.cols s.rows)
  check "compose: the composition at the caret, the line moved right"
    ((rowText scr row).drop col |>.toString.startsWith "かなカナdef a := 1")
    s!"{rowText scr row}"
  check "compose: the cells left of the caret and the other rows do not change"
    (((scr.cells.getD row #[]).extract 0 col == (base.cells.getD row #[]).extract 0 col) &&
      rowText scr (row + 1) == rowText base (row + 1)) ""
  check "compose: a thin underline under the text, a thick one under the selected part"
    (scr.decos.extract base.decos.size scr.decos.size ==
      #[.hline row col 8 .bottom s.theme.editor.fg,
        .hline row (col + 4) 4 .bottom s.theme.editor.fg (thick := true)])
    s!"{reprStr (scr.decos.extract base.decos.size scr.decos.size)}"
  check "compose: the caret at the end of the selected part"
    (scr.cursor == some (row, col + 8)) s!"{scr.cursor}"
  check "compose: the document does not change" (s.cur.buf.lines == s0.cur.buf.lines) ""
  check "compose: no part selected gives no thick underline, and the caret after the text"
    (let s1 := withComposition { text := "ab", start := 2 }
     let f := Composition.apply s1 l (render s1 s1.cols s1.rows)
     f.cursor == some (row, col + 2) &&
       f.decos.extract base.decos.size f.decos.size ==
         #[.hline row col 2 .bottom s.theme.editor.fg])
    ""
  check "compose: not shown when the side bar has the focus"
    (let s1 := { s with focus := .sidebar }
     (Composition.apply s1 l (render s1 s1.cols s1.rows)).decos.size ==
       (render s1 s1.cols s1.rows).decos.size) ""
  -- the row cut at the right edge of the text area: 10 cells, the area to cell 8
  let small := (Screen.blank 10 1).putStr 0 0 "abcdefghij"
  let cut := Composition.splice small 0 2 8 { text := "XY" } .default
  check "compose: cells past the right edge of the text area are not shown, the rest stays"
    (rowText cut 0 == "abXYcdefij") s!"{rowText cut 0}"
  let wide := Composition.splice small 0 6 8 { text := "かな" } .default
  check "compose: a wide glyph cut at the edge is a blank"
    (rowText wide 0 == "abcdefかij") s!"{rowText wide 0}"
  let wide2 := Composition.splice ((Screen.blank 10 1).putStr 0 0 "abcdefかij") 0 1 8
    { text := "X" } .default
  check "compose: a wide glyph of the line moved past the edge is a blank"
    (rowText wide2 0 == "aXbcdef ij" && !((wide2.cells.getD 0 #[]).getD 7 {}).cont)
    s!"{rowText wide2 0}"
  let over := Composition.splice small 0 4 8 { text := "X", start := 1 } .default (cut := 2)
  check "compose: a composition over the cells before the caret takes their place"
    (rowText over 0 == "abXefgh ij" && over.cursor == some (0, 3)) s!"{rowText over 0}"
  -- marked text over the `e` before the caret (press-and-hold, a reconversion): shown in its
  -- place, the document unchanged; the empty composition shows the `e` again
  let se := (Compose.decode #[charWord 'e']).foldl (fun s e => (s.update e).1) s0
  let sm := { se with composition := { text := "é", start := 1, replaces := 1 } }
  let fm := Composition.apply sm l (render sm sm.cols sm.rows)
  check "compose: marked text over the text before the caret is shown in its place"
    (((rowText fm row).drop col).toString.startsWith "édef a := 1" &&
      fm.cursor == some (row, col + 1) && sm.cur.buf.lines[0]? == some "edef a := 1")
    s!"{rowText fm row} {fm.cursor}"
  let (sc, _) := sm.update (.compose {})
  let fc := Composition.apply sc l (render sc sc.cols sc.rows)
  check "compose: a composition over text that ends without a commit leaves the text"
    (sc.cur.buf.lines[0]? == some "edef a := 1" &&
      ((rowText fc row).drop col).toString.startsWith "edef a := 1") s!"{rowText fc row}"
  -- the candidate window: on the caret's row, from the selected part to the caret
  let f := Draw.frame s
  let g := s.pxGeom.get!
  match Composition.rect? s l f, f.cursorPt with
  | some (x, y, w, h), some (cx, cy) =>
    check "compose: the candidate window under the selected part, on the caret's row"
      (y == cy && x + w == cx && w == 4 * g.cellW / 100 && h == g.cellH / 100)
      s!"{x} {y} {w} {h} caret {cx} {cy}"
  | r, p => check "compose: the frame has a caret and a rectangle" false s!"{r} {p}"
  let f0 := Draw.frame s0
  check "compose: without a composition, the rectangle is the caret's cell"
    (match Composition.rect? s0 l f0, f0.cursorPt with
      | some (x, y, w, _), some (cx, cy) => x == cx && y == cy && w == g.cellW / 100
      | _, _ => false) ""
  check "compose: the underlines are chrome ops of the composed frame"
    (f.chrome.size > f0.chrome.size) s!"{f.chrome.size} {f0.chrome.size}"

/-- Checks of the reducer and of the script step. -/
def events (check : Check) : IO Unit := do
  let s0 := withComposition {}
  let c : Composition := { text := "x", start := 1 }
  let (s1, _) := s0.update (.compose c)
  check "compose: the reducer keeps the composition, and the document does not change"
    (s1.composition == c && s1.cur.buf.lines == s0.cur.buf.lines) ""
  check "compose: the script step"
    (match Script.parse "compose 2 2 かなカナ\ncompose 0 0\n" with
      | .ok #[.input #[.compose a], .input #[.compose b]] =>
        a == { text := "かなカナ", start := 2, len := 2 } && b == {}
      | _ => false) ""
  check "compose: the script step of a composition in the place of the code points before the caret"
    (match Script.parse "compose-over 1 1 0 ê\n" with
      | .ok #[.input #[.compose a]] => a == { text := "ê", start := 1, replaces := 1 }
      | _ => false) ""

/-- Checks of the erase message and the text before the caret. -/
def replace (check : Check) : IO Unit := do
  check "compose: an erase word decodes to the replacement before the text"
    (Compose.decode #[Compose.eraseWord 1, charWord 'é'] ==
      #[.replace 1, .key (.char 'é') {}]) ""
  check "compose: erase words among key words keep their places"
    (Compose.decode #[charWord 'a', Compose.eraseWord 2, charWord 'b', 259] ==
      #[.key (.char 'a') {}, .replace 2, .key (.char 'b') {}, .key .backspace {}]) ""
  check "compose: the erase word has bits 31 and 29; no composition header has bit 29"
    (Compose.eraseWord 2 == 0xA0000002 && Compose.markWord 0xFFFF &&& Compose.eraseBit == 0) ""
  -- a key that the input method took while it replaced text: the withdrawal follows the key word
  -- directly (the view holds the input method's words until it knows), so the replacement stays
  check "compose: a taken key's withdrawal before the input method's words removes only the key"
    (Compose.decode (#[50, Compose.takenWord] ++ markWords "" 0 0 ++
        #[Compose.eraseWord 1, charWord 'é']) ==
      #[.replace 1, .key (.char 'é') {}, .compose {}]) ""
  let s0 := withComposition {}
  let typed :=
    (Compose.decode #[charWord 'e']) ++ Compose.decode #[Compose.eraseWord 1, charWord 'é']
  let s1 := typed.foldl (fun s e => (s.update e).1) s0
  check "compose: press-and-hold leaves é, not eé"
    (s1.cur.buf.lines[0]? == some "édef a := 1") s!"{s1.cur.buf.lines[0]?}"
  -- the replacement is one undo step: the first undo gives back `e`, the second the line
  let undo (s : State) : State := (s.update (.key (.ctrl 'z') {})).1
  check "compose: one undo step takes the replacement back, the next the typed letter"
    ((undo s1).cur.buf.lines[0]? == some "edef a := 1" &&
      (undo (undo s1)).cur.buf.lines[0]? == some "def a := 1")
    s!"{(undo s1).cur.buf.lines[0]?} {(undo (undo s1)).cur.buf.lines[0]?}"
  -- typed text after a typed Backspace stays its own step, as without an input method
  let sb := #[Event.key (.char 'a') {}, .key (.char 'b') {}, .key .backspace {},
      .key (.char 'c') {}] |>.foldl (fun s e => (s.update e).1) s0
  check "compose: a typed Backspace, then typed text, are two undo steps"
    ((undo sb).cur.buf.lines[0]? == some "adef a := 1" &&
      (undo (undo sb)).cur.buf.lines[0]? == some "abdef a := 1") s!"{(undo sb).cur.buf.lines[0]?}"
  -- text typed just before the press-and-hold keeps its own step: the replacement starts a new one
  let st := #[Event.key (.char 'a') {}, .key (.char 'b') {}, .key (.char 'e') {}, .replace 1,
      .key (.char 'é') {}] |>.foldl (fun s e => (s.update e).1) s0
  check "compose: typed text, then a replacement at once, are two undo steps"
    (st.cur.buf.lines[0]? == some "abédef a := 1" &&
      (undo st).cur.buf.lines[0]? == some "abedef a := 1" &&
      (undo (undo st)).cur.buf.lines[0]? == some "def a := 1") s!"{(undo st).cur.buf.lines[0]?}"
  let l := layout s1
  check "compose: the text before the caret goes to the view"
    (Composition.before s1 l == "é") s!"{Composition.before s1 l}"
  let (s2, _) := s1.update (.key .endKey)
  check "compose: the text before the caret at the end of the line"
    (Composition.before s2 l == "édef a := 1") s!"{Composition.before s2 l}"
  let long := (List.replicate 100 "ab").foldl (· ++ ·) ""
  let s3 := (long.toList.map fun c => Event.key (.char c) {}).foldl (fun s e => (s.update e).1) s0
  check "compose: at most 64 code points before the caret"
    (Composition.before s3 l == String.ofList (long.toList.drop 136)) s!"{Composition.before s3 l}"
  let (b1, m1) := Composition.beforeMemo s2 l none
  let (b2, m2) := Composition.beforeMemo s2 l m1
  let (b3, _) := Composition.beforeMemo s1 l m2
  check "compose: the memo of the text before the caret gives what before gives"
    (b1 == "édef a := 1" && b2 == b1 && m2.isSome && b3 == "é") s!"{b1} {b2} {b3}"
  -- the line changes under a caret at the same place (Home, then `z`): the memo is not used
  let (_, m4) := Composition.beforeMemo s1 l none
  let s4 := #[Event.key .home {}, .key (.char 'z') {}].foldl (fun s e => (s.update e).1) s1
  let (b4, _) := Composition.beforeMemo s4 l m4
  check "compose: the memo of the text before the caret follows a change of its line"
    (s4.buf.cur.col == s1.buf.cur.col && b4 == "z") s!"{b4}"
  check "compose: no text before the caret where the editor does not have it"
    (Composition.before { s2 with focus := .sidebar } l == "") ""
  -- the terminal panel: the candidate window at its cursor, on the panel's rows
  let t0 := { s0 with panel := { s0.panel with tab := .terminal }, focus := .panel,
                      build := { s0.build with visible := true, scroll := some 0 } }
  let body := Terminal.bodyRect (layout t0)
  let vt := Vt.VtScreen.new body.w body.h |>.feed "$ ".toUTF8
  let t := { t0 with term := { t0.term with vt, alive := true } }
  let tl := layout t
  match Composition.rect? t tl (Draw.frame t), tl.px, Terminal.cursor? t.term body with
  | some (x, y, _, _), some p, some (r, c) =>
    check "compose: the candidate window at the terminal's cursor"
      ((x, y) == p.cellPt (PxFrame.placeTiles (PxFrame.tiles t tl) (t.pxGeom.map (·.cellH)
        |>.getD 0)) c r && c == body.x + 2) s!"{x} {y} cell {r} {c}"
  | r, _, cur => check "compose: the terminal has a cursor and a rectangle" false s!"{r} {cur}"

/-- The events of `t` typed, one character key each. -/
def typeText (t : String) : Array Event := t.toList.toArray.map fun c => .key (.char c) {}

/-- `s` after the events `es`. -/
def after (s : State) (es : Array Event) : State := es.foldl (fun s e => (s.update e).1) s

/-- Checks of the replacement in the editor: exactly the code points before the caret go, whatever
a Backspace key would delete there (an indent stop, the selection, the line break). -/
def replaceExact (check : Check) : IO Unit := do
  let s0 := withComposition {}
  let undo (s : State) : State := (s.update (.key (.ctrl 'z') {})).1
  let line (s : State) (n : Nat) : String := s.cur.buf.lines[n]?.getD ""
  -- in the leading spaces a Backspace key deletes back to a 2-column stop
  let si := after s0 (typeText "    ab" ++ #[.replace 3, .key (.char 'Q') {}])
  check "compose: a replacement in the indent deletes only its code points"
    (line si 0 == "   Qdef a := 1" && si.buf.cur == ⟨0, 4⟩) s!"{line si 0} {reprStr si.buf.cur}"
  check "compose: one undo step gives back the text before a replacement in the indent"
    (line (undo si) 0 == "    abdef a := 1" && line (undo (undo si)) 0 == "def a := 1")
    s!"{line (undo si) 0} {line (undo (undo si)) 0}"
  -- `y` selected from its end: the replacement takes the code point before the caret, not the
  -- selection
  let ss := after s0 (typeText "xy" ++ #[.key .left { shift := true }, .replace 1,
    .key (.char 'Q') {}])
  check "compose: a replacement with a selection deletes the code points before the caret"
    (line ss 0 == "Qydef a := 1" && ss.selection?.isNone) s!"{line ss 0}"
  -- more code points than the caret's column: the line break stays
  let sk := after s0 (#[.key .down {}] ++ typeText "z" ++ #[.replace 3, .key (.char 'Q') {}])
  check "compose: a replacement longer than the caret's column stays on its line"
    (sk.cur.buf.lines.size == s0.cur.buf.lines.size && line sk 0 == "def a := 1" &&
      line sk 1 == "Qdef b := 2")
    s!"{sk.cur.buf.lines}"
  -- a glyph of two code points (a thumb and its skin tone), and one space of the indent
  let se := after s0 (typeText "    👍🏽" ++ #[.replace 3, .key (.char 'é') {}])
  check "compose: a replacement over a glyph of two code points deletes three code points"
    (line se 0 == "   édef a := 1" && line (undo se) 0 == "    👍🏽def a := 1")
    s!"{line se 0} {line (undo se) 0}"
  -- the inputs of the pixel chrome take Backspace keys: the quick pick's query
  let (sq, _) := s0.update (.key (.ctrl 'p') {})
  let sq := after sq (typeText "ab" ++ #[.replace 1, .key (.char 'c') {}])
  check "compose: in the quick pick, the replacement is Backspace keys"
    (match sq.overlay with
      | some (.quickPick q) => q.query == "ac" && line sq 0 == "def a := 1"
      | _ => false) ""

/-- Checks of the one predicate for "the editor takes the text" (`State.editorTakesText`): a
replacement while a chord is pending cancels the chord and keeps the committed text, and where the
input method reads the text before the caret (`Composition.beforeShown`), the replacement deletes
it exactly. -/
def takesText (check : Check) : IO Unit := do
  let s0 := withComposition {}
  let line (s : State) : String := s.cur.buf.lines[0]?.getD ""
  -- `e` typed, then Cmd-K, then the input method replaces the `e` with `é`
  let se := after s0 (typeText "e")
  let sc := after se #[.key (.ctrl 'k') { ctrl := true, cmd := true }]
  check "compose: Cmd-K leaves a chord pending" sc.chord?.isSome ""
  check "compose: with a chord pending, the input method reads the text before the caret"
    (Composition.beforeShown sc (layout sc) && Composition.before sc (layout sc) == "e")
    (Composition.before sc (layout sc))
  let sr := after sc #[.replace 1, .key (.char 'é') {}]
  check "compose: a replacement cancels a pending chord and keeps the committed text"
    (line sr == "édef a := 1" && sr.chord?.isNone) s!"{line sr}"
  -- a sample of states: where `beforeShown` holds, `editorTakesText` holds
  let onKind (k : DocKind) : State := s0.modifyDoc fun d => { d with kind := k }
  let samples : Array (String × State) := #[
    ("editor", s0), ("chord", sc), ("help", { s0 with mode := .help }),
    ("panel", { s0 with focus := .panel }),
    ("quick pick", (s0.update (.key (.ctrl 'p') {})).1),
    ("find", (s0.update (.key (.ctrl 'f') { ctrl := true, cmd := true })).1),
    ("welcome", onKind .welcome), ("library", onKind .library),
    ("theme editor", onKind .themeEditor), ("markdown", onKind (.markdown "/w/a.md"))]
  for (name, s) in samples do
    check s!"compose: the input method reads the text only where the editor takes it ({name})"
      (!Composition.beforeShown s (layout s) || s.editorTakesText) ""
  check "compose: the sample has states with and without the text before the caret"
    (samples.any (fun (_, s) => Composition.beforeShown s (layout s)) &&
      samples.any (fun (_, s) => !Composition.beforeShown s (layout s))) ""

/-- Checks of `Composition.tookText`, the rule by which the count that the native view gets says
whether the editor took the text of a typed code point or of a replacement: typed text and a
replacement that went in count; a key that ends a pending chord unbound, text in the find widget,
and typed text over a selection (more than the code point changes) do not. -/
def tookText (check : Check) : IO Unit := do
  let s0 := withComposition {}
  let took (s : State) (e : Event) : Bool := Composition.tookText s (s.update e).1 e
  let x : Event := .key (.char 'x') {}
  check "taken: a typed code point in the editor" (took s0 x) ""
  let se := after s0 (typeText "ab")
  check "taken: a replacement of the code point before the caret" (took se (.replace 1)) ""
  let sc := after s0 #[.key (.ctrl 'k') { ctrl := true, cmd := true }]
  check "taken: a key that ends a chord unbound is not" (!took sc x && sc.chord?.isSome) ""
  let sf := (s0.update (.key (.ctrl 'f') { ctrl := true, cmd := true })).1
  check "taken: text in the find widget is not" (!took sf x) ""
  -- `b` selected, then `x` typed over it: the line has `x` in the place of `b`
  let ss := after se #[.key .left { shift := true }]
  check "taken: typed text over a selection is not"
    ((after ss #[x]).cur.buf.lines[0]? == some "axdef a := 1" && !took ss x)
    s!"{repr (after ss #[x]).cur.buf.lines[0]?}"
  check "taken: other events are not" (!took s0 (.key .left {}) && !took s0 (.compose {})) ""
  -- the text went in, but in `s'` another tab is active, a copy of this one (the same caret and
  -- line text): only the tab clause says that the text is not in the tab where it was typed
  let other (t : State) : State := { t with docs := t.docs.push t.cur, active := t.docs.size }
  let sx := (s0.update x).1
  let sr := (se.update (.replace 1)).1
  check "taken: typed text that also switches the active tab is not"
    (Composition.tookText s0 sx x && !Composition.tookText s0 (other sx) x)
    s!"{Composition.tookText s0 sx x} {Composition.tookText s0 (other sx) x}"
  check "taken: a replacement that also switches the active tab is not"
    (Composition.tookText se sr (.replace 1) && !Composition.tookText se (other sr) (.replace 1)) ""

/-- Checks of the text before the caret that the GUI's loop gives the native view
(`Backend.setImeRect`, through the stub backend): after a step with typed text the view gets Lean's
text, also when the editor dropped the text (`e` after Cmd-K ends the chord unbound, as in VS Code)
and Lean's text did not change, so the view's copy holds only text in the document; with it goes
the count of the view's text messages that the editor took, which does not grow for the dropped
key and grows by one for each typed code point and each replacement that went in; a step without
such an event gives the view nothing when nothing changed. -/
def beforePush (check : Check) : IO Unit := do
  let (r, b) ← PixelChrome.pxShell 1440 900
  let line (sh : Shell) : String := sh.st.cur.buf.lines[0]?.getD ""
  let pushes : IO (Array String) := return (← Stub.take r).filter (·.startsWith "ime-rect ")
  -- one step with the events `es`
  let stepWith (sh : Shell) (es : Array Event) : IO (Option Shell) := do
    r.events.set es
    IdeilGui.step b {} sh
  let some sh ← stepWith { st := withComposition {} } #[] | check "push: first frame" false ""
  let some sh ← stepWith sh (typeText "ab") | check "push: typed text" false ""
  let typed ← pushes
  check "push: after typed text the view gets the text before the caret and the count taken"
    (typed.back?.any (·.endsWith " 2 ab")) s!"{typed}"
  let some sh ← stepWith sh #[.key (.ctrl 'k') { ctrl := true, cmd := true }]
    | check "push: Cmd-K" false ""
  let _ ← pushes
  let some sh ← stepWith sh (typeText "e") | check "push: the dropped key" false ""
  let dropped ← pushes
  check "push: a key that ends the chord unbound is dropped"
    (line sh == "abdef a := 1" && sh.st.chord?.isNone) s!"{line sh}"
  check "push: after the dropped key the view gets Lean's text again, without the key's text"
    (dropped.size == 1 && dropped.all (·.endsWith " ab")) s!"{dropped}"
  check "push: the count of taken messages does not grow for the dropped key"
    (dropped.all (·.endsWith " 2 ab") && sh.imeTaken == 2) s!"{dropped} {sh.imeTaken}"
  let some sh ← stepWith sh #[.replace 1, .key (.char 'é') {}] | check "push: replacement" false ""
  let replaced ← pushes
  check "push: a replacement and its code point that went in count two"
    (replaced.back?.any (·.endsWith " 4 aé") && sh.imeTaken == 4) s!"{replaced}"
  -- a caret move that no text message made counts as one message not taken: a range that the input
  -- method took at the old caret names other text at the new one
  let some sh ← stepWith sh #[.key .left {}] | check "push: a caret move" false ""
  let moved ← pushes
  check "push: a caret move by a key counts as one message not taken"
    (moved.back?.any (·.endsWith " 3 a")) s!"{moved}"
  let some sh ← stepWith sh #[.key .right {}, .key (.char 'x') {}] | check "push: move, x" false ""
  let typed2 ← pushes
  check "push: a caret move and a typed code point in one step: one not taken, one taken"
    (typed2.back?.any (·.endsWith " 3 aéx")) s!"{typed2}"
  let some sh ← stepWith sh #[] | check "push: a step without input" false ""
  let some _ ← stepWith sh #[] | check "push: a second step without input" false ""
  let idle ← pushes
  check "push: steps without input give the view nothing" idle.isEmpty s!"{idle}"

/-- The stub shell's state on the file `path` as `Document.load` reads it, the caret at the end of
its first line. -/
def onFile (path : System.FilePath) : IO Shell := do
  let (doc, buf) ← Ideil.Core.Document.load path
  let s := { withComposition {} with docs := #[{ buf, doc }], active := 0 }
  return { st := s.setBuf (s.buf.setCursor ⟨0, (s.buf.getLine 0).length⟩) }

/-- Checks of the moves of the caret that the GUI counts before it gives the view its text
(`noteCaret` before `Backend.setImeRect`), and of the text that it gives while the frame has no
place for the candidate window:

* a reload of the file by the disk poll after the step's events (`afterTick`, after their own
  counts) changes the caret's line: the count that the view gets is one lower;
* with the caret scrolled out of the view (no candidate rectangle), File: Revert File changes the
  caret's line: the view gets the empty text and the lower count at once, so a range that the input
  method holds from the old line erases nothing; the caret back in view gives the view the text,
  and the count does not go back up. -/
def movedPush (check : Check) : IO Unit := LeanTests.Support.withTempDir fun dir => do
  let (r, b) ← PixelChrome.pxShell 1440 900
  let pushes : IO (Array String) := return (← Stub.take r).filter (·.startsWith "ime-rect ")
  let stepWith (sh : Shell) (es : Array Event) : IO (Option Shell) := do
    r.events.set es
    IdeilGui.step b {} sh
  let line (sh : Shell) : String := sh.st.cur.buf.lines[0]?.getD ""
  let one := Composition.count 0 1
  -- a reload by the disk poll after the events (`afterTick`): only the count before the push sees
  -- it (the step's events were counted before it)
  let f := dir / "reload.lean"
  IO.FS.writeFile f "abc\n"
  let some sh ← stepWith (← onFile f) #[] | check "moved: first frame" false ""
  let first ← pushes
  IO.FS.writeFile f "abcd\n"
  let some sh ← stepWith { sh with diskCheckAt := 0 } #[] | check "moved: the poll" false ""
  let reload ← pushes
  check "moved: a reload by the disk poll counts one move before the view gets its text"
    (line sh == "abcd" && first.back?.any (·.endsWith " 0 abc") &&
      reload.back?.any (·.endsWith s!" {one} abc")) s!"{first} {reload} {line sh}"
  -- the caret out of the view, then File: Revert File
  let g := dir / "long.lean"
  IO.FS.writeFile g ("abc\n" ++ String.join ((List.range 299).map (s!"line {·}\n")))
  let some sh ← stepWith (← onFile g) #[] | check "moved: first frame" false ""
  let some sh ← stepWith sh (typeText "e") | check "moved: typed text" false ""
  let held ← pushes
  let some sh ← stepWith { sh with st := sh.st.setScrollLine 100 } #[]
    | check "moved: the scroll" false ""
  let scrolled ← pushes
  check "moved: the typed letter goes to the view; a scroll alone gives it nothing"
    (line sh == "abce" && held.back?.any (·.endsWith " 1 abce") && scrolled.isEmpty)
    s!"{held} {scrolled}"
  let some sh ← stepWith sh #[.app (.command .revertFile)] | check "moved: revert" false ""
  let reverted ← pushes
  let two := Composition.count 1 2
  check "moved: a revert with the caret out of the view gives the view no text and the lower count"
    (line sh == "abc" && reverted.size == 1 && reverted.all (·.endsWith s!" {two} "))
    s!"{reverted} {line sh}"
  let some _ ← stepWith { sh with st := sh.st.setScrollLine 0 } #[]
    | check "moved: the scroll back" false ""
  let back ← pushes
  check "moved: the caret back in the view gives the view its text, the count not higher"
    (back.size == 1 && back.all (·.endsWith s!" {two} abc")) s!"{back}"

/-- Checks of the cells that a composition over the text before the caret hides: those that the
editor draws for that text (a tab, a concealed formula), not one per code point. -/
def hiddenCells (check : Check) : IO Unit := do
  -- one line `txt` of a Lean file with the math preview on, the caret at `col`, and the
  -- composition `Z` in the place of the `k` code points before it
  let onLine (txt : String) (col k : Nat) : State :=
    let d : EditorDoc := ({ buf := Ideil.Core.Buffer.ofString txt,
                            doc := { path := "/w/m.lean" } } : EditorDoc).withLang
    let s := { State.ofDoc d 80 24 with mathPreview := true }
    let s := (s.setBuf (s.buf.setCursor ⟨0, col⟩)).prepareFrame
    { s with composition := { text := "Z", start := 1, replaces := k } }
  let shown (s : State) (withIt : Bool) : String :=
    let l := layout s
    let scr := render s s.cols s.rows
    let scr := if withIt then Composition.apply s l scr else scr
    match editorCaret? s l with
    | some (row, _) => ((rowText scr row).drop l.text.x).toString
    | none => ""
  -- `$x^2$` drawn as `x²` (two cells), the caret after `ab`: the composition takes the place of
  -- the formula, the space and `ab`, which the editor draws in five cells
  let sm := onLine "-- $x^2$ ab" 11 8
  check "compose: the formula before the caret is concealed"
    ((shown sm false).startsWith "-- x² ab") (shown sm false)
  check "compose: a composition over a concealed formula hides the cells that the editor draws"
    (Composition.cutCells sm == 5 && (shown sm true).startsWith "-- Z")
    s!"{Composition.cutCells sm} {shown sm true}"
  -- two full-width glyphs before the caret: two code points, four cells
  let sw := onLine "ab漢字" 4 2
  check "compose: a composition over wide glyphs hides their cells"
    (Composition.cutCells sw == 4 && (shown sw true).startsWith "abZ") s!"{Composition.cutCells sw}"
  let st := onLine "a\tb" 3 2
  check "compose: a composition over a tab hides the tab's cells"
    ((shown st true).startsWith "aZ") (shown st true)

/-- The checks of the module. -/
def run (check : Check) : IO Unit := do
  decoder check
  frames check
  events check
  replace check
  replaceExact check
  takesText check
  tookText check
  beforePush check
  movedPush check
  hiddenCells check

end InlineCompose
