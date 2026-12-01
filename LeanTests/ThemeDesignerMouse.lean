/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ThDesigner

/-!
# Colour theme designer by mouse

Checks of mouse control on the theme designer, run from `LeanTests/Gui.lean`'s `main`: the list
wheel (`wheelTop?`), the picker's wheel / nudges / buttons / title glyphs, the compact box, the
keys that replaced the slot action row, pointing at the preview (what paints a cell, from the
scene's provenance) and `ThemeSlot.ofToken`, `clickable`, and the stub backend (hand pointer, a
wheel repaint, `[Cancel]`); see `docs/design/theme-designer.md` and
`docs/design/theme-designer.md`.
-/

namespace ThemeDesignerMouse

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)

private def evs (s : State) (es : List Event) : State :=
  es.foldl (fun s e => (update s e).1) s
private def mouse (k : MouseKind) (c r : Nat) (mods : Mods := {}) (clicks := 1) : Event :=
  .mouse { kind := k, button := if k == .press || k == .release then .left else .none, col :=
             c, row := r, mods, clicks }
private def press (c r : Nat) (clicks := 1) : Event := mouse .press c r (clicks := clicks)
private def click (c r : Nat) : List Event := [press c r, mouse .release c r]
private def wheel (c r : Nat) (up := false) (shift := false) : Event :=
  mouse (if up then .wheelUp else .wheelDown) c r (mods := { shift })
private def keys (s : State) (ks : List Key) : State := ks.foldl (fun s k => (updateKey s k).1) s

/-- The GUI state of the script (140×40, sidebar, command bar and chrome on), the sample
fixture open. -/
def gui (cols : Nat := 140) (rows : Nat := 40) : State :=
  let dd : Document := { path := "/tmp/theme_sample.lean", displayName := "theme_sample.lean" }
  let d : EditorDoc := { buf := Buffer.ofString (ThemeEditor.sampleText), doc := dd }
  let s : State := { State.ofDoc d cols rows with isGui := true }
  let s := { s with prefs := { s.prefs with sidebar := true } }.initTheme {}
  ((s.withBar none).withChrome (some "on")).ensureVisible

/-- The designer opened, its preview filled and its jobs run (`ThDesigner.runJobs`): the preview's
map, which says what paints each cell, arrives from a job, and a press on the preview before it
is kept until then (`ThemeEditor.selectAtCell`), so pointing needs the map. -/
private def openTE (s : State) : State :=
  let (s, c1) := Command.run .openThemeEditor s
  let (s, c2) := update s (.focus true)
  ThDesigner.runJobs s (c1 ++ c2)
private def kwIdx : Nat := (ThemeSlot.all.findIdx? (· == .tokKeyword)).getD 0
private def picker (s : State) : Option Picker := s.cur.themeEd.picker
private def prect (s : State) : Rect := (ThemeEditor.pickerRect s (layout s)).getD {}
private def kw (s : State) : Style := s.themeSpec.get .tokKeyword

/-- The host cell where `word` starts inside rectangle `r` of a frame. -/
def findIn (scr : Screen) (r : Rect) (word : String) : Option (Nat × Nat) := Id.run do
  for y in [r.y:r.y + r.h] do
    let t := (List.range r.w).map fun i => (scr.get y (r.x + i)).ch
    let w := word.toList
    for x in [0:r.w] do
      if (t.drop x).take w.length == w then return some (r.x + x, y)
  return none

/-- The design state with `token.keyword` selected (the Syntax page) and the theme fitted. -/
def kwState (s : State) : State := (ThDesigner.withRecipe s).select (.slot .tokKeyword .fg)

/-- The design state on the Workbench page (longer than the list), its first slot selected. -/
def longPage (s : State) : State := s.showPage .workbench

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let s0 := openTE (gui)
  let rg := s0.themeRegions
  let lc := rg.list
  -- 1. the list wheel
  let s0k := kwState s0
  let lw := longPage s0
  let top0 := ThemeEditor.listTop lw rg
  let w3 := evs lw [wheel (lc.x + 4) (lc.y + 5), wheel (lc.x + 4) (lc.y + 5),
    wheel (lc.x + 4) (lc.y + 5)]
  check "wheel ×3 over the list moves its first row, keeps the selection"
    (ThemeEditor.listTop w3 rg > top0 && w3.cur.themeEd.sel == lw.cur.themeEd.sel &&
      w3.cur.themeEd.wheelTop?.isSome)
    s!"{top0} {ThemeEditor.listTop w3 rg}"
  let wup := evs w3 [wheel (lc.x + 4) (lc.y + 5) (up := true)]
  check "theme designer: the wheel up scrolls the list up"
      (ThemeEditor.listTop wup rg < ThemeEditor.listTop w3 rg) ""
  let d1 := evs w3 [.key .down]
  check "a Down key clears wheelTop?, the selection is visible"
    (d1.cur.themeEd.wheelTop?.isNone && (ThemeEditor.selRowY? d1 rg).isSome) ""
  let ws := evs s0k [wheel (rg.preview.x + 5) (rg.preview.y + 5)]
  check "wheel over the preview: nothing"
      (ws.cur.themeEd.wheelTop?.isNone && ws.scrollLine == s0k.scrollLine) ""
  -- 2. the picker: wheel, nudges, buttons, title glyphs
  let p0 := keys s0k [.enter, .enter]
  let r := prect p0
  let h0 := (picker p0).map fun p => (ColorPicker.hslNat p.hsl).1
  let ph := evs p0 [wheel (r.x + 1 + 3) (r.y + 1)]
  -- Wheel down lowers a value (wheel up raises it)
  check "wheel down on a hue cell → hue −15"
    ((picker ph).map (fun p => (ColorPicker.hslNat p.hsl).1) == h0.map (fun h => (h + 345) % 360))
        s!"{h0}"
  let gj0 := ((picker p0).map (·.gridCell.2)).getD 0
  let pg := evs p0 [wheel (r.x + 5) (r.y + ColorPicker.gridRow + 2)]
  check "wheel on the grid → the next lightness row"
    ((picker pg).map (fun p => p.hsl.2.2) == some (ColorPicker.gridL (gj0 + 1))) s!"{gj0}"
  let g0 := (kw p0).fg
  let pG := evs p0 [wheel (r.x + 12) (r.y + ColorPicker.fieldRow)]
  let pGs := evs p0 [wheel (r.x + 12) (r.y + ColorPicker.fieldRow) (up := true) (shift := true)]
  check "wheel down on G −1, Shift-wheel-up +16"
    -- Dark 2026 #FF7B72
    (g0 == .rgb 255 123 114 && (kw pG).fg == .rgb 255 122 114 && (kw pGs).fg == .rgb 255 139 114)
    s!"{repr (kw pG).fg} {repr (kw pGs).fg}"
  let pB := evs p0 (click (r.x + 23) (r.y + ColorPicker.fieldRow))
  check "press ▸ of B → +1" ((kw pB).fg == .rgb 255 123 115 && (picker pB).isSome)
      s!"{repr (kw pB).fg}"
  let pR := evs p0 (click (r.x + 1) (r.y + ColorPicker.fieldRow))
  check "press ◂ of R → −1" ((kw pR).fg == .rgb 254 123 114) s!"{repr (kw pR).fg}"
  let pH := evs p0 (click (r.x + 1 + 8) (r.y + 1))  -- green
  let pc := evs pH (click (r.x + 8) (r.y + ColorPicker.buttonRow))
  check "[Cancel] → orig restored, closed"
      ((kw pH).fg != g0 && (kw pc).fg == g0 && (picker pc).isNone) ""
  let pk := evs pH (click (r.x + 2) (r.y + ColorPicker.buttonRow))
  check "[OK] → kept, closed" ((kw pk).fg == (kw pH).fg && (picker pk).isNone) ""
  let pd := evs pH (click (r.x + 20) (r.y + ColorPicker.buttonRow))
  check "[Default] → fg default, closed"
      ((kw pd).fg == .default && (kw pd).bold == (kw p0).bold && (picker pd).isNone) ""
  let pt := evs pH (click (r.x + 35) r.y)
  check "theme designer: the title tick applies the colour"
      ((kw pt).fg == (kw pH).fg && (picker pt).isNone) ""
  check "clickable on nudges, buttons, title glyphs"
    ([(r.x + 1, r.y + ColorPicker.fieldRow), (r.x + 23, r.y + ColorPicker.fieldRow),
          (r.x + 2, r.y + ColorPicker.buttonRow),
      (r.x + 10, r.y + ColorPicker.buttonRow), (r.x + 20, r.y + ColorPicker.buttonRow),
      (r.x + 35, r.y), (r.x + 38, r.y)].all
      fun (c, rr) => ThemeEditor.clickable pH c rr) ""
  -- 3. the compact box (100×24: 13 free rows at most) keeps the flags, has no buttons row
  -- the first slot of the Editor page whose picker gets the compact box at 100×24
  let te24 := ThDesigner.withRecipe (openTE (gui 100 24))
  let sm := ((ThemeSlot.onTab .editor).toList.map fun k =>
      keys (te24.select (.slot k (ThemeEditor.firstChannel k))) [.enter,
        .enter]).find?
    (fun s => (prect s).h == ColorPicker.compactH && (picker s).any (·.field == .fg)) |>.getD te24
  let rs := prect sm
  let fs := render sm.prepareFrame sm.cols sm.rows
  let rowAt (dy : Nat) := fs.rowText (rs.y + dy)
  check "compact box: 13 rows, flags row, no buttons row"
    (rs.h == ColorPicker.compactH && ColorPicker.compactH == 13 &&
        ((rowAt ColorPicker.flagRow).splitOn "[B]old").length > 1 &&
      !(((List.range rs.h).map rowAt).any fun t => (t.splitOn "[Cancel]").length > 1))
      s!"{repr rs} {rowAt ColorPicker.flagRow}"
  let smH := evs sm (click (rs.x + 1 + 8) (rs.y + 1))
  let smX := evs smH (click (rs.x + 38) rs.y)
  let ss (s : State) : Style := s.themeSpec.get s.selectedSlot
  check "compact box: title ✗ cancels"
      ((ss smH).fg != (ss sm).fg && (ss smX).fg == (ss sm).fg && (picker smX).isNone)
    s!"{repr sm.selectedSlot} {repr rs}"
  let fl := evs sm (click (rs.x + 9) (rs.y + ColorPicker.flagRow))
  check "compact box: a flag toggles" ((ss fl).italic != (ss sm).italic) ""
  -- 4. the keys that replaced the slot action row
  let st0 := kw s0k
  check "Enter, Enter opens the fg picker"
      ((picker p0).any fun p => p.field == .fg && p.slot == .tokKeyword) ""
  let pb := keys s0k [.char 'b', .enter, .enter]
  check "b, Enter, Enter opens the bg picker" ((picker pb).any fun p => p.field == .bg) ""
  check "d = fg → default" ((kw (keys s0k [.char 'd'])).fg == .default) ""
  let sb := (s0k.setSlotStyle .tokKeyword { st0 with bg := .rgb 1 2 3 }).1
  check "D = bg → default" ((kw (keys sb [.char 'D'])).bg == .default && (kw sb).bg ==
    .rgb 1 2 3) ""
  check "theme designer: i and u toggle italic and underline"
      ((kw (keys s0k [.char 'i'])).italic != st0.italic &&
    (kw (keys s0k [.char 'u'])).underline != st0.underline) ""
  let sw := keys (s0.select (.slot .trailingWsBg .bg)) [.enter, .enter]
  check "a bg-only slot: its picker is on the background"
    ((picker sw).any (·.field == .bg)) ""
  -- 5. pointing at the preview and ofToken
  let fr := render s0.prepareFrame s0.cols s0.rows
  match findIn fr rg.preview "theorem" with
  | none => check "the preview shows theorem" false ""
  | some (tx, ty) =>
    let sp := evs s0 (click tx ty)
    check "press on the preview's theorem selects token.keyword, on the hint row"
      (sp.cur.themeEd.sel == .slot .tokKeyword .fg && sp.message.isEmpty &&
        sp.cur.themeEd.hint == "token.keyword · foreground — from the preview")
      s!"{repr sp.cur.themeEd.sel} {sp.cur.themeEd.hint}"
    let dp := evs s0 [press tx ty, mouse .release tx ty, press tx ty (clicks := 2)]
    check "double press opens its card" (dp.cur.themeEd.cardOpen) ""
    check "clickable: a slot row, a preview cell; not the divider"
      (ThemeEditor.clickable s0k (lc.x + 4) ((ThemeEditor.selRowY? s0k rg).getD 0) &&
          ThemeEditor.clickable s0 tx ty && !ThemeEditor.clickable s0 rg.divider.x rg.divider.y)
      ""
  match findIn fr rg.preview "-- a" with
  | none => check "the preview shows the comment" false ""
  | some (cx, cy) =>
    let sc := evs s0 (click (cx + 3) cy)
    check "press on the preview's comment selects token.comment"
      (sc.cur.themeEd.sel == .slot .tokComment .fg) s!"{repr sc.cur.themeEd.sel}"
  let kinds : List Ideil.Lang.Lex.Kind :=
      [.text, .comment, .docComment, .string, .interp, .char, .number, .keyword,
    .hashCommand, .attribute, .sorry, .ident, .symbol, .variable, .property, .function]
  let thms := [Theme.dark, Theme.gui, Theme.dark16, Theme.ofSpec .light {}]
  check "ofToken agrees with Theme.token for every Lex.Kind"
    (kinds.length == 16 && thms.all fun t => kinds.all fun k =>
        ThemeSpec.themeSlot? t (ThemeSlot.ofToken k) == some (t.token k)) ""
  check "theme designer: ofToken gives each token kind its own slot"
      ((kinds.map ThemeSlot.ofToken).eraseDups.length == 16) ""
  -- 6. the stub backend: the hand, a wheel repaint, [Cancel]
  let tr ← Stub.new 140 40
  let tb := Stub.backend tr
  let some sh ← step tb {} { st := lw } | check "stub: step" false ""; return
  let _ ← Stub.take tr
  let (tx, ty) := (findIn fr rg.preview "theorem").getD (0, 0)
  let selY := (ThemeEditor.selRowY? s0k rg).getD 0
  check "stub: hand over a slot row and over the preview"
    (shapeAt s0k (lc.x + 4) selY == .pointingHand && shapeAt s0k tx ty == .pointingHand) ""
  tr.events.set #[wheel (lc.x + 4) (lc.y + 5), wheel (lc.x + 4) (lc.y + 5)]
  let some sh ← step tb {} sh | check "stub: wheel step" false ""; return
  let log ← Stub.take tr
  let runs := log.filter (·.startsWith "run ")
  check "stub: a wheel over the list repaints its rows"
    (sh.st.cur.themeEd.wheelTop?.isSome && runs.any fun l =>
      (l.splitOn " ").getD 2 "" == toString lc.y) s!"{runs.size}"
  let sp := keys s0k [.enter, .enter]
  let rp := prect sp
  tr.events.set #[press (rp.x + 1 + 8) (rp.y + 1), mouse .release (rp.x + 1 + 8) (rp.y + 1),
    press (rp.x + 8) (rp.y + ColorPicker.buttonRow),
    mouse .release (rp.x + 8) (rp.y + ColorPicker.buttonRow)]
  let some sh2 ← step tb {} { sh with st := sp } | check "stub: cancel step" false ""; return
  let some sh2 ← step tb {} sh2 | check "stub: cancel step 2" false ""; return
  let _ ← Stub.take tr
  check "stub: [Cancel] restores #FF7B72"
      ((sh2.st.themeSpec.get .tokKeyword).fg == .rgb 0xFF 0x7B 0x72 &&
    (sp.themeSpec.get .tokKeyword).fg == .rgb 0xFF 0x7B 0x72 && (picker sh2.st).isNone)
    s!"{repr (sh2.st.themeSpec.get .tokKeyword).fg}"

end ThemeDesignerMouse
