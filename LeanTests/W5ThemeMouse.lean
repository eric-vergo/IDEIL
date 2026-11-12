/-
Copyright (c) 2026 Eric Vergo. All rights reserved.
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Menu
import LeanTests.Support

/-!
# Colour theme page by mouse

Checks of mouse control on the colour theme page, run from `LeanTests/Gui.lean`'s
`main`: the list wheel (`wheelTop?`), the picker's wheel / nudges / buttons / title glyphs, the
compact box, the slot action row, `slotAtSample` and `ThemeSlot.ofToken`, `clickable`, the
cells `tests/gui/theme_mouse.txt` presses (`ScriptCells`, 140×40, sidebar, command bar and
chrome on) and the stub backend (hand pointer, a wheel repaint, `[Cancel]`); see
`docs/decisions/WP4-W5-theme-mouse.md`.
-/

namespace W5ThemeMouse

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
  ((s.withBar none (some "on")).withChrome (some "on")).ensureVisible

private def openTE (s : State) : State := (Command.run .openThemeEditor s).1
private def kwIdx : Nat := (ThemeSlot.all.findIdx? (· == .tokKeyword)).getD 0
private def picker (s : State) : Option Picker := s.cur.themeEd.picker
private def prect (s : State) : Rect := (ThemeEditor.pickerRect s (layout s)).getD {}
private def kw (s : State) : Style := s.themeSpec.get .tokKeyword

/-- The cells `tests/gui/theme_mouse.txt` uses (140×40). -/
structure ScriptCells where
  /-- A list cell for the wheel (×7: the list's first row goes 0 → 21, three presses → 9 with the
  Editor slots in the list). -/
  listWheel : Nat × Nat := (40, 20)
  /-- `token.keyword`'s key cell after the wheel. -/
  kwRow : Nat × Nat := (35, 9)
  /-- The action row's `[fg…]`, `[fg=dflt]`, `[bg…]`, `[I]`. -/
  actFg : Nat × Nat := (30, 37)
  /-- The action row's `[fg=dflt]`. -/
  actFgDflt : Nat × Nat := (36, 37)
  /-- The action row's `[bg…]`. -/
  actBg : Nat × Nat := (46, 37)
  /-- The action row's `[I]`. -/
  actI : Nat × Nat := (65, 37)
  /-- The picker (hanging under `token.keyword` on row 9: box at (55, 10)): hue cell 8, the
  `▸` of B, a grid cell, `[OK]`, `[Cancel]`. -/
  hue8 : Nat × Nat := (64, 11)
  /-- The picker's `▸` of the blue field. -/
  bNudge : Nat × Nat := (78, 21)
  /-- A cell of the picker's colour grid. -/
  grid : Nat × Nat := (60, 15)
  /-- The picker's `[OK]`. -/
  ok : Nat × Nat := (57, 23)
  /-- The picker's `[Cancel]`. -/
  cancel : Nat × Nat := (63, 23)
  /-- The sample's `sorry` (line 13) and `theorem` (line 2). -/
  sorry_ : Nat × Nat := (92, 15)
  /-- The sample's `theorem`. -/
  theorem_ : Nat × Nat := (98, 4)
  /-- The title's `✗` of the picker opened from the sample (`token.keyword` back in view). -/
  titleX : Nat × Nat := (93, 16)  -- token.keyword sits 3 rows higher once back in view
  /-- `[Reset]`, the theme tab's `×`. -/
  reset : Nat × Nat := (37, 3)
  /-- The theme tab's `×`. -/
  tabClose : Nat × Nat := (62, 1)

/-- Runs the checks of this module, reporting each through `check`. -/
def run (check : Check) : IO Unit := do
  let s0 := openTE (gui)
  let l0 := layout s0
  let a := ThemeEditor.area l0
  -- 1. the list wheel
  let s0k := (s0.setBuf (s0.buf.setCursor ⟨kwIdx, 0⟩)).setAnchor none
  let top0 := ThemeEditor.listTop s0k a
  let w3 := evs s0k [wheel 40 20, wheel 40 20, wheel 40 20]
  check "W5: wheel ×3 over the list moves its first row, keeps Ln"
    (ThemeEditor.listTop w3 a == top0 + 9 && w3.buf.cur.line == kwIdx && w3.cur.themeEd.wheelTop? ==
        some (top0 + 9))
    s!"{top0} {ThemeEditor.listTop w3 a} {w3.buf.cur.line}"
  let w3far := evs w3 (List.replicate 6 (wheel 40 20))
  check "W5: the wheel shows rows without the selection (no snap back)"
    (!w3far.selInView && ThemeEditor.listTop w3far a > top0 + 9) s!"{ThemeEditor.listTop w3far a}"
  let wup := evs w3 [wheel 40 20 (up := true)]
  check "W5: wheel up" (ThemeEditor.listTop wup a == top0 + 6) ""
  let d1 := keys w3far [.down]
  check "W5: a Down key clears wheelTop?, the selection is visible"
    (d1.cur.themeEd.wheelTop?.isNone && d1.buf.cur.line == kwIdx + 1 && d1.selInView) ""
  let ws := evs s0k [wheel 100 10]
  check "W5: wheel over the sample: nothing"
      (ws.cur.themeEd.wheelTop?.isNone && ws.scrollLine == s0k.scrollLine) ""
  -- 2. the picker: wheel, nudges, buttons, title glyphs
  let p0 := keys s0k [.enter]
  let r := prect p0
  let h0 := (picker p0).map fun p => (ColorPicker.hslNat p.hsl).1
  let ph := evs p0 [wheel (r.x + 1 + 3) (r.y + 1)]
  -- Wheel down lowers a value (wheel up raises it)
  check "W5: wheel down on a hue cell → hue −15"
    ((picker ph).map (fun p => (ColorPicker.hslNat p.hsl).1) == h0.map (fun h => (h + 345) % 360))
        s!"{h0}"
  let gj0 := ((picker p0).map (·.gridCell.2)).getD 0
  let pg := evs p0 [wheel (r.x + 5) (r.y + ColorPicker.gridRow + 2)]
  check "W5: wheel on the grid → the next lightness row"
    ((picker pg).map (fun p => p.hsl.2.2) == some (ColorPicker.gridL (gj0 + 1))) s!"{gj0}"
  let g0 := (kw p0).fg
  let pG := evs p0 [wheel (r.x + 12) (r.y + ColorPicker.fieldRow)]
  let pGs := evs p0 [wheel (r.x + 12) (r.y + ColorPicker.fieldRow) (up := true) (shift := true)]
  check "W5: wheel down on G −1, Shift-wheel-up +16 (F-1, QA7-110)"
    -- Dark 2026 #FF7B72
    (g0 == .rgb 255 123 114 && (kw pG).fg == .rgb 255 122 114 && (kw pGs).fg == .rgb 255 139 114)
    s!"{repr (kw pG).fg} {repr (kw pGs).fg}"
  let pB := evs p0 (click (r.x + 23) (r.y + ColorPicker.fieldRow))
  check "W5: press ▸ of B → +1" ((kw pB).fg == .rgb 255 123 115 && (picker pB).isSome)
      s!"{repr (kw pB).fg}"
  let pR := evs p0 (click (r.x + 1) (r.y + ColorPicker.fieldRow))
  check "W5: press ◂ of R → −1" ((kw pR).fg == .rgb 254 123 114) s!"{repr (kw pR).fg}"
  let pH := evs p0 (click (r.x + 1 + 8) (r.y + 1))  -- green
  let pc := evs pH (click (r.x + 8) (r.y + ColorPicker.buttonRow))
  check "W5: [Cancel] → orig restored, closed"
      ((kw pH).fg != g0 && (kw pc).fg == g0 && (picker pc).isNone) ""
  let pk := evs pH (click (r.x + 2) (r.y + ColorPicker.buttonRow))
  check "W5: [OK] → kept, closed" ((kw pk).fg == (kw pH).fg && (picker pk).isNone) ""
  let pd := evs pH (click (r.x + 20) (r.y + ColorPicker.buttonRow))
  check "W5: [Default] → fg default, closed"
      ((kw pd).fg == .default && (kw pd).bold == (kw p0).bold && (picker pd).isNone) ""
  let pt := evs pH (click (r.x + 35) r.y)
  check "W5: title ✓ applies" ((kw pt).fg == (kw pH).fg && (picker pt).isNone) ""
  check "W5: clickable on nudges, buttons, title glyphs"
    ([(r.x + 1, r.y + ColorPicker.fieldRow), (r.x + 23, r.y + ColorPicker.fieldRow),
          (r.x + 2, r.y + ColorPicker.buttonRow),
      (r.x + 10, r.y + ColorPicker.buttonRow), (r.x + 20, r.y + ColorPicker.buttonRow),
      (r.x + 35, r.y), (r.x + 38, r.y)].all
      fun (c, rr) => ThemeEditor.clickable pH c rr) ""
  -- 3. the compact box (100×24: 13 free rows at most) keeps the flags, has no buttons row
  -- the first slot whose picker gets the compact box at 100×24
  let te24 := openTE (gui 100 24)
  let sm := ((List.range 30).map fun i =>
      keys ((te24.setBuf (te24.buf.setCursor ⟨i, 0⟩)).setAnchor none) [.enter]).find?
    (fun s => (prect s).h == ColorPicker.compactH && (picker s).any (·.field == .fg)) |>.getD te24
  let rs := prect sm
  let fs := render sm.prepareFrame sm.cols sm.rows
  let rowAt (dy : Nat) := fs.rowText (rs.y + dy)
  check "W5: compact box: 13 rows, flags row, no buttons row"
    (rs.h == ColorPicker.compactH && ColorPicker.compactH == 13 &&
        ((rowAt ColorPicker.flagRow).splitOn "[B]old").length > 1 &&
      !(((List.range rs.h).map rowAt).any fun t => (t.splitOn "[Cancel]").length > 1))
      s!"{repr rs} {rowAt ColorPicker.flagRow}"
  let smH := evs sm (click (rs.x + 1 + 8) (rs.y + 1))
  let smX := evs smH (click (rs.x + 38) rs.y)
  let ss (s : State) : Style := s.themeSpec.get s.selectedSlot
  check "W5: compact box: title ✗ cancels"
      ((ss smH).fg != (ss sm).fg && (ss smX).fg == (ss sm).fg && (picker smX).isNone)
    s!"{repr sm.selectedSlot} {repr rs}"
  let fl := evs sm (click (rs.x + 9) (rs.y + ColorPicker.flagRow))
  check "W5: compact box: a flag toggles" ((ss fl).italic != (ss sm).italic) ""
  -- 4. the slot action row
  let ay := ThemeEditor.actionRow a
  let act (dx : Nat) : State := evs s0k (click (a.x + dx) ay)
  let st0 := kw s0k
  check "W5: [fg…] opens the fg picker"
      ((picker (act 2)).any fun p => p.field == .fg && p.slot == .tokKeyword) ""
  check "W5: [bg…] opens the bg picker" ((picker (act 18)).any fun p => p.field == .bg) ""
  check "W5: [fg=dflt]" ((kw (act 8)).fg == .default) ""
  let sb := (s0k.setSlotStyle .tokKeyword { st0 with bg := .rgb 1 2 3 }).1
  check "W5: [bg=dflt]"
      ((kw (evs sb (click (a.x + 24) ay))).bg == .default && (kw sb).bg == .rgb 1 2 3) ""
  check "W5: [B][I][U][R] toggle"
    ((kw (act 34)).bold != st0.bold && (kw (act 37)).italic != st0.italic &&
     (kw (act 40)).underline != st0.underline && (kw (act 43)).reverse != st0.reverse) ""
  check "W5: keyboard D = bg → default" ((kw (keys sb [.char 'D'])).bg == .default) ""
  let tw := ThemeSlot.all.findIdx? (· == .trailingWsBg) |>.getD 0
  let sw := (s0.setBuf (s0.buf.setCursor ⟨tw, 0⟩)).setAnchor none
  let swf := evs sw (click (a.x + 2) ay)
  check "W5: a bg-only slot: [fg…] is inert and not clickable"
    ((picker swf).isNone && !ThemeEditor.clickable sw (a.x + 2) ay &&
        ThemeEditor.clickable sw (a.x + 18) ay) ""
  let fr := render s0k.prepareFrame s0k.cols s0k.rows
  check "W5: the action row is drawn"
      (((fr.rowText ay).splitOn "[fg…] [fg=dflt] [bg…] [bg=dflt] [B][I][U][R]").length > 1)
    (fr.rowText ay)
  -- 5. slotAtSample and ofToken
  match ThemeEditor.sampleGeo a with
  | none => check "W5: sample geometry" false ""
  | some g =>
    let at_ (line c : Nat) := ThemeEditor.slotAtSample s0 l0 (g.rx + g.gw + c) (g.ry + line)
    check "W5: slotAtSample theorem → token.keyword"
        (at_ 1 8 == some .tokKeyword && at_ 11 0 == some .tokKeyword) s!"{repr (at_ 1 8)}"
    check "W5: slotAtSample oops → diagError" (at_ 14 21 == some .diagError) s!"{repr (at_ 14 21)}"
    check "W5: slotAtSample the gutter W of line 12 → diagWarning"
      (ThemeEditor.slotAtSample s0 l0 (g.rx + 4) (g.ry + 11) == some .diagWarning) ""
    check "W5: slotAtSample git mark → gitModified / gitAdded"
      (ThemeEditor.slotAtSample s0 l0 (g.rx + 4) (g.ry + 8) == some .gitModified &&
       ThemeEditor.slotAtSample s0 l0 (g.rx + 4) (g.ry + 9) == some .gitAdded) ""
    check "W5: slotAtSample line numbers → gutterCurrent / gutter"
      (ThemeEditor.slotAtSample s0 l0 (g.rx + 1) (g.ry + 8) == some .gutterCurrent &&
       ThemeEditor.slotAtSample s0 l0 (g.rx + 1) (g.ry + 2) == some .gutter) ""
    check "W5: slotAtSample answer (selected) → selection" (at_ 8 5 == some .selection)
        s!"{repr (at_ 8 5)}"
    check "W5: slotAtSample past the cursor line's end → currentLineBg"
        (at_ 8 40 == some .currentLineBg) ""
    check "W5: slotAtSample sorry → token.sorry, comment, string, number"
      (at_ 12 3 == some .tokSorry && at_ 4 3 == some .tokComment && at_ 6 6 == some .tokString &&
          at_ 8 21 == some .tokNumber)
      s!"{repr (at_ 12 3)} {repr (at_ 4 3)} {repr (at_ 6 6)} {repr (at_ 8 21)}"
    check "W5: slotAtSample the error lens → lensError" (at_ 14 28 == some .lensError)
        s!"{repr (at_ 14 28)}"
    check "W5: slotAtSample warning span comm → diagWarning" (at_ 11 9 == some .diagWarning) ""
    let tsY := g.ivY + 5  -- `⊢ n + 0 = n`
    let rowT := fr.rowText tsY
    let tsX := ((rowT.toList.idxOf? '⊢').getD 0)
    check "W5: slotAtSample ⊢ → infoTurnstile, its goal → infoGoal"
      (ThemeEditor.slotAtSample s0 l0 tsX tsY == some .infoTurnstile &&
       ThemeEditor.slotAtSample s0 l0 (tsX + 2) tsY == some .infoGoal) s!"{tsX} {rowT}"
    check "W5: slotAtSample hyp name → infoHyp, goal header → infoCase"
      (ThemeEditor.slotAtSample s0 l0 tsX (tsY - 1) == some .infoHyp &&
       ThemeEditor.slotAtSample s0 l0 (g.rx + 6) (g.ivY + 3) == some .infoCase) ""
    check "W5: slotAtSample status strip → status, rule → dim"
      (ThemeEditor.slotAtSample s0 l0 (g.rx + 3) g.status.y == some .status &&
       ThemeEditor.slotAtSample s0 l0 g.rule.x (g.ry + 3) == some .dim &&
       ThemeEditor.slotAtSample s0 l0 (g.rx + 3) g.ivY == some .dim) ""
    check "W5: infoview message row → msgWarning"
      (ThemeEditor.infoSlotAt s0.theme 60 6 6 == some .msgWarning) ""
    -- a press on theorem selects token.keyword; a double press opens its picker
    let sp := evs s0 (click (g.rx + g.gw + 8) (g.ry + 1))
    check "W5: press on theorem selects token.keyword (Ln 25)"  -- the Editor slots are in the list
      (sp.selectedSlot == .tokKeyword && sp.buf.cur.line + 1 == 25 && sp.message ==
          "token.keyword — from the sample") sp.message
    let dp := evs s0
        [press (g.rx + g.gw + 8) (g.ry + 1), mouse .release (g.rx + g.gw + 8) (g.ry + 1),
      press (g.rx + g.gw + 8) (g.ry + 1) (clicks := 2)]
    check "W5: double press opens its fg picker"
        ((picker dp).any fun p => p.slot == .tokKeyword && p.field == .fg) ""
    check "W5: clickable: slot row key cell, sample cell; not a blank sample row"
      (ThemeEditor.clickable s0 (a.x + 4) (a.y + 2) &&
          ThemeEditor.clickable s0 (g.rx + g.gw + 8) (g.ry + 1) &&
       !ThemeEditor.clickable s0 (g.rx + 3) (g.ivY + 8)) ""
  let kinds : List Ideil.Lang.Lex.Kind :=
      [.text, .comment, .docComment, .string, .interp, .char, .number, .keyword,
    .hashCommand, .attribute, .sorry, .ident, .symbol, .variable, .property, .function]
  let thms := [Theme.dark, Theme.gui, Theme.dark16, Theme.ofSpec .light {}]
  check "W5: ofToken agrees with Theme.token for every Lex.Kind"
    (kinds.length == 16 && thms.all fun t => kinds.all fun k =>
        ThemeSpec.themeSlot? t (ThemeSlot.ofToken k) == some (t.token k)) ""
  check "W5: ofToken is injective" ((kinds.map ThemeSlot.ofToken).eraseDups.length == 16) ""
  -- 6. the script's cells (tests/gui/theme_mouse.txt), replayed
  let c : ScriptCells := {}
  let pt (p : Nat × Nat) (n : Nat := 1) : Event := press p.1 p.2 (clicks := n)
  let rel (p : Nat × Nat) : Event := mouse .release p.1 p.2
  let tap (p : Nat × Nat) : List Event := [pt p, rel p]
  let t1 := evs s0 (List.replicate 7 (wheel c.listWheel.1 c.listWheel.2))
  let t2 := evs t1 (tap c.kwRow)
  check "script: the wheel ×7 then token.keyword's row"
      (ThemeEditor.listTop t1 a == 21 && t2.selectedSlot == .tokKeyword)
    s!"{ThemeEditor.listTop t1 a} {repr t2.selectedSlot}"
  let t3 := evs t2 (tap c.actFg)
  let r3 := prect t3
  check "script: [fg…] → the picker at (55, 10)"
      ((picker t3).any (·.field == .fg) && r3.x == 55 && r3.y == 10)
    s!"{repr r3}"
  let t4 := evs t3 (tap c.hue8)
  let t5 := evs t4 (tap c.bNudge ++ tap c.bNudge)
  let t6 := evs t5 [wheel c.grid.1 c.grid.2]
  check "script: hue 8 green, ▸ B ×2, the grid wheel"
    ((kw t4).fg == .rgb 114 255 114 && (kw t5).fg == .rgb 114 255 116 && (kw t6).fg != (kw t5).fg)
        s!"{repr (kw t5).fg}"
  let t7 := evs t6 (tap c.ok)
  check "script: [OK] keeps it" ((picker t7).isNone && (kw t7).fg == (kw t6).fg) ""
  let t8 := evs t7 (tap c.actBg)
  let t9 := evs t8 (tap c.cancel)
  check "script: [bg…] then [Cancel]"
      ((picker t8).any (·.field == .bg) && prect t8 == r3 && (picker t9).isNone && kw t9 == kw t7)
      ""
  let t10 := evs t9 (tap c.actFgDflt ++ tap c.actI)
  check "script: [fg=dflt], [I]" ((kw t10).fg == .default && (kw t10).italic != (kw t9).italic) ""
  let t11 := evs t10 (tap c.sorry_)
  check "script: the sample's sorry → token.sorry" (t11.selectedSlot == .tokSorry)
      s!"{repr t11.selectedSlot}"
  let t12 := evs t11 [pt c.theorem_, rel c.theorem_, pt c.theorem_ 2, rel c.theorem_]
  let r12 := prect t12
  check "script: double press on theorem → the picker on token.keyword, ✗ at the pinned cell"
    ((picker t12).any (·.slot == .tokKeyword) && r12.x + 38 == c.titleX.1 && r12.y == c.titleX.2)
        s!"{repr r12}"
  let t13 := evs t12 (tap c.titleX)
  check "script: ✗ cancels" ((picker t13).isNone && kw t13 == kw t11) ""
  let t14 := evs t13 (tap c.reset)
  check "script: [Reset]" (t14.themeSpec == t14.darkPreset) ""
  let fr14 := render t14.prepareFrame t14.cols t14.rows
  let tabRow := fr14.rowText c.tabClose.2
  check "script: the theme tab's × cell" ((fr14.get c.tabClose.2 c.tabClose.1).ch == '×')
    s!"{(List.range 140).filter fun x => (fr14.get c.tabClose.2 x).ch == '×'} {tabRow}"
  let t15 := evs t14 (tap c.tabClose)
  check "script: the × closes the theme tab" (t15.docs.size == 1 && t15.cur.kind == .text)
      s!"{t15.docs.size}"
  -- 7. the stub backend: the hand, a wheel repaint, [Cancel]
  let tr ← Stub.new 140 40
  let tb := Stub.backend tr
  let some sh ← step tb {} { st := s0k } | check "W5 stub: step" false ""; return
  let _ ← Stub.take tr
  check "W5 stub: hand over a slot row and over the sample"
    (shapeAt s0 (a.x + 4) (a.y + 2) == .pointingHand && shapeAt s0 c.theorem_.1 c.theorem_.2 ==
        .pointingHand &&
     shapeAt s0 c.sorry_.1 c.sorry_.2 == .pointingHand) ""
  tr.events.set #[wheel 40 20]
  let some sh ← step tb {} sh | check "W5 stub: wheel step" false ""; return
  let log ← Stub.take tr
  let runs := log.filter (·.startsWith "run ")
  check "W5 stub: a wheel over the list repaints its rows (editor.text scrolled away)"
    (sh.st.cur.themeEd.wheelTop? == some 3 &&
        runs.any (fun l => (l.splitOn " ").getD 2 "" == toString (a.y + 1) &&
      (l.splitOn "editor.gutterCurrent").length > 1)) s!"{runs}"
  let sp := keys sh.st [.enter]
  let rp := prect sp
  tr.events.set #[press (rp.x + 1 + 8) (rp.y + 1), mouse .release (rp.x + 1 + 8) (rp.y + 1),
    press (rp.x + 8) (rp.y + ColorPicker.buttonRow),
    mouse .release (rp.x + 8) (rp.y + ColorPicker.buttonRow)]
  let some sh2 ← step tb {} { sh with st := sp } | check "W5 stub: cancel step" false ""; return
  let some sh2 ← step tb {} sh2 | check "W5 stub: cancel step 2" false ""; return
  let _ ← Stub.take tr
  check "W5 stub: [Cancel] restores #FF7B72"
      ((sh2.st.themeSpec.get sh2.st.selectedSlot).fg == (sp.themeSpec.get sp.selectedSlot).fg &&
    (sp.themeSpec.get sp.selectedSlot).fg == .rgb 0xFF 0x7B 0x72 && (picker sh2.st).isNone)
    s!"{repr sh2.st.selectedSlot} {repr (sh2.st.themeSpec.get sh2.st.selectedSlot).fg}"

end W5ThemeMouse
