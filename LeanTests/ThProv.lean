/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Scene
import Ideil.UI.Paint.Pairs
import IdeilGui.Palette
import LeanTests.Support
import LeanTests.ThScenes
import LeanTests.R6B5aHit

/-!
# Paint provenance

Run from `LeanTests/Gui.lean`'s `main`. Checks of what paints each element of the theme designer's
sample scenes:

1. guards: the GUI palette's words of every colour class (frozen), and the frames of every preset,
   scene and front end (`tests/th/frame-digests.txt`, `IDEIL_TH_DIGEST_UPDATE=1` rewrites it);
   the information diagnostic's recolour keeps a token colour equal to the editor text; the import
   closure of `Paint/Types` holds no `State` module; `Screen.resolve`;
2. the codes: unique, far from every constant the painters draw, free of hover-mix aliases, and
   answering every side test as the real colour does (every preset and a theme on `std 7`);
3. the record's tests on the scenes (section 8.2 of the theme designer's architecture record):
   shape (5), substitution (4), owner coverage, agreement and inclusion (3), value decode equals
   perturbation (2), the reach partition (1), the expected failure (7), depth (9);
4. the acceptance points: the status bar as drawn (Dark+ GUI, darkPlus in the terminal), an
   identifier's owner and drawn value (Dark 2026), the tab hover pill as a known site, the reach of
   `editor.text`, the pairs' ratios from provenance after a colour edit;
5. the cost of the visible scene's probes and of the owner job, under the machine-wide timing lock.

The stub suite runs the guards and the codes (`run`). The rest runs alone (`runAll`, with
`IDEIL_TH_ONLY=1`): the quick run, the `th-provenance` stage of `scripts/qa.sh`, takes each test's
quick-gate presets and the ten scenes; `IDEIL_TH_FULL=1` runs every preset of `Paint.presetMatrix`
on the ten scenes and on the pure whole-window states of `LeanTests/R6B5aHit.lean` (the
`th-provenance` row of `scripts/accept.sh`).
-/

namespace ThProv

open Ideil.Core Ideil.Term Ideil.UI Ideil.UI.Scene
open LeanTests.Support (Check)

/-! ## Front ends and frames -/

/-- The GUI's default window at the reference size's cell metrics. -/
def geom : PxGeom := defaultGeom 1440 900

/-- The UI metrics the GUI scenes are built with (codicons on, as in the app). -/
def metrics : UiMetrics := { icons := true }

/-- The presets every check runs, with the names the digest file uses. -/
def matrix : Array (String × ThemeSpec) :=
  #[("dark2026", .dark2026), ("darkModern", .darkModern), ("darkPlusGui", .darkPlusGui),
    ("dark16", .dark16), ("light", .light), ("light2026", .light2026), ("ideilDark", .ideilDark),
    ("ideilLight", .ideilLight), ("darkPlus", .darkPlus), ("dark2026Term", .dark2026Term)]

/-- A front end's name in test labels and the digest file. -/
def feName : ThemeSlot.FrontEnd → String
  | .gui => "gui" | .guiCells => "guiCells" | .terminal => "terminal"

/-- Scene `sc` built for front end `fe` at its reference size: the GUI with pixel chrome at the
preview's points; the GUI drawn in cells (a GUI state without pixel geometry, as
`IDEIL_PX_CHROME=off` runs it) and the terminal at 96 × 28 cells. -/
def built (sc : Scene) : ThemeSlot.FrontEnd → State
  | .gui => sc.build metrics (refSize (some geom))
  | .guiCells => Build.settle { sc.build {} (refSize none) with isGui := true }
  | .terminal => sc.build {} (refSize none)

/-- A state's frame as its front end draws it: composed with pixel chrome, the cells otherwise. -/
def frameOf (s : State) : Screen :=
  let scr := render s s.cols s.rows
  if s.pxGeom.isSome then PxFrame.screen s scr else scr

/-- Every scene built once per front end. -/
def builtAll : Array (ThemeSlot.FrontEnd × Scene × State) :=
  ThemeSlot.FrontEnd.all.flatMap fun fe => Scene.all.map fun sc => (fe, sc, built sc fe)

/-! ## Guards -/

/-- The GUI palette's word of every colour class with the built-in ANSI colours and the default
`0x11223344`, frozen from the backend's resolution before it moved into the UI core. -/
def wordTable : Array (Color × UInt32) :=
  #[(.default, 287454020), (.std 0, 505290495), (.std 3, 3856994559), (.std 7, 3857049087),
    (.std 9, 3442553343), (.bright 0, 1987475199), (.bright 5, 3597719295),
    (.bright 7, 4294967295), (.bright 12, 999222015), (.idx 0, 505290495), (.idx 7, 3857049087),
    (.idx 15, 4294967295), (.idx 16, 255), (.idx 100, 2273771775), (.idx 231, 4294967295),
    (.idx 232, 134744319), (.idx 255, 4008636159), (.idx 256, 255), (.idx 300, 14145535),
    (.rgb 0 0 0, 255), (.rgb 255 255 255, 4294967295), (.rgb 0x12 0x34 0x56, 305420031),
    (.rgb 200 3 99, 3355665407)]

/-- The digest file of the frames before the information recolour compared provenance. -/
def digestPath : System.FilePath := "tests/th/frame-digests.txt"

/-- One line per preset, scene and front end: names and the frame's digest. -/
def digestLines : Array String := Id.run do
  let mut out : Array String := #[]
  for (fe, sc, st) in builtAll do
    for (name, sp) in matrix do
      out := out.push s!"{name} {sc.id.key} {feName fe} {frameDigest (frameOf (themed st sp {}))}"
  return out

/-- A theme whose keyword colours are the editor text's: Dark 2026 with `token.keyword` and
`token.hashCommand` (`#eval`) set to `editor.text`'s foreground. -/
def keywordAsText : ThemeSpec :=
  let sp := ThemeSpec.dark2026
  let fg := (sp.get .editor).fg
  (sp.set .tokKeyword { sp.get .tokKeyword with fg }).set .tokHashCommand
    { sp.get .tokHashCommand with fg }

/-- The foregrounds of the first three cells showing `#eval` (the workbench's last line, under
an information diagnostic). -/
def evalFgs (scr : Screen) : Array Color := Id.run do
  for r in [0:scr.rows] do
    let row := scr.cells[r]!
    for c in [0:row.size] do
      if c + 5 ≤ row.size && (List.range 5).all fun i => row[c + i]!.ch == "#eval".toList[i]! then
        return (List.range 5).toArray.map fun i => row[c + i]!.style.fg
  return #[]

/-- The guards and the information recolour. -/
def runGuards (ck : Check) : IO Unit := do
  -- the palette words
  let ansi := IdeilGui.Palette.legacy.extract 4 20
  let bad := wordTable.filter fun (c, w) => IdeilGui.Palette.word ansi c 0x11223344 != w
  ck "TH14: the GUI palette's word of every colour class is unchanged" bad.isEmpty
    s!"{bad.map fun (c, _) => reprStr c}"
  let short := ansi.extract 0 4
  ck "TH14: a palette entry the palette lacks takes the default word"
    ([Color.std 5, .bright 2, .idx 9].all fun c =>
      IdeilGui.Palette.word short c 0x11223344 == 0x11223344) ""
  -- the frame digests
  let lines := digestLines
  if (← IO.getEnv "IDEIL_TH_DIGEST_UPDATE").isSome then
    IO.FS.createDirAll "tests/th"
    IO.FS.writeFile digestPath ("\n".intercalate lines.toList ++ "\n")
    IO.println s!"TH14: wrote {digestPath} ({lines.size} frames)"
  else
    let want := ((← IO.FS.readFile digestPath).splitOn "\n").filter (!·.isEmpty) |>.toArray
    let diff := lines.filter (!want.contains ·)
    ck s!"TH14: every preset's frame of every scene and front end is unchanged ({lines.size})"
      (diff.isEmpty && want.size == lines.size) s!"{diff.size} differ, first {diff[0]?}"
  -- the information recolour: a keyword coloured as the editor text keeps its colour
  let kw := (keywordAsText.get .tokHashCommand).fg
  let info := (keywordAsText.get .diagInfo).fg
  for fe in #[ThemeSlot.FrontEnd.gui, .terminal] do
    let st := themed (built (Scene.get .workbench) fe) keywordAsText {}
    let fgs := evalFgs (render st st.cols st.rows)
    ck s!"TH14: a keyword coloured as the editor text keeps its colour under an information \
        diagnostic ({feName fe})"
      (fgs.size == 5 && fgs.all (· == kw) && kw != info) s!"{fgs.map reprStr}"

/-! ## Probing a scene -/

open Ideil.UI.Paint in
/-- A frame's placement for the decode: its UI metrics and the GUI's cell size. -/
def frameMetrics (st : State) : Paint.Frame :=
  let cw := (st.pxGeom.map fun g => g.cellW).getD 0
  let chh := (st.pxGeom.map fun g => g.cellH).getD 0
  { ui := st.uiMetrics, cellW := cw, cellH := chh }

/-- The GUI palette of a state's theme; empty in the terminal (which never resolves). -/
def palOf (fe : ThemeSlot.FrontEnd) (st : State) : Array UInt32 :=
  if fe == .terminal then #[] else ThemePalette.ofTheme st.theme

/-- The cells where the terminal's program writes: the terminal panel's body, when it shows. -/
def programBoxes (st : State) : Array Paint.Box :=
  if st.panel.tab != .terminal then #[] else
  let r := Ideil.UI.Terminal.bodyRect (layout st)
  if r.isEmpty then #[] else #[⟨r.x, r.y, r.w, r.h⟩]

/-- A state themed with `sp` at the colour depth `caps`: the themed state, its frame and its
palette. -/
def renderWith (fe : ThemeSlot.FrontEnd) (base : State) (sp : ThemeSpec) (caps : Ansi.Caps := {}) :
    State × Screen × Array UInt32 :=
  let st := themed base sp caps
  (st, frameOf st, palOf fe st)

/-- One scene probed on one front end with one preset: the real frame, its palette, and the value
map with the owner column merged (or why the shape gate refused a probe frame). -/
structure Probed where
  /-- The front end. -/
  fe : ThemeSlot.FrontEnd
  /-- The scene's name. -/
  name : String
  /-- The scene's id, for the pairs (the whole-window states count as the workbench). -/
  id : Scene.Id
  /-- The preset's key. -/
  key : String
  /-- The preset. -/
  sp : ThemeSpec
  /-- The built, unthemed scene. -/
  base : State
  /-- The themed scene. -/
  st : State
  /-- The real frame. -/
  real : Screen
  /-- Its palette (empty in the terminal). -/
  pal : Array UInt32
  /-- The decoded map, owners merged. -/
  map : Paint.SlotMap
  /-- The shape gate's refusal of the value or the owner probe frame. -/
  err : Option String

instance : Inhabited Probed :=
  ⟨{ fe := .gui, name := "", id := .workbench, key := "", sp := {}, base := default,
     st := default, real := Screen.blank 0 0, pal := #[], map := default, err := none }⟩

open Ideil.UI.Paint in
/-- Probe scene `base` (named `name`) on `fe` with preset `sp`: real, value and owner frames. -/
def probe (fe : ThemeSlot.FrontEnd) (name : String) (id : Scene.Id) (key : String)
    (sp : ThemeSpec) (base : State) : Probed :=
  let (st, real, pal) := renderWith fe base sp
  let (vsp, vb) := valueProbe sp
  let (_, vfr, vpal) := renderWith fe base vsp
  let (osp, ob) := ownerProbe sp
  let (_, ofr, opal) := renderWith fe base osp
  let none' : Option String := none
  match decode real vfr vb pal vpal (frameMetrics st),
      decodeOwners real ofr ob opal (programBoxes st) with
  | .ok m, .ok o =>
    { fe, name, id, key, sp, base, st, real, pal, map := m.withOwners o, err := none' }
  | .error e, _ =>
    { fe, name, id, key, sp, base, st, real, pal, map := default, err := some s!"value: {e}" }
  | _, .error e =>
    { fe, name, id, key, sp, base, st, real, pal, map := default, err := some s!"owner: {e}" }

/-- The probe's label in check names. -/
def Probed.label (p : Probed) : String := s!"{p.name}/{p.key}/{feName p.fe}"

/-- Whether element `i` of a map is drawn: an op's colour, a shown cell's background, or a shown
cell's foreground where it shows ink. -/
def relevant (m : Paint.SlotMap) (i : Nat) : Bool :=
  let n := m.cols * m.rows
  i ≥ 2 * n || (m.shown.getD (i / 2) false && (i % 2 == 0 || m.ink.getD (i / 2) false))

/-- The drawn elements of a map. -/
def drawnElems (m : Paint.SlotMap) : Array Nat :=
  (Array.range m.paints.size).filter (relevant m)

/-- The probe's frame with slot channels `chs` alone nudged, and its palette. -/
def Probed.nudged (p : Probed) (chs : Array (ThemeSlot × Paint.Channel)) :
    Screen × Array UInt32 :=
  let (_, scr, pal) := renderWith p.fe p.base (Paint.nudgeAll p.sp chs)
  (scr, pal)

/-- The elements that change when slot channels `chs` alone are nudged. -/
def Probed.changed (p : Probed) (chs : Array (ThemeSlot × Paint.Channel)) : Array Nat :=
  let (scr, pal) := p.nudged chs
  match Paint.diffElems p.real scr p.pal pal with
  | .ok es => es
  | .error _ => #[0x7FFFFFFF]

/-- Every slot channel. -/
def allChannels : Array (ThemeSlot × Paint.Channel) :=
  ThemeSlot.all.flatMap fun k => #[(k, .fg), (k, .bg)]

/-- A slot channel's value in a spec. -/
def chValue (sp : ThemeSpec) (k : ThemeSlot) (ch : Paint.Channel) : Color :=
  let st := sp.get k
  if ch == .fg then st.fg else st.bg

/-- A slot channel's key (`editor.text.fg`). -/
def chKey (kc : ThemeSlot × Paint.Channel) : String := s!"{kc.1.key}.{kc.2.key}"

/-! ## The scenes probed -/

/-- The whole-window states of the hit-path matrix that are pure (no web view, image file,
formula bitmaps or the theme editor's colour values), each in the GUI with pixel chrome, drawn in
cells by the GUI and in the terminal (both at 96 × 28 cells). -/
def windowScenes : Array (ThemeSlot.FrontEnd × String × State) := Id.run do
  -- the Markdown preview of this state keeps the colours of the theme it was opened under (the
  -- ten scenes' Markdown scene is themed as it is built)
  let skip := #["web", "web-side", "image", "math", "theme-editor", "markdown"]
  let mut out : Array (ThemeSlot.FrontEnd × String × State) := #[]
  for (n, s) in R6B5aHit.scenes do
    if skip.contains n then continue
    out := out.push (.gui, n, s)
    let cellsOf (gui : Bool) : State :=
      let s := { s with pxGeom := none, isGui := gui, uiMetrics := {} }
      ((update s (.resize 96 28)).1).prepareFrame
    out := out.push (.guiCells, n, cellsOf true)
    out := out.push (.terminal, n, cellsOf false)
  return out

/-- The probes of the ten scenes on every front end with the presets whose keys are `keys`. -/
def sceneProbes (keys : Array String) : Array Probed :=
  builtAll.flatMap fun (fe, sc, st) =>
    (matrix.filter fun (k, _) => keys.contains k).map fun (k, sp) =>
      probe fe sc.id.key sc.id k sp st

/-- The probes of the whole-window states with the presets whose keys are `keys`. -/
def windowProbes (keys : Array String) : Array Probed :=
  windowScenes.flatMap fun (fe, n, st) =>
    (matrix.filter fun (k, _) => keys.contains k).map fun (k, sp) => probe fe n .workbench k sp st

/-! ## Shape, substitution, owners -/

/-- Whether a fixed colour is a known constant: a painter's or the palette's (`Paint.avoid`), or
any colour where a program writes (the terminal scene). -/
def knownFixed (p : Probed) (c : Color) : Bool :=
  match c with
  | .rgb r g b => Paint.avoid.contains (Paint.pack r.toNat g.toNat b.toNat) ||
      !(programBoxes p.st).isEmpty
  | .idx n => n ≥ 16
  | _ => !(programBoxes p.st).isEmpty

/-- The real frame's elements: colour and palette default. -/
def realElems (p : Probed) : Array (Color × Nat) :=
  Paint.walk p.real p.real (p.fe != .terminal) fun a _ d _ _ _ => (a, d)

/-- The elements whose value decode is wrong: an attributed element its source does not
reproduce (re-checked from the real spec), a derived element outside the known sites, or a
fixed colour that is not a known constant. -/
def substitutionFailures (p : Probed) : Array String := Id.run do
  let els := realElems p
  let mut out : Array String := #[]
  for i in drawnElems p.map do
    let (rc, d) := els.getD i (.default, 0)
    let w (c : Color) := ThemePalette.wordIn p.pal c d
    let ok := match (p.map.paints.getD i default).drawn with
      | .slot k ch => if p.fe == .terminal then chValue p.sp k ch == rc
          else w (chValue p.sp k ch) == w rc
      | .viaDefault .. => p.fe != .terminal && w .default == w rc
      | .ansi n => p.fe != .terminal && w (.idx n) == w rc
      | .termDefault => p.fe == .terminal && rc == .default
      | .termAnsi n => p.fe == .terminal && (rc == .idx n || Paint.ansiIndex? rc == some n)
      | .derived s => [.hoverTint, .hoverLighten, .sliderUnblend, .alpha, .shadow].contains s
      | .fixed c => c == rc && knownFixed p c
    if !ok && out.size < 6 then
      out := out.push s!"el {i} {reprStr (p.map.paints.getD i default).drawn} real {reprStr rc}"
  return out

/-- Whether a real colour is a kept `.default` or palette-relative channel. -/
def keptSource : Paint.Source → Bool
  | .viaDefault .. | .ansi _ | .termDefault | .termAnsi _ => true
  | _ => false

/-- Kept elements with neither an owner nor a known site, and owner sites the record does not
know (`unexplained`, `branch`). -/
def ownerFailures (p : Probed) : Array String := Id.run do
  let mut out : Array String := #[]
  for i in drawnElems p.map do
    let pt := p.map.paints.getD i default
    let bad := match pt.owner with
      | .slot .. => false
      | .site s => s == .unexplained || s == .branch
      | .none | .pending => keptSource pt.drawn
    if bad && out.size < 6 then out := out.push s!"el {i} {reprStr pt.drawn} {reprStr pt.owner}"
  return out

/-- Elements whose owner does not agree with the value decode: drawn as slot `k`, owned by a slot
that is neither `k`, nor one whose real value is `.default` or palette-relative (consulted before
`k`, or drawn through it), nor a known site. -/
def agreementFailures (p : Probed) : Array String := Id.run do
  let mut out : Array String := #[]
  for i in drawnElems p.map do
    let pt := p.map.paints.getD i default
    match pt.drawn, pt.owner with
    | .slot k ch, .slot k' ch' =>
      let v := chValue p.sp k' ch'
      let ok := (k, ch) == (k', ch') || !Paint.isRgb v
      if !ok && out.size < 6 then
        out := out.push s!"el {i} drawn {chKey (k, ch)} owner {chKey (k', ch')}"
    | _, _ => pure ()
  return out

/-! ## Perturbation, inclusion, reach -/

/-- The explicit slot channels of a spec. -/
def explicitChannels (sp : ThemeSpec) : Array (ThemeSlot × Paint.Channel) :=
  allChannels.filter fun (k, ch) => Paint.isRgb (chValue sp k ch)

/-- The channels among `chs` whose nudge alone changes something in `p`, by bisection: one render
for a group that changes nothing. -/
partial def reachingIn (p : Probed) (chs : Array (ThemeSlot × Paint.Channel)) :
    Array (ThemeSlot × Paint.Channel) :=
  if chs.isEmpty || (p.changed chs).isEmpty then #[] else
  if chs.size == 1 then chs else
  let h := chs.size / 2
  reachingIn p (chs.extract 0 h) ++ reachingIn p (chs.extract h chs.size)

/-- Value decode equals perturbation on one probe: for each explicit channel, the elements that
change when it alone is nudged are those the map gives to it, apart from known-site elements
(derived in the map). Channels the map gives nothing are nudged together, and a change outside
the known sites is bisected to the channels that make it. -/
def perturbationFailures (p : Probed) : Array String := Id.run do
  let m := p.map
  let derived := (drawnElems m).filter fun i =>
    match (m.paints.getD i default).drawn with | .derived _ => true | _ => false
  let mut given : Std.HashMap Nat (Array Nat) := {}
  for i in drawnElems m do
    if let .slot k ch := (m.paints.getD i default).drawn then
      let j := Paint.chIndex k ch
      given := given.insert j ((given.getD j #[]).push i)
  let mut out : Array String := #[]
  let mut idle : Array (ThemeSlot × Paint.Channel) := #[]
  for (k, ch) in explicitChannels p.sp do
    match given.get? (Paint.chIndex k ch) with
    | none => idle := idle.push (k, ch)
    | some a =>
      let e := p.changed #[(k, ch)]
      let missing := a.filter (!e.contains ·)
      let extra := e.filter fun i => !a.contains i && !derived.contains i
      if (!missing.isEmpty || !extra.isEmpty) && out.size < 6 then
        out := out.push s!"{chKey (k, ch)}: {missing.size} given not changed, {extra.size} \
          changed not given (first {extra[0]?})"
  -- the channels given nothing change at most known-site elements
  let e := p.changed idle
  if e.any (!derived.contains ·) then
    for kc in reachingIn p idle do
      let e1 := p.changed #[kc]
      if e1.any (!derived.contains ·) && out.size < 6 then
        out := out.push s!"{chKey kc}: given nothing, changes {e1.size}"
  return out

/-- Owner inclusion on one probe: every element a channel owns changes when it alone is nudged. -/
def inclusionFailures (p : Probed) : Array String := Id.run do
  let m := p.map
  let mut owned : Std.HashMap Nat (ThemeSlot × Paint.Channel × Array Nat) := {}
  for i in drawnElems m do
    if let .slot k ch := (m.paints.getD i default).owner then
      let j := Paint.chIndex k ch
      let (_, _, a) := owned.getD j (k, ch, #[])
      owned := owned.insert j (k, ch, a.push i)
  let mut out : Array String := #[]
  for (_, (k, ch, a)) in owned.toArray do
    let e := p.changed #[(k, ch)]
    let missing := a.filter (!e.contains ·)
    if !missing.isEmpty && out.size < 6 then
      out := out.push s!"{chKey (k, ch)}: {missing.size} of {a.size} owned elements unchanged"
  return out

/-- The slots measured as drawn on a front end over the probes `ps` (of that front end): a slot
some channel of which, nudged alone, changes an element of some probe. Owners are checked by one
nudge where they own; the other channels by grouped nudges, bisected. -/
def measuredReach (ps : Array Probed) : Array Bool := Id.run do
  let mut drawn : Array Bool := Array.replicate ThemeSlot.all.size false
  -- channels that own something: one nudge where they own
  for p in ps do
    let mut owners : Array (ThemeSlot × Paint.Channel) := #[]
    for i in drawnElems p.map do
      if let .slot k ch := (p.map.paints.getD i default).owner then
        if !drawn[k.index]! && !owners.contains (k, ch) then owners := owners.push (k, ch)
    for kc in owners do
      if !drawn[kc.1.index]! && !(p.changed #[kc]).isEmpty then
        drawn := drawn.set! kc.1.index true
  -- the rest: grouped
  for p in ps do
    let rest := allChannels.filter fun (k, _) => !drawn[k.index]!
    for (k, _) in reachingIn p rest do
      drawn := drawn.set! k.index true
  return drawn

/-- Where `ThemeSlot.drawnIn` and the measured reach differ for a known reason: the slot, the front
ends, what is measured (`false`: no scene reaches it; `true`: reached although `drawnIn` says not
drawn) and why. A scene that reaches one of the slots, or a painter that stops reading one, fails
the check until this table (or `ThemeSlot.drawnIn`) follows. -/
def reachExceptions : Array (ThemeSlot × Array ThemeSlot.FrontEnd × Bool × String) :=
  let all : Array ThemeSlot.FrontEnd := #[.gui, .guiCells, .terminal]
  let gui : Array ThemeSlot.FrontEnd := #[.gui]
  let cells : Array ThemeSlot.FrontEnd := #[.guiCells, .terminal]
  #[-- drawn only under the pointer, with focus or while dragging: scenes have no pointer
    (.linkActive, gui, false, "a hovered link"),
    (.statusItemHoverBg, gui, false, "a hovered status item"),
    (.scrollbarSliderHoverBg, gui, false, "a hovered scroll slider"),
    (.scrollbarSliderActiveBg, gui, false, "a dragged scroll slider"),
    (.buttonHoverBg, gui, false, "a hovered button"),
    (.sashHover, gui, false, "a hovered sash"),
    (.activityBarActiveBg, gui, false, "a pressed activity bar item"),
    (.breadcrumbFocusFg, gui, false, "focused breadcrumbs"),
    (.listActiveSel, gui, false, "the selected row of a focused panel list"),
    -- states no scene is in
    (.semProperty, all, false, "a semantic token from the engine"),
    (.success, all, false, "a successful check's mark"),
    (.infoStale, all, false, "a stale infoview"),
    (.panelError, all, false, "a find without matches, a failed build"),
    (.progress, all, false, "the elaboration progress bar"),
    (.lensWarning, all, false, "error lens on a warning line"),
    (.abbrevFg, cells, false, "a pending abbreviation"),
    (.msgError, cells, false, "an error message in the message line"),
    (.msgWarning, cells, false, "a warning message in the message line"),
    -- the fallback of a slot every preset sets
    (.tabInactiveBg, gui, false, "the fallback of chrome.widget and chrome.tabBarBorder"),
    (.tabUnderline, gui, false, "the fallback of the accent colour"),
    -- hidden at the terminal reference size (96 × 28: the explorer needs 100 columns, a split
    -- 108)
    (.sidebar, cells, false, "the explorer, hidden at 96 columns"),
    (.gitModified, cells, false, "the explorer's git marks, hidden at 96 columns"),
    (.gitDeleted, cells, false, "the explorer's git marks, hidden at 96 columns"),
    (.indentGuide, cells, false, "indent guides of the explorer's tree, hidden at 96 columns"),
    (.gitTreeAdded, cells, false, "the explorer's names, hidden at 96 columns"),
    (.gitTreeModified, cells, false, "the explorer's names, hidden at 96 columns"),
    (.gitTreeDeleted, cells, false, "the explorer's names, hidden at 96 columns"),
    (.gitTreeUntracked, cells, false, "the explorer's names, hidden at 96 columns"),
    (.gitTreeConflict, cells, false, "the explorer's names, hidden at 96 columns"),
    (.sectionHeader, cells, false, "the explorer's headers, hidden at 96 columns"),
    -- the cell front ends' default chrome shows no indent guides in the editor
    (.indentGuideActive, cells, false, "the editor's indent guides, off in the cells' chrome"),
    (.borderLine, #[.terminal], false, "the explorer's and a split's border, hidden at 96 columns"),
    (.borderActive, #[.terminal], false, "the focused group's border of a split, refused at 96 \
      columns"),
    -- drawnIn counts the line, the measure also the background a default border paints
    (.border, #[.gui, .guiCells], true, "its background, `.default` in every preset, paints the \
      infoview's divider column"),
    (.helpBorder, #[.gui, .guiCells], true, "its background paints the key reference's frame \
      cells")]

/-! ## Depth -/

/-- The slots whose foreground the 16-colour border swap may replace (`Theme.ofSpec`'s `edge`). -/
def edgeSlots : Array ThemeSlot := #[.border, .borderLine, .panelEdge, .findEdge]

/-- Depth on one terminal probe at `caps`: the frame keeps its shape, and every slot-attributed
element shows `Ansi.quantize caps` of its slot's value, except the border swap (counted). -/
def depthFailures (p : Probed) (caps : Ansi.Caps) : Array String × Nat := Id.run do
  let (_, q, _) := renderWith .terminal p.base p.sp caps
  if let some e := Paint.shapeError? p.real q false then return (#[s!"shape: {e}"], 0)
  let els := Paint.walk q q false fun a _ _ _ _ _ => a
  let mut out : Array String := #[]
  let mut swaps := 0
  for i in drawnElems p.map do
    if let .slot k ch := (p.map.paints.getD i default).drawn then
      let want := Ansi.quantize caps (chValue p.sp k ch)
      let got := els.getD i .default
      if got != want then
        if edgeSlots.contains k && ch == .fg && (got == .std 7 || got == .bright 0) then
          swaps := swaps + 1
        else if out.size < 6 then
          out := out.push s!"el {i} {chKey (k, ch)}: {reprStr got} for {reprStr want}"
  return (out, swaps)

/-! ## The checks -/

/-- Report a failure list. -/
def ckList (ck : Check) (name : String) (fails : Array String) : IO Unit :=
  ck name fails.isEmpty (", ".intercalate fails.toList)

/-- The probes' failures of `f`, labelled. -/
def over (ps : Array Probed) (f : Probed → Array String) : Array String :=
  ps.flatMap fun p => if p.err.isSome then #[] else (f p).map fun x => s!"{p.label}: {x}"

/-- The theme on `std 7`: Dark 2026 with the editor's and the active tab's backgrounds
palette-relative. -/
def std7 : ThemeSpec :=
  let sp := ThemeSpec.dark2026
  (sp.set .editor { sp.get .editor with bg := .std 7 }).set .tabActiveBg
    { sp.get .tabActiveBg with bg := .std 7 }

/-- A hexadecimal digit's value. -/
def hexDigit? (c : Char) : Option Nat :=
  if c.isDigit then some (c.toNat - '0'.toNat)
  else if 'a' ≤ c.toLower && c.toLower ≤ 'f' then some (c.toLower.toNat - 'a'.toNat + 10)
  else none

/-- A decimal or `0x` hexadecimal literal's value. -/
def parseNum (t : String) : Option Nat :=
  if t.startsWith "0x" then
    (t.drop 2).toString.foldl
      (fun acc c => do let a ← acc; let d ← hexDigit? c; pure (a * 16 + d))
      (some 0)
  else t.toNat?

/-- The painters' `.rgb` literals, read from the sources (as `0xRRGGBB`). -/
def sourceLiterals : IO (Array Nat) := do
  let mut out : Array Nat := #[]
  let dirs : Array System.FilePath := #["Ideil/UI", "Ideil/UI/View"]
  for d in dirs do
    for e in ← d.readDir do
      let n := e.fileName
      if !n.endsWith ".lean" then continue
      if ["ThemeVsCode", "ThemeRecipe", "ThemeSpec", "ThemeRules", "ColorPicker", "ThemeEditor",
          "ThemePalette"].any (n.startsWith ·) then continue
      let src ← IO.FS.readFile e.path
      for part in (src.splitOn "rgb ").drop 1 do
        let toks := (part.splitOn " ").take 3 |>.map fun t =>
          (t.takeWhile fun c => c.isAlphanum).toString
        match toks.map parseNum with
        | [some r, some g, some b] =>
          if r < 256 && g < 256 && b < 256 then out := out.push (Paint.pack r g b)
        | some v :: _ => if (toks.head?.getD "").length == 8 then out := out.push v
        | _ => pure ()
  return out

open Ideil.UI.Paint in
/-- The guards on the types, the palette's resolution and the codes. -/
def runCodes (ck : Check) : IO Unit := do
  -- the import closure of the types holds no state
  let c ← ThScenes.closure "Ideil.UI.Paint.Types"
  let isState (x : String) := x == "Ideil.UI.State" || x.startsWith "Ideil.UI.State."
  ck "TH14: the import closure of Paint.Types holds no Ideil.UI.State module"
    (!c.any isState && c.contains "Ideil.UI.Scene.Id") s!"{c.filter isState}"
  ck "TH14: presetMatrix is ThemeSpec.presets and the two terminal defaults, keyed"
    (presetMatrix == matrix.map (·.2) && presetKeys == matrix.map (·.1)) ""
  -- the palette words under their new name
  let ansi := ThemePalette.legacy.extract 4 20
  ck "TH14: ThemePalette.word gives the frozen word of every colour class"
    (wordTable.all fun (c, w) => ThemePalette.word ansi c 0x11223344 == w) ""
  -- Screen.resolve
  let pal := ThemePalette.ofTheme (Theme.ofSpec .dark2026)
  let scr : Screen := { (Screen.blank 2 1) with
    chrome := #[.text 0 0 "x" 12 .default, .rect 0 0 4 4 .default, .icon 1 0 0 8 (.std 1)],
    decos := #[.hline 0 0 1 .bottom .default] }
  let scr :=
    (scr.set 0 0 { ch := 'a' }).set 0 1 { ch := 'b', style := { fg := .std 2, reverse := true } }
  let r := scr.resolve pal
  let word (c : Color) (d : Nat) := ThemePalette.rgbOf (ThemePalette.wordIn pal c d)
  let rgbC (c : Ideil.Core.Color.Rgb) : Color := .rgb c.r c.g c.b
  ck "TH14: Screen.resolve makes every colour rgb as the backend draws it, reverse swapped"
    ((r.get 0 0).style == { fg := rgbC (word .default 0), bg := rgbC (word .default 1) } &&
      (r.get 0 1).style == { fg := rgbC (word .default 1), bg := rgbC (word (.std 2) 0) } &&
      r.chrome == #[.text 0 0 "x" 12 (rgbC (word .default 0)),
        .rect 0 0 4 4 (rgbC (word .default 1)),
        .icon 1 0 0 8 (rgbC (word (.std 1) 0))] &&
      r.decos == #[.hline 0 0 1 .bottom (rgbC (word .default 3))]) s!"{repr (r.get 0 1)}"
  let inv := scr.resolve pal fun c => ⟨255 - c.r, 255 - c.g, 255 - c.b⟩
  ck "TH14: Screen.resolve maps every resolved colour"
    ((inv.get 0 0).style.fg == (let w := word .default 0; .rgb (255 - w.r) (255 - w.g) (255 - w.b)))
    ""
  -- the codes
  let cs := codes
  ck "TH14: the written-out codes are the allocation's" (cs == allocateCodes avoid) ""
  let distinct := cs.size == (cs.toList.eraseDups).length
  ck s!"TH14: {cs.size} distinct codes, one per slot channel and four per tested channel"
    (distinct && cs.size == channelCount + 4 * sideChannels.size) ""
  let mut alias := 0
  for i in [0:cs.size] do
    for j in [i + 1:cs.size] do
      if aliases cs[i]! cs[j]! then alias := alias + 1
  ck "TH14: no two codes differ by a hover-mix alias (every channel 0, ±192 or ±204)" (alias == 0)
    s!"{alias}"
  let lits ← sourceLiterals
  let close := cs.filter fun v => (lits ++ avoid).any (near 6 v)
  ck s!"TH14: every code is more than 6 from each of the painters' {lits.size} colour literals"
    (close.isEmpty && lits.size > 40) s!"{close.size}"
  ck "TH14: the hover mix of two codes is never a code"
    ((List.range 64).all fun i =>
      let (a, b) := (cs[i]!, cs[(i * 7 + 13) % cs.size]!)
      let (r, g, bl) := unpack a
      let (r', g', bl') := unpack b
      let mx := pack (mixHover r r') (mixHover g g') (mixHover bl bl')
      a == b || !cs.contains mx) ""
  -- the side tests
  let specs := matrix.map (·.2) |>.push std7
  let mut bad : Array String := #[]
  for sp in specs do
    let (vsp, _) := valueProbe sp
    let (osp, _) := ownerProbe sp
    for site in sideSites do
      let real := chValue sp site.slot site.ch
      let codesOf := [chValue osp site.slot site.ch,
        chValue (nudge sp site.slot site.ch) site.slot site.ch] ++
        (if isRgb real then [chValue vsp site.slot site.ch] else [])
      for c in codesOf do
        if site.answer c != site.answer real then bad := bad.push s!"{sp.name}: {site.site}"
  ck "TH14: every probe code answers every side test as the real colour does (every preset, std 7)"
    bad.isEmpty s!"{bad}"
  ck "TH14: the value probe keeps every channel that is not explicit, the owner probe codes all"
    (specs.all fun sp =>
      let (vsp, _) := valueProbe sp
      let (osp, ob) := ownerProbe sp
      allChannels.all (fun (k, ch) =>
        let v := chValue sp k ch
        (isRgb v || chValue vsp k ch == v) && isRgb (chValue osp k ch)) &&
        ob.decode.size == channelCount) ""
  ck "TH14: ownerKey ignores a slot set to .default; valueKey does not"
    (let sp := ThemeSpec.dark2026
     let sp' := sp.set .tokKeyword { sp.get .tokKeyword with fg := .default }
     ownerKey sp {} == ownerKey sp' {} && valueKey sp {} != valueKey sp' {} &&
       valueKey sp {} ==
         valueKey (sp.set .tokKeyword { sp.get .tokKeyword with fg := .rgb 1 2 3 }) {})
    ""

open Ideil.UI.Paint in
/-- The record's tests over a probe set; the reach partition over `reach`. -/
def runTests (ck : Check) (ps reach : Array Probed) (tag : String) (full : Bool) : IO Unit := do
  -- 8.2.5 shape
  let shapeBad := ps.filterMap fun p => p.err.map fun e => s!"{p.label}: {e}"
  ckList ck s!"TH14 8.2.5: real, value and owner frames have the same shape ({ps.size} probes{tag})"
    shapeBad
  -- 8.2.4 substitution
  ckList ck s!"TH14 8.2.4: every attributed element reproduces the real one; the rest are known \
      sites{tag}" (over ps substitutionFailures)
  -- 8.2.3 owners
  ckList ck s!"TH14 8.2.3: every kept default or ANSI element has an owner or a known site{tag}"
    (over ps ownerFailures)
  ckList ck s!"TH14 8.2.3: owners agree with the value decode{tag}" (over ps agreementFailures)
  let incl := ps.filter fun p => full || (p.key == "darkPlusGui" && p.fe == .gui) ||
    (p.key == "dark16" && p.fe == .terminal)
  ckList ck s!"TH14 8.2.3: every element a channel owns changes when it alone is nudged \
      ({incl.size} probes{tag})" (over incl inclusionFailures)
  -- 8.2.2 perturbation
  let pert := ps.filter fun p => full || p.key == "dark2026" || p.key == "light2026"
  ckList ck s!"TH14 8.2.2: the value decode equals perturbation ({pert.size} probes{tag})"
    (over pert perturbationFailures)
  -- 8.2.1 reach partition
  for fe in ThemeSlot.FrontEnd.all do
    if reach.isEmpty then continue
    let drawn := measuredReach (reach.filter fun p => p.fe == fe && p.err.isNone)
    let diff := (Array.range ThemeSlot.all.size).filterMap fun i =>
      let sl := ThemeSlot.all[i]!
      let known := reachExceptions.any fun (k, f, m, _) =>
        k == sl && f.contains fe && m == drawn[i]!
      if sl.drawnIn fe == drawn[i]! || known then none
      else some s!"{sl.key} {if drawn[i]! then "reached" else "not reached"}"
    ckList ck s!"TH14 8.2.1: drawnIn {feName fe} equals the measured reach, apart from the known \
        exceptions{tag}" diff
  -- 8.2.9 depth
  let deep := ps.filter fun p =>
    p.fe == .terminal && (full || p.key == "dark2026Term" || p.key == "darkModern")
  let mut fails : Array String := #[]
  let mut swaps := 0
  for p in deep do
    if p.err.isSome then continue
    let depths : List Ansi.Caps :=
      [{ truecolor := false, colors := 256 }, { truecolor := false, colors := 16 }]
    for caps in depths do
      let (f, n) := depthFailures p caps
      fails := fails ++ f.map (s!"{p.label} {caps.colors}: " ++ ·)
      swaps := swaps + n
  ckList ck s!"TH14 8.2.9: at 256 and 16 colours the terminal frames keep their shape and slot \
      elements quantise ({deep.size} probes, {swaps} border swaps{tag})" fails

/-! ## The acceptance points -/

/-- The first probe of a scene, preset and front end. -/
def find? (ps : Array Probed) (name key : String) (fe : ThemeSlot.FrontEnd) : Option Probed :=
  ps.find? fun p => p.name == name && p.key == key && p.fe == fe

/-- The cells of the first row containing `t`, from its first character: (row, col). -/
def textAt? (scr : Screen) (t : String) : Option (Nat × Nat) := Id.run do
  for r in [0:scr.rows] do
    let row := scr.cells[r]!
    let cs := t.toList
    for c in [0:row.size] do
      if c + cs.length ≤ row.size &&
          (List.range cs.length).all fun i => row[c + i]!.ch == cs[i]! then
        return some (r, c)
  return none

/-- A paint's owner and drawn value as text. -/
def paintStr (p : Paint.Paint) : String := s!"{reprStr p.drawn} / {reprStr p.owner}"

/-- The measured contrast of a pair at its place in a frame (the real colours of its elements). -/
def measuredRatio (p : Probed) (pr : Paint.Pair) : Float :=
  let els := realElems p
  let rgb (i : Nat) := let (c, d) := els.getD i (.default, 0)
    ThemePalette.rgbOf (ThemePalette.wordIn p.pal c d)
  Ideil.Core.Color.contrast (rgb pr.elems.1) (rgb pr.elems.2)

open Ideil.UI.Paint in
/-- The acceptance points on the probes `ps` (quick presets) and the hover-tab window. -/
def runAcceptance (ck : Check) (ps : Array Probed) : IO Unit := do
  -- Dark+ GUI: the status band and its text
  if let some p := find? ps "workbench" "darkPlusGui" .gui then
    let rs := regionsOf p.st
    let band := (rs.find? (·.2 == "status bar")).map (·.1)
    let marks := band.toArray.flatMap fun b =>
      (Array.range b.w).filterMap fun dx => p.map.at? (b.x + dx) (b.y + b.h / 2)
    let surf := marks.find? (·.fg?.isNone)
    let text := marks.find? fun mk => mk.role matches .text ..
    ck "TH14: Dark+ GUI: the status band is owned and drawn by chrome.titleBar.bg"
      (surf.any fun mk => mk.bg.owner == .slot .titleBar .bg && mk.bg.drawn == .slot .titleBar .bg)
      s!"{(surf.map fun mk => paintStr mk.bg).getD "none"}"
    ck "TH14: Dark+ GUI: the status bar's text is owned and drawn by chrome.status.fg"
      (text.any fun mk => mk.fg?.any fun f =>
        f.owner == .slot .status .fg && f.drawn == .slot .status .fg)
      s!"{(text.bind (·.fg?) |>.map paintStr).getD "none"}"
  -- darkPlus in the terminal: the bar's background
  if let some p := find? ps "workbench" "darkPlus" .terminal then
    let l := layout p.st
    let blank := (List.range l.status.w).reverse.find? fun dx =>
      (p.real.get l.status.y (l.status.x + dx)).ch == ' '
    let mk := blank.bind fun dx => p.map.atCell? (l.status.x + dx) l.status.y
    ck "TH14: darkPlus terminal: the status bar's background is owned by chrome.status.fg, drawn \
        as the terminal's default"
      (mk.any fun mk => mk.bg.owner == .slot .status .fg && mk.bg.drawn == .termDefault)
      s!"{(mk.map fun mk => paintStr mk.bg).getD "none"}"
  -- Dark 2026: an identifier
  if let some p := find? ps "workbench" "dark2026" .gui then
    let at? := (textAt? p.real "(name :").map fun (r, c) => (r, c + 1)
    let mk := at?.bind fun (r, c) => p.map.atCell? c r
    ck "TH14: Dark 2026: an identifier is owned by token.ident and drawn as editor.text"
      (mk.any fun mk => mk.fg?.any fun f =>
        f.owner == .slot .tokIdent .fg && f.drawn == .slot .editor .fg)
      s!"{(mk.bind (·.fg?) |>.map paintStr).getD "none"}"
    -- the reach of editor.text
    let (nscr, npal) := p.nudged #[(.editor, .fg)]
    let boxes := match diffBoxes p.real nscr p.pal npal (frameMetrics p.st) with
      | .ok b => b | .error _ => #[]
    let regions := p.map.regions .editor .fg
    let covered (b : Box) := let (x, y) := b.centre; boxes.any (·.contains x y)
    let idents := (drawnElems p.map).filter fun i =>
      let pt := p.map.paints.getD i default
      pt.owner == .slot .tokIdent .fg && pt.drawn == .slot .editor .fg
    let idBoxes := idents.filterMap p.map.elemBox?
    ck "TH14: Dark 2026: the reach of editor.text contains its owner regions and the identifier \
        glyphs"
      (!regions.isEmpty && !idBoxes.isEmpty && regions.all covered && idBoxes.all covered)
      s!"{regions.size} regions, {idBoxes.size} identifiers, {boxes.size} reach boxes"
    -- 8.2.7: editor.text on editor.selection at 3.94; the workbench's selection lies under an
    -- information diagnostic, so the check selects plain identifiers of the same line
    let selBase := Build.settle (p.base.modifyDoc fun d =>
      { d with buf := d.buf.setCursor ⟨1, 36⟩, anchor := some ⟨1, 27⟩ })
    let q := probe .gui "workbench, selection on (n : Nat)" .workbench "dark2026" .dark2026 selBase
    let selPairs := q.map.pairs .workbench (regionsOf q.st)
    let hit := selPairs.find? fun pr =>
      (pr.fg.owner == .slot .editor .fg || pr.fg.drawn == .slot .editor .fg) &&
        pr.bg.drawn == .slot .selection .bg
    let r := (hit.bind fun pr => pr.ratio q.sp q.pal).getD 0
    ck "TH14 8.2.7: Dark 2026 draws editor.text on editor.selection at 3.94, with a place"
      ((r * 100).round == 394 && hit.any fun pr => !pr.where_.isEmpty && !pr.place.isEmpty)
      s!"{r} at {(hit.map (·.where_)).getD "none"}"
    let pairs := p.map.pairs .workbench (regionsOf p.st)
    -- the ratios from provenance after a colour edit with unchanged keys
    let edit := (((p.sp.set .editor { p.sp.get .editor with fg := .rgb 0x80 0x90 0xA0 }).set
      .selection { p.sp.get .selection with bg := .rgb 0x30 0x50 0x70 }).set .tokKeyword
      { p.sp.get .tokKeyword with fg := .rgb 0xE0 0x60 0x40 })
    let keys := valueKey edit {} == valueKey p.sp {} && ownerKey edit {} == ownerKey p.sp {}
    let fresh := probe .gui p.name p.id "edit" edit p.base
    let bad := pairs.filter fun pr =>
      match pr.ratio edit fresh.pal with
      | some x => (x - measuredRatio fresh pr).abs > 1e-9
      | none => false
    let scored := pairs.filter fun pr => (pr.ratio edit fresh.pal).isSome
    ck s!"TH14: every pair's ratio from provenance equals the fresh render's after a colour edit \
        ({scored.size} of {pairs.size} pairs)"
      (keys && fresh.err.isNone && bad.isEmpty && scored.size * 2 > pairs.size)
      s!"{bad.size} differ"
  -- the Dark+ tab hover pill
  match windowScenes.find? fun (fe, n, _) => fe == .gui && n == "hover-tab" with
  | some (_, n, st) =>
    let p := probe .gui n .workbench "darkPlusGui" .darkPlusGui st
    let pills := p.map.ops.filter fun o =>
      o.role == .surface && (p.map.paints.getD o.elem default).owner == .site .hoverTint
    ck "TH14: Dark+ GUI: the tab hover pill is the known site 'tab hover tint'"
      (p.err.isNone && !pills.isEmpty &&
        pills.all fun o => ((p.map.paints.getD o.elem default).site?) == some .hoverTint)
      s!"{pills.size} pills"
  | none => ck "TH14: the hover-tab window exists" false ""

/-! ## Timing -/

/-- The 1-minute load average, from `sysctl` (0 when it cannot be read). -/
def loadAvg : IO Float := do
  try
    let out ← IO.Process.output { cmd := "/usr/sbin/sysctl", args := #["-n", "vm.loadavg"] }
    let toks := (out.stdout.splitOn " ").filter fun t => !t.isEmpty && t != "{" && t != "}"
    match toks.head? with
    | some t =>
      let (i, f) := match t.splitOn "." with | [a, b] => (a, b) | [a] => (a, "") | _ => ("0", "")
      let den := (10 : Float) ^ f.length.toFloat
      return i.toNat!.toFloat + f.toNat!.toFloat / den
    | none => return 0
  catch _ => return 0

/-- Take the machine-wide timing lock (`/tmp/ideil-timing.lock`), waiting for it; a lock older than
30 minutes whose owner process is gone is taken over. -/
def withTimingLock {α : Type} (act : IO α)
    (owner : String := "TH14 (LeanTests/ThProv.lean timing)") : IO α := do
  let dir : System.FilePath := "/tmp/ideil-timing.lock"
  let mut taken := false
  let mut tries := 0
  while !taken do
    taken ← try IO.FS.createDir dir; pure true catch _ => pure false
    if !taken then
      tries := tries + 1
      if tries > 2400 then throw (IO.userError "timing lock: still held after 20 minutes")
      IO.sleep 500
  IO.FS.writeFile (dir / "owner") (owner ++ "\n")
  try
    let r ← act
    IO.FS.removeDirAll dir
    return r
  catch e =>
    IO.FS.removeDirAll dir
    throw e

/-- The median and the 95th percentile of samples (ms). -/
def stats (xs : Array Float) : Float × Float :=
  let s := xs.qsort (· < ·)
  (s.getD (s.size / 2) 0, s.getD ((s.size * 95) / 100) 0)

/-- Time `n` runs of `f i` (each forcing its result's size), in ms. -/
def timeRuns (n : Nat) (f : Nat → Nat) : IO (Array Float) := do
  let mut out : Array Float := #[]
  let mut sink := 0
  for i in [0:n] do
    let t0 ← IO.monoNanosNow
    sink := sink + f i
    let t1 ← IO.monoNanosNow
    out := out.push ((t1 - t0).toFloat / 1e6)
  if sink == 0xFFFFFFFFFFFF then IO.println ""
  return out

open Ideil.UI.Paint in
/-- The cost of the visible scene's real render, value probe and decode, and of the owner job
(owner probe and its decode, with the real render), on the workbench at the GUI reference size
under Dark 2026 with one explicit slot nudged per run; under the timing lock, with the load. Above
load 33 it retries once and then logs `not comparable` instead of failing. -/
def runTiming (ck : Check) : IO Unit := do
  let base := built (Scene.get .workbench) .gui
  let chans := explicitChannels .dark2026
  let specOf (i : Nat) : ThemeSpec :=
    let (k, ch) := chans[i % chans.size]!
    let st := ThemeSpec.dark2026.get k
    let v : Color := match (if ch == .fg then st.fg else st.bg) with
      | .rgb r g b => .rgb (r ^^^ 1) g b | c => c
    ThemeSpec.dark2026.set k (if ch == .fg then { st with fg := v } else { st with bg := v })
  let step (i : Nat) : Nat :=
    let sp := specOf i
    let (st, real, pal) := renderWith .gui base sp
    let (vsp, vb) := valueProbe sp
    let (_, vfr, vpal) := renderWith .gui base vsp
    match decode real vfr vb pal vpal (frameMetrics st) with
    | .ok m => m.paints.size
    | .error _ => 1
  let job (i : Nat) : Nat :=
    let sp := specOf i
    let (st, real, _) := renderWith .gui base sp
    let (osp, ob) := ownerProbe sp
    let (_, ofr, opal) := renderWith .gui base osp
    match decodeOwners real ofr ob opal (programBoxes st) with
    | .ok o => o.size
    | .error _ => 1
  let measure : IO (Float × (Float × Float) × (Float × Float)) := withTimingLock do
    let _ ← timeRuns 5 step
    let a ← timeRuns 40 step
    let b ← timeRuns 40 job
    let load ← loadAvg
    return (load, stats a, stats b)
  let first ← measure
  let (load, a, b) ← if first.1 > 33 then measure else pure first
  let line := s!"real + value probe + decode {a.1} ms median, {a.2} ms p95; owner job {b.1} ms \
    median, {b.2} ms p95 (load {load})"
  if load > 33 then
    IO.println s!"TH14 timing: not comparable (load {load}): {line}"
    ck "TH14: probe timing (not comparable above load 33)" true ""
  else
    IO.println s!"TH14 timing: {line}"
    ck "TH14: real + value probe + decode p95 ≤ 10 ms; owner job p95 ≤ 10 ms"
      (a.2 ≤ 10 && b.2 ≤ 10)
      line

/-! ## Running -/

/-- The quick run's presets: the record's quick-gate presets of every test (Dark 2026, Light 2026,
Dark+ GUI, dark16 and the terminal defaults), Dark Modern for the 16-colour border swap. -/
def quickKeys : Array String :=
  #["dark2026", "light2026", "darkPlusGui", "dark16", "darkModern", "darkPlus", "dark2026Term"]

/-- The stub suite's part: the guards and the codes (the record's tests run alone, `runAll`). -/
def run (ck : Check) : IO Unit := do
  runGuards ck
  runCodes ck

/-- Every check, alone (`IDEIL_TH_ONLY=1`, the `th-provenance` stage of `scripts/qa.sh`): the quick
run, or with `IDEIL_TH_FULL=1` every preset on the ten scenes and the whole-window states (the
`th-provenance` row of `scripts/accept.sh`). -/
def runAll (ck : Check) : IO Unit := do
  runGuards ck
  runCodes ck
  let full := (← IO.getEnv "IDEIL_TH_FULL").isSome
  let keys := if full then matrix.map (·.1) else quickKeys
  let ps := sceneProbes keys
  let ws := windowProbes (if full then keys else #["dark2026", "darkPlusGui"])
  runTests ck ps (ps ++ ws) "" full
  runAcceptance ck ps
  runTests ck ws #[] ", whole windows" full
  -- the hand-made theme whose keyword colours are the editor text's: substitution and
  -- perturbation hold on it too (the colour-equality branch failed both)
  let kw := #[ThemeSlot.FrontEnd.gui, .terminal].map fun fe =>
    let p := probe fe "workbench" .workbench "keywordAsText" keywordAsText
      (built (Scene.get .workbench) fe)
    { p with key := "keywordAsText" }
  ckList ck "TH14 8.2.4: substitution holds on a theme whose keywords are coloured as the text"
    (over kw substitutionFailures)
  ckList ck "TH14 8.2.2: perturbation holds on a theme whose keywords are coloured as the text"
    (over kw perturbationFailures)
  if (← IO.getEnv "IDEIL_TH_NO_TIMING").isNone then runTiming ck

end ThProv
