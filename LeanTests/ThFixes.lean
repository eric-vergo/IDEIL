/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import LeanTests.ThHeader
import LeanTests.ThBudget

/-!
# The theme designer's undo, filter, reach, contrast and import checks

Run from `LeanTests/Gui.lean`'s `main` (and alone with `IDEIL_THEME_FIXES_ONLY=1`):

1. undo: a pin, and a link to a value of the same colour, are undo steps of their own (`z` takes
   back the pin only, `z` again the edit before it, `Z` brings both back);
2. the filter: when it hides the selected row the selection moves to the first row it keeps, so
   `p`, `i` and Enter act on a row the user sees, and the probe line names it (cells and pixels);
3. the reach: every element a real edit of the selection changes (the values that follow it
   through a link of the rules or of the recipe included) lies inside the reach, for IDEiL Dark's
   token.keyword, token.string, token.comment and editor.text, in cells and in pixels;
4. controls on a themed fill: for the eight presets of the View menu and three synthetic themes
   (button and accent unset, light and dark; a mid-grey background) the designer's primary buttons
   (Save; Accept in an import's preview) and the Mode switch's lit segment draw their text at
   4.5 : 1 or more on their fill, and so do the dialogs', the Library's and the badges' colours
   (the theme's text where it sets one, else white or black, whichever reads);
5. Contrast High: IDEiL Dark and IDEiL Light have no contrast failure at High, as at Normal, in
   the terminal, the GUI in cells and the pixel GUI; their Normal themes are unchanged;
6. an import's line counts the contrast problems the Check page lists (measured on the imported
   theme's scenes), `…` until they are measured, never the import's own count of declared pairs;
7. small things: `P` in a window too narrow for two previews says that it needs a wider window;
   the colour picker opened on a seed is named after the seed;
8. the slow keys: `m` making the other mode, `o`, `C` and `M` ask the recipe job and show the
   pending state at once; edits made meanwhile are kept and applied in order after the answer; a
   stale answer is dropped (the theme set from outside, or `z` taking the edit back); a scene not
   shown yet, and a mode switch, leave the preview's map to the map job, a stale map is dropped.
-/

namespace ThFixes

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check Span Stamp)
open ThDesigner (ted cacheOf)
open ThPair (go designer k recipeOf)

/-! ## Undo of a pin and a link -/

/-- `i` on one row, `p` on the next: `z` undoes the pin only, `z` again the italic, `Z` twice
brings both back; a link to a value of the same colour is an undo step too. -/
def undoChecks (ck : Check) : IO Unit := do
  let s := go (designer .ideilDark) [k '3']
  let kw := s.selectedSlot
  let s1 := go s [k 'i']
  let s2 := go s1 [.key .down]
  let other := s2.selectedSlot
  let s3 := go s2 [k 'p']
  let italic (s : State) := (s.themeSpec.get kw).italic
  let pinned (s : State) := (recipeOf s).isPinned other
  let z1 := go s3 [k 'z']
  let z2 := go z1 [k 'z']
  let r1 := go z2 [k 'Z']
  let r2 := go r1 [k 'Z']
  ck "undo: i, then p on another row; z takes back the pin only, z again the italic"
    (kw != other && italic s3 && pinned s3 && italic z1 && !pinned z1 && !italic z2 &&
      !pinned z2)
    s!"{kw.key}/{other.key}: s3 {italic s3}/{pinned s3} z1 {italic z1}/{pinned z1} \
      z2 {italic z2}/{pinned z2}"
  ck "undo: Z twice brings the italic and the pin back"
    (italic r1 && !pinned r1 && italic r2 && pinned r2)
    s!"r1 {italic r1}/{pinned r1} r2 {italic r2}/{pinned r2}"
  -- token.interp follows token.keyword by its rule: a link to it changes no colour
  let t := go (s.select (.slot .tokInterp .fg)) []
  let t1 := go t [k 'l']
  let linked (s : State) := (recipeOf s).linkOf? .tokInterp == some .tokKeyword
  let t2 := go t1 [k 'z']
  ck "undo: a link that changes no colour is an undo step; z takes it back"
    (linked t1 && t1.themeSpec.styles == t.themeSpec.styles && !linked t2 &&
      (ted t1).undo.size == (ted t).undo.size + 1)
    s!"linked {linked t1} → {linked t2}, undo {(ted t).undo.size} → {(ted t1).undo.size}"

/-! ## The filter and the selection -/

/-- From token.keyword on the Syntax page, `/token.string` and Enter: the selection is
token.string, the probe line names it, `p` pins it (not token.keyword) and Enter opens its card;
the same in the pixel GUI. -/
def filterChecks (ck : Check) : IO Unit := do
  let s := go (designer .ideilDark) [k '3']
  let s1 := go s ([k '/'] ++ ThHeader.typed "token.string" ++ [.key .enter])
  let s2 := go s1 [k 'p']
  let s3 := go s1 [.key .enter]
  let probe := ThemeEditor.probeLine s1
  ck "filter: a filter that hides the selection moves it to the first row it keeps"
    (s.selectedSlot == .tokKeyword && s1.selectedSlot == .tokString &&
      (probe.splitOn "token.string").length > 1)
    s!"{s.selectedSlot.key} → {s1.selectedSlot.key}; probe '{probe}'"
  ck "filter: p then pins the row shown, Enter opens its card"
    ((recipeOf s2).isPinned .tokString && !(recipeOf s2).isPinned .tokKeyword &&
      (ted s3).cardOpen && s3.selectedSlot == .tokString) ""
  -- a filter that keeps the selection leaves it where it is
  let sk := go s ([k '/'] ++ ThHeader.typed "keyword" ++ [.key .enter])
  ck "filter: a filter that keeps the selection leaves it" (sk.selectedSlot == .tokKeyword) ""
  -- the pixel GUI: the selection `probe themeslot` names follows too
  let g := ThPixel.feedG (ThPixel.openAt 1440 900 .ideilDark) [k '3']
  let g1 := ThPixel.feedG g ([k '/'] ++ ThHeader.typed "token.string" ++ [.key .enter])
  ck "filter (GUI): the selection moves to the kept row"
    (g.selectedSlot == .tokKeyword && g1.selectedSlot == .tokString)
    s!"{g.selectedSlot.key} → {g1.selectedSlot.key}"

/-! ## The reach and the values that follow the selection -/

/-- Whether every point of box `b` lies in one of `bs`. -/
def inside (bs : Array Paint.Box) (b : Paint.Box) : Bool :=
  (List.range b.h).all fun dy => (List.range b.w).all fun dx =>
    bs.any fun r => r.contains (b.x + dx) (b.y + dy)

/-- The boxes an edit of slot `k`'s foreground to `c` changes in the visible scene of `s` (the
frames before and after, through the designer's real edit), that its reach does not hold; `none`
when the reach or the port is missing. `step` runs the designer's step (its jobs answered). -/
def outside? (s : State) (step : State → State) (k : ThemeSlot) (c : Color)
    (alone : Bool := false) : Option (Array Paint.Box × Nat) := do
  let s := step (s.select (.slot k .fg))
  let c0 := cacheOf s
  let (_, reach) ← c0.reach
  let p ← (ted s).port
  -- `alone`: the reach of the selection's own channel, without the values that follow it
  let reach := if alone then reachOf p s.themeSpec c0.frame #[(k, .fg)] else reach
  let st := s.themeSpec.get k
  let s1 := step (s.setSlotStyle k { st with fg := c }).1
  let c1 := cacheOf s1
  let changed ← (Paint.diffBoxes c0.frame c1.frame (p.pal s.themeSpec) (p.pal s1.themeSpec)
    p.placement).toOption
  if changed.isEmpty then none
  return ((changed.filter fun b => !inside reach b), changed.size)

/-- Every box a real edit of token.keyword, token.string, token.comment or editor.text changes on
IDEiL Dark's workbench scene lies inside the selection's reach, in cells and in pixels; the
keyword's reach holds the interpolation braces, which follow it by a rule's link. -/
def reachChecks (ck : Check) : IO Unit := do
  let red : Color := .rgb 0xC0 0x40 0x40
  let fronts : List (String × State × (State → State)) :=
    [("cells", designer .ideilDark, fun s => go s []),
     ("pixels", ThPixel.openAt 1440 900 .ideilDark, fun s => ThPixel.feedG s [])]
  for (fe, s, step) in fronts do
    let mut bad : Array String := #[]
    for k in [ThemeSlot.tokKeyword, .tokString, .tokComment, .editor] do
      match outside? s step k red with
      | some (out, n) =>
        unless out.isEmpty do
          bad := bad.push s!"{k.key}: {out.size} of {n} outside, first {repr (out[0]?)}"
      | none => bad := bad.push s!"{k.key}: no reach or no change"
    ck s!"reach ({fe}): every box a real edit changes lies inside the reach" bad.isEmpty
      s!"{bad}"
    -- what the reach missed before it held the followers: the keyword's braces
    let missed := (outside? s step .tokKeyword red (alone := true)).map (·.1.size)
    ck s!"reach ({fe}): the keyword's own channel alone misses boxes the edit changes"
      (missed.any (· > 0)) s!"{missed}"
  -- the followers themselves: token.interp follows token.keyword by its rule
  let r := ThemeRecipe.ideil
  let fk := reachChannels (some r) (.slot .tokKeyword .fg)
  ck "reach: the keyword's channels include the values that follow it (token.interp)"
    (fk.contains (.tokInterp, .fg) && fk.contains (.tokKeyword, .fg) &&
      !fk.contains (.tokString, .fg)) s!"{fk.map fun (k, _) => k.key}"
  -- an override stops following; a recipe link starts it
  let ro := r.setOverride r.mode .tokInterp (ThemeSpec.ideilDark.get .tokInterp)
  let rl := (r.link? .tokNumber .tokKeyword).getD r
  ck "reach: an overridden value does not follow; a recipe link does"
    (!(reachChannels (some ro) (.slot .tokKeyword .fg)).contains (.tokInterp, .fg) &&
      (reachChannels (some rl) (.slot .tokKeyword .fg)).contains (.tokNumber, .fg)) ""

/-! ## Controls on a themed fill -/

/-- `sp` with slots `sls` left at the default colours. -/
def unset (sp : ThemeSpec) (sls : List ThemeSlot) : ThemeSpec :=
  { sp with styles := sp.styles.map fun (k, st) => if sls.contains k then (k, {}) else (k, st) }

/-- The themes the control checks run on: the View menu's eight presets and three synthetic
themes. -/
def controlThemes : List (String × ThemeSpec) :=
  let bare := [ThemeSlot.button, .buttonHoverBg, .accent, .badge]
  [("Dark 2026", .dark2026), ("Dark Modern", .darkModern), ("Dark+", .darkPlusGui),
   ("Dark 16", .dark16), ("Light+", .light), ("Light 2026", .light2026),
   ("IDEiL Dark", .ideilDark), ("IDEiL Light", .ideilLight),
   ("light, no button or accent", unset .light2026 bare),
   ("dark, no button or accent", unset .dark2026 bare),
   ("mid grey", (unset .dark2026 bare).set .editor
      { (ThemeSpec.dark2026.get .editor) with bg := .rgb 0x77 0x77 0x77 })]

/-- The ratios of the primary controls' text on their fill in the designer's header ops: the
labels in `labels`, each measured on the last fill drawn under it. -/
def headerRatios (s : State) (labels : List String) : Array (String × Float) := Id.run do
  let some G := PxThemeEd.geo? s | return #[]
  let mut out : Array (String × Float) := #[]
  let mut fill? : Option (Nat × Nat × Nat × Nat × Color) := none
  for op in PxThemeEd.headerOps s G do
    match op with
    | .rect x y w h c _ _ => fill? := some (x, y, w, h, c)
    | .text x y t _ c _ =>
      if labels.contains t then
        if let some (fx, fy, fw, fh, fc) := fill? then
          if fx ≤ x && x < fx + fw && fy ≤ y && y < fy + fh then
            out := out.push (t, ThemePalette.controlRatio s.theme fc c)
    | _ => pure ()
  return out

/-- For every theme of `controlThemes`, in the pixel GUI at 1440 × 900: Save and the lit Mode
segment, and Accept while the theme is shown as an imported one, reach 4.5 : 1; the colours the
dialogs' and the Library's primary buttons and the badges are drawn with reach it too. -/
def controlChecks (ck : Check) : IO Unit := do
  let mut bad : Array String := #[]
  let mut seen : Nat := 0
  for (nm, sp) in controlThemes do
    let s := ThPixel.openAt 1440 900 sp
    let lit := if ThemeEditor.shownMode s == .light then "Light" else "Dark"
    let rs := headerRatios s ["Save", lit]
    -- the same theme shown as an imported one: its preview's Accept
    let (si, _) := ThPixel.openAt 1440 900 .dark2026 |>.startImport sp {}
    let si := ThPixel.feedG si []
    let ri := headerRatios si ["Accept"]
    if rs.size < 2 || ri.size < 1 then bad := bad.push s!"{nm}: controls not found {rs} {ri}"
    for (l, r) in rs ++ ri do
      seen := seen + 1
      if r < 4.5 then bad := bad.push s!"{nm}: {l} {ThemeCheck.ratioStr r}"
    let th := s.theme
    for (l, sl, f) in [("dialog and Library primary button", ThemeSlot.button,
          th.bgOr .button th.accent.fg),
        ("badge", .badge, th.bgOr .badge th.accent.fg)] do
      let r := ThemePalette.controlRatio th f (ThemePalette.controlText th sl f)
      if r < 4.5 then bad := bad.push s!"{nm}: {l} {ThemeCheck.ratioStr r}"
  ck "controls: every primary button's text reaches 4.5:1 on its fill, in every theme"
    (bad.isEmpty && seen ≥ 3 * controlThemes.length) s!"{seen} measured; {bad}"
  -- without the rule the light theme's Accept was white on its near-white fill
  let light := unset .light2026 [.button, .buttonHoverBg, .accent, .badge]
  let th := (ThPixel.openAt 1440 900 light).theme
  let raw := ThemePalette.controlRatio th (th.bgOr .button th.accent.fg)
    (th.fgOr .button (.rgb 255 255 255))
  ck "controls: a light theme without button colours draws white on a near-white fill unhelped"
    (raw < 1.5) (ThemeCheck.ratioStr raw)

/-! ## Contrast High -/

/-- IDEiL Dark and IDEiL Light at Contrast High (`C`): no failure on the Check page in any front
end; and their Normal themes are the recorded ones (`ThemePreview.specHash`). -/
def highChecks (ck : Check) : IO Unit := do
  let mut bad : Array String := #[]
  for fe in ThCheck.fronts do
    for (k, sp) in [("ideilDark", ThemeSpec.ideilDark), ("ideilLight", .ideilLight)] do
      let s := ThCheck.go (ThCheck.openIn sp fe) [k' 'C', k' '9']
      let fs? := ThemeEditor.failuresNow? s
      if !s.contrastHigh then bad := bad.push s!"{k} {fe}: not High"
      if fs?.isNone then bad := bad.push s!"{k} {fe}: not measured"
      for f in fs?.getD #[] do bad := bad.push s!"{k} {fe}: {ThCheck.failStr f}"
  ck "contrast: IDEiL Dark and IDEiL Light have no contrast failure at High in any front end"
    bad.isEmpty s!"{bad.toList.take 6}"
  -- the Normal themes stay as they were
  let dk := ThemePreview.specHash .ideilDark
  let lt := ThemePreview.specHash .ideilLight
  ck "contrast: IDEiL Dark's and IDEiL Light's Normal themes are unchanged"
    (dk == normalDark && lt == normalLight) s!"{dk} {lt}"
where
  /-- A key. -/
  k' (c : Char) : Event := .key (.char c)
  /-- `ThemePreview.specHash .ideilDark` as recorded before chrome.accent was solved as text, with
  the banner slots added (`chrome.banner`, `chrome.bannerIcon`: the list's active selection
  colours); without those two slots the digest is the earlier 12745164017942923044. -/
  normalDark : UInt64 := 2948274748729492284
  /-- `ThemePreview.specHash .ideilLight` as recorded before chrome.accent was solved as text, with
  the banner slots added; without them the digest is the earlier 12909883661200814675. -/
  normalLight : UInt64 := 9079551245861970325

/-! ## The import's count -/

/-- An imported theme in the preview: the import line says `contrast problems …` until the scenes
are measured, then the Check page's count (the measured failures), not the import's own count. -/
def importCountChecks (ck : Check) : IO Unit := do
  let s0 := designer .dark2026 (w := 220)
  let rep : ThemeImportReport :=
    { name := "QA Dark", file := "qa-dark-color-theme.json", keysRead := 22, slotsSet := 26,
      slotsDefault := 162, contrast := 99 }
  let sp := { ThemeSpec.darkModern with name := "QA Dark" }
  let (s1, _) := s0.startImport sp rep
  let before := ThemeEditor.toolbarInfo s1 220 none
  let s2 := go s1 []
  let fs := (ThemeEditor.failuresNow? s2).getD #[]
  let after := ThemeEditor.toolbarInfo s2 220
  let check := ThemeEditor.failuresOn fs .check
  ck "import: the line counts the measured contrast problems, the Check page's, once measured"
    ((before.splitOn "contrast problems …").length > 1 &&
      (after.splitOn s!"· {fs.size} contrast problem").length > 1 &&
      (after.splitOn "99 contrast").length == 1 && check.size == fs.size && fs.size > 0)
    s!"before '{before}' after '{after}' ({fs.size} measured, {check.size} on the Check page)"

/-! ## The Pair view in a narrow window; the picker on a seed -/

/-- `P` at 640 × 420 points and in an 80 × 24 terminal says that it needs a wider window; at 1440 ×
900 it shows both modes. The picker opened on the Background seed (80 × 24) names the seed. -/
def smallChecks (ck : Check) : IO Unit := do
  -- 640 × 420 points as the designer opens there: the list only, the preview hidden
  let s640 := PixelHitPath.settle ((PixelHitPath.scene 640 420 #["/w/a.lean"]).setTheme .ideilDark)
  let (s640, cs) := ThDesigner.openD s640
  let narrow := ThPixel.feedG (ThPixel.settled s640 cs) [k 'P']
  let wide := ThPixel.feedG (ThPixel.openAt 1440 900 .ideilDark) [k 'P']
  let term := go (designer .ideilDark (w := 80) (h := 24)) [k 'P']
  let says (s : State) (t : String) := ((ted s).hint.splitOn t).length > 1
  ck "pair: P in a window too narrow for two previews says it needs a wider window"
    (says narrow "needs a wider window" && says term "needs a wider window" &&
      says wide "the scene in both modes" && (ted wide).pairView)
    s!"640: '{(ted narrow).hint}'; 80x24: '{(ted term).hint}'; 1440: '{(ted wide).hint}'"
  -- the Background seed: the Palette page's first row
  let s := go (designer .ideilDark (w := 80) (h := 24)) [k '1']
  let s := go (s.select (.seed .background)) [.key .enter, .key .enter]
  ck "picker: opened on a seed, the hint names the seed, not the slot it is read from"
    ((ted s).picker.isSome && (ted s).hint.startsWith "Background seed: pick a colour")
    (ted s).hint

/-! ## The slow keys behind the jobs -/

/-- The commands of one step, with the jobs left unanswered. -/
def stepOnly (s : State) (es : List Event) : State × Array Cmd := ThDesigner.feed s es

/-- The recipe job's answer to the first `AppJob.themeWork` among `cs`, fed to `s`. -/
def answerWork (s : State) (cs : Array Cmd) : State × Array Cmd :=
  match cs.findSome? ThBudget.workAnswer with
  | some ev => update s ev
  | none => (s, #[])

/-- `m`, `o`, `C`, `M` and `s` behind the recipe and map jobs: the pending state at once, edits
made meanwhile applied in order, stale answers dropped. -/
def jobChecks (ck : Check) : IO Unit := do
  let s := go (designer .ideilDark) [k '3']
  -- `m`: nothing derived yet, the hint says so; `i` meanwhile waits
  let (s1, c1) := stepOnly s [k 'm']
  let (s2, c2) := stepOnly s1 [k 'i']
  ck "jobs: m asks the recipe job; the theme stays as it is meanwhile and the hint says so"
    ((ted s1).work?.isSome && s1.themeSpec == s.themeSpec &&
      (ted s1).hint.endsWith ThemeEditor.preparing && (c1.findSome? ThBudget.workAnswer).isSome)
    (ted s1).hint
  ck "jobs: an edit made meanwhile waits" ((ted s2).pending.size == 1 && c2.isEmpty) (ted s2).hint
  let (s3, c3) := answerWork s2 c1
  let s3 := go s3 []
  let kw := s3.selectedSlot
  ck "jobs: the answer shows the light mode, then applies the edit that waited"
    ((recipeOf s3).mode == .light && (recipeOf s3).paired && (s3.themeSpec.get kw).italic &&
      (ted s3).pending.isEmpty && (ted s3).work?.isNone && !(ted s3).hint.endsWith
        ThemeEditor.preparing && c3.size ≥ 0)
    s!"{repr (recipeOf s3).mode} {kw.key} {(s3.themeSpec.get kw).italic}"
  -- a stale answer: the theme set from outside meanwhile
  let (sx, _) := (s1.applyTheme s1.darkPreset)
  let (sx, _) := answerWork (go sx []) c1
  ck "jobs: an answer for a theme no longer in use is dropped"
    (sx.themeSpec.name != "IDEiL Light (edited)" && (ted sx).work?.isNone) sx.themeSpec.name
  -- `z` takes back the edit being prepared; its answer is dropped
  let (sz, _) := stepOnly s1 [k 'z']
  let (sz, _) := answerWork sz c1
  ck "jobs: z before the answer takes the edit back; the answer is dropped"
    ((recipeOf sz).mode == .dark && sz.themeSpec == s.themeSpec) (ted sz).hint
  -- `C`, `o`, `M` ask the job too
  let asks (t : State) (c : Char) := ((stepOnly t [k c]).2.findSome? ThBudget.workAnswer).isSome
  let sp := go s [k 'm']
  ck "jobs: C, o and M ask the recipe job"
    (asks s 'C' && asks sp 'o' && asks s 'M') ""
  -- the map job: a scene not shown yet, its map pending until the answer; a stale map dropped
  let g := ThPixel.openAt 1440 900 .ideilDark
  let (g1, gc) := stepOnly g [k 's']
  let pend := (cacheOf g1).mapPending && (cacheOf g1).map.paints.isEmpty
  let mev := gc.findSome? ThBudget.mapAnswer
  let (g2, _) := match mev with | some ev => update g1 ev | none => (g1, #[])
  ck "jobs: s to a scene not shown yet draws it at once, its map pending until the map job answers"
    (pend && mev.isSome && !(cacheOf g2).mapPending && (cacheOf g2).map.paints.size > 0 &&
      (cacheOf g1).frame.cols > 0) s!"pending {pend}"
  -- a press on the preview while its map is pending is made when the map arrives
  let m2 := (cacheOf g2).map
  let cell := ((Array.range (m2.cols * m2.rows)).find? fun j => m2.ink.getD j false).map
    fun j => (j % m2.cols, j / m2.cols)
  match cell, mev with
  | some (x, y), some ev =>
    let want := (g2.selectAtCell x y).cur.themeEd.sel
    let p1 := g1.selectAtCell x y
    let p2 := (update p1 ev).1
    ck "jobs: a press on the preview while its map is pending is made when the map arrives"
      ((ted p1).pickWant?.isSome && (ted p2).sel == want && (ted p2).pickWant?.isNone)
      s!"{repr want} {repr (ted p2).sel}"
  | _, _ => ck "jobs: a cell to press" false ""
  let (g3, _) := stepOnly g1 [k 's']
  let (g3, _) := match mev with | some ev => update g3 ev | none => (g3, #[])
  ck "jobs: a map made for a scene no longer shown is dropped"
    ((cacheOf g3).mapPending && (cacheOf g3).map.paints.isEmpty) ""

/-! ## What the slow keys cost -/

/-- What each part of the slow keys' steps costs, printed (`IDEIL_THEME_FIXES_BREAKDOWN=1`, under
the
timing lock): the whole step (`update` and `kick`) of `m` on a recipe that is not a pair yet, `z`
after it, `o`, `C`, `M` and `s` to a scene not shown yet, and the parts of `m`. -/
def breakdown (_ck : Check) : IO Unit := do
  if (← IO.getEnv "IDEIL_THEME_FIXES_BREAKDOWN").isNone then return
  for (w, h) in #[(1440, 900), (2560, 1440)] do
    let s0 := ThDesigner.withRecipe (ThPixel.openAt w h .ideilDark)
    let s0 := { s0 with sysLight? := some false }
    let afterM := ThPixel.feedG s0 [k 'm']
    let step (s : State) (es : List Event) (i : Nat) : Nat :=
      let (s1, _) := ThDesigner.feed s es
      (ted s1).hint.length + i
    let r := (ted s0).recipe?.getD default
    let pairUp (i : Nat) : Nat := (r.pairUp r.mode ThemeEditor.takenNames).overDark.size + i
    let r1 := r.pairUp r.mode ThemeEditor.takenNames
    let apply (i : Nat) : Nat :=
      (s0.applyRecipe r1 { r1 with mode := .light } .all).1.themeSpec.styles.size + i
    let sLight := (s0.applyRecipe r1 { r1 with mode := .light } .all).1
    let kickOnly (i : Nat) : Nat := (kick sLight).1.cols + i
    -- a key's step, and the step of the recipe job's answer it asked for (the job's work done
    -- before the timing, as the job does it off the main thread)
    let answered (s : State) (es : List Event) : State × Option Event :=
      let (s1, cs) := ThDesigner.feed s es
      let ev := cs.findSome? fun
        | .io (.themeWork r ed l key) =>
          some (Event.app (.themeWork key (r.work l ThemeEditor.takenNames ed)))
        | _ => none
      (s1, ev)
    -- the answer step alone: the key's step and the job's work done before the timing
    let answerOf (s : State) (es : List Event) : IO (Nat → Nat) := do
      let (s1, ev?) ← pure (answered s es)
      let some ev := ev? | return fun i => i
      if (ted s1).work?.isNone then IO.println "THFIX breakdown: no work asked"
      return fun i => (ted (update s1 ev).1).hint.length + i
    let mAns ← answerOf s0 [k 'm']
    let oAns ← answerOf afterM [k 'o']
    let cAns ← answerOf s0 [k 'C']
    let fAns ← answerOf s0 [k 'M']
    let (load, rows) ← ThProv.withTimingLock (owner := "LeanTests/ThFixes.lean") do
      let _ ← ThProv.timeRuns 3 (step s0 [k 'C'])
      let mut out : Array (String × Array Span) := #[]
      out := out.push ("m, the key", ← ThProv.timeRuns 8 (step s0 [k 'm']))
      out := out.push ("m, the answer", ← ThProv.timeRuns 8 mAns)
      out := out.push ("  pairUp", ← ThProv.timeRuns 8 pairUp)
      out := out.push ("  applyRecipe .all", ← ThProv.timeRuns 8 apply)
      out := out.push ("  kick after it", ← ThProv.timeRuns 8 kickOnly)
      out := out.push ("z after m", ← ThProv.timeRuns 8 (step afterM [k 'z']))
      out := out.push ("o, the key", ← ThProv.timeRuns 8 (step afterM [k 'o']))
      out := out.push ("o, the answer", ← ThProv.timeRuns 8 oAns)
      out := out.push ("C, the key", ← ThProv.timeRuns 8 (step s0 [k 'C']))
      out := out.push ("C, the answer", ← ThProv.timeRuns 8 cAns)
      out := out.push ("M, the key", ← ThProv.timeRuns 8 (step s0 [k 'M']))
      out := out.push ("M, the answer", ← ThProv.timeRuns 8 fAns)
      out := out.push ("s, a scene not shown yet", ← ThProv.timeRuns 8 (step s0 [k 's']))
      let sz := previewSize s0
      let nextId := (ted (ThDesigner.feed s0 [k 's']).1).scene
      out := out.push ("  portOf", ← ThProv.timeRuns 8 fun i =>
        (portOf nextId sz .gui s0.uiMetrics).regions.size + i)
      let pt := portOf nextId sz .gui s0.uiMetrics
      out := out.push ("  frame", ← ThProv.timeRuns 8 fun i => (pt.frame s0.themeSpec).cols + i)
      let fr := pt.frame s0.themeSpec
      out := out.push ("  shown", ← ThProv.timeRuns 8 fun i =>
        (fr.resolve (pt.pal s0.themeSpec)).cols + i)
      out := out.push ("  ThemeCheck.kick", ← ThProv.timeRuns 8 fun i =>
        (ThemeCheck.kick (ThDesigner.feed s0 [k 's']).1).1.cols + i)
      return (← ThProv.loadAvg, out)
    for (n, xs) in rows do
      let (m, p) := ThProv.stats xs
      LeanTests.Support.say
        note!"THFIX breakdown {w} × {h}: {n} {m.msFloatText} / {p.msFloatText} ms (load \
        {load})"
    -- the frame's parts after the recipe job's answer to `m` (the theme switched to light)
    let (s1, ev?) ← pure (ThBudget.askedJob s0 [k 'm'] ThBudget.workAnswer)
    if let some ev := ev? then
      let (sA, _) ← pure (update s1 ev)
      let parts : Array (String × (State → Nat → Nat)) := #[
        ("prepareFrame", fun s i => (s.prepareFrame).cols + i),
        ("Draw.frame", fun s i => (Draw.frame s).chrome.size + i),
        ("render", fun s i => (render s s.cols s.rows).cols + i),
        ("hit map", fun s i => (VM.Hit.Map.of s).lines.size + i),
        ("palette", fun s i => (ThemePalette.ofTheme s.theme).size + i)]
      for (n, f) in parts do
        let a ← ThProv.timeRuns 5 (f sA)
        let b ← ThProv.timeRuns 5 (f s0)
        LeanTests.Support.say
          note!"THFIX parts {w} × {h}: {n} after m {(ThProv.stats a).1.msFloatText} ms, \
          before {(ThProv.stats b).1.msFloatText} ms"
    -- the GUI shell's whole steps on the stub backend: the key's, then the next ones while the
    -- jobs answer (2 ms apart)
    for c in ['m', 'C', 'M', 's'] do
      let (r, b) ← PixelChrome.pxShell w h
      let some sh ← IdeilGui.step b {} { st := s0 } | IO.println "THFIX frames: no shell"
      let mut sh := sh
      for _ in [0:3] do sh := (← IdeilGui.step b {} sh).getD sh
      discard <| IdeilGui.Stub.take r
      r.keys.set #[.char c]
      let mut out : Array LeanTests.Support.SpanText := #[]
      for _ in [0:6] do
        let (sh', t) ← LeanTests.Support.timeOf (IdeilGui.step b {} sh)
        sh := sh'.getD sh
        out := out.push t.msFloatText
        IO.sleep 2
      LeanTests.Support.say note!"THFIX frames {w} × {h}: {c}: {out} ms"

/-- A timing unit (under the timing lock): in the GUI shell on the stub backend at 2560 × 1440,
the step that takes `m`, `o`, `C` or `s` costs at most 4 ms more than a step with no input (the
median of the paired differences of 9 runs each): the work those keys start runs in the jobs'
tasks, not while the tasks are made. -/
def shellTiming (ck : Check) : IO Unit := do
  let s0 := ThDesigner.withRecipe (ThPixel.openAt 2560 1440 .ideilDark)
  let s0 := { s0 with sysLight? := some false }
  let afterM := ThPixel.feedG s0 [k 'm']
  let (load, rows) ← ThProv.withTimingLock (owner := "LeanTests/ThFixes.lean shell") do
    let mut out : Array (Char × Span) := #[]
    for (c, st) in [('m', s0), ('o', afterM), ('C', s0), ('s', s0)] do
      let mut diffs : Array Span := #[]
      for _ in [0:9] do
        let (r, b) ← PixelChrome.pxShell 2560 1440
        let some sh ← IdeilGui.step b {} { st } | continue
        let mut sh := sh
        for _ in [0:2] do sh := (← IdeilGui.step b {} sh).getD sh
        discard <| IdeilGui.Stub.take r
        let (idle, still) ← LeanTests.Support.timeOf (IdeilGui.step b {} sh)
        let idle := idle.getD sh
        r.keys.set #[.char c]
        let (_, keyed) ← LeanTests.Support.timeOf (IdeilGui.step b {} idle)
        -- (a span less a longer one is no time)
        diffs := diffs.push (keyed - still)
      out := out.push (c, (ThProv.stats diffs).1)
    return (← ThProv.loadAvg, out)
  for (c, d) in rows do
    LeanTests.Support.say note!"  shell: {c} adds {d.msFloatText} ms to a step (load {load})"
  LeanTests.Support.boundCheckAll ck
      "jobs: m, o, C and s add at most 4 ms to the GUI shell's step (the work runs in the tasks)"
    (rows.map fun (c, d) => (c.toString, d, Span.ofMs 4)) s!"load {load}"

/-- Every check of this module that needs no timing. -/
def run (ck : Check) : IO Unit := do
  undoChecks ck
  filterChecks ck
  reachChecks ck
  controlChecks ck
  highChecks ck
  importCountChecks ck
  smallChecks ck
  jobChecks ck

end ThFixes
