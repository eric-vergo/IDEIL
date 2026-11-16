/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Update
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.ThScenes
import LeanTests.ThProv

/-!
# The theme designer in cells

Run from `LeanTests/Gui.lean`'s `main`: the model's checks in the stub suite (`run`), the rest alone
with `IDEIL_TH_ONLY=1` (`runAll`, `runTiming`). Checks of the preview-first theme designer
(`Ideil/UI/ThemeEditor.lean`, `Ideil/UI/ThemePreview/Kick.lean`), driven through `update` as the
shells drive it, with the two background jobs run in place and their answers fed back as
`Event.app`:

1. pointing: the cell the perturbation oracle says only `token.keyword` paints selects it (and the
   pty scenario `129_theme_designer` clicks that cell); on darkPlus in the terminal the status bar's
   background selects `chrome.status`'s foreground, and the probe line says it is reversed;
2. before the owner job answers the probe line names the drawn value and a click selects it; `g` on
   `token.ident` selects `editor.text`;
3. the reach: selecting `editor.text` underlines the identifier cells too; the cache equals a fresh
   nudged render and contains the owner regions (the record's test 8.2.8);
4. `t` steps in reading order; at 80 × 24 the preview is hidden and `v` shows it;
5. the counts: Dark 2026's page counts equal the failing measured pairs once the pair job answers,
   `…` before; a stale answer is dropped;
6. no designer action raises a toast; `f` raises the selected pair to its target; no
   `slotAtSample` remains; the designer's state imports no `State` module;
7. the partial re-derive equals a whole `derive`; the layout constants are the scenes';
8. (`runTiming`, alone) the compiled cost of a seed nudge and of a reach, under the timing lock.
-/

namespace ThDesigner

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.ThemePreview
open LeanTests.Support (Check)

/-! ## Driving the designer -/

/-- A terminal (or GUI drawn in cells) state on a Lean file, `w × h`, theme `sp`; no side bar, as
the pty scenarios open a single file. -/
def base (w h : Nat) (sp : ThemeSpec) (gui : Bool := false) : State :=
  let d : EditorDoc :=
    { buf := Buffer.ofString ThemeEditor.sampleText, doc := { path := "/tmp/th5/a.lean" } }
  let s : State := { State.ofDoc d w h with isGui := gui }
  let s := { s with prefs := { s.prefs with sidebar := false } }.initTheme {}
  let s := s.setTheme sp
  (update s (.resize w h)).1

/-- Feed events through `update`, keeping the commands. -/
def feed (s : State) (es : List Event) : State × Array Cmd :=
  es.foldl (fun (s, cs) e => let (s, c) := update s e; (s, cs ++ c)) (s, #[])

/-- The designer's jobs among `cmds` (the owner column, the pairs, the recipe) run in place, their
answers fed back (`rounds` times, since an
answer can issue another job). -/
def runJobs (s : State) (cmds : Array Cmd) (rounds : Nat := 3) : State := Id.run do
  let mut s := s
  let mut cmds := cmds
  for _ in [0:rounds] do
    let mut next : Array Cmd := #[]
    for c in cmds do
      match c with
      | .io (.themeOwner sc size fe sp caps m key) =>
        let (shape, col) := runOwner sc size fe sp caps m
        let (s', c') := update s (.app (.themeOwner key sc shape col))
        s := s'
        next := next ++ c'
      | .io (.themeProbe ids size fe sp caps m keys) =>
        let (s', c') := update s (.app (.themePairs keys (runProbe ids size fe sp caps m)))
        s := s'
        next := next ++ c'
      | .io (.themeReach sc size fe sp nsp m key) =>
        let (s', c') := update s (.app (.themeReach key (runReach sc size fe sp nsp m)))
        s := s'
        next := next ++ c'
      | .io (.themeMap sc size fe sp m key) =>
        let (mp, shape) := runMap sc size fe sp m
        let (s', c') := update s (.app (.themeMap key mp shape))
        s := s'
        next := next ++ c'
      | .io (.themeRecipe sp _ key c?) =>
        let (s', c') := update s (.app (.themeRecipe key (sp.designRecipe c?) #[]))
        s := s'
        next := next ++ c'
      | .io (.themeWork r ed l key) =>
        let (s', c') := update s (.app (.themeWork key (r.work l ThemeEditor.takenNames ed)))
        s := s'
        next := next ++ c'
      | _ => pure ()
    cmds := next
  return s

/-- The map jobs among `cmds` alone answered (`AppJob.themeMap`: the visible scene's decoded value
probe), the other jobs left unanswered. -/
def mapsOnly (s : State) (cmds : Array Cmd) : State :=
  cmds.foldl (init := s) fun s c =>
    match c with
    | .io (.themeMap sc size fe sp m key) =>
      let (mp, shape) := runMap sc size fe sp m
      (update s (.app (.themeMap key mp shape))).1
    | _ => s

/-- `LeanTests.Support.withRecipe`: the designer's recipe for the theme in use, as its job answers.
-/
def withRecipe (s : State) : State := LeanTests.Support.withRecipe s

/-- The designer opened on `s` (its first step run, the jobs not). -/
def openD (s : State) : State × Array Cmd :=
  let (s, _) := Command.run .openThemeEditor s
  update s (.focus true)

/-- A key event. -/
def key (k : Ideil.Term.Key) : Event := .key k

/-- A press and release at a screen cell. -/
def click (c r : Nat) (clicks : Nat := 1) : List Event :=
  [.mouse { kind := .press, button := .left, col := c, row := r, clicks },
   .mouse { kind := .release, button := .left, col := c, row := r }]

/-- The designer's state on the active tab. -/
def ted (s : State) : ThemeEditorState := s.cur.themeEd

/-- The designer's cache. -/
def cacheOf (s : State) : Cache := (ted s).preview.getD default

/-- The host cell of scene cell (`x`, `y`) of the preview. -/
def hostCell (s : State) (x y : Nat) : Nat × Nat :=
  let rg := s.themeRegions
  (rg.preview.x + x, rg.preview.y + y)

/-- The scene cells whose foreground is owned by slot channel `k`/`ch` and changes when it alone
is nudged (the perturbation oracle), with no other slot's nudge among `others` changing it. -/
def oracleCells (s : State) (k : ThemeSlot) (others : Array ThemeSlot) : Array (Nat × Nat) :=
  let c := cacheOf s
  match (ted s).port with
  | none => #[]
  | some p =>
    let sp := s.themeSpec
    let changed (sl : ThemeSlot) : Array Nat :=
      match Paint.diffElems c.frame (p.frame (Paint.nudge sp sl .fg)) #[] #[] with
      | .ok es => es
      | .error _ => #[]
    let mine := changed k
    let theirs := others.flatMap changed
    let m := c.map
    (mine.filter fun i => i % 2 == 1 && !theirs.contains i &&
        (m.paints.getD i default).owner == .slot k .fg).map fun i =>
      ((i / 2) % m.cols, (i / 2) / m.cols)

/-- The scenario that clicks the oracle's `token.keyword` cell. -/
def scenarioPath : System.FilePath := "tests/scenarios/129_theme_designer.txt"

/-! ## The checks -/

/-- Pointing, selection and the probe line. -/
def runPointing (ck : Check) : IO Unit := do
  -- 1. the oracle's token.keyword cell, in the terminal at 140 × 40 (the scenario's size)
  let (s, cs) := openD (base 140 40 .dark2026Term)
  let s := runJobs s cs
  ck "TH5: the designer is wide at 140 × 40 and shows the workbench"
    (s.themeRegions.wide && (cacheOf s).frame.cols > 0 && (cacheOf s).map.owned)
    s!"{repr s.themeRegions.preview}"
  let cells := oracleCells s .tokKeyword #[.tokHashCommand, .tokInterp]
  match cells[0]? with
  | none => ck "TH5: the oracle finds a cell only token.keyword paints" false ""
  | some (x, y) =>
    let (hc, hr) := hostCell s x y
    let (s1, _) := feed s (click hc hr)
    ck "TH5: a click on the cell only token.keyword paints selects it"
      ((ted s1).sel == .slot .tokKeyword .fg) s!"{repr (ted s1).sel} at {hc},{hr}"
    -- the scenario clicks one of the oracle's cells (1-based)
    let txt ← IO.FS.readFile scenarioPath
    let clickLine := (txt.splitOn "\n").find? (·.startsWith "click ")
    let target := match clickLine.map (·.splitOn " ") with
      | some [_, a, b] => (a.toNat?, b.toNat?)
      | _ => (none, none)
    let inOracle := match target with
      | (some a, some b) => cells.any fun (x, y) => hostCell s x y == (a - 1, b - 1)
      | _ => false
    ck "TH5: the pty scenario clicks a cell only token.keyword paints" inOracle
      s!"{clickLine} oracle {cells.extract 0 4} first host {hc + 1} {hr + 1}"
  -- 2. darkPlus in the terminal: the status bar's background
  let (s, cs) := openD (base 140 40 .darkPlus)
  let s := runJobs s cs
  let c := cacheOf s
  let bar := ((ted s).port.map (·.regions)).getD #[] |>.find? (·.2 == "status bar")
  match bar with
  | none => ck "TH5: the workbench shows a status bar" false ""
  | some (b, _) =>
    -- a cell of the bar without ink
    let blank := (List.range b.w).find? fun i =>
      !(c.map.ink.getD ((b.y) * c.map.cols + b.x + b.w - 1 - i) false)
    let x := b.x + b.w - 1 - blank.getD 0
    let (hc, hr) := hostCell s x b.y
    let (s1, _) := feed s (click hc hr)
    let line := ThemeEditor.probeLine s1
    ck "TH5: darkPlus: a click on the status bar's background selects chrome.status's foreground"
      ((ted s1).sel == .slot .status .fg) s!"{repr (ted s1).sel}"
    ck "TH5: darkPlus: the probe line says the bar is reversed"
      ((line.splitOn "reversed").length > 1) line
  -- 3. before the owner job: the drawn value (the GUI drawn in cells: explicit editor text)
  let (s, cs) := openD (base 140 40 .dark2026 (gui := true))
  let s := mapsOnly s cs
  let c := cacheOf s
  let idents := (Array.range (c.map.cols * c.map.rows)).filter fun j =>
    c.map.ink.getD j false && (c.map.paints.getD (2 * j + 1) default).drawn == .slot .editor .fg
  match idents[0]? with
  | none => ck "TH5: the workbench draws editor.text" false ""
  | some j =>
    let (x, y) := (j % c.map.cols, j / c.map.cols)
    let (hc, hr) := hostCell s x y
    let (s1, _) := feed s (click hc hr)
    let line := ThemeEditor.probeLine s1
    ck "TH5: before the owner job the probe line names the drawn value"
      (!c.map.owned && (line.splitOn "drawn as editor.text").length > 1) line
    ck "TH5: before the owner job a click selects the drawn value"
      ((ted s1).sel == .slot .editor .fg) s!"{repr (ted s1).sel}"
  -- g on token.ident (from the list: Syntax page)
  let (s, _) := openD (base 140 40 .dark2026)
  let s := s.select (.slot .tokIdent .fg)
  let (s1, _) := feed s [key (.char 'g')]
  ck "TH5: g on token.ident selects editor.text" ((ted s1).sel == .slot .editor .fg)
    s!"{repr (ted s1).sel} {(ted s1).hint}"
  -- after the owner job, an identifier is owned by token.ident and g goes to editor.text
  let (s, cs) := openD (base 140 40 .dark2026Term)
  let s := runJobs s cs
  let c := cacheOf s
  let owned := (Array.range (c.map.cols * c.map.rows)).find? fun j =>
    c.map.ink.getD j false && (c.map.paints.getD (2 * j + 1) default).owner == .slot .tokIdent .fg
  match owned with
  | none => ck "TH5: an identifier is owned by token.ident" false ""
  | some j =>
    let (hc, hr) := hostCell s (j % c.map.cols) (j / c.map.cols)
    let (s1, _) := feed s (click hc hr)
    let (s2, _) := feed s1 [key (.char 'g')]
    ck "TH5: a click on an identifier selects token.ident, g then editor.text"
      ((ted s1).sel == .slot .tokIdent .fg && (ted s2).sel == .slot .editor .fg)
      s!"{repr (ted s1).sel} {repr (ted s2).sel} {ThemeEditor.probeLine s1}"

/-- The reach (test 8.2.8) and `t` stepping, the narrow arrangement. -/
def runReach (ck : Check) : IO Unit := do
  -- Dark 2026 in the GUI drawn in cells: identifiers follow editor.text
  let (s, cs) := openD (base 140 40 .dark2026 (gui := true))
  let s := runJobs s cs
  let (s, _) := update (s.select (.slot .editor .fg)) (.focus true)
  let c := cacheOf s
  match c.reach, (ted s).port with
  | some (rk, bs), some p =>
    let n := nudged s.themeSpec (reachChannels (ted s).recipe? (.slot .editor .fg))
    let fresh := Paint.diffBoxes c.frame (p.frame n) (p.pal s.themeSpec) (p.pal n) p.placement
    ck "TH5 8.2.8: the reach cache equals a fresh nudged render"
      (rk.sel == .slot .editor .fg && fresh.toOption == some bs) s!"{bs.size}"
    let inReach (b : Paint.Box) := (List.range b.h).all fun dy => (List.range b.w).all fun dx =>
      bs.any fun r => r.contains (b.x + dx) (b.y + dy)
    let own := c.map.regions .editor .fg
    ck "TH5 8.2.8: the reach contains the owner regions" (own.all inReach) s!"{own.size}"
    -- the identifier cells drawn in editor.text's colour (owned by token.ident)
    let m := c.map
    let idents := ((Array.range (m.cols * m.rows)).filter fun j =>
      m.ink.getD j false && (m.paints.getD (2 * j + 1) default).owner == .slot .tokIdent .fg &&
        (m.paints.getD (2 * j + 1) default).drawn == .slot .editor .fg).map fun j =>
      (⟨j % m.cols, j / m.cols, 1, 1⟩ : Paint.Box)
    ck "TH5: selecting editor.text underlines the identifier cells too"
      (!idents.isEmpty && idents.all inReach)
      s!"{idents.size} {(idents.filter (!inReach ·)).extract 0 3 |>.map fun b => (b.x, b.y)}"
    let scr := render s s.cols s.rows
    let some b := idents[0]? | ck "TH5: identifier region" false ""; return
    let (hc, hr) := hostCell s b.x b.y
    ck "TH5: the reach is drawn as underlined cells" (scr.get hr hc).style.underline ""
  | _, _ => ck "TH5: the reach exists" false ""
  -- t steps in reading order
  let (s1, _) := feed s [key (.char 't'), key (.char 't'), key (.char 't'), key (.char 't')]
  let steps := (cacheOf s).map.steps
  ck "TH5: t steps through the preview's regions in reading order"
    ((ted s1).step? == some 3 && (ted s1).probe? == (steps[3]?.map fun (b, _) => (b.x, b.y)) &&
      (List.range 3).all fun i => match steps[i]?, steps[i + 1]? with
        | some (a, _), some (b, _) => a.y < b.y || (a.y == b.y && a.x ≤ b.x)
        | _, _ => false)
    s!"{repr (ted s1).step?} {repr (ted s1).probe?} {steps.extract 0 5 |>.map fun (b, _) =>
      (b.x, b.y)}"
  let (s2, _) := feed s1 [key .enter]
  ck "TH5: Enter selects what t stepped to" ((ted s2).step?.isNone) ""
  -- 80 × 24: hidden; v shows it
  let (n, _) := openD (base 80 24 .dark2026Term)
  ck "TH5: at 80 × 24 the preview is hidden"
    (n.themeRegions.preview.isEmpty && !n.themeRegions.wide && (cacheOf n).frame.cols == 0) ""
  let (n1, _) := feed n [key (.char 'v')]
  ck "TH5: v shows the preview at the list's width"
    (n1.themeRegions.preview.w == (ThemeEditor.area (layout n1)).w &&
      (cacheOf n1).frame.cols == n1.themeRegions.preview.w && n1.themeRegions.list.isEmpty)
    s!"{repr n1.themeRegions.preview}"

/-- The counts, a stale answer, Fix and the toasts. -/
def runCounts (ck : Check) : IO Unit := do
  let (s, cs) := openD (base 140 40 .dark2026 (gui := true))
  let pillOf (s : State) (tb : ThemeSlot.Tab) : String :=
    ThemeEditor.pills.pillText s tb true
  ck "TH5: the page counts show … before the pair job answers"
    ((cacheOf s).pairs.isNone && (pillOf s .editor).endsWith "✗…") (pillOf s .editor)
  -- a stale answer: keys of another theme
  let (st, _) := update s (.app (.themePairs (1, 2) #[]))
  ck "TH5: a stale pair answer is dropped" ((cacheOf st).pairs.isNone) ""
  let (st, _) := update s (.app (.themeOwner 1 .workbench 2 #[]))
  ck "TH5: a stale owner answer is dropped" (!(cacheOf st).map.owned) ""
  let s := runJobs s cs
  let c := cacheOf s
  match ThemeEditor.failuresNow? s with
  | none => ck "TH5: the pairs arrived" false ""
  | some fs =>
    let pages := #[ThemeSlot.Tab.editor, .syntax, .workbench, .widgets, .statusGit, .infoPanel,
      .terminal]
    let ok := pages.all fun tb =>
      let n := (fs.filter fun f => f.page? == some tb).size
      let pill := pillOf s tb
      if n == 0 then !((pill.splitOn "✗").length > 1) else pill.endsWith s!"✗{n}"
    -- the judged failing pairs, distinct, and the declared failures of the slots no scene draws
    let brute := (c.scoredPairs.filter fun (p, r) =>
      failing p r && ThemeCheck.kindOf p r == .judged).map fun (p, _) => ThemeCheck.pairId p
    let declared := (fs.filter (·.declared)).size
    ck "TH5: Dark 2026's page counts equal the failing measured pairs"
      (ok && fs.size == brute.toList.eraseDups.length + declared && fs.size > 0)
      s!"{pages.map (pillOf s ·)} total {fs.size}"
    -- f on the worst failing pair of its foreground slot
    let fixable (p : Paint.Pair) : Bool :=
      (p.fg.drawn matches .slot _ .fg) && (p.bg.drawn matches .slot _ .bg) &&
        (p.role == .glyph || p.role matches .text ..) && (paintSlot? p.fg).isSome &&
        ((paintSlot? p.fg).any fun (k, _) => (s.themeSpec.get k).fg matches .rgb ..)
    let pairs := fs.filterMap fun f => f.pair?.map (·, f.ratio)
    match pairs.reverse.find? fun (p, _) => fixable p with
    | none => ck "TH5: a failing pair with slots on both sides" false ""
    | some (p, r) =>
      let (k, ch) := (paintSlot? p.fg).getD (.editor, .fg)
      let (s1, c1) := feed (s.select (.slot k ch)) [key (.char 'f')]
      let s1 := runJobs s1 c1
      let after := (cacheOf s1).scoredPairs.filter fun (q, _) =>
        paintSlot? q.fg == some (k, ch) && paintSlot? q.bg == paintSlot? p.bg && q.role == p.role
      ck "TH5: f raises the selected pair to its target"
        (!after.isEmpty && after.all fun (q, r?) => r?.any (· ≥ q.role.target - 0.005))
        s!"{k.key} {ThemeEditor.ratioText r} → {after.map fun (_, r) => r} {(ted s1).hint}"
      ck "TH5: f's message is on the hint row, no toast"
        (s1.message.isEmpty && s1.toastStack.isEmpty && !(ted s1).hint.isEmpty) s1.message
  -- no designer action raises a toast
  let acts : List Event := [key (.char '3'), key .down, key .enter, key (.char 'r'),
    key (.char 'p'), key (.char 'l'), key (.char 'g'), key (.char 'z'), key (.char 'Z'),
    key (.char 's'), key (.char 'c'), key (.char 'v'), key (.char 't'), key .esc, key .enter,
    key .enter, key .esc, key (.ctrl 's')]
  let (s2, _) := feed s acts
  ck "TH5: no designer action raises a toast" (s2.message.isEmpty && s2.toastStack.isEmpty)
    s!"{s2.message} / {(ted s2).hint}"

/-- The re-derive, the layout constants, the import closure, the deleted names. -/
def runModel (ck : Check) : IO Unit := do
  let recipes : Array ThemeRecipe :=
    #[ThemeRecipe.ideil, { ThemeRecipe.ideil with mode := .light },
      ThemeRecipe.fit .dark2026 .dark]
  let mut bad : Array String := #[]
  for r in recipes do
    let (sp, e) := ThemeEditor.deriveAll r
    for sd in ThemeRules.Seed.all do
      let c := r.seeds.get sd r.mode
      let r' := r.setSeed sd r.mode ⟨c.r + 9, c.g, c.b - 7⟩
      if (ThemeEditor.rederive r' e sp (.seed sd)).1 != r'.derive r'.mode then
        bad := bad.push s!"seed {sd.key}"
    for k in #[ThemeSlot.tokKeyword, .editor, .selection, .status, .tokIdent, .currentLineBg] do
      let r' := r.setOverride r.mode k { sp.get k with fg := .rgb 200 30 40 }
      if (ThemeEditor.rederive r' e sp (.slot k)).1 != r'.derive r'.mode then
        bad := bad.push s!"override {k.key}"
      let r'' := r.pin k
      if (ThemeEditor.rederive r'' e sp (.slot k)).1 != r''.derive r''.mode then
        bad := bad.push s!"pin {k.key}"
  ck "TH5: the partial re-derive equals a whole derive (every seed, slot edits)" bad.isEmpty
    s!"{bad}"
  let f : Scene.DesignerFrame := {}
  ck "TH5: the scenes' designer frame is the designer's layout"
    (f.listCols == ThemeEditor.listCols + 1 && f.headerRows == ThemeEditor.headerRows &&
      f.trayRows == ThemeEditor.trayRows && f.hintRows == ThemeEditor.hintRows &&
      f.probeRows == ThemeEditor.probeRows) ""
  let cp ← ThScenes.closure "Ideil.UI.ColorPicker"
  let isState (x : String) := x == "Ideil.UI.State" || x.startsWith "Ideil.UI.State."
  ck "TH5: the import closure of ColorPicker holds no Ideil.UI.State module"
    (!cp.any isState && cp.contains "Ideil.UI.ThemePreview.Cache") ""
  -- the deleted re-derivation of the sample
  let mut hits : Array String := #[]
  for d in #["Ideil", "IdeilGui"] do
    for f in ← System.FilePath.walkDir d do
      if f.extension != some "lean" then continue
      let t ← IO.FS.readFile f
      for n in #["slotAtSample", "infoSlotAt", "sampleState", "sampleLayout", "sampleStatus"] do
        if (t.splitOn n).length > 1 then hits := hits.push s!"{f}: {n}"
  ck "TH5: no slotAtSample, infoSlotAt, sampleState, sampleLayout or status strip remains"
    hits.isEmpty s!"{hits}"
  -- every designer key is the designer's, never the key map's
  let (s, _) := openD (base 140 40 .dark2026Term)
  let ks : List Ideil.Term.Key := ['1', '9', '[', ']', 'v', 't', 'T', 'b', 'r', 'p', 'l', 'g', 'f',
    'z', 'Z',
    's', 'S', 'c'].map .char ++ [.up, .down, .enter, .esc]
  let missed := ks.filter fun k => (s.themeEditorKey k {}).isNone
  ck "TH5: the designer takes every key of its map before the key map" missed.isEmpty
    s!"{missed.map reprStr}"

/-- The stub suite's checks: the model (the rest probes scenes: `runAll`). -/
def run (ck : Check) : IO Unit := runModel ck

/-- The checks that probe scenes and run the jobs (a unit of the stub suite's shards; alone with
`IDEIL_TH_ONLY=1`): pointing, the reach, stepping, the counts and Fix; then the timing. -/
def runAll (ck : Check) : IO Unit := do
  runPointing ck
  runReach ck
  runCounts ck

/-! ## Timing -/

/-- The compiled cost of a seed nudge (the edit, the visible scene's refresh and the re-score of
every scene's pairs) and of a reach (one nudged render and its diff) on the workbench in a
140 × 40 terminal, Dark 2026's recipe, under the machine-wide timing lock with the load. Above
load 33 it retries once and then logs `not comparable` instead of failing. -/
def runTiming (ck : Check) : IO Unit := do
  let (s0, cs) := openD (base 140 40 .ideilDark)
  let s0 := runJobs s0 cs
  let s0 := s0.select (.seed .keyword)
  let (s0, _) := update s0 (.focus true)
  let nudge (i : Nat) : Nat :=
    let c := ThemeRecipe.ideil.seeds.get .keyword .dark
    let (s, _) := s0.setSeedColor .keyword ⟨c.r, c.g, c.b - (i % 5).toUInt8 - 1⟩
    let (s, _) := kick s
    (cacheOf s).ratios.size + (cacheOf s).frame.cols
  let reach (i : Nat) : Nat :=
    match (ted s0).port with
    | some p =>
      let sel : Selection := if i % 2 == 0 then .slot .editor .fg else .slot .tokKeyword .fg
      (reachOf p s0.themeSpec (cacheOf s0).frame (reachChannels (ted s0).recipe? sel)).size
    | none => 0
  let measure : IO (Float × (Float × Float) × (Float × Float)) := ThProv.withTimingLock (owner :=
      "TH5 (LeanTests/ThDesigner.lean timing)") do
    let _ ← ThProv.timeRuns 5 nudge
    let a ← ThProv.timeRuns 40 nudge
    let b ← ThProv.timeRuns 40 reach
    let load ← ThProv.loadAvg
    return (load, ThProv.stats a, ThProv.stats b)
  let first ← measure
  let (load, a, b) ← if first.1 > 33 then measure else pure first
  let pairs := ((cacheOf s0).pairs.map (·.size)).getD 0
  let line := s!"seed nudge (edit, visible scene, re-score of {pairs} pairs) {a.1} ms median, \
    {a.2} ms p95; reach {b.1} ms median, {b.2} ms p95 (load {load})"
  if load > 33 then
    IO.println s!"TH5 timing: not comparable (load {load}): {line}"
    ck "TH5: designer timing (not comparable above load 33)" true ""
  else
    IO.println s!"TH5 timing: {line}"
    ck "TH5: seed nudge p95 ≤ 4 ms; reach p95 ≤ 4 ms" (a.2 ≤ 4 && b.2 ≤ 4) line

end ThDesigner
