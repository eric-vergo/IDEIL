/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.ThemeEditor.Tray
import Ideil.UI.RowScroll

/-!
# The theme designer's keys and mouse

Keys with the designer focused (before the key map, which never sees them):

- `1`–`9`, `[` `]`: pages; `↑` `↓`: rows of the page; `Enter` opens the selection's card, again
  opens the colour picker on it; `Esc` stops stepping, closes the card, else closes the tab;
- `v`: hide the list column (wide) or swap the list for the preview (narrow);
- `t` / `T`: step through the preview's regions in reading order, the probe line following;
  `Enter` selects what is stepped to; `b`: the probed element's background instead of its
  foreground (or the selected slot's other channel);
- `r` reset the slot to its rule, `p` pin or unpin it, `l` link it to the value it follows (or
  unlink it), `g` go to that value ("go to source"), `f` fix the selected value's worst failing pair
  (lightness only, never a pin; on the other side of the surface when its own side cannot reach
  the target), `a` fix every failing pair on the page the same way;
- `z` / `Z` undo / redo, `s` / `S` next / previous scene, `Ctrl-S` save;
- `c`: the colour-blindness view, not available yet;
- `m`: the Mode switch, the other mode shown and edited, live (generated from this one the first
  time); `o` generates the other mode again from this one; `M` follows the macOS appearance with
  this pair, or stops; `P` the Pair view, the scene in both modes side by side;
- `i` / `u` toggle italic / underline, `d` / `D` the foreground / background to the default colour.

The mouse: a press on a toolbar button runs it, on a page pill shows the page, on a row selects it
(twice: opens its card), on the preview selects what paints the element there (twice: its card), on
a seed chip selects the seed, on one of the card's controls runs it (and its close button closes
it); in the GUI a press on one of the card's OKLCH strips sets that component of the colour, its
`◂ ▸` nudge it. Inside the colour picker a press acts there, outside it closes it. Pointer motion
over the preview moves the probe line to the element under it. The wheel scrolls the list and turns
the picker's values.

Every message of the designer goes to its hint row; it raises no toast.
-/

namespace Ideil.UI

namespace ThemeEditor

open Ideil.Core Ideil.Term ThemePreview ThemeRules

/-- A `boxW`-wide box hanging from row `ay` (column `ax`) of the area `a`: below or above the row
(`Hover.place`); the whole box when 14 rows are free there, else the compact one; when not even
that fits, inside the area over the row, cut to the area. -/
def placeBox (a : Rect) (ax ay : Nat) : Rect :=
  if a.isEmpty || ay < a.y || ay ≥ a.y + a.h then {} else
  let below := a.y + a.h - (ay + 1)
  let above := ay - a.y
  let free := max below above
  let h := if free ≥ ColorPicker.boxH then ColorPicker.boxH else ColorPicker.compactH
  if free ≥ h then Hover.place a ax ay ColorPicker.boxW h else
  let w := min ColorPicker.boxW a.w
  let x := min (max ax a.x) (a.x + a.w - w)
  let h := min h a.h
  let y := if above ≥ below then a.y else a.y + a.h - h
  ⟨x, y, w, h⟩

/-- The open picker's box: in the list column (and its divider) over the whole height of the
designer, hanging from the selected row. -/
def pickerRect (s : State) (l : Layout) : Option Rect :=
  if s.cur.kind != .themeEditor then none else
  s.cur.themeEd.picker.map fun _ =>
    let rg := s.themeRegions l
    let a := rg.area
    let x := if rg.list.isEmpty then a.x else rg.list.x
    let col : Rect := ⟨x, a.y, min a.w (max rg.list.w (listCols + 1)), a.h⟩
    let y := (selRowY? s rg).getD col.y
    placeBox col col.x y

/-- What Fix works on for measured pair `p` of slot channel `k`/`ch`: the foreground's slot, and
the slot whose colour is drawn under it (Fix measures against it) with whether that colour is the
slot's foreground (a cell drawn on a colour swatch). -/
def fixSlots (p : Paint.Pair) (k : ThemeSlot) (ch : Paint.Channel) : ThemeSlot × ThemeSlot × Bool :=
  let fgSlot := if ch == .fg then k else ((paintSlot? p.fg).map (·.1)).getD k
  let (bgSlot, onFg) := match p.bg.drawn with
    | .slot b c => (b, c == .fg)
    | _ => match paintSlot? p.bg with
      | some (b, c) => (b, c == .fg)
      | none => (.editor, false)
  (fgSlot, bgSlot, onFg)

/-- The surfaces Fix all measures slot `fg`'s foreground against: every measured pair it draws
(failing or not, so that a fix keeps the pairs that meet their targets), once each. -/
def fixSurfaces (c : Cache) (fg : ThemeSlot) : Array (ThemeSlot × Bool × Float) :=
  (pairsOf c fg .fg).foldl (init := #[]) fun acc (p, _) =>
    if p.role == .surface then acc else
    let (_, b, onFg) := fixSlots p fg .fg
    let e := (b, onFg, p.role.target)
    if acc.contains e then acc else acc.push e

/-- The hint row's text for what Fix did to slot `fg` on slot `bg` (`wasDefault`: its foreground
was the default colour). -/
def fixNote (fg bg : ThemeSlot) (target : Float) (wasDefault : Bool) :
    ThemeRecipe.FixResult → String
  | .fixed _ _ flipped =>
    let side := if flipped then
      ", to the other side of the surface (no lightness on its own side reaches the target)"
      else ""
    let note := if wasDefault then " (it gets its own colour, an override)" else ""
    s!"Fixed {fg.key} on {bg.key}: lightness only{side}{note}"
  | .meets => s!"{fg.key} on {bg.key} already meets {ratioText target}"
  | .pinned => s!"{fg.key} is pinned: Fix never moves a pin (p unpins it)"
  | .notExplicit => s!"{fg.key} on {bg.key}: no explicit colour to measure, nothing to fix"
  | .unreachable w b =>
    s!"{fg.key} on {bg.key}: no lightness reaches {ratioText target} on that surface \
      (white gives {ratioText w}, black {ratioText b}); change the surface instead"

end ThemeEditor

namespace State

open Ideil.Core Ideil.Term ThemeEditor ThemeRules
open ThemePreview (Selection paintSlot? failing)

/-- The selected slot (a seed's anchor slot). -/
def selectedSlot (s : State) : ThemeSlot := s.cur.themeEd.sel.slotOf

/-- Select slot `sl` (the buffer's cursor line). -/
def selectSlotOf (s : State) (sl : ThemeSlot) : State :=
  let i := (ThemeSlot.all.findIdx? (· == sl)).getD 0
  (s.setBuf (s.buf.setCursor ⟨i, 0⟩)).setAnchor none

/-- Select `sel`: its page is shown, the wheel's view is dropped, the buffer's cursor follows. -/
def select (s : State) (sel : Selection) : State :=
  let te := s.cur.themeEd
  let page := pageOf sel
  let s := s.setThemeEd
    { te with sel, page, wheelTop? := none, cardOpen := te.cardOpen && page == te.page }
  s.selectSlotOf sel.slotOf

/-- Show page `tb`, selecting its first row unless the selection is on it. -/
def showPage (s : State) (tb : ThemeSlot.Tab) : State :=
  let te := s.cur.themeEd
  let s := s.setThemeEd { te with page := tb, cardOpen := false, wheelTop? := none, hint := "" }
  if pageOf te.sel == tb then s else
  match (selectable tb)[0]? >>= fun i => (ThemeEditor.rows tb)[i]? >>= Row.sel? with
  | some sel => s.select sel
  | none => s

/-- Move the selection `d` selectable rows on the page. -/
def moveRow (s : State) (d : Int) : State :=
  let te := s.cur.themeEd
  let idx := selectable te.page
  if idx.isEmpty then s else
  let cur := ((rowOf? te.page te.sel).bind fun r => idx.findIdx? (· == r)).getD 0
  let n := Int.ofNat idx.size
  let j := (max 0 (min (n - 1) (Int.ofNat cur + d))).toNat
  match (ThemeEditor.rows te.page)[idx[j]!]? >>= Row.sel? with
  | some sel =>
    let s := s.select sel
    s.setThemeEd { s.cur.themeEd with step? := none, probe? := none, hint := "" }
  | none => s

/-- Step `d` regions through the visible scene, the probe line following. -/
def stepPreview (s : State) (d : Int) : State :=
  let te := s.cur.themeEd
  match te.preview with
  | none => s.hintMsg "The preview is not shown (v shows it)"
  | some c =>
    if c.frame.cols == 0 then s.hintMsg "The preview is not shown (v shows it)" else
    let steps := c.map.steps
    if steps.isEmpty then s.hintMsg "Nothing to step through" else
    let n := steps.size
    let i := match te.step? with
      | none => if d ≥ 0 then 0 else n - 1
      | some i => ((Int.ofNat i + d) % Int.ofNat n).toNat
    let (b, _) := steps[i]!
    s.setThemeEd { te with step? := some i, probe? := some (b.x, b.y), probeBg := false,
                           hint := s!"Region {i + 1} of {n}" }

/-- Select what paints scene cell (`x`, `y`) of the preview (`bgSide`: its background). -/
def selectAtCell (s : State) (x y : Nat) (bgSide : Bool := false) : State :=
  let te := s.cur.themeEd
  let s := s.setThemeEd { te with probe? := some (x, y), probeBg := bgSide, step? := none }
  match markAt? s x y with
  | none => s
  | some mark =>
    match pick? mark bgSide with
    | some sel =>
      let s := s.select sel
      s.hintMsg s!"{sel.name} — from the preview"
    | none => s.hintMsg s!"{probeText s x y}: not part of the theme"

/-- The value the selection follows: the value drawn where the probed element is drawn in its
colour, else the recipe's or the rule's link, else the editor's colour for a default one. -/
def sourceOfSel? (s : State) : Option Selection :=
  let te := s.cur.themeEd
  match te.sel with
  | .seed _ => none
  | .slot k ch =>
    let fromProbe : Option Selection := do
      let (x, y) ← te.probe?
      let mark ← markAt? s x y
      let p := if te.probeBg || mark.fg?.isNone then mark.bg else mark.fg?.getD mark.bg
      if paintSlot? p != some (k, ch) then none
      let (k', ch') ← drawnSlot? p.drawn
      if k' == k && ch' == ch then none
      some (.slot k' ch')
    let fromRecipe : Option Selection :=
      te.recipe?.bind fun r => (r.follows k).head?.map fun t => .slot t ch
    let st := s.themeSpec.get k
    let v := if ch == .fg then st.fg else st.bg
    let fromDefault : Option Selection :=
      if v == .default && k != .editor then some (.slot .editor ch) else none
    fromProbe <|> fromRecipe <|> fromDefault

/-- `g`: select the value the selection follows. -/
def goSource (s : State) : State :=
  match s.sourceOfSel? with
  | some sel =>
    let name := s.cur.themeEd.sel.name
    (s.select sel).hintMsg s!"{name} follows {sel.name}"
  | none => s.hintMsg s!"{s.cur.themeEd.sel.name} does not follow another value"

/-- `r`: reset the selected slot to its rule. -/
def resetSel (s : State) : State × Array Cmd :=
  match s.cur.themeEd.sel with
  | .seed _ => (s.hintMsg "r resets a slot to its rule; a seed has no rule", #[])
  | .slot k _ =>
    match s.recipeNow? with
    | none => (s.queueEdit (.reset k) s!"{k.key}: reset", #[])
    | some r =>
      let (s, c) := s.applyEdit r (.reset k)
      (s.hintMsg s!"{k.key}: reset to its rule ({sourceOf s k})", c)

/-- `p`: pin the selected slot, or unpin it. -/
def pinSel (s : State) : State × Array Cmd :=
  match s.cur.themeEd.sel with
  | .seed _ => (s.hintMsg "p pins a slot", #[])
  | .slot k _ =>
    match s.recipeNow? with
    | none => (s.queueEdit (.togglePin k) s!"{k.key}: pin", #[])
    | some r =>
      let pinned := r.isPinned k
      let (s, c) := s.applyEdit r (.togglePin k)
      (s.hintMsg s!"{k.key}: {if pinned then "unpinned" else "pinned (Fix never moves it)"}", c)

/-- `l`: link the selected slot to the value it follows, or unlink it. -/
def linkSel (s : State) : State × Array Cmd :=
  match s.cur.themeEd.sel with
  | .seed _ => (s.hintMsg "l links a slot", #[])
  | .slot k _ =>
    let to? := s.sourceOfSel?.map (·.slotOf)
    match s.recipeNow? with
    | none => (s.queueEdit (.toggleLink k to?) s!"{k.key}: link", #[])
    | some r =>
      match r.linkOf? k with
      | some t =>
        let (s, c) := s.applyEdit r (.toggleLink k none)
        (s.hintMsg s!"{k.key}: no longer linked to {t.key}", c)
      | none =>
        match to? with
        | some t =>
          if (r.link? k t).isNone then
            (s.hintMsg s!"{k.key}: a link to {t.key} would make a cycle", #[]) else
          let (s, c) := s.applyEdit r (.toggleLink k (some t))
          (s.hintMsg s!"{k.key}: linked to {t.key}", c)
        | none => (s.hintMsg s!"{k.key} follows no other value to link to", #[])

/-- `f`: fix the selected value's worst failing measured pair, in lightness only. -/
def fixSel (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.sel, te.preview with
  | .seed _, _ => (s.hintMsg "f fixes a slot's failing pair", #[])
  | .slot k ch, some c =>
    match c.pairs with
    | none => (s.hintMsg "The scenes are being measured; try again in a moment", #[])
    | some _ =>
      let bad := (pairsOf c k ch).filter fun (p, r?) => failing p r?
      let worstBad := bad.foldl (init := none) fun acc (p, r?) =>
        match acc, r? with
        | some (_, a), some r => if r < a then some (p, r) else acc
        | none, some r => some (p, r)
        | _, none => acc
      match worstBad with
      | none => (s.hintMsg s!"{te.sel.name}: no failing pair", #[])
      | some (p, _) =>
        let (fgSlot, bgSlot, onFg) := fixSlots p k ch
        let target := p.role.target
        match s.recipeNow? with
        | none =>
          (s.queueEdit (.fix fgSlot bgSlot target onFg) s!"Fix {fgSlot.key} on {bgSlot.key}",
            #[])
        | some r =>
          let wasDefault := (s.themeSpec.get fgSlot).fg == .default
          let res := r.fixPairIn s.themeSpec fgSlot bgSlot target onFg
          let (s, cmds) := s.applyEdit r (.fix fgSlot bgSlot target onFg)
          (s.hintMsg (fixNote fgSlot bgSlot target wasDefault res), cmds)
  | .slot _ _, none => (s.hintMsg "The preview is not ready", #[])

/-- The most passes `fixPage` makes over a page's foregrounds (a fix of one can move the surface
of another, a colour swatch). -/
def fixPagePasses : Nat := 3

/-- `a`: fix every failing measured pair on the page as one edit: each failing foreground once,
against all its measured pairs together (`fixJointIn`: lightness only, never a pin, keeping the
pairs that already meet their targets). The hint row counts what was fixed and what Fix cannot fix
(pinned, or no one lightness meets all its surfaces). -/
def fixPage (s : State) : State × Array Cmd :=
  let te := s.cur.themeEd
  match te.preview, te.preview.bind failures with
  | some c, some fs =>
    let fgs := (failuresOn fs te.page).foldl (init := #[]) fun acc (p, _) =>
      match paintSlot? p.fg with
      | some (k, ch) =>
        let (fg, _, _) := fixSlots p k ch
        if acc.contains fg then acc else acc.push fg
      | none => acc
    let todo := fgs.map fun fg => (fg, fixSurfaces c fg)
    if todo.isEmpty then (s.hintMsg s!"{te.page.label}: no failing pair", #[]) else
    match s.recipeNow? with
    | none =>
      let s := todo.foldl (init := s) fun s (fg, sf) =>
        s.queueEdit (.fixJoint fg sf) s!"Fix all on {te.page.label}"
      (s, #[])
    | some r0 => Id.run do
      -- one re-derive per fix, of what it reaches; the theme set once, as one undo entry
      let mut r := r0
      let mut (sp, e) := (s.themeSpec, te.env?.getD (ThemeRecipe.env r0 r0.mode))
      let mut fixed : Array ThemeSlot := #[]
      let mut left := 0
      for _ in [0:fixPagePasses] do
        let mut moved := false
        left := 0
        for (fg, sf) in todo do
          match r.fixJointIn sp fg sf with
          | .fixed r' _ _ =>
            let (sp', e') := rederive r' e sp (.slot fg)
            r := r'
            sp := sp'
            e := e'
            moved := true
            unless fixed.contains fg do fixed := fixed.push fg
          | .meets => pure ()
          | _ => left := left + 1
        if !moved then break
      if fixed.isEmpty then
        return (s.hintMsg s!"{te.page.label}: Fix can fix none of its {todo.size} failing \
          {if todo.size == 1 then "value" else "values"} (pinned, or no one lightness meets all \
          their surfaces)", #[])
      let (s, c) := s.applyDerived r0 r sp e
      let tail := if left == 0 then "" else
        s!"; {left} it cannot fix (pinned, or no one lightness meets all their surfaces)"
      return (s.hintMsg s!"{te.page.label}: fixed {fixed.size} {if fixed.size == 1 then "value"
        else "values"}, lightness only{tail}", c)
  | _, _ => (s.hintMsg "The scenes are being measured; try again in a moment", #[])

/-- Show scene `d` steps on from the one shown. -/
def stepScene (s : State) (d : Int) : State :=
  let te := s.cur.themeEd
  let ids := Scene.Id.all
  let i := (ids.findIdx? (· == te.scene)).getD 0
  let j := ((Int.ofNat i + d) % Int.ofNat ids.size).toNat
  let sc := ids.getD j .workbench
  s.setThemeEd { te with scene := sc, probe? := none, step? := none,
                         hint := s!"Scene {j + 1} of {ids.size}: {sc.key}" }

/-- `b`: the probed element's other side, or the selected slot's other channel. -/
def toggleSide (s : State) : State :=
  let te := s.cur.themeEd
  match te.probe? with
  | some (x, y) => s.selectAtCell x y (!te.probeBg)
  | none =>
    match te.sel with
    | .slot k ch =>
      let ch' := if ch == .fg then Paint.Channel.bg else .fg
      if (ch' == .fg && !k.paints.usesFg) then s.hintMsg s!"{k.key} draws no foreground" else
      s.select (.slot k ch')
    | .seed _ => s

/-- Open the picker on the selection (`f`: which colour of a slot). -/
def openPicker (s : State) (f : PickField) : State × Array Cmd :=
  let te := s.cur.themeEd
  let s := s.setThemeEd { te with wheelTop? := none, step? := none }
  let te := s.cur.themeEd
  let snap := s.themeSnap
  let p := match te.sel with
    | .seed sd =>
      let rgb := ((s.seedRgb? sd).map fun c => (c.r.toNat, c.g.toNat, c.b.toNat)).getD (0, 0, 0)
      let sl := sd.anchor.1
      { Picker.ofColor sl .fg { fg := ColorPicker.colorOf rgb } rgb with
          label := s!"{sd.label} seed" }
    | .slot sl _ =>
      -- a background-only slot has no foreground to pick
      let f := if sl.bgOnly then .bg else f
      let dflt := match f with
        | .fg => ColorPicker.rgbOfColor s.theme.editor.fg (212, 212, 212)
        | .bg => ColorPicker.rgbOfColor s.theme.editor.bg (30, 30, 30)
      Picker.ofColor sl f (s.themeSpec.get sl) dflt
  (s.setThemeEd { te with picker := some p, specAtOpen? := some s.themeSpec,
                          undo := te.undo.push snap, redo := #[],
                          hint := s!"{p.slot.key}: pick a colour (Tab next field, Enter applies, \
                            Esc restores)" }, #[])

/-- Apply one picker step: the colour live, and on closing with the theme as it was, the theme's
name and history back as they were. -/
def pickerStep (s : State) (st : Picker.Step) (dragging : Bool := false) : State × Array Cmd :=
  let te := s.cur.themeEd
  let sel := te.sel
  let sl := (te.picker.map (·.slot)).getD s.selectedSlot
  -- the colour first, while the picker is open (its edits share the entry it opened)
  let (s, c) := match st.style?, sel with
    | some style, .seed sd =>
      match ThemeRules.rgbOf? style.fg with
      | some rgb => s.setSeedColor sd rgb
      | none => (s, #[])
    | some style, _ => s.setSlotStyle sl style
    | none, _ => (s, #[])
  let s := s.setThemeEd
    { s.cur.themeEd with picker := st.picker?, flagsCol := st.flagsCol, dragging }
  if st.picker?.isSome then (s, c) else
  let te := s.cur.themeEd
  match te.specAtOpen? with
  | none => (s, c)
  | some sp0 =>
    let s := s.setThemeEd { te with specAtOpen? := none }
    -- unchanged: the same styles and the same design (a seed whose users are all pinned changes
    -- no style, but it is an edit)
    let design (r? : Option ThemeRecipe) :=
      r?.map fun r => { r with nameDark := "", nameLight := "" }
    if s.themeSpec.styles == sp0.styles && te.pending.isEmpty &&
        design te.recipe? == design (te.undo.back?.bind (·.recipe?)) then
      -- unchanged: the theme, its recipe and the history as before the picker opened
      match te.undo.back? with
      | some sn =>
        let s := s.restoreSnap sn
        let te := s.cur.themeEd
        (s.setThemeEd { te with undo := te.undo.pop, hint := s!"{sl.key}: unchanged" },
          c.push .redraw)
      | none => (s, c)
    else (s.hintMsg "", c)

/-- Toggle flag `j` (the indices of `ColorPicker.flagOf`) of the selected slot, live. -/
def toggleSlotFlag (s : State) (j : Nat) : State × Array Cmd :=
  let sl := s.selectedSlot
  s.setSlotStyle sl (ColorPicker.toggleFlag (s.themeSpec.get sl) j)

/-- Open the theme designer tab (or switch to it). -/
def openThemeEditor (s : State) : State × Array Cmd :=
  let (s, c0) := s.toGroupWith (·.kind == .themeEditor)  -- in the group that has it
  match s.docs.findIdx? (·.kind == .themeEditor) with
  | some i =>
    let (s, c) := s.switchTab i
    let s := { s with focus := .editor }
    (s.setThemeEd { s.cur.themeEd with wheelTop? := none }, c0 ++ c)
  | none =>
    let te : ThemeEditorState :=
      { atOpen? := some s.themeSnap, hint := "Color Theme: 1-9 pages, Enter a card, Esc closes" }
    let doc : EditorDoc :=
      { buf := Buffer.ofLines (ThemeSlot.all.map (·.key)),
        doc := { path := "<Color Theme>", displayName := "Color Theme" },
        readOnly := true, kind := .themeEditor, gitHunks := some #[], themeEd := te }
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    let s := { s with docs := s.docs.push doc, active := s.docs.size, focus := .editor }
    (s.selectSlotOf (Selection.seed .background).slotOf, #[.docSwitched])

/-- Keys of the theme designer (before the key map). `none`: not the designer, or a key it leaves
to the usual handling (Ctrl chords, function keys). -/
def themeEditorKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || s.cur.kind != .themeEditor || s.overlay.isSome || s.mode != .normal then
    none else
  let te := s.cur.themeEd
  match te.picker with
  | some p =>
    if k == .ctrl 's' then some s.saveThemeEd else
    (p.key te.flagsCol k m).map s.pickerStep
  | none =>
    let plain := !m.ctrl && !m.alt
    let s := s.setThemeEd { te with hint := "" }
    let te := s.cur.themeEd
    let pure' (s : State) : Option (State × Array Cmd) := some (s, #[])
    match k with
    | .ctrl 's' => some s.saveThemeEd
    | .esc =>
      if te.step?.isSome then pure' (s.setThemeEd { te with step? := none })
      else if te.cardOpen then pure' (s.setThemeEd { te with cardOpen := false })
      else some (s.closeTabNow s.active)
    | .enter =>
      match te.step?, te.probe? with
      | some _, some (x, y) =>
        let s := s.selectAtCell x y te.probeBg
        pure' (s.setThemeEd { s.cur.themeEd with step? := none })
      | _, _ =>
        if te.cardOpen then some (s.openPicker (match te.sel with
          | .slot _ .bg => .bg | _ => .fg))
        else pure' (s.setThemeEd { te with cardOpen := true })
    | .up | .down =>
      if m.ctrl || m.alt || m.shift then none else
      pure' (s.moveRow (if k == .up then -1 else 1))
    | .char c =>
      if !plain then none else
      if '1' ≤ c && c ≤ '9' then
        pure' (s.showPage (ThemeSlot.Tab.all.getD (c.toNat - '1'.toNat) .palette)) else
      match c with
      | '[' | ']' =>
        let n := ThemeSlot.Tab.all.size
        let i := pageIndex te.page
        pure' (s.showPage (ThemeSlot.Tab.all.getD ((i + (if c == ']' then 1 else n - 1)) % n)
          .palette))
      | 'v' =>
        let s := s.setThemeEd { te with swapped := !te.swapped, probe? := none, step? := none }
        pure' (s.hintMsg (if s.cur.themeEd.swapped then "v: the preview takes the list's place"
          else "v: the list is back"))
      | 't' => pure' (s.stepPreview 1)
      | 'T' => pure' (s.stepPreview (-1))
      | 'b' => pure' s.toggleSide
      | 'g' => pure' s.goSource
      | 'r' => some s.resetSel
      | 'p' => some s.pinSel
      | 'l' => some s.linkSel
      | 'f' => some s.fixSel
      | 'a' => some s.fixPage
      | 'z' => some s.undoTheme
      | 'Z' => some s.redoTheme
      | 's' => pure' (s.stepScene 1)
      | 'S' => pure' (s.stepScene (-1))
      | 'c' => pure' (s.hintMsg "c: the colour-blindness view is not available yet")
      | 'm' => some s.switchMode
      | 'M' => some s.toggleFollow
      | 'o' => some s.generateOther
      | 'P' => some s.togglePair
      | 'i' => some (s.toggleSlotFlag 1)
      | 'u' => some (s.toggleSlotFlag 2)
      | 'd' | 'D' =>
        let sl := s.selectedSlot
        let st := s.themeSpec.get sl
        some (s.setSlotStyle sl (if c == 'd' then { st with fg := .default }
          else { st with bg := .default }))
      | _ => none
    | _ => none

/-- Set OKLCH component `k` of the selection's colour to `v`, live (a strip of the card). -/
def setComp (s : State) (k : Comp) (v : Float) : State × Array Cmd :=
  match selRgb? s with
  | none => (s.hintMsg s!"{s.cur.themeEd.sel.name}: not an explicit colour", #[])
  | some c =>
    let o := Ideil.Core.Color.Rgb.ofOkLch (k.set c.toOkLch v)
    let (s, cmds) := match s.cur.themeEd.sel with
      | .seed sd => s.setSeedColor sd o
      | .slot sl ch =>
        let st := s.themeSpec.get sl
        s.setSlotStyle sl
          (if ch == Paint.Channel.fg then { st with fg := ofRgb o } else { st with bg := ofRgb o })
    let hue := k == Comp.h
    (s.hintMsg s!"{k.label} {compText (k.get o.toOkLch) hue} · {colorText (ofRgb o)}", cmds)

/-- A press on the card at its row `dy` and column `dx` (`frac`: where in the cell, in hundredths):
the controls of its last row, the close button at the end of its title, and in the GUI the
strips. -/
def cardPress (s : State) (r : Rect) (dx dy frac : Nat) : State × Array Cmd :=
  let te := s.cur.themeEd
  if dy == 0 && dx + 2 ≥ r.w then (s.setThemeEd { te with cardOpen := false }, #[]) else
  if dy + (cardRows te.sel).size ≥ r.h then
    let fromEnd := r.h - 1 - dy
    match (cardActions te.sel).find? fun (e, x, w, _) => e == fromEnd && x ≤ dx && dx < x + w with
    | some (_, _, _, a) =>
      match a with
      | .colour => s.openPicker (if te.sel matches .slot _ .bg then .bg else .fg)
      | .reset => s.resetSel
      | .pin => s.pinSel
      | .link => s.linkSel
      | .source => (s.goSource, #[])
      | .fix => s.fixSel
      | .close => (s.setThemeEd { te with cardOpen := false }, #[])
    | none => (s, #[])
  else
  match Comp.all.find? (·.row == dy), s.frontEnd == .gui, selRgb? s with
  | some k, true, some c =>
    let (x0, n, minus, plus) := stripCols r.w
    let v := k.get c.toOkLch
    if dx == minus then s.setComp k (v - k.step)
    else if dx == plus then s.setComp k (v + k.step)
    else if x0 ≤ dx && dx < x0 + n && n > 0 then
      s.setComp k (k.top * ((dx - x0).toFloat + frac.toFloat / 100) / n.toFloat)
    else (s, #[])
  | _, _, _ => (s, #[])

/-- Pointer motion over the preview (no button): the probe line follows it. `none` elsewhere. -/
def themeEditorMotion (s : State) (m : Mouse) : Option (State × Array Cmd) := do
  let te := s.cur.themeEd
  if te.dragging || m.button != .none then none
  let (x, y) ← previewAt? s m.col m.row m.pt
  if te.probe? == some (x, y) && !te.probeBg && te.step?.isNone then some (s, #[]) else
  some (s.setThemeEd { te with probe? := some (x, y), probeBg := false, step? := none }, #[])

/-- The screen row a pointer at host cell (`col`, `row`) and window point `pt?` stands for in the
list column: with pixel chrome and the list scrolled by part of a row, the drawn row under the
point (`RowScroll.rowAt`; the row shown in part under the last whole row is `list.y + list.h`),
else the cell's row. -/
def listRowAt (s : State) (rg : Regions) (col row : Nat) (pt? : Option (Nat × Nat))
    (l : Layout) : Nat :=
  let sub := listSub s rg
  match pt?, l.px with
  | some (_, y), some px =>
    if sub == 0 || !rg.list.contains col row then row else
    let (_, y0) := px.cellPt px.tiles rg.list.x rg.list.y
    rg.list.y + min rg.list.h (RowScroll.rowAt y0 (listRowPt s) sub y)
  | _, _ => row

/-- The screen row a press in the list column stands for (`listRowAt` of the event). -/
def listPressRow (s : State) (rg : Regions) (m : Mouse) (l : Layout) : Nat :=
  listRowAt s rg m.col m.row m.pt l

/-- A press on the designer outside the picker (`pre`: the commands of closing it). -/
def themeEditorPress (s : State) (m : Mouse) (pre : Array Cmd) : State × Array Cmd :=
  let l := layout s
  let rg := s.themeRegions l
  let te := s.cur.themeEd
  -- a press in the list column: the drawn row (the list may be scrolled by part of a row)
  let inList := rg.list.contains m.col m.row
  let lrow := listPressRow s rg m l
  -- the preview: select what paints the element
  match previewAt? s m.col m.row m.pt l with
  | some (x, y) =>
    let s := s.selectAtCell x y
    let s := if m.clicks ≥ 2 then s.setThemeEd { s.cur.themeEd with cardOpen := true } else s
    (s, pre)
  | none =>
  if rg.toolbar.contains m.col m.row then
    let dx := m.col - rg.toolbar.x
    match (tools rg.toolbar.w).find? fun (x, label, _) => x ≤ dx && dx < x + label.length with
    | some (_, _, .undo) => let (s, c) := s.undoTheme; (s, pre ++ c)
    | some (_, _, .redo) => let (s, c) := s.redoTheme; (s, pre ++ c)
    | some (_, _, .cancel) => let (s, c) := s.cancelTheme; (s, pre ++ c)
    | some (_, _, .save) => let (s, c) := s.saveThemeEd; (s, pre ++ c)
    | none =>
      match (headerCtls s rg.toolbar.w).find? fun (x, w, _) => x ≤ dx && dx < x + w with
      | some (_, _, .mode md) =>
        if md == shownMode s then (s, pre) else let (s, c) := s.switchMode; (s, pre ++ c)
      | some (_, _, .follow) => let (s, c) := s.toggleFollow; (s, pre ++ c)
      | none => (s, pre)
  else if rg.pages.contains m.col m.row then
    let dx := m.col - rg.pages.x
    match (pills s rg.pages.w).find? fun (x, w, _) => x ≤ dx && dx < x + w with
    | some (_, _, tb) => (s.showPage tb, pre)
    | none => (s, pre)
  else if let some cr := (cardRect? s rg).filter fun cr => inList && cr.contains m.col lrow then
    let (s, c) := s.cardPress cr (m.col - cr.x) (lrow - cr.y) m.frac
    (s, pre ++ c)
  else if inList then
    match (ThemeEditor.rows te.page)[listTop s rg + (lrow - rg.list.y)]? >>= Row.sel? with
    | some sel =>
      let same := sel == te.sel
      let s := s.select sel
      let te' := s.cur.themeEd
      let s := s.setThemeEd
        { te' with step? := none, probe? := none,
                   cardOpen := te'.cardOpen || (m.clicks ≥ 2 && same) }
      (s, pre)
    | none => (s, pre)
  else if rg.tray.contains m.col m.row then
    let dx := m.col - rg.tray.x
    let row := m.row - rg.tray.y
    let hit := (chips rg.tray.w).find? fun (r, x, sd) =>
      r == row && x ≤ dx && dx < x + sd.label.length + 3
    match hit with
    | some (_, _, sd) => (s.select (.seed sd), pre)
    | none =>
      match pairCtl rg.tray.w with
      | some (px, label) =>
        if row == 2 && px ≤ dx && dx < px + label.length then
          let (s, c) := s.togglePair; (s, pre ++ c) else (s, pre)
      | none => (s, pre)
  else (s, pre)

/-- The mouse on the theme designer tab; `none` elsewhere. -/
def themeEditorMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.cur.kind != .themeEditor || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  let a := area l
  let rg := s.themeRegions l
  let te := s.cur.themeEd
  match m.kind with
  | .wheelUp | .wheelDown =>
    -- over the picker it adjusts the colour; over the list it scrolls it; the preview is fixed
    if !a.contains m.col m.row then none else
    match te.picker, pickerRect s l with
    | some _, some r =>
      if r.contains m.col m.row then
        -- a spinner: one step per notch's worth of travel (`Wheel.notchU`), Option unscaled
        let (d, s) := s.wheelRows .picker m Wheel.notchU (fast := false)
        let one (acc : State × Array Cmd) (_ : Nat) : State × Array Cmd :=
          let (s, c) := acc
          match s.cur.themeEd.picker with
          | some p =>
            match p.wheel s.cur.themeEd.flagsCol (m.col - r.x) (m.row - r.y) (d < 0)
                m.mods.shift with
            | some st => let (s, c') := s.pickerStep st; (s, c ++ c')
            | none => (s, c)
          | none => (s, c)
        some ((List.range d.natAbs).foldl one (s, #[]))
      else some (s, #[])  -- the picker hangs from the selected row: the list stays
    | _, _ =>
      if !rg.list.contains m.col m.row then some (s, #[]) else
      let rs := ThemeEditor.rows te.page
      let h := max rg.list.h 1
      let top := listTop s rg
      let maxTop := rs.size - min rs.size h
      -- with pixel chrome by points over the rows (VS Code's lists scroll by pixels), in the
      -- terminal by rows
      if s.pxGeom.isSome then
        let sub := listSub s rg
        let (d, s) := s.wheelRows .themeList m Wheel.unitsPerPt
        let (t, sub) := RowScroll.move (fun _ => listRowPt s) maxTop top sub d
        some (s.setThemeEd { s.cur.themeEd with wheelTop? := some t, wheelSub := sub }, #[]) else
      let (d, s) := s.wheelRows .themeList m (s.wheelUnit (some Wheel.themeRowPt))
      some (s.setThemeEd { s.cur.themeEd with wheelTop? := some (wheelTo top d maxTop) }, #[])
  | .release => if te.dragging then some (s.setThemeEd { te with dragging := false }, #[]) else none
  | .wheelLeft | .wheelRight => if a.contains m.col m.row then some (s, #[]) else none
  | .drag =>
    if !te.dragging then s.themeEditorMotion m else
    match te.picker, pickerRect s l with
    | some p, some r =>
      -- clamp to the box so a drag past the edge pins the extreme
      let rx := min (max m.col (r.x + 1)) (r.x + 2 * ColorPicker.gridCols) - r.x
      let ry := min (max m.row r.y) (r.y + r.h - 1) - r.y
      let ry := if p.focus == .hueStrip then ColorPicker.hueRow else
        min (max ry ColorPicker.gridRow) (ColorPicker.gridRow + ColorPicker.gridRows - 1)
      let rx := if p.focus == .hueStrip then min rx ColorPicker.hueCells else rx
      some (match p.press te.flagsCol rx ry (drag := true) with
        | some st => s.pickerStep st (dragging := true)
        | none => (s, #[]))
    | _, _ => some (s, #[])
  | .press =>
    if m.button != .left || !a.contains m.col m.row then none else
    let s := { s with focus := .editor }
    let s := s.setThemeEd { s.cur.themeEd with hint := "" }
    -- the picker first: a press inside it acts there, outside it closes it (keeping the colour)
    match te.picker, pickerRect s l with
    | some p, some r =>
      if r.contains m.col m.row then
        match p.press te.flagsCol (m.col - r.x) (m.row - r.y) (shift := m.mods.shift) with
        | some st =>
          let drag := st.picker?.any fun q => q.focus == .hueStrip || q.focus == .slGrid
          some (s.pickerStep st (dragging := drag))
        | none => some (s, #[])
      else
        let (s', c) :=
          s.pickerStep { picker? := none, flagsCol := te.flagsCol, style? := some p.current }
        some (s'.themeEditorPress m c)
    | _, _ => some (s.themeEditorPress m #[])

end State

namespace ThemeEditor

/-- The theme designer's commands; `saveTheme` only while the designer is the active tab. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .openThemeEditor => some s.openThemeEditor
  | .resetTheme => some (s.applyTheme s.darkPreset)
  | .saveTheme => if s.cur.kind == .themeEditor then some s.saveThemeEd else none
  | .themeFollowMac => some s.followMacCmd
  | _ => none

end ThemeEditor

end Ideil.UI
