# The theme designer: architecture

## Preface (not part of the record)

This preface says where the record comes from and how the owner's later answers and the merged code
relate to it. The record below it is the design run's text as it was handed over, with its section
numbers unchanged, because package briefs cite it by section. It is not rewritten when the code
departs from it: **the code wins**, and the departures are listed at the end of this preface.

### The request

The owner, 2026-11-12: "let's also punch up the theme design feature. rather than have allt he colors
listed in a single blob, lets have dedicated tabs where colors are grouped and decided in a coherent and
principled way." The feature is IDEiL's Color Theme Editor, which then listed all 188 colour slots in one
list under nine dim headings and set each slot on its own with an HSL picker.

### The first study: three models

A read-only discovery run (two readers, three designers, a synthesis) proposed three ways to make colours
"decided in a coherent and principled way":

1. **Seeds and roles.** A Palette page holds about twelve seed colours and four controls; every slot
   comes from a written rule solved for contrast in OKLCH; the other pages group slots by what they paint,
   and any slot can be overridden, pinned, linked or reset to its rule. "Fit to theme" turns any existing
   theme into seeds plus overrides that look identical. Its costs: a 188-row rule table to write by
   judgement, and default seeds that do not reproduce Dark 2026 exactly.
2. **VS Code-category tabs.** Pages follow the categories of VS Code's theme colour reference; each
   channel is its own value, a link with one transform, or locked; each row shows contrast guards with a
   Fix. The most familiar and the closest to today, but the user still makes most of the 188 decisions.
3. **Tonal scales.** Eight hue scales of twelve steps of fixed meaning (in the manner of Radix), each
   from one seed; about 45 roles name a scale step and every slot links to a role. The strongest
   guarantee of coherence and the least free-form; the VS Code presets fit it worst.

The owner chose **Seeds and roles** (2026-11-12, about 23:00). With it he chose all four extras (a Check
page, a light/dark pair that follows the macOS appearance, VS Code theme import and export, drawing the 41
slots nothing paints); to keep the VS Code presets exact and add IDEiL Dark and IDEiL Light (the default
theme unchanged); and to flag contrast failures with a one-click Fix that never blocks saving (WCAG 2; no
APCA until its licence is checked). The overseer's defaults, told to him: the recipe is stored in `#@`
lines of `theme.conf`; git "modified" is blue; rendered layout variants are shown to him before the
interface is built.

### The layout study: three layouts

A second read-only run (two readers, three designers, three judges, a synthesis) drew three layouts as
clickable mock-ups:

1. **Top tabs.** A row of page pills under the header; each page is the slot list on the left with a
   live sample on the right; a value's controls open inside the list under its row. Closest to the plan,
   the smallest to build (TH5 medium to large, TH6 medium), and the same at 80 × 24.
2. **Side rail and inspector.** A rail of pages with slot counts and ✗ badges, a seed strip across the
   top of every page, rows in the middle and a fixed inspector on the right that explains and edits the
   selected value. The strongest in a wide GUI window; below about 120 columns the inspector becomes a
   box over the rows.
3. **Preview first.** A large preview of the whole app fills the middle; pointing at a region names the
   value that paints it and a click selects it; a narrow list of the current page sits on the left, the
   selected value's card opens in the list column, and a tray of seeds and the ladder is docked along the
   bottom. Best by eye; in the study its preview was a hand-drawn copy of the app's painters.

The judges scored Top tabs 22 (7 + 8 + 7), Side rail 20.5 (8 + 5 + 7.5) and Preview first 13 (5 + 3 + 5),
and the run recommended Top tabs. The owner picked **Preview first** against that ranking (decision 70:
"For the color selection, variant 3 looks great"), and then removed the variant's weakness: the preview
is the real app drawn by the app's own drawing code from built-in sample scenes (decisions 71 and 72),
accepting that the designer's interface arrives late in the round. He took both ideas borrowed from the
rail (a count of contrast problems on each page tab; in a value's card its contrast against every surface
it is drawn on, decision 73) and the keys `f` fix, `a` fix all on the page, `F` Fit to theme (decision 74).
The record below is the architecture a third read-only run worked out for that choice, tested by two
experiments and a consistency review (section 14).

The chosen mock-up is in the repository beside this file:
`docs/research/round7/theme-designer/preview-first-mockup.html`, the HTML fragment as the design run left
it. It is a drawing: its colours, counts and rule names were invented for it, and it was never checked in
a browser by the run that made it.

### The owner's answers to the record's questions (section 17)

1. *Narrow windows*: not asked separately; TH5 took the recommended answer (the scene as the app would
   look at that size, `v` widens the preview).
2. *Terminal colours*: **ask the terminal** (decision 82). Package TH16 sends the standard colour
   queries at start-up with a short time limit; replies are untrusted input parsed with bounds;
   terminals that do not answer stay "not measurable".
3. *Maths while a theme is edited*: the recommended answer stands (keep a formula's previous picture until
   the new one is ready), in the TeX chain, which owns `Ideil/UI/MathImg.lean`.
4. *Colour-blindness matrices*: **no view this round** (decision 81). TH17 is dropped; no matrices are
   derived or added and the Check page builds no simulation code; its key says the view is not available.
   Where the record below describes a colour-blindness view (sections 1, 3, 6.4, 11, 15, TH17), that part
   is not built this round.
5. *What a click selects*: not asked separately; TH5 took the recommended answer (the slot that controls
   the element; `g` goes to the value it follows).

### Where the code departs from this record

Each package that built part of the record wrote its departures into its decision file; the code is the
truth and the record is not rewritten.

- **TH13** (scenes; `docs/decisions/WP7-TH13-scenes.md` section 2): on FE9's layout nothing is hidden for
  lack of room in the GUI (narrow windows clip, decision 76), so the "side bar empty below the minimum"
  check became a check of the clipped layout; IDEiL has no preview tabs; no toast is drawn beside a
  dialog, so the notification is in the split scene; the terminal reference size (96 columns) is under
  the terminal's 100-column side-bar rule, so the terminal workbench scene has no explorer; the caret does
  not blink, so "freezing the caret" keeps its position. The sizes of section 7.2 were re-measured on
  FE9's layout: the GUI preview at 1440 × 900 is 887 × 648 points at (544, 101), the host cell rectangle
  122 × 36, the scene grids 114 × 33 to 115 × 34, the workbench minimum 613 points wide; the terminal
  reference stays 96 × 28 (`docs/status/WP7-TH13.md`, the decision file).
- **TH14** (paint provenance; `docs/decisions/WP7-TH14-provenance.md` section 1): a `SlotMap` holds one
  paint per element and builds the record's marks on demand; owners are a type with `pending`, `slot`,
  `site` and `none`, and known sites are an enumeration, not strings; the reach takes the palettes of both
  frames; the decode takes a frame description instead of `UiMetrics`; one fixed code per slot channel
  for every probe; the GUI's text cursor is an element; program colours are attributed by region;
  `Screen.blit` is not added (FE9b's `PxFrame.blitCells` is used); check 8.2.7 runs on a variant of the
  workbench scene; the reach partition has a table of 27 documented exceptions. Compiled timing under the
  timing lock at load 12: real render, value probe and decode 3.59 ms median, 3.98 ms p95; owner job
  2.67 / 3.06 ms (budget 10 ms).
- **TH5** (the designer in cells; `docs/decisions/WP7-TH5-designer.md` section 1): two more modules
  (`ThemeEditor/Layout.lean`, `ThemeEditor/Edit.lean`); the scene handle is a structure of closures
  (`ThemePreview.Port`); the reach key holds a `Selection`; the cache keeps the owner column and the
  scores; the preview is copied by `ThemeEditor.drawPreview`, not `PxFrame.blitCells`; pointing in the
  GUI uses the press's cell. Only the slots an edit reaches are derived again, because a whole `derive`
  costs 6 to 8 ms against the 4 ms budget of a colour edit.
- **TH5b** (recipe and jobs; `docs/decisions/WP7-TH5b-recipe-jobs.md`): a **third background job**,
  `AppJob.themeRecipe`, prepares the recipe off the main thread (the record lists two jobs); edits made
  before it arrives are queued and applied in order; the recipe is saved and loaded as `#@` lines; `f`
  takes the other side of a surface when its own side cannot reach the target, and `a` (fix all on the
  page) is bound here, by a joint fix per foreground, rather than in TH7.
- **TH6** (pixel chrome; `docs/decisions/WP7-TH6-pixel-chrome.md` section 1): the preview's targets are
  written with every frame's targets (from the scene's region table, never from the decode), not only
  when a script asks; the status bar's slot under a point depends on the host's layout, so the scripts
  expect either channel of `chrome.status`; no designer golden and no compositor (TH15's). The pixel
  chrome is drawn over the cells it stands for, so rows are a cell high.

Until TH15 lands the GUI designer shows the terminal rendition of the scene and is not releasable in the
GUI (section 2, "Until the compositor lands").

### State of the packages

Merged: TH1, TH2, TH3, TH4, TH13, TH14, TH5, TH5b, TH6 and FE9b (each with `docs/status/WP7-<id>.md`).
Running: TH15. Queued: TH7, TH16, TH8, TH9, TH12, TH10. Dropped: TH17 (decision 81). The plan's blocks for
all of them are in `docs/PLAN-7.md` section 3.12.

---

This record describes how IDEiL's Color Theme Editor becomes a theme designer whose main surface is a preview
of the whole app, drawn by the app's own code. It names the modules, the interfaces, the tests that prove each
part and the packages that build it.

Code is cited as `path:line` at main `56e9ebcc` unless a line says otherwise. Three other states are cited by
name: TH1's colour core at main `e048fb13` (TH1 merged at `fb7a1574`; `Ideil/Core/Color.lean` does not exist
at `56e9ebcc`), TH2's slot metadata at main `2ed307db` (TH2 merged there), and FE9's layout
in its worktree at `5e9989c9` (running). Two experiments are reported in section 14: the first at main
`9d3a6883` (files in `th0b/spike/` of the design run's scratch directory), the second at main `56e9ebcc`
(files in `th0c/spike/`).

## 1 What the owner decided

| # | Decision | Consequence for the architecture |
|---|---|---|
| Model | **Seeds and roles.** A few seed colours and controls; every one of the 188 slots comes from a written rule solved for contrast in OKLCH; any slot can be overridden, pinned, linked or reset. A Check page lists contrast failures worst first with a one-click Fix (WCAG 2; never blocks saving), simulates colour blindness and checks 24-bit, 256 and 16 colours. A light/dark pair can follow the macOS appearance. VS Code themes import and export. The 41 slots nothing paints get drawn. VS Code presets stay exact; IDEiL Dark and IDEiL Light are added. | TH1 to TH4, TH8, TH9 and TH12 as planned, with the changes in section 12. The colour-blindness matrices are question 4. |
| Layout | **Preview first** (variant 3, "variant 3 looks great"). A large preview of the whole app fills the middle; pointing at a region names the value that paints it and a click selects it; a narrow list of the current page sits on the left; the selected value's card opens in the list column under its row; a tray of seeds and the ladder is docked along the bottom. | Section 3. What a click selects is question 5. |
| Engine | **The app's own drawing code.** The preview is the real app drawn from a sample state by the code that draws the window. Pointing works on everything the app draws; the contrast check measures the pairs the app really draws. The designer's interface arrives late in the round, after the layout chain. | Sections 4 to 7. No hand-drawn miniature and no second copy of the drawing rules anywhere. TH5 comes after FE9b; TH6 and TH7 after FE12; TH15 after FE9b, FE11 and FE12 (section 11). |
| Content | **Sample scenes only.** Built-in scenes that exercise every colour, the same for everyone, repeatable in tests. Not the user's own window. | Section 8. |
| Extras | A count of contrast problems on each page tab; in a value's card, its contrast against every surface it is drawn on. | Section 6. |
| Keys | `f` fixes the selected failure, `a` fixes all on the page, `F` runs Fit to theme. | Section 3. |

The design is the mock-up `th0/canvas.html` of the design run (the "Preview first" variant). Its markup is the
reference for every region named below.

## 2 The architecture in one page

The designer has four parts, each a pure function or a pure value, plus one cache and two background jobs.

1. **Scenes** (`Ideil/UI/Scene.lean`, `Ideil/UI/Scene/*.lean`). Ten built-in whole-app states, built without IO
   from the `State` record defaults and frozen in time (no clock, no pointer, no caret blink, no fades). A
   scene does not depend on the theme: it is built and prepared once per (scene, size, UI metrics) and themed
   with `State.setTheme`. Re-theming a prepared scene with `setTheme` alone gives the same frame as preparing
   it again (section 14, E5). The scene's identity and size types live in `Ideil/UI/Scene/Id.lean`, which
   imports no `State`, so the designer state can hold them.
2. **Paint provenance** (`Ideil/UI/Paint/*.lean`). The scene is drawn three times by the app's own pipeline,
   and the three frames are compared element by element (cells and `ChromeOp`s, never pixels):
   - the **real** frame, with the real theme;
   - the **value probe**: every explicit `.rgb` slot channel gets a unique code colour, while every
     `.default`, `std`, `bright`, `idx`, every flag and the light or dark side of every tested colour stay as
     in the real theme. Each decoded element is **checked by substitution**: the real value of the decoded
     slot channel must equal what the real frame drew there. This names the *value that is drawn* (a slot, a
     default through the palette, an ANSI entry, a blend or a constant);
   - the **owner probe**: every slot channel gets a code, the `.default`, `std`, `bright` and `idx` ones
     included; flags and sides stay. Its decode names the *owner* of each element: the first slot the
     drawing code consulted, which takes over when it is given a colour. On Dark 2026 an identifier is
     drawn as `editor.text` and owned by `token.ident`; under a reversed status style (darkPlus, dark16,
     dark2026Term) the status bar's background is owned by `chrome.status.fg`.
   The result is a `SlotMap`: what owns and what is drawn at a point, and the foreground/background pairs the
   app really draws. Where a slot paints is not read from owners (an edit of a slot also changes what falls
   back to it): it is measured by re-drawing the visible scene with that slot alone nudged (section 5.5).
3. **The designer** (`ThemeEditor/*.lean`, `PxThemeEd`, `PxPicker`, `PxThemeSample`). Pages, list, card, tray,
   Check page and keys. It reads the preview and the `SlotMap` from a cache in `ThemeEditorState`; it never
   draws the preview itself.
4. **The compositor** (`Ideil/UI/Draw/*.lean`, GUI only). `Draw.frame` is the whole window as a pure function
   (today's `screenOf`, `IdeilGui/Loop.lean:517`). `Screen.resolve` turns palette-relative colours into RGB
   under a given palette. The `embeds` parameter of `PxFrame.screen`, added by package **FE9b** after FE9
   lands, places one composed frame inside another; `ChromeOp.translate`, added by **FE11**, moves the
   scene's ops to the preview's origin.

**The cache.** `ThemePreview.kick : State → State × Array Cmd` sits in a module above `PxFrame`, the only place
that can import both `View.render` and `PxFrame.screen` without an import cycle (`View/Editor.lean:8` imports
`ThemeEditor`, which imports `RunTheme`; `PxChrome` imports `PxThemeSample`; `PxFrame` imports `PxChrome`). It
runs at the end of the top reducer `update` (`Ideil/UI/Update.lean:540`) and in the GUI's `liveResize`
(`IdeilGui/Loop.lean:631`). When the designer is open and the key of the **visible** scene is stale, it
re-themes and renders that scene, runs the value probe, decodes it and stores the result in
`ThemeEditorState`; when a slot is selected it also draws the selection's reach (section 5.5). It returns the
job commands below. `render`, the painters and the hit map only read the cache.

**The background jobs.** Two pure computations run off the main thread through the existing job runner
(`Ideil/UI/App/Jobs.lean:46`). A job carries plain data only (scene ids, size, spec, caps, metrics and the keys
it was made for); the runner rebuilds the scenes it needs, which is exact because scenes are pure and
independent of the theme. Each answer returns as an `AppMsg` inside `Event.app` and is kept only if its keys are
still current.
- `AppJob.themeOwner`: the real frame and the owner probe of the visible scene at its shown size, decoded to an
  owner column, issued when its `ownerKey` goes stale. Until it returns, pointing names the drawn value only
  ("drawn as editor.text").
- `AppJob.themeProbe`: real, value and owner frames of all ten scenes at the reference size, giving the pairs
  behind the counts on the page tabs and the Check page. Until it returns, counts show `…`.

**The front ends.** TH2 names three (`FrontEnd.gui`, `.guiCells` for `IDEIL_PX_CHROME=off`, `.terminal`):
- **terminal**: parts 1 to 3 with cells only; the scene is rendered at the preview's cell size with the
  terminal layout and copied into the designer's cells with its palette-relative colours kept, so the
  terminal's own palette draws them;
- **guiCells**: the terminal path, drawn by the GUI backend's palette; its pairs are measured on that cell
  rendition resolved with the GUI palette (`ThemePalette.ofTheme`);
- **gui**: all four parts; the scene is composed at the preview's point size with the window's own cell
  metrics and UI fonts, at full scale, resolved to RGB and embedded.

**Until the compositor lands** (TH15), the GUI shows the terminal rendition of the scene inside the designer,
captioned "terminal rendition" in the probe line. Pointing then converts the window point to a host cell with
the host's cell metrics and calls `SlotMap.atCell?` on that rendition's map. The GUI's counts, card lists and
Check page measure the **composed GUI scene from the start** (TH14 composes each scene alone, off screen, with
today's `PxFrame.screen`; no embed is needed for that), so the GUI never measures the terminal's pairs. This
state exists only in main between TH5 and TH15 and is never released.

## 3 The layout of the designer

The regions follow the mock-up.

| Region | Content | GUI | Terminal |
|---|---|---|---|
| Header, row 1 | Undo, Redo, Cancel, Save, ⋯; theme name and `● edited`; Mode Dark/Light; follow macOS; Contrast control; "N seeds · N overrides · N ✗" | `PxThemeEd` pills and buttons | one row; below 100 columns Follow macOS, Contrast, undo/redo and Cancel go into ⋯ |
| Header, row 2 | Filter `/`; page pills `1 Palette … 9 Check` (TH2's `Tab.all` and `Tab.label`), each with `●N` (changed by the last seed edit) and `✗N` (contrast problems on that page) | pills | full labels at 94+ columns, short labels at 70–93, `◂ Syntax 3/9 ▸` below 70 |
| List column (39 cells) | The current page's rows: marker, key, swatches, source, ratio. The selected value's **card** opens under its row, over the rows below it, never over the preview | `PxThemeEd` rows, `PxPicker` strips | cells |
| Preview | The scene, full scale; a one-line **probe line** at its foot ("token.ident · follows editor.text · on editor.background", then the ratio and target) | composed frame (TH15) | cells |
| Tray (4 rows) | Seeds as chips; the ladder S0…T3 with ratios against S0; Fit `F`, Pair `P` | ops | cells |
| Hint row | the keys of the current page; the designer's own messages | ops | cells |

**The designer raises no toasts.** Its messages (today `"editor.text — from the sample"`) go to the hint row.
A toast sits over the preview's bottom-right corner and `pxEvents` drops presses under it (section 14, E4).

**Keys** (designer focus), with the package that adds each:
- TH5: `1`–`9`, `[` `]` pages; `↑` `↓` rows; `Enter` opens the card; `Esc` closes it; `v` hides the list column
  (wide) or swaps the list for the preview (narrow, section 9); `t`/`T` step through the preview's regions in
  reading order, the probe line following, `Enter` selecting; `b` switches the selection between the
  foreground and the background of the element under the probe; `r` reset to rule, `p` pin, `l` link, `g` go
  to source (selects the slot the selection follows, section 5.4); `f` fix the selected failure; `z`/`Z`
  undo/redo; `s`/`S` next/previous scene;
- TH7: `a` fix all on the page, `F` Fit to theme, `c` colour-blind view, `q` colour depth;
- TH9: `P` Pair.

TH5 checks every key against `KeyMap` and records the final map in the hint rows; `f`, `a` and `F` are fixed by
decision.

**Live re-theme stays.** Every edit still calls `State.setTheme` (`RunTheme.lean:41`), so the real window
around the designer re-themes as today and Cancel restores the saved theme.

## 4 Interfaces

Signatures are Lean 4 in Mathlib style; docstrings shortened. Every type the designer state holds lives in a
module that `ColorPicker.lean` (which defines `ThemeEditorState`, `:276`) can import without reaching any
`Ideil.UI.State` module: `Scene/Id.lean`, `Paint/Types.lean` and `ThemePreview/Cache.lean`. TH13 and TH5 check
this with an import-closure test (section 11).

### 4.1 Scenes (TH13): `Ideil/UI/Scene/Id.lean`, `Ideil/UI/Scene.lean`, `Ideil/UI/Scene/*.lean`

```lean
-- Ideil/UI/Scene/Id.lean: imports Ideil.UI.Layout.Px and Ideil.Term.Screen only.
namespace Ideil.UI.Scene

/-- The built-in scenes, in the order `s` steps through them. -/
inductive Id
  | workbench | search | menu | hover | completion | dialog | terminal | diff | split | markdown
  deriving BEq, Hashable, Repr, Inhabited

/-- The size a scene is laid out at: cells for the terminal and `guiCells`, or the GUI geometry
(window points, the host's cell metrics and DPI) for the pixel chrome. -/
inductive Size
  | cells (cols rows : Nat)
  | px (geom : PxGeom)
  deriving BEq, Repr

/-- Hand-written: `PxGeom` derives no `Hashable` (`Ideil/UI/Layout/Px.lean:30`). -/
instance : Hashable Size

/-- A digest of everything the shape and colour of a frame consist of (cells, ops, tiles). `Screen` has no
`BEq`; tests compare frames with this. -/
def frameDigest (scr : Screen) : UInt64
def sameFrame (a b : Screen) : Bool
```

```lean
-- Ideil/UI/Scene.lean: imports State; never imported by ColorPicker.lean.
namespace Ideil.UI.Scene

/-- A built-in scene. `build` is pure, independent of the theme, and returns a state that has been
through `prepareFrame` with `nowMs`, `hoverPt`, `hoverSince`, the fades and the caret frozen. -/
structure Scene where
  id : Id
  title : String
  /-- The smallest GUI width and height, in points, at which every region the scene exists for is
  visible under the app's own layout rules. -/
  minPt : Nat × Nat
  /-- The same in terminal cells. -/
  minCells : Nat × Nat
  /-- Region names from the scene's `Layout` ("doc comment, line 1"). -/
  regions : UiMetrics → Size → Array (Paint.Box × String)
  build : UiMetrics → Size → State

/-- All scenes, in `Id` order. -/
def all : Array Scene

/-- The size every scene is measured at, per front end; counts and tests use it. In the GUI it is
`Size.px` of the preview rectangle the designer's own layout gives in a 1440 × 900 window with the
default font and the side bar shown; in the terminal and `guiCells` it is 96 × 28 cells, the
preview of a 136 × 36 terminal. -/
def refSize (gui : Option PxGeom) : Size

/-- The scene themed: `setTheme` on a built scene; no rebuild, no relex. -/
def themed (st : State) (sp : ThemeSpec) (caps : Ansi.Caps) : State
```

`Paint.Box` is declared in `Paint/Types.lean`; `Scene.lean` imports it (`Paint/Types.lean` imports
`Scene/Id.lean`, not `Scene.lean`, so there is no cycle). Until TH14 lands, TH13 declares `Box` in
`Scene/Id.lean` and TH14 moves it.

### 4.2 Provenance (TH14): `Ideil/UI/Paint/{Types,Probe,Decode,Pairs}.lean`, `Ideil/UI/ThemePalette.lean`

```lean
-- Ideil/UI/Paint/Types.lean: imports Scene/Id, ThemeSlot, ThemeSpec and Ideil.Term.Screen; no State.
namespace Ideil.UI.Paint

inductive Channel | fg | bg deriving BEq, Hashable, Repr

/-- What a drawn colour is, as the value probe and substitution establish it. -/
inductive Source
  /-- The verbatim value of a slot channel; substitution confirmed it. -/
  | slot (k : ThemeSlot) (ch : Channel)
  /-- GUI: a `.default` the backend palette draws as the editor default (or `borderLine` for
  decorations). -/
  | viaDefault (k : ThemeSlot) (ch : Channel)
  /-- GUI: palette entry `n` (0–15), drawn through the `terminal.ansi*` slot `n`. -/
  | ansi (n : Nat)
  /-- Terminal: the terminal's own default colour; unknown to IDEiL unless the terminal reports it. -/
  | termDefault
  /-- Terminal: entry `n` of the terminal's own 16- or 256-colour palette. -/
  | termAnsi (n : Nat)
  /-- A colour the drawing code computed (blend, lighten, alpha) or chose by a branch substitution
  rejected; `site` names the known site. Never offered for Fix. -/
  | derived (site : String)
  /-- A constant outside the theme. -/
  | fixed (c : Color)
  deriving BEq, Repr

/-- One channel of a drawn element: what is drawn, and the slot whose edit changes it. -/
structure Paint where
  drawn : Source
  /-- From the owner probe; `none` for constants, blends and elements no slot reaches, and while the
  owner job runs. -/
  owner? : Option (ThemeSlot × Channel)
  deriving BEq, Repr

/-- What a drawn element is for; it sets the WCAG target. -/
inductive Role
  | glyph                         -- editor cell text: 4.5
  | text (pt : Nat) (bold : Bool) -- UI text: 4.5, or 3.0 when ≥ 18 pt or ≥ 14 pt bold
  | icon | line                   -- non-text, WCAG 1.4.11: 3.0
  | surface                       -- a fill; surface on surface feeds the ladder, not Check
  deriving BEq, Repr

/-- What paints one element. -/
structure Mark where
  fg? : Option Paint
  bg : Paint
  role : Role
  deriving BEq, Repr

/-- A rectangle in scene points (GUI) or scene cells (terminal, `guiCells`). -/
structure Box where
  x : Nat
  y : Nat
  w : Nat
  h : Nat
  deriving BEq, Repr

/-- The owner of each element of a frame, cells first and then ops, as the owner job returns it. -/
abbrev OwnerColumn := Array (Option (ThemeSlot × Channel))

/-- The decoded scene: one mark per cell, the ops topmost first, and the cell-to-point placement. -/
structure SlotMap where
  cols : Nat
  rows : Nat
  cells : Array Mark
  ops : Array (Box × Mark)
  tiles : Array Tile
  /-- Coarse bucket index over `ops`, 16-point buckets, built once. -/
  index : Array (Array Nat)

/-- What paints scene point `(x, y)`: over-tile ops, then the cell, then under-tile ops. -/
def SlotMap.at? (m : SlotMap) (x y : Nat) : Option Mark
/-- What paints scene cell `(col, row)` (terminal, `guiCells`, and the GUI before TH15). -/
def SlotMap.atCell? (m : SlotMap) (col row : Nat) : Option Mark
/-- The map with the owner job's column merged in; no re-decode. -/
def SlotMap.withOwners (m : SlotMap) (o : OwnerColumn) : SlotMap
/-- Where the slot channel `k`/`ch` is the owner, as merged boxes in reading order. A subset of where an
edit of `k` shows (the reach, section 5.5); used for `t` stepping and region names, not for outlines. -/
def SlotMap.regions (m : SlotMap) (k : ThemeSlot) (ch : Channel) : Array Box
/-- The distinct marks in reading order, for `t` stepping. -/
def SlotMap.steps (m : SlotMap) : Array (Box × Mark)

/-- A foreground drawn on a background, with its role, area and one sample place. -/
structure Pair where
  fg : Paint
  bg : Paint
  role : Role
  scene : Scene.Id
  place : Box
  /-- A human name of the place from the scene's region table ("doc comment, line 1"). -/
  where_ : String
  area : Nat
  deriving BEq, Repr

/-- The theme presets every test and acceptance row runs: `ThemeSpec.presets` (`ThemeSpec.lean:391`:
Dark 2026, Dark Modern, Dark+ GUI, dark16, Light+, Light 2026) followed by the terminal defaults
`darkPlus` (`:270`) and `dark2026Term` (`:386`): 8 presets, and 10 once TH3 adds IDEiL Dark and IDEiL
Light to `ThemeSpec.presets`. -/
def presetMatrix : Array ThemeSpec
```

```lean
-- Ideil/UI/Paint/{Probe,Decode,Pairs}.lean
namespace Ideil.UI.Paint

/-- The pairs the scene really draws. Text and icon ops are paired with the topmost earlier rect in
the same pass under their box centre, else with the cell's background there, else with the
under-tile rect. -/
def SlotMap.pairs (m : SlotMap) (scene : Scene.Id) (names : Array (Box × String)) : Array Pair

/-- The code book of a probe spec: which code means which slot channel. -/
structure CodeBook where
  decode : Std.HashMap (UInt8 × UInt8 × UInt8) (ThemeSlot × Channel)

/-- The value probe: every explicit `.rgb` slot channel replaced by a unique code; `.default`,
`std`, `bright`, `idx`, the flags and the side of every colour-value test kept. Built by slot
index, never through the linear `ThemeSpec.get` (`ThemeSpec.lean:394`). -/
def valueProbe (sp : ThemeSpec) : ThemeSpec × CodeBook
/-- The owner probe: every slot channel replaced by a unique code, palette-relative and `.default`
ones included; flags kept; each code answers every side test the drawing code applies to its channel
as the real value does (section 5.1). -/
def ownerProbe (sp : ThemeSpec) : ThemeSpec × CodeBook

/-- The real spec with slot channel `k`/`ch` alone set to a code of the same sides (for the reach). -/
def nudge (sp : ThemeSpec) (k : ThemeSlot) (ch : Channel) : ThemeSpec

/-- The elements of `real` that differ in `nudged`, as merged boxes in reading order. -/
def diffBoxes (real nudged : Screen) (m : UiMetrics) : Except ShapeError (Array Box)

/-- A digest of a frame's shape only (glyphs, flags, op count, op geometry, text, weight, alpha, tiles). -/
def shapeDigest (scr : Screen) : UInt64

/-- What the value probe depends on besides the scene: per slot channel, default or
palette-relative or explicit; the flags; the side of each colour-value test. -/
def valueKey (sp : ThemeSpec) (caps : Ansi.Caps) : UInt64
/-- What the owner probe depends on: the flags and the sides only. Setting a slot to `.default`
or back does not change it. -/
def ownerKey (sp : ThemeSpec) (caps : Ansi.Caps) : UInt64

/-- Decode the value probe of one scene. Each element of `value` decodes through `vb` (after
resolving with `probePal`) and is accepted only if the real theme's value of that slot channel,
resolved with `realPal` as the backend resolves it, equals the real element (substitution);
otherwise it is `derived` (with its known site) or `fixed`. Owners are `none`. Cells are swapped
under `reverse` after resolving. No strings are built in the loop. -/
def decode (real value : Screen) (vb : CodeBook) (realPal probePal : Array UInt32) (m : UiMetrics) :
    Except ShapeError SlotMap
/-- Decode the owner probe of one scene to its owner column; `real` is used for the shape gate. -/
def decodeOwners (real owner : Screen) (ob : CodeBook) (probePal : Array UInt32) :
    Except ShapeError OwnerColumn

/-- The WCAG 2 ratio of a pair (TH1's `Color.contrast`, `Ideil/Core/Color.lean:270` at `e048fb13`),
resolved from the pair's provenance under the current spec: `slot k ch` takes the current value of
`k`'s channel in `sp`, resolved through `pal`; `viaDefault` and `ansi` take `pal`; `termDefault` and
`termAnsi` give `none` unless `term?` holds the terminal's reported colours (TH16); `derived` with
alpha and shadows give `none`. Valid while `valueKey` and `ownerKey` are unchanged (the substitution
gate then guarantees that the slot still paints the element). -/
def Pair.ratio (p : Pair) (sp : ThemeSpec) (pal : Array UInt32)
    (term? : Option (Array UInt32) := none) : Option Float
def Role.target : Role → Float
```

```lean
-- Ideil/UI/ThemePalette.lean: moved from IdeilGui/Palette.lean, which re-exports it.
namespace Ideil.UI.ThemePalette

/-- The GUI backend's palette words of a theme (today's `Palette.ofTheme`, `IdeilGui/Palette.lean:51`). -/
def ofTheme (t : Theme) : Array UInt32
/-- One colour as the backend draws it (today's `Palette.word`, `IdeilGui/Palette.lean:41`). -/
def word (ansi : Array UInt32) (c : Color) (dflt : UInt32) : UInt32
/-- Every palette-relative colour in cells and ops made `.rgb` under `pal` (text and icon ops and
cell foregrounds take the foreground default, everything else the background default; reverse
cells swapped after resolving), then mapped by `f` (colour-blindness simulation, or identity).
GUI only: the terminal never resolves (section 9). -/
def Screen.resolve (scr : Screen) (pal : Array UInt32) (f : Rgb → Rgb := id) : Screen
/-- Write a scene's cells into a host screen at a cell rectangle (terminal, `guiCells`, the GUI before
TH15). TH15 reuses it. -/
def Screen.blit (host sub : Screen) (col row : Nat) : Screen
```

### 4.3 The cache, the kick and the jobs (TH5): `Ideil/UI/ThemePreview/{Cache,Kick}.lean`, `State/Cmd.lean`, `AppMsg.lean`

```lean
-- Ideil/UI/ThemePreview/Cache.lean: imports Scene/Id, Paint/Types, Ideil.Core.Color; no State.
namespace Ideil.UI.ThemePreview

/-- What the preview shows. -/
inductive PreviewView
  | normal
  | cvd (k : Cvd)
  | depth (c : Ansi.Caps)
  deriving BEq

/-- What the visible preview was made from. -/
structure Key where
  spec : UInt64          -- hash of the edited spec for the shown mode
  scene : Scene.Id
  size : Scene.Size
  fe : FrontEnd          -- TH2's
  caps : Ansi.Caps
  metrics : UInt64
  view : PreviewView
  deriving BEq

/-- What the reach was made for. -/
structure ReachKey where
  sel : Sum (ThemeSlot × Paint.Channel) Nat   -- a slot channel, or a seed's index
  scene : Scene.Id
  size : Scene.Size
  valueKey : UInt64
  ownerKey : UInt64
  deriving BEq

/-- Held in `ThemeEditorState.preview`. Pure data: no `State` inside. -/
structure Cache where
  key : Key
  /-- The visible scene's frame. GUI after TH15: the composed scene resolved to RGB under the scene's
  palette, ready to embed. Terminal, `guiCells` and the GUI before TH15: the scene's cells as `render`
  gives them, palette-relative colours kept. -/
  frame : Screen
  /-- Provenance of the shown frame (points after TH15 in the GUI, cells otherwise), valid for `mapKeys`
  (`valueKey`, `ownerKey`); owners merged from the owner job when it returns. -/
  map : Paint.SlotMap
  mapKeys : UInt64 × UInt64
  /-- Whether the owner column is merged into `map`. -/
  owned : Bool
  /-- Measured pairs of every scene at the reference size for the front end in use, and the keys they
  were made for; `none` while the job runs. Re-scored from provenance on a colour edit. -/
  pairs : Option (Array Paint.Pair)
  pairsKeys : UInt64 × UInt64
  /-- Where the selection paints in the visible scene (`Paint.diffBoxes` of a real render with it alone
  nudged). -/
  reach : Option (ReachKey × Array Paint.Box)
```

```lean
-- Ideil/UI/State/Cmd.lean: two `AppJob` constructors, plain data, `deriving Repr, BEq` kept.
  | themeOwner (scene : Scene.Id) (size : Scene.Size) (fe : FrontEnd) (spec : ThemeSpec)
      (caps : Ansi.Caps) (metrics : UiMetrics) (ownerKey : UInt64)
  | themeProbe (ids : Array Scene.Id) (size : Scene.Size) (fe : FrontEnd) (spec : ThemeSpec)
      (caps : Ansi.Caps) (metrics : UiMetrics) (keys : UInt64 × UInt64)

-- Ideil/UI/AppMsg.lean: the answers, reaching the reducer as `Event.app`; `deriving Repr, BEq` kept.
  | themeOwner (ownerKey : UInt64) (scene : Scene.Id) (shape : UInt64) (owners : Paint.OwnerColumn)
  | themePairs (keys : UInt64 × UInt64) (pairs : Array Paint.Pair)
```

```lean
-- Ideil/UI/ThemePreview/Kick.lean: above PxFrame; imports Scene, Paint, PxFrame, View.
namespace Ideil.UI.ThemePreview

/-- Refresh the visible scene when the designer is open and a key is stale: real render and value
probe in the step, the selection's reach when the `ReachKey` changed; issue `AppJob.themeOwner` when
the visible scene's `ownerKey` is stale and `AppJob.themeProbe` when the pairs' keys are stale, each
only when no job for the same keys is running. A colour edit with unchanged keys re-scores
`Cache.pairs` with `Pair.ratio`. -/
def kick (s : State) : State × Array Cmd

/-- The owner job's work: build the scene, render it real and with the owner probe, decode the owner
column. Returns the real frame's `shapeDigest` so the step merges the column only into a map of the
same shape. Pure; `App/Jobs.lean` runs it in a task. -/
def runOwner (scene : Scene.Id) (size : Scene.Size) (fe : FrontEnd) (sp : ThemeSpec)
    (caps : Ansi.Caps) (m : UiMetrics) : UInt64 × Paint.OwnerColumn

/-- The pair job's work: build every scene at `size`, probe, decode and pair it. Pure. -/
def runProbe (ids : Array Scene.Id) (size : Scene.Size) (fe : FrontEnd) (sp : ThemeSpec)
    (caps : Ansi.Caps) (m : UiMetrics) : Array Paint.Pair
```

The built visible scene is held next to the cache, in `ThemeEditorState.scenes`, reached through an opaque
handle whose contents (`Array (Scene.Id × Scene.Size × State)`) are defined in `ThemePreview/Kick.lean`, so
`ColorPicker.lean` keeps importing no `State`. TH5 checks this placement against the import graph before it
writes code. The jobs never touch it: they rebuild.

### 4.4 The compositor: `PxFrame.lean` (FE9b), `ChromeOp.translate` (FE11), `Ideil/UI/Draw/*.lean` (TH15)

```lean
namespace Ideil.Term   -- FE11 adds it with its fractional ops
/-- Move an op by a signed offset; an op wholly outside the clip is dropped (`none`), one partly
outside is kept for the clip to cut. Covers every constructor. -/
def ChromeOp.translate (dx dy : Int) : ChromeOp → Option ChromeOp

namespace Ideil.UI   -- FE9b, in Ideil/UI/PxFrame.lean
/-- An embedded frame. `x y w h` is the preview rectangle in window points; `col row` is the top-left
of the **host cell rectangle** (the host cells that rectangle covers). The frame's own grid (the scene
grid) must fit inside the host cell rectangle. -/
structure Embed where
  x : Nat
  y : Nat
  w : Nat
  h : Nat
  col : Nat
  row : Nat
  frame : Screen

/-- `PxFrame.screen` with embeds (empty by default, which leaves every frame as it is). For each
embed it cuts the host's tiles around the host cell rectangle, places the embed's under-tile ops
before the host's `.tiles` marker and its over-tile ops straight after it, each run in its own
`clip`/`unclip`, and appends the embed's tiles moved by `(x, y)` and re-based to `(col, row)`. -/
def PxFrame.screen (s : State) (scr : Screen) (l : Layout := layout s)
    (embeds : Array Embed := #[]) : Screen

namespace Ideil.UI.Draw   -- TH15
/-- The window's whole frame: `render`, `PxFrame.screen` with the designer's embed, the tooltip.
`IdeilGui/Loop.lean`'s `screenOf` becomes this. -/
def frame (s : State) (l : Layout := layout s) : Screen
/-- The designer's embed, from the cache (none when the designer is closed or the cache is empty). -/
def designerEmbed (s : State) (l : Layout) : Option Embed
```

FE9 changes `PxFrame.lean` (in its worktree at `5e9989c9`, `cardOps` is at `:85` and `screen` at `:117`;
`fitGrid` becomes `gridFor`, `:45`). FE9b writes against FE9 as merged.

## 5 Provenance in detail

### 5.1 The two probe specs

- **Codes.** Unique `.rgb` codes on a 12-step lattice, one per slot channel the probe codes. The value probe of
  Dark 2026 needs 224 codes; the owner probe at most 376 (188 slots × 2 channels); the lattice has room for
  both on each side. The 6 % tab hover mix (`PxTabs.lean:158-160`, `(6f + 94g + 50) / 100` per channel) of two
  lattice values lands on the lattice when their difference is 0, ±192 or ±204, so the allocator rejects any
  pair of codes whose three channel differences all lie in that set. Substitution stays the gate, and the hover
  pill is a known site in any case (section 5.2).
- **Sides by the test that reads them.** The drawing code tests `editor.bg` by `r+g+b > 384`
  (`PxFrame.lean:122-123`, `PxSide.lean:299-300`, `PxPick.lean:175-176`) and `tabActiveBg` by luma > 128000
  (`PxPick.lean:135-137`); `IdeilGui/Loop.lean:453-457` tests `tabActiveBg` for the appearance follow, outside
  any scene's drawing. Each code is chosen to answer every one of these tests exactly as the real value does,
  through the test's own arms: an explicit colour by its class, a `.default` or palette-relative value by the
  test's non-`.rgb` arm (dark in all four drawing sites). These sites are a table in `Paint/Probe.lean`; a test
  checks every code against every site for every preset of `presetMatrix` and against a hand-made theme whose
  `editor.bg` and `tabActiveBg` are `std 7`. New painters add no side tests (TH12's rule, section 12); one that
  must exist is added to the table in the same commit.
- **Kept.** Both probes keep `bold`, `underline`, `italic` and `reverse`. The value probe also keeps `.default`,
  `std`, `bright` and `idx`, and codes the `terminal.ansi*` slots, so palette-relative values decode to
  `ansi n` in the GUI after resolving with the probe palette.
- **Avoided.** Black, white and the constants the pixel layer draws (`PxIcons.lean:27-39`,
  `PxSide.lean:302-305`, `PxHover.lean:436-438`, `PxPick.lean:148-149`, `PxGutter.lean:48`,
  `PxDialog.lean:87,117,212-213`, the `PxHelp` keycaps): a test asserts no code is within 6 steps of any of
  them.
- **Truecolour.** Both probes render at truecolour caps so `Ansi.quantize` (`Ansi.lean:137`) never touches a
  code. The 256 and 16 colour checks render the real spec's terminal rendition at those caps and attribute each
  element by position through its truecolour `SlotMap` (section 6.4).
- **Built by index.** The probe specs are built over `ThemeSlot.all` by position and cached by key; building
  one through `ThemeSpec.get`'s linear find costs a quarter of a keystroke frame (section 14, E3).

### 5.2 The value probe and the substitution gate

- **Cells.** fg and bg resolved, then swapped under `reverse`; a `cont` cell inherits its left neighbour.
- **Ops.** `rect` gives a background (`Role.surface`); `text`, `icon`, `line` and `stroke` a foreground with
  the role of their kind; `shadow` is `fixed`; an op with alpha below 255 is `derived`.
- **Substitution, per element.** The decoded slot channel's real value, resolved through the real palette as
  the backend resolves it, must equal the colour of the same element in the real frame. It catches the
  colour-equality branch at `View/Editor.lean:256` (`| .info => if style.fg == base.fg then ds.fg else
  style.fg`), blends that land on a code, and the 16-colour border swap (`ThemeSpec.lean:540-545`) when the
  real frame is rendered at 16 colours.
- **Shape gate.** Real and probe frames must have the same glyphs, flags, op count and op geometry (alpha
  included); if not, the scene is marked unproven and a test fails. Two things fail it by construction and are
  never in a scene: the theme-editor tab, which prints colour values as text, and display maths, whose bitmap
  cache key contains the ink colour (`Ideil/UI/MathImg.lean:80-84`), so a probe frame shows the TeX source
  where the real one shows a bitmap.
- **The equal-colour branch is changed to compare provenance.** Every preset reaches `View/Editor.lean:256`
  (`:258` at main `8d51e991` and later): identifier, symbol and plain-text tokens have a `.default` foreground
  in the built-in token tables (`Theme.lean:72-74`, `:93-95`) and in every preset the experiments ran, so their
  cells keep the base foreground, equal it, and an info diagnostic recolours them (5 cells of the Dark 2026
  workbench). TH14 rewrites the branch to recolour exactly the cells whose foreground no earlier layer set: no
  token span, or a token whose slot foreground is `.default` (`View/Editor.lean:227-228` already makes that
  distinction), and no abbreviation or maths-error colour (`:246`, `:248`). Unless a preset gives some token an
  explicit colour equal to its editor text, that is the same set of cells (identifier, symbol and text tokens)
  as today. The proof is a committed frame-digest file generated on the parent commit (every preset × scene,
  both front ends), which the rewrite must leave unchanged, and a hand-made theme whose keyword colour equals
  `editor.text`, which keeps its keyword colour under an info diagnostic as it would with any other colour.
- **Known sites.** What the probes leave `derived`, `fixed` or without owner is an explicit table with reasons:
  - constants: the file icon colours in `PxSide`, `PxTabs` and `PxCrumbs`; the `PxHelp` and `PxPick` key caps;
    `PxPick`'s fills (light or dark as the theme); black shadows;
  - alpha below 255: the shadows and two `PxDiff` rects;
  - **formulas chosen by whether a colour is explicit.** `PxTabs.hoverBg` (`PxTabs.lean:156-161`, the tab
    hover pill), `PxHover.lighten20` (`PxHover.lean:74-79`, used at `:419-420`) and `PxIcons.sliderUnblend`
    (`PxIcons.lean:83-90`) match `| .rgb` and fall back to a slot or to their input otherwise. The owner probe
    makes every input explicit, so it takes the other formula: on Dark+, dark16 and darkPlus the hover pill
    is drawn as `tabBarBorder.bg` in the real frame and has no owner. An edit of either input changes these
    elements, so they have no single owner: they are labelled ("tab hover tint, from editor.foreground and the
    tab strip, or tab.hoverBackground") and never attributed;
  - **colours the terminal's program draws** (SGR runs: `std`, `bright`, `idx` and 24-bit, e.g. idx 24 and 208
    in the terminal scene): drawn, not owned by any slot; labelled "colour from the program's output".
  A test fails when an element outside the table fails substitution or has no owner while its real colour is a
  kept `.default` or ANSI channel.

### 5.3 The owner probe

- **Why.** In presets built on `.default` and ANSI values (Dark+, dark16 and the terminal presets) most of what
  is drawn is a kept `.default` or ANSI channel, so the value probe can only say "drawn as the editor default".
  The owner probe codes those channels too, so every element reached through a slot decodes to the **first
  slot the drawing code consulted**: the slot that takes over when it is given a colour, so editing it
  changes that element (the inclusion check below).
- **The first slot is often an intermediate `.default` slot.** On Dark 2026, 16,332 identifier and symbol
  glyphs are owned by `token.ident` or `token.symbol`, drawn as `editor.text`; the editor background under
  lens, border and gutter cells is owned by `diag.lens*.bg`, `chrome.border.bg` or `editor.gutterCurrent.bg`;
  the GUI panel body is drawn `panel.header.bg` and owned by `chrome.dim.bg` (`View/Panes.lean:145-153`). So
  owners say what a click selects, not how far an edit reaches: an edit of `editor.text.fg` changes 24,371
  elements of the Dark+ GUI scenes and owns 6,650 of them. The card names both ends of the chain (owner and
  drawn value: "token.ident · follows editor.text"), and outlines show the measured reach (section 5.5).
- **The status bar, as drawn.** In the GUI the status band has no background of its own: `statusOps` drops it
  (`PxChrome.lean:249-251`, `let _ := bg`) and the band is the window shell, `bgOr .titleBar editor.bg`
  (`PxFrame.lean:124-125`). On Dark+ GUI the band is drawn and owned by `chrome.titleBar.bg` and the text by
  `chrome.status.fg`. Under a reversed status style (darkPlus, dark16, dark2026Term) the bar background is
  owned by `chrome.status.fg` (in the terminal drawn as the terminal's default) and, in the GUI, the text by
  `chrome.status.bg` (drawn as the editor default, `viaDefault`, #d4d4d4). In the terminal rendition of Dark+
  GUI the bar cells are drawn by `chrome.status.bg`. `chrome.status.bg` therefore paints nothing in the GUI
  under a non-reversed theme; its list row says so ("not drawn in the window with this theme"), from the
  measured reach of the scenes, not from a table.
- **What it changes in the drawing.** Branches that test `== .default` (the `bgOr`/`fgOr` fallbacks,
  `Theme.lean:278-287`, about 209 call sites, and about 29 explicit branches) take the explicit side for every
  slot. Those branches choose colours, not geometry; the shape gate checks that per scene and preset, and the
  owner map of a scene that fails it is not used (the probe line then names the drawn value only) and a test
  fails. Branches that match `| .rgb` to choose a formula are labelled known sites (section 5.2).
- **No substitution.** The owner probe's colours are not the real ones, so it cannot be checked by
  substitution. It is checked against the user's own action instead: for a channel `k`, give `k` alone a code
  in the real spec (`Paint.nudge`) and diff the frames; every element the owner map gives to `k` must change
  (`owner(k) ⊆ changed(k)`). Elements in `changed(k)` but owned by another slot are those whose owner is also
  `.default` and falls back to `k`.
- **Agreement.** For an element whose value probe passes substitution as `slot k`, the owner is `k`, a
  `.default` slot consulted before `k`, or a palette-relative channel that draws through `k`
  (`editor.gutter.fg = bright 0`, drawn as `terminal.brightBlack`), or the element is a known site.
- **Off the step.** The owner probe depends only on `ownerKey` (flags and sides), so resetting a slot to its
  rule (which may make it `.default`) or overriding it does not re-run it. It runs in `AppJob.themeOwner`, not
  in the reducer step (section 10); until its result arrives the probe line names the drawn value only, and a
  click selects the drawn slot where the value probe names one.

### 5.4 Pointing and selection

- **GUI after TH15.** `Mouse.pt` carries the window point (`Ideil/Term/Input.lean:130-132`). `themeEditorMouse`
  (`ThemeEditor.lean:732`) subtracts the preview origin and calls `SlotMap.at?`. No hit layer is added and
  `VM/Hit.lean` is not edited: every point of the editor card outside the list box answers on the `.canvas`
  layer and reaches `themeEditorMouse` with its point (section 14, E4).
- **GUI before TH15.** The point is converted to a host cell with the host's cell metrics, the preview's cell
  origin is subtracted, and `SlotMap.atCell?` answers on the terminal rendition's map.
- **Terminal and `guiCells`.** `SlotMap.atCell?` on the mouse cell.
- **Hover.** `PxThemeSample.ops` reads `s.hoverPt`, looks it up and draws the probe line and the hover
  outline. Because it is inside `PxChrome.ops` (`PxChrome.lean:270`), a pointer move over the preview changes
  `PxChrome.ops` and the GUI loop draws a frame (`IdeilGui/Loop.lean:428`). In the terminal the probe line
  follows motion reports where the terminal sends them, and `t` stepping always.
- **Click.** Selects the **owner** of the foreground when the element has one, otherwise of the background; `b`
  switches to the other; `g` ("go to source") selects the slot the selection follows (its drawn value), so an
  identifier on Dark 2026 is one key from `editor.text`. The probe line names owner, drawn value and pair:
  "token.ident · follows editor.text · on editor.background", then ratio and target; for a reversed element it
  says so ("status.foreground · reversed, paints the bar · terminal default"). Known sites name themselves
  ("tab hover tint, from editor.foreground and the tab strip, or tab.hoverBackground"; "fixed colour, not part
  of the theme"; "colour from the program's output") and a click on them falls through to the next mark
  beneath. The owner's decision reads "names the value that paints it and a click selects it"; question 5 asks
  whether a click should select the drawn value instead.
- **Today's re-derivation goes.** `slotAtSample` and `infoSlotAt` (`ThemeEditor.lean:404,373`) and
  `sampleState`'s inheritance of the user's own state (`ThemeEditor.lean:300`) are deleted by TH5.

### 5.5 Outlines

- An outline shows where an edit of the selection shows: the **reach** of the selected slot channel, the
  elements of the visible scene that change when it alone is nudged (`Paint.nudge`, one real render,
  `Paint.diffBoxes`), cached in `Cache.reach` under its `ReachKey` (selection, scene, size, `valueKey`,
  `ownerKey`). For a seed, every slot in TH3's `feeds seed` is nudged at once, still one render. The owner
  regions are a subset of it (the inclusion test); outlines never use them alone.
- GUI: 1-point `stroke` ops in the host's focus colour around each merged box, emitted by `PxThemeSample.ops`
  over the embedded scene. Solid lines (there is no dash op).
- Terminal and `guiCells`: underline added to the region's cells on the copy, which changes no colour being
  judged.

## 6 Counts, the card's surfaces and the Check page's pair set

### 6.1 The measured pair set

- The union of `SlotMap.pairs` over all ten scenes at the reference size of the front end in use (GUI pairs in
  the GUI, `guiCells` pairs under `IDEIL_PX_CHROME=off`, terminal pairs in the terminal), computed by the
  background job.
- A pair is identified by its owners and role. Its ratio is computed from its provenance with `Pair.ratio`
  under the current spec, so a colour edit re-scores every scene's pairs without rendering anything; a change
  of `valueKey` or `ownerKey` re-runs the job. The workbench at the GUI reference size has 61 distinct owner
  pairs (section 14.2, P2); the first experiment's rule found 35 at full window size.
- Pairs with a `derived` side are listed on the Check page as information, never counted and never offered for
  Fix.
- **Terminal colours.** `termDefault` and `termAnsi` sides have no known colour, so their pairs are "not
  measurable" and are not counted; the Check page states how many there are ("41 pairs use your terminal's own
  colours"). When the editor slot is explicit, `fillDefaults` (`ThemeSpec.lean:626`) paints it and those cells
  are measured. Whether IDEiL asks the terminal for its colours is question 2.

### 6.2 Declared pairs

TH2's `surfaces` gives the surfaces each slot is meant to be drawn on. Declared pairs are used only for slots no
scene draws (the not-drawn slots until TH12 draws them); the Check page marks each pair "seen in scene X" or
"declared". A test checks that every declared surface of a drawn slot appears among its measured pairs.

### 6.3 Counts and the card

- **Per-page ✗ count:** the number of distinct failing measurable pairs whose foreground owner is on that page
  (TH2's `tab`). That is the page where Fix acts. The header's total is the sum.
- **The card's "contrast against every surface":** for a foreground slot, its measured pairs grouped by
  background owner, each with ratio, target, ✓/✗ and one place ("on editor.selection · 3.94 ✗ · selected
  text, line 9"). For a background slot, the foregrounds drawn on it, worst first. The card also lists, marked
  "via token.ident" and so on, the pairs whose drawn value is this slot but whose owner is a `.default` slot
  that follows it, because an edit of this slot changes them too.
- **Fix on a `.default` owner** makes it an explicit override and says so in the card before it is applied.
- **Targets:** 4.5 for glyphs and normal UI text; 3.0 for UI text at 18 pt or more or 14 pt bold or more, for
  icons and for lines. Surface on surface feeds the ladder ratios in the tray.

### 6.4 Colour blindness and depth

- **CVD view** (`c`). The colour-blindness matrices do not exist yet: TH1 left `cvdMatrix?` answering `none`
  (`Ideil/Core/Color.lean:387` at `e048fb13`) because the terms of the published Machado, Oliveira and
  Fernandes matrices are unclear (`docs/decisions/WP7-TH1-colour-core.md:38-46`). Where they come from is
  question 4; the view is built by TH7 and switched on by the package that supplies them (TH17 if the answer is
  "derive"). With matrices: in the GUI the shown frame is `Screen.resolve`d with the simulation as `f` and the
  pairs are re-scored under the same transform; in the terminal only cells
  whose colour is known (explicit, or reported under TH16) are transformed, and the probe line says how many
  are left as drawn ("terminal colours not simulated"); `guiCells` resolves with the GUI palette like the GUI.
- **Depth** (`q`, 24-bit/256/16) is a check of the **terminal rendition**, in every front end, because only a
  terminal draws at 256 or 16 colours: the GUI never quantises its constants or the terminal panel's colours,
  and its light/dark side tests read a quantised colour as dark (`PxPick.lean:135-137`; light presets get dark
  key caps, a change of alpha and colour in 47 and 216 ops), so a GUI frame at reduced caps shows something
  no front end draws. The real spec is rendered with the terminal layout at the scene's terminal reference
  size and those caps; each element is attributed by position through that scene's truecolour terminal
  `SlotMap` and measured with the colour actually drawn (`Ansi.quantize`, the theme's `terminal.ansi*` colours
  for entries 0–15, or the terminal's reported ones under TH16). A pair that changes its colour source at low
  depth (the 16-colour border swap, `ThemeSpec.lean:540-545`, `chrome.border.fg` and `chrome.borderLine.fg`
  on Dark 2026 and Dark Modern) is labelled "16-colour fallback". In the GUI, `q` shows that terminal
  rendition in the preview, captioned "as a 256-colour terminal shows it", and the terminal pairs of all
  scenes at depth come from `AppJob.themeProbe` run for the terminal rendition on first use of `q`.

## 7 The pixel layer

### 7.1 Composition (TH15)

`Draw.frame` replaces `screenOf` (`IdeilGui/Loop.lean:517`) with the same output for every state without a
designer. With the designer open:

1. The cache's frame is the scene composed by the app's own `render` and `PxFrame.screen` at the preview's
   point size, with the host's cell metrics and `uiMetrics`, then `Screen.resolve`d with the **scene's**
   palette. That last step lets the preview show the other mode (Pair) or a colour-blindness view while the
   backend keeps one palette per frame. The depth view is the terminal rendition (section 6.4), embedded as
   cells.
2. `PxFrame.screen … embeds` (FE9b) places it:
   - the preview rectangle in points covers a **host cell rectangle** (124 × 38 cells at the reference size,
     section 7.2); `Embed.col`/`row` is its top-left. The scene's own grid (the **scene grid**, 116 × 35 at the
     reference size, from the scene laid out as its own window) must fit inside it; the scene's cells go into
     the host grid from that corner, and the strip of the host cell rectangle outside the scene grid shows the
     scene's under-tile ops (its window shell);
   - the host's editor tile is cut into at most four tiles around the host cell rectangle;
   - the scene's tiles are moved by the preview origin and re-based to `(col, row)`;
   - the scene's ops before its own `.tiles` marker go before the host's marker and the rest straight after
     it, each run wrapped in its own `clip`/`unclip` (the C replay restarts the clip stack in each pass,
     `c/ideil_gui_px.c:54-81`), moved by `ChromeOp.translate` (FE11);
   - host overlays, decorations, the designer's own ops (list, card, tray, outlines, probe line) and the caret
     come after.
3. Images, maths bitmaps and web views are never in scenes (they need IO or the backend).

### 7.2 Size and limits

- **Full scale.** The preview is the app laid out at the preview's size, not a scaled picture. On today's
  layout, in a 1440 × 900 window with the side bar shown, the preview is about 900 × 686 points: a host cell
  rectangle of about 124 × 38 cells at the default cell size (7.22 × 18 points), and a scene grid of 116 × 35
  cells (the scene's own fitted grid). With the side bar hidden it is about 1102 × 686 points (section 14, E2).
  The workbench scene shows explorer, editor, infoview, problems panel and status bar from 780 points wide at
  540 points high; below that the app's own narrow rule hides the explorer (section 9, question 1).
- **These figures are pre-FE9.** FE9 replaces the GUI layout with a point-first layout; TH13 (after FE9)
  re-measures the reference size, both grids and every `minPt` on FE9's layout and writes them into the code.
- **Caps.** One embedded scene and the host stay far below `NOPS 4096`, `NPOOL 65536`
  (`c/ideil_gui_px.c:17-18`) and `NTILES 64` (`c/ideil_gui_tiles.c:9`): the host designer frame plus the
  workbench scene use 679 ops, 1,833 text bytes and 4 tiles. The caps are not raised. A pure test asserts that
  the designer frame of every scene stays under 3,000 ops, 48 KiB of text and 48 tiles (Lean constants
  mirroring the C caps, no FFI counter).

## 8 Scenes and the coverage test

### 8.1 The scenes

The page labels are TH2's (`Tab.label`, `Ideil/UI/ThemeSlot.lean:885-899` at main `2ed307db`).

| Scene | Content | Default for page |
|---|---|---|
| `workbench` | `theme_sample.lean` text (`ThemeEditor.lean:59`): error and warning (`sampleDiags`), four info diagnostics, `sorry`, a selection, current line, bracket pair, trailing whitespace; explorer with git marks M/U/D/! and a folder; active, dirty and preview tabs; breadcrumbs; infoview with goals, a case, a stale expected type and messages; problems panel; status bar with engine and kernel labels | Palette, Editor, Syntax, Status and Git, Info and Panel |
| `search` | in-file find with matches and the current match; find-in-files results filled by hand; quick pick open | Widgets |
| `menu` | the context menu over the editor | Widgets |
| `hover` | a hover with code and a link | Widgets |
| `completion` | completion list with kinds | Widgets |
| `dialog` | a dialog and a toast | Workbench |
| `terminal` | `Vt.feed` (`Vt.lean:830`) of 16 + bright + 256 + 24-bit SGR runs, bold, reverse, a selection and the cursor | Terminal |
| `diff` | `DiffData.make` (`Ideil/UI/Diff.lean:155`) with added, removed and changed lines | Editor |
| `split` | two groups, the inactive one through `inactiveLook` (`State/Groups.lean:76`) | Workbench |
| `markdown` | a `.md` document for the derived md styles | Syntax |

On the Check page the preview shows the scene of the selected failure.

- **Rules.** Built from the `State` record defaults (`State/Record.lean:161-449`), plain fields,
  `Buffer.ofString`, `FileTree.setChildren`, `Vt.feed`, and the pure reducer for find and menus. `nowMs := 0`,
  `hoverPt := none`, no fades, a steady caret, a fixed sidebar width and panel height, no images, maths or web
  views. The builders come from `LeanTests/Support/Fixtures.lean:22-30` and `LeanTests/PixelHitPath.lean:45-60`
  (as FE9 leaves them: `PxFrame.gridFor` in place of `fitGrid`) into the product; the tests keep their own
  copies until a later cleanup.
- **Minimum sizes** are measured by TH13 under the app's own layout rules (FE9's) and written into each
  `Scene`; on today's layout the workbench's GUI minimum is 780 × 540 points.
- **Peek.** No peek view exists; TH12 adds a `peek` scene when it draws the `peek*` slots.

### 8.2 The coverage test (`LeanTests/ThScenes.lean`, `LeanTests/ThProv.lean`)

All tests run the presets of `Paint.presetMatrix` (section 4.2).

1. **Reach partition** (TH14). Per front end (`gui`, `guiCells`, `terminal`) and per slot, TH2's
   `drawnIn slot fe` equals the measured reach: some channel of the slot, nudged alone, gives non-empty
   `diffBoxes` in some scene under some preset. A slot drawn only as the fallback of another slot counts as
   drawn on both sides. A new slot fails until TH2's table places it; a slot TH12 draws fails until its
   `drawnIn` changes.
2. **Value decode equals perturbation** (TH14). For each scene and each explicit slot channel, change only that
   channel, re-render and diff with the base frame: the changed elements must be exactly those the value map
   gives to that channel, apart from the elements of the known-site table (blends, alpha, the `| .rgb` formula
   sites), which change with their inputs and are `derived` in the map. Quick gate: every slot on Dark 2026 and
   Light 2026 at the reference size. `accept.sh`: every preset of the matrix.
3. **Owner inclusion** (TH14). For each channel `k` that owns an element: `owner(k) ⊆ changed(k)` when `k`
   alone is nudged; every element whose real colour is a kept `.default` or ANSI channel has an owner or is a
   known site; agreement with the value probe (section 5.3). Quick gate: Dark+ in the GUI and dark16 in the
   terminal; `accept.sh`: every preset.
4. **Substitution** (TH14). For every preset and scene, every element the value map attributes reproduces the
   real element; what it leaves `derived` or `fixed` equals the known-site table.
5. **Shape** (TH14). Real, value-probe and owner-probe frames have the same glyphs, flags, op count, op
   geometry, text, weight and alpha, and tiles, for every preset and scene. Side tests: every probe code answers
   every site of the side-test table as the real value does, for every preset and the `std 7` theme
   (section 5.1).
6. **Determinism** (TH13). Building a scene twice gives frames with equal `Scene.frameDigest`; no scene module
   imports IO (purity and layer gates).
7. **Expected failure** (TH14). Dark 2026 reports `editor.text` (as owner, or as the drawn value of a
   `.default` token owner) on `editor.selection` at 3.94 as a measured pair with a place.
8. **Reach cache** (TH5). For the selected slot channel, `Cache.reach` equals the `diffBoxes` of a fresh nudged
   render, and contains the owner regions.
9. **Depth** (TH14). For every preset and scene in the terminal at 256 and 16 colours: same shape as at
   truecolour, and every slot-attributed element equals `Ansi.quantize` of its slot's value, except the border
   swap, which is labelled.

## 9 The terminal and narrow widths

- **Terminal preview.** The scene at the preview's cell size, terminal layout, rendered by `render` with
  `pxGeom := none`, copied with `Screen.blit` with its palette-relative colours kept. `Ansi.frame` quantises
  at output with the host's caps as for every cell, and the terminal's own palette draws `.default`, `std` and
  `bright`. Pointing on cells; `t` stepping; underline outlines.
- **`guiCells`.** The same path, drawn by the GUI backend's palette.
- **Wide terminal** (at least 100 columns and 24 rows: the 39-column list, a divider and a 60 × 16 preview
  under 8 rows of header, tray, hint and probe line): list, preview and tray side by side.
- **Narrow terminal** (80 × 24 and below the wide minimum): the preview is hidden; list and card fill the body;
  `v` swaps the list for the preview at full body width (80 × 16 at 80 × 24), keeping the probe line and the
  tray.
- **GUI.** The preview takes what the editor card leaves after the list column. When it is narrower than the
  visible scene's `minPt`, the scene is laid out at the size it has by the app's own rules, and the probe line
  says what that hides ("Explorer hidden at this width · v for full width"); `v` hides the list column, which
  gives the preview the card's full width. Below 640 points of preview the designer switches to the narrow
  arrangement (list or preview, `v` swaps).
- **Counts never depend on the window**: they come from the reference-size pairs of the job.

## 10 Performance budget and caching

Reference figures: FE6 paces at the display rate (8.3 ms at 120 Hz); gate M3 key-to-swap p95 ≤ 12 ms; M9 idle
CPU ≤ 1 %. The measured column is the compiled experiment of section 14.2 (P2): main `56e9ebcc`, the workbench
at the GUI reference size 900 × 686 points (scene grid 116 × 35 cells, 179 ops, 61 distinct owner pairs), Dark
2026 with one explicit slot nudged per iteration, runs 2 to 5 at load 18 to 33, under the timing lock. The host
keystroke frame measured the same way (1440 × 900, typing in the editor) is 1.18–1.21 ms median.

| Event | Work | Measured compiled: median; worst p95 | Budget, compiled, p95 |
|---|---|---|---|
| Frame with nothing changed (hover, caret elsewhere) | copy cached cells; append cached ops; bucket lookup; a few outline ops | not measured | ≤ 0.5 ms added |
| Colour edit (seed nudge, slider drag), keys unchanged | re-theme the built scene, real render + compose, resolve, re-score the pairs from provenance | 1.06–1.12 ms (0.85–0.91 × keystroke); 2.83 ms. Covers the visible workbench's 61 pairs only; the re-score of all scenes' pairs from provenance is not measured | ≤ 4 ms added to the step |
| Selection changed, or `valueKey` changed with a selection | the reach: one real render with the selection nudged, and a diff | not measured; re-theme + render + compose alone: runs 2–5 0.71–0.77 × keystroke (run 4: 0.89 and 0.92 ms) | ≤ 4 ms |
| `valueKey` or `ownerKey` change on the visible scene (a slot to or from `.default`; a flag; a side crossed) | in the step: real + value probe + lean decode | 2.45–2.50 ms (1.94–2.08 ×); 6.24 ms | ≤ 10 ms |
| `ownerKey` change, owner map | `AppJob.themeOwner`: real + owner probe + owner decode of the visible scene, off the main thread | about 1.6 ms for the owner probe and its decode (difference of the medians of real + both probes, 3.98–4.16 ms, and the row above), plus a real render | ≤ 10 ms to the result |
| Pairs of all scenes | `AppJob.themeProbe` at the reference size: build + real + both probes + decode + pairs for ten scenes, sequential | 36.1–41.3 ms (about 30 ×); 55.8 ms | off the main thread; counts show `…`; ≤ 150 ms to the result |
| Live resize | re-lay out and render the visible scene (no probes); probes on the first reducer step after the resize | not measured | as a colour edit |
| Idle | nothing: scenes have no clock | — | zero frames |

- **The owner probe runs in a job.** Real + both probes in the step measured 3.98–4.16 ms median and a worst
  p95 of 9.69 ms at load 23, 0.3 ms inside the 10 ms budget, with a decode lighter than the product's will be
  (section 14.3). `ownerKey` changes only when a flag or a side changes, so moving the owner probe into
  `AppJob.themeOwner` costs a short wait for owner names on rare edits and keeps every step budget with room.
- **Contention.** At load 41 to 43 every p95 budget failed (colour edit 22.5–38.6 ms, real + both probes
  62.7–90.8 ms, all scenes 256–377 ms) while the minimums stayed at the quiet values: the tails are scheduler
  preemption from other work on the machine, not the designer's cost.
- Scenes are built and prepared once per (scene, size, metrics) and themed per edit.
- During a slider drag, a key change re-probes the visible scene only; the jobs are issued on release.
- The decode builds no strings and keeps lookups in arrays and the code book (interpreted, a naive decode with
  strings and a painter table cost 2.6 keystroke frames, the lean one 0.4).
- The cache is filled in `kick`, never during drawing; `PxChrome.ops` is evaluated twice per pointer move
  (`IdeilGui/Loop.lean:428`), so the painters only read.
- A hover over the preview changes only the probe line and outline ops, but the op store is re-sent whenever the
  op array differs (`Render.lean:116`), so both views' ops are re-sent; measured by TH15.
- **Gates.** A compiled unit timing test (style of `LeanTests/MathPreviewModel.lean:390`) for the colour-edit row
  (visible scene and the all-scene re-score from provenance), the reach row and the visible-probe row. It holds
  `/tmp/ideil-timing.lock` around each measured stretch and records the 1-minute load beside each figure. Above
  load 33 (the highest load at which every p95 held) it retries once; if the load is still above 33 the check
  passes and logs `not comparable (load N)` with the figures, and the end-of-round acceptance has a row that
  re-runs the test on the quiet machine and fails on any such line. The job rows are checked by the same test as
  plain function calls. The op-cap test; `idle_cpu.sh` with the designer open; M3 in the end-of-round
  acceptance with the designer open.

## 11 Packages

All packages: agent `ideil-worker`, model Opus. "After" lists packages that must be merged first. Every
package passes `lake build --wfail`, its own tests and `scripts/qa.sh --quick`. Each new test fails on the
parent commit, except tests marked **guard**, which pin behaviour that must not change and are paired with a
test that does fail before.

| Id | Title | Size | After | Owns |
|---|---|---|---|---|
| FE9b | Embeds in `PxFrame.screen` | S | FE9 | `Ideil/UI/PxFrame.lean` (the `Embed` structure, the `embeds` parameter, the host-tile cut, the splice, clip/unclip per run), `LeanTests/PxEmbed.lean`; hot chain FE4 → FE9 → **FE9b** → FE10 → FE12 → FE13 → TX4 |
| TH13 | Scene library | M | FE9, TH2 | new `Ideil/UI/Scene/Id.lean`, `Ideil/UI/Scene.lean`, `Ideil/UI/Scene/*.lean`, `LeanTests/ThScenes.lean` |
| TH14 | Paint provenance | L | TH1, TH2, TH13 | new `Ideil/UI/Paint/*.lean`, new `Ideil/UI/ThemePalette.lean`, `IdeilGui/Palette.lean` (becomes a re-export), `View/Editor.lean:256` (`:258` at main `8d51e991`), new `LeanTests/ThProv.lean`, new `tests/th/frame-digests.txt` |
| TH5 | Preview-first designer (cells) | L | TH3, TH4, TH13, TH14, FU1, FE9b; never beside FE13 | `ThemeEditor.lean` → `ThemeEditor/*.lean`, `ColorPicker.lean`, `RunTheme.lean`, new `ThemePreview/{Cache,Kick}.lean`, `Update.lean` (one step and the two `AppMsg` arms), `State/Cmd.lean` (`AppJob.themeOwner`, `AppJob.themeProbe`), `AppMsg.lean` (`AppMsg.themeOwner`, `AppMsg.themePairs`), `App/Jobs.lean` (two runner arms; never beside EN6, TR6, TR7 or BP3), `TrustPolicy.lean` (two rows), digest row 25, the theme scenarios and Lean tests listed below |
| TH6 | Designer pixel chrome | L | TH5, FE12, FE14 | `PxThemeEd.lean`, `PxPicker.lean`, `PxThemeSample.lean`, `PxTargets.lean` (theme targets), `IdeilGui/Probe.lean` (`themeslot`), the theme GUI scripts, digest row 25 |
| TH7 | Check page | M | TH3, TH6, TH14, FE12 (TH17 for the CVD view) | new `ThemeEditor/Check.lean`, new `Ideil/UI/ThemeCheck.lean`, `LeanTests/ThCheck.lean`, a new theme-check scenario |
| TH15 | GUI preview compositor | L | TH6, TH14, FE6, FE9b, FE11, FE12 | new `Ideil/UI/Draw/*.lean`, `IdeilGui/Loop.lean` (`screenOf := Draw.frame`, `kick` in `liveResize`), a designer golden, digest row 25 |
| TH16 | Terminal colours (if question 2 is answered "ask the terminal") | M | TH14 | new `Ideil/Term/ColorQuery.lean`, the terminal shell's start-up, the input parser's OSC reply arm, `LeanTests/ThTermColors.lean` |
| TH17 | Colour-blindness matrices (if question 4 is answered "derive") | S | none | `cvdMatrix?` in `Ideil/Core/Color.lean`, `LeanTests/CvdMatrix.lean`, a decision record, `docs/THIRD-PARTY.md` row |

### FE9b Embeds in `PxFrame.screen`

- Add `structure Embed` and the parameter `(embeds : Array Embed := #[])` after `(l : Layout := layout s)` in
  `PxFrame.screen` (section 4.4), against FE9's point-first layout as merged.
- For each embed: cut the host's tiles around the host cell rectangle (at most four pieces); write the embed's
  cells into the host grid from `(col, row)`; put the embed's under-tile ops before the host's `.tiles` marker
  and its over-tile ops straight after it, each run in its own `clip`/`unclip` to the preview rectangle; append
  the embed's tiles moved by `(x, y)` and re-based to `(col, row)`.
- Until FE11 lands, move ops with a local helper limited to the constructors the embed test uses; TH15 switches
  to `ChromeOp.translate`.
- Acceptance: a unit test on a trivial embed (one cell, one rect, one text op, one tile) gives the expected
  cells, op order, clips and tiles; every existing frame is unchanged with `embeds := #[]` (**guard**: the
  b5 hit digests and the goldens unchanged); FE10, FE12, FE13 and TX4 keep the embed test green.

### TH13 Scene library

- Add `Ideil/UI/Scene/Id.lean` (`Id`, `Size` with a hand-written `Hashable`, `frameDigest`, `sameFrame`; a
  temporary `Box` until TH14 moves it), `Ideil/UI/Scene.lean` (`Scene`, `all`, `refSize`, `themed`, region
  tables) and one module per scene under `Ideil/UI/Scene/` (section 4.1).
- Build every scene from the `State` record defaults, never from the user's state. Move the pure builders in
  `LeanTests/Support/Fixtures.lean:22-30` and `LeanTests/PixelHitPath.lean:45-60` (settle, `scene`), as FE9 leaves
  them, into `Ideil/UI/Scene/Build.lean`; leave the test copies alone.
- Freeze `nowMs`, `hoverPt`, `hoverSince`, fades and the caret; run `prepareFrame`.
- Fill the contents of section 8.1; take the UI metrics as an argument.
- `refSize`: in the GUI derive the preview rectangle at 1440 × 900 from the designer's layout constants (list
  column 39 cells, header, tray, hint, probe line) on FE9's layout; in the terminal 96 × 28. Record the host
  cell rectangle and the scene grid it gives.
- Measure and record `minPt` and `minCells` for every scene on FE9's layout; give each scene a region name table
  from its `Layout` ("doc comment, line 1").
- Use TH2's `drawnIn` for the not-drawn slots; index slots by position in `ThemeSlot.all`.
- Acceptance: each scene builds twice to equal `frameDigest`s at reference size in both front ends; the
  workbench at the GUI reference size has non-empty explorer, editor, infoview, problems and status rects, and
  just below its `minPt` width its sidebar rect is empty (documents the minimum); `setTheme` alone on a built
  scene gives the same frame as `setTheme` followed by `prepareFrame` again; the terminal scene's cells carry
  all 16 `std`/`bright` foregrounds; `render` of every scene at 80 × 24 does not panic; the scene grid at
  reference size fits inside the host cell rectangle; the import closure of `Scene/Id.lean` and of
  `ColorPicker.lean` contains no `Ideil.UI.State` module (**guard**); no scene module imports IO (purity and
  layer gates).

### TH14 Paint provenance

- Add `Ideil/UI/Paint/{Types,Probe,Decode,Pairs}.lean` (section 4.2): `presetMatrix`, `valueProbe`,
  `ownerProbe`, `nudge`, `diffBoxes`, `shapeDigest`, `valueKey`, `ownerKey`, `decode`, `decodeOwners`,
  `SlotMap.withOwners`, the side-test table, the substitution gate, the shape gate, the pair rule,
  `Pair.ratio` from provenance, the known-site table (constants, alpha, the `| .rgb` formula sites
  `PxTabs.hoverBg`, `PxHover.lighten20` and `PxIcons.sliderUnblend`, colours from program output). Move `Box`
  from `Scene/Id.lean`.
- Move `Palette.ofTheme` and `Palette.word` (`IdeilGui/Palette.lean:41,51`) into `Ideil/UI/ThemePalette.lean`
  unchanged, legacy constants included; keep `IdeilGui/Palette.lean` as a re-export so `Raylib.lean` and
  `Loop.lean` keep their imports. Add `Screen.resolve` and `Screen.blit`.
- Build probe specs by slot index; decode with no strings; the code allocator rejects hover-mix aliases
  (section 5.1).
- Rewrite `View/Editor.lean:256` to recolour by provenance (section 5.2).
- Prove the maps on the TH13 scenes and on the pure `R6B5aHit` scenes (whole windows, `gui`, `guiCells`,
  `terminal`). Compose the GUI scenes alone, off screen, with `PxFrame.screen` so the GUI pairs are GUI pairs
  from the start.
- Acceptance: tests 1 to 5, 7 and 9 of section 8.2 on their quick-gate presets, and the `accept.sh` rows for the
  whole matrix; probe codes answer every colour-value test like the real colours for every preset;
  `ThemePalette.word` gives a table of expected words for each `Color` class frozen on the parent commit
  (**guard**); `tests/th/frame-digests.txt`, generated on the parent commit with `IDEIL_TH_DIGEST_UPDATE=1`,
  is unchanged by the `:256` rewrite (**guard**), and the hand-made theme with keyword colour = `editor.text`
  keeps its keyword colour under an info diagnostic (fails before); the info recolour of identifier cells on
  Dark 2026 is kept; on Dark+ GUI a point in the status band has owner and drawn `chrome.titleBar.bg` and a
  point on its text owner and drawn `chrome.status.fg`; on darkPlus in the terminal the bar background has
  owner `chrome.status.fg` and drawn `termDefault`; on Dark 2026 an identifier glyph has owner `token.ident`
  and drawn `slot editor.text`; the Dark+ tab hover pill is a labelled known site;
  `diffBoxes real (render (nudge sp editor.text fg))` contains `regions editor.text fg` and covers the
  identifier glyphs; `Pair.ratio` from provenance equals the ratio measured on a fresh render after a colour
  edit with unchanged keys, for every pair of the workbench; the import closure of `Paint/Types.lean` contains
  no `Ideil.UI.State` module (**guard**); compiled timing of real + value probe + decode and of the owner job of
  the workbench at reference size within section 10, under the timing lock with the load recorded.

### TH5 Preview-first designer (cells)

- Split `ThemeEditor.lean` into `ThemeEditor/{Header,Pages,List,Card,Tray,Preview,Keys}.lean`; build the regions
  of section 3 in cells for every front end, and TH5's keys (section 3).
- Add `ThemePreview/{Cache,Kick}.lean` above `PxFrame` (section 4.3) and the `kick` step at the end of `update`
  (`Ideil/UI/Update.lean:540`). Add `AppJob.themeOwner` and `AppJob.themeProbe` (plain data), their runner arms
  in `App/Jobs.lean` calling `runOwner`/`runProbe` in a task, their `TrustPolicy` rows, and the answers
  `AppMsg.themeOwner` and `AppMsg.themePairs`; drop stale results by key, and merge an owner column only when
  its shape digest matches the cached frame.
- The preview copies `Cache.frame`'s cells (`Screen.blit`). In the GUI until TH15 it is the terminal rendition,
  captioned "terminal rendition", pointed at through host cells (section 5.4); the pairs and counts come from
  the composed GUI scene. Under `guiCells` the pairs are the cell rendition's, resolved with the GUI palette.
- Pointing through `SlotMap.atCell?`; selection by owner (by drawn slot until the owner job returns); `t`/`T`,
  `b`, `g`; outlines from `Cache.reach` as underlines; per-page ✗ counts and the card's per-surface list, with
  its "via" rows, from the pairs, re-scored from provenance on colour edits; a list row of a slot that reaches
  nothing in any scene for the current theme says "not drawn in the window with this theme".
- Route the designer's messages to the hint row; it raises no toast.
- Delete `slotAtSample`, `infoSlotAt`, `sampleState`, `sampleLayout` and the hand-drawn status strip.
- `themeEditorMouse`'s wheel arm (`ThemeEditor.lean:732-760`) is in FE13's scope: TH5 and FE13 never run at the
  same time; whoever lands second keeps the other's wheel test.
- Re-baseline digest row 25 of `tests/b5/hit-digests.txt` (`theme-editor`) at merge with the reason stated.
- Rewrite, keeping their intent: `LeanTests/ThemeDesignerMouse.lean` (`:202-210`),
  `tests/scenarios/72_theme_editor.txt`, `86_theme_mouse.txt`, `62_theme_light.txt`, `tests/pty/test_f6.py`, and
  the theme parts of `F4Fixes`, `F5Fixes`, `V6Pages`, `V7Polish`, `Wheel`, `GuiFeatures` and `Unit.lean`.
- Acceptance: a pty scenario clicks the preview cell the perturbation oracle says only `token.keyword` paints
  and asserts the selection; on darkPlus in the terminal a click on the status bar's background selects the
  `chrome.status` foreground and the probe line says it is reversed; selecting `editor.text` underlines the
  identifier cells too (its reach); test 8.2.8 (the reach cache); before the owner job returns the probe line
  names the drawn value and a click selects it; `g` on `token.ident` selects `editor.text`; `t` steps in
  reading order; at 80 × 24 the preview is hidden and `v` shows it; per-page ✗ counts equal the failing
  measured pairs for Dark 2026 once the job returns and show `…` before; a stale job result is dropped; no
  designer action raises a toast; `f` on the selection pair raises it to ≥ 4.5; no symbol `slotAtSample`
  remains; the import closure of `ColorPicker.lean` contains no `Ideil.UI.State` module; compiled timing of a
  seed nudge (visible scene and the all-scene re-score) and of a selection's reach within section 10, under the
  timing lock.

### TH6 Designer pixel chrome

- Draw the pill row (✗ and ● counts), the list rows, the card, the OKLCH strips (`PxPicker`), the tray's seed
  chips and ladder with ratios, in `PxThemeEd`/`PxPicker`.
- `PxThemeSample` keeps only the probe line, the hover outline and the selection outlines (until TH15
  underline-equivalent cell outlines on the terminal rendition; 1-point strokes from `Cache.reach` after),
  reading `s.hoverPt`.
- Named targets `theme.tab:<n>`, `theme.seed:<n>`, `theme.ladder:<step>`, `theme.slot:<key>`, and
  `theme.preview:<region>` from the scene's region table (never from the decode), produced only when a script
  or probe asks.
- Add the probe key `themeslot` in `IdeilGui/Probe.lean`. Re-baseline digest row 25 in one commit with the
  reason. `PxTargets.lean` and `IdeilGui/Probe.lean` are also being edited by EN6 and FE2: merge work, not a hot
  file.
- Own and update `tests/gui/theme_mouse.txt`, `f4_theme.txt`, `v7_theme.txt`, `v5_pages_mouse.txt`,
  `v7_sweep.txt`, `docs_theme.txt`, `v2_dark2026_mouse.txt`.
- Acceptance: a stub test feeds `VM.Hit.Map.of` and a mouse event at a preview point at 1440 × 900 and at
  1200 × 800 and asserts the selection; a hover changes `PxChrome.ops`; outlines cover the reach; a press at the
  preview's bottom-right corner reaches `themeEditorMouse`; a hidden `gui-drive.sh` run on Dark+ GUI does
  `move @theme.preview:status`, `expect chrome ~ <slot from the oracle fixture>` (the terminal rendition's
  answer: `chrome.status` background), click, `expect themeslot = <slot>`.

### TH7 Check page

- The Check page: measured ∪ declared pairs below target, worst first, each with place, before/after and Fix
  (lightness of the foreground only; pins never move; TH3's solver); `a`, `F`.
- Derived pairs as information rows; not-measurable pairs as one summary row.
- Depth (`q`) per section 6.4: depth measures and shows the terminal rendition in every front end.
- CVD view (`c`) per section 6.4, built against `simulate?`; while `cvdMatrix?` answers `none` the key says
  "colour-blindness view not available" and the view is off.
- Acceptance: the Check list equals the sorted failing measured pairs plus declared ones; `a` on a page leaves
  zero failures there for Dark 2026 without moving pins; Fix on a `.default` owner creates an override and
  says so; a pty scenario switches to 16 colours and sees the border fallback labelled; in the GUI, `q` shows the
  terminal rendition with its caption and no pair from the GUI frame at reduced caps; IDEiL Dark and IDEiL
  Light (TH3) have zero measured failures (blocking); the VS Code presets are reported, never changed. With
  TH17 merged: the CVD view transforms the preview and the pairs, matching TH17's reference values on known
  colours; without it: `c` reports the view unavailable.

### TH15 GUI preview compositor

- Add `Ideil/UI/Draw/{Frame,Embed}.lean` (section 4.4); `screenOf := Draw.frame` and `kick` in `liveResize`
  (`IdeilGui/Loop.lean:517,631`).
- Use FE9b's `embeds` parameter and FE11's `ChromeOp.translate`; reuse `Screen.blit` from TH14.
- Switch the GUI preview to the composed frame, pointing to `SlotMap.at?` on points, outlines to strokes; drop
  the "terminal rendition" caption.
- Add the pure op, text and tile cap test of section 7.2.
- One designer golden at 1440 × 900 in its own golden commit, not beside an FE9, FE14 or TX4 re-baseline.
- Acceptance: an embedded scene equals the scene composed alone, translated (cells, ops, tiles); `Draw.frame` of
  every digest scene without the designer equals the old `screenOf` output (**guard**, digests recorded on the
  parent); op-level value decode equals perturbation, owner inclusion and reach hold on the composed GUI
  scenes; Pair and CVD views change the preview's colours while the host palette stays; caps hold for every
  scene; a hidden `gui-drive.sh` run on Dark+ GUI does `move @theme.preview:status`,
  `expect chrome ~ chrome.titleBar` (background), click, `expect themeslot = chrome.titleBar`; the designer
  golden.

### TH16 Terminal colours (conditional)

- At start-up the terminal shell asks for the default foreground and background and the 16 palette entries
  (OSC 10, 11 and 4 queries), with a short time limit; replies are parsed by the input parser and stored as
  plain data; no reply leaves them unknown.
- `Pair.ratio` takes them as `term?` for `termDefault` and `termAnsi` sides; the CVD view transforms those cells
  too; the Check page shows "measured against your terminal's colours".
- Acceptance: a pty test with a fake terminal that answers the queries yields measured ratios for dark16; one
  that does not answer leaves them "not measurable" and start-up is not delayed beyond the time limit; replies
  never reach the editor as typed text.

### TH17 Colour-blindness matrices (conditional)

- Derive protanopia, deuteranopia and tritanopia matrices from first principles by the published Viénot,
  Brettel and Mollon method (projection in LMS space onto the plane or half-planes of the dichromat's
  confusion lines), from the sRGB primaries and a cone-response transform.
- Check and record the source and terms of every numeric input (primaries, cone transform, anchor
  wavelengths) in a decision record and `docs/THIRD-PARTY.md` before writing a value; stop and report if any is
  unclear.
- Fill `cvdMatrix?`; `simulate?` then answers for every kind.
- Acceptance: white, black and the neutral greys map to themselves; reference colours computed independently
  in the test from the stated inputs match to 1e-4; protan and deutan collapse red/green confusion pairs to equal
  outputs within tolerance.

## 12 Changes to the planned packages

- **TH2** (merged, main `2ed307db`): no change. Its `FrontEnd` (`gui`, `guiCells`, `terminal`),
  `heading`, `surfaces : List ThemeSlot` and `drawnIn sl fe` (which counts a slot read as the fallback of
  another as drawn, `Ideil/UI/ThemeSlot.lean:936-960,1213-1238`) are what the designer uses. TH14 tests
  `drawnIn` against measured reach per front end (test 8.2.1). Index slots by position in `ThemeSlot.all`; no
  new index.
- **TH3:** add IDEiL Dark and IDEiL Light to `ThemeSpec.presets`, so `Paint.presetMatrix` has 10 presets.
  Expose `feeds : Seed → Array ThemeSlot` (the outlines of a seed) and the Fix solver as
  `fixPair : Recipe → (fg bg : ThemeSlot) → (target : Float) → Recipe`, changing only the foreground's L, never
  a pin, and turning a `.default` foreground into an override. Its "derived pairs meet targets" acceptance
  moves onto the measured pairs (TH7). Resetting a slot to its rule may make it `.default`; that changes
  `valueKey` only.
- **TH4:** no change; the scene and page are not persisted.
- **TH8:** keep `.default` where a VS Code theme leaves a key unset (the terminal keeps the user's colours, the
  owner probe still names the key's slot); expose the import as a pure `String → Except Error ThemeSpec` so the
  designer can show an imported theme in the preview before Accept. Imports may give a token the colour of
  `editor.text`; the provenance rewrite of `View/Editor.lean:256` makes that harmless.
- **TH9:** the Pair view and the `P` key: two previews of the same scene, one per mode, each
  `Screen.resolve`d with its own palette; in the GUI it needs TH15, in the terminal two cell copies. Following
  the macOS appearance is unchanged (FE6 has landed). After TH15.
- **TH12:** after TH15. Each slot it draws changes its `drawnIn` in TH2's table in the same commit (the reach
  partition test forces it) and gains a scene region; it adds the `peek` scene with a peek view, and the
  terminal panel slots in the `terminal` scene. New painters take colours only from `Theme` fields, and branch
  on slot identity, never on colour equality, never on whether a colour is `.rgb`, and add no light/dark side
  test; a site that needs one joins the known-site or side-test table in the same commit.
- **FE9:** no change (it is running and does not add the hook). **FE9b** adds the `embeds` parameter after FE9
  lands (section 11).
- **FE11** (amend before dispatch): add `ChromeOp.translate (dx dy : Int) : ChromeOp → Option ChromeOp`
  covering every constructor, fractional ops included: an op wholly outside the clip is dropped, one partly
  outside is kept for the clip to cut. A unit test per constructor. FE10, FE12, FE13 and TX4 keep FE9b's embed
  test green. No FE12 hit hook is needed.
- **TX4** (if question 3 is answered "keep the previous bitmap"): the maths lookup keeps drawing a formula's
  previous bitmap until the bitmap for the new ink colour arrives. `Ideil/UI/MathImg.lean` is hot
  (TX4 → TX6 → TX8), so this stays in the TX chain, not in TH5.
- **PLAN-7:** add the TH rows (TH5 to TH7, TH13 to TH17) and FE9b to §4.1. In §4.2: the `PxFrame.lean` row
  becomes FE4 → FE9 → FE9b → FE10 → FE12 → FE13 → TX4; add `ThemeEditor.lean`'s mouse and wheel arms to the
  `FE5 → FU1 → FE13` row as "TH5 and FE13 one at a time"; add TH5 to the `App/Jobs.lean` row as "never beside
  EN6, TR6, TR7 or BP3"; and add `tests/b5/hit-digests.txt` as regenerate-at-merge (whoever merges second runs
  `IDEIL_B5_HIT_UPDATE=1` and states the reason).

## 13 Order of work

- **Merged:** TH1 (`fb7a1574`), TH2 (`2ed307db`). **Running:** FE9 (worktree head `5e9989c9`).
- **Now:** the FE11 brief amendment (FE11 is not yet dispatched); the PLAN-7 rows; TH17 as soon as the owner
  answers question 4 with "derive" (no dependency).
- **After FE9 lands:** FE9b and TH13. **After TH13:** TH14. **After TH14, if chosen:** TH16.
- **After TH3, TH4, TH14 and FE9b:** TH5, never beside FE13; it touches `App/Jobs.lean`, so never beside EN6,
  TR6, TR7 or BP3.
- **After TH5, FE12 and FE14:** TH6; then TH7.
- **After TH6, FE9b, FE11 and FE12:** TH15; then TH9 and TH12.

## 14 Evidence

### 14.1 First experiment (main `9d3a6883`, interpreter, throw-away worktree, load 29 to 39)

- **E1, value probe.** The 29 pure `R6B5aHit` scenes plus a workbench scene with diagnostics, in the GUI
  (render + `PxFrame.screen` at each scene's window size) and the terminal (96 × 28), under Dark 2026,
  Light 2026, Dark+ (GUI and terminal), dark16, dark2026Term and a hand-made theme whose keyword, ident and
  variable colours equal `editor.text`:
  - real and probe frames had the same glyphs, flags, op count and op geometry everywhere except the
    theme-editor tab (it prints colour values);
  - Dark 2026 and Light 2026: 99.7 % of 203,365 GUI elements and 100.0 % of 101,554 terminal elements decoded
    and passed substitution; every other element was a known constant, blend or alpha site; no preset had a
    substitution failure;
  - on the hand-made theme, 8 GUI and 3 terminal cells failed substitution, all at `View/Editor.lean:256`;
  - on Dark+ and dark16, 88 to 99.9 % of elements were kept `.default` or ANSI channels, which the value probe
    can attribute only to the editor default. This is why the owner probe exists.
- **E2, preview size.** At 1440 × 900 the preview is 900 × 686 points (a host cell rectangle of about
  124 × 38 cells), 1102 × 686 with the side bar hidden. The workbench shows all five regions from 780 points
  wide at 540 high; at 707 × 540 its explorer is hidden. Host plus scene: 679 of 4,096 ops, 1,833 of 65,536 text
  bytes, 4 of 64 tiles. All on the layout before FE9.
- **E3, cost (interpreted).** As multiples of a host keystroke frame: re-theme + render + compose 0.69; probe
  render 0.94 (of which 0.25 is building the probe spec through `ThemeSpec.get`); lean decode 0.40 (naive
  2.62); pair extraction and scoring of the workbench's 35 pairs (that experiment's pair rule, full window
  size) 4.8 ms absolute, scoring alone 0.14 ms; ten scenes at full window size with real, probe and decode 43.
- **E4, pointing.** On a grid every 24 points over the editor card right of the list box, at 1440 × 900 (816
  points) and 1200 × 800 (570), the first layer was `.canvas` everywhere; every point inside the designer's
  area reached `themeEditorMouse` with its point and gave the same result as the reducer. One point per host,
  under the designer's own toast, was dropped by `pxEvents`.
- **E5, re-theming.** `setTheme` alone on a prepared scene gave a frame identical to a re-prepared one in every
  scene, theme and front end.

### 14.2 Second experiment: the three claims (main `56e9ebcc`)

**Set-up.** P1 and P3 ran in the Lean interpreter (the experiment's `Lib.lean` followed by a body file); P2 ran
as a compiled executable built in a throw-away worktree under a gate slot. The machine carried six package
agents; the 1-minute load was 18 to 43 over the run. P1 and P3 report counts, which load does not change; P2's
figures are given with their load. Scenes: the 29 pure `R6B5aHit` scenes, plus the 4 web, image and maths
scenes run separately (the 33 rows of `tests/b5/hit-digests.txt`), plus three built for the experiment
(workbench with diagnostics; terminal with `Vt.feed` of 16-colour, bright, 256-colour and 24-bit SGR runs, bold
and reverse; workbench with goals: a case name, an inserted hypothesis, a removed goal). Presets: the 8 of
`Paint.presetMatrix` (Dark 2026, Dark Modern, Dark+ GUI, dark16, Light+, Light 2026, darkPlus, dark2026Term).
Front ends: the GUI (render + `PxFrame.screen` at each scene's own window size: 1440 × 900, 1200 × 800 or
640 × 420) and the terminal (96 × 28). `guiCells` was not run.

- **P1: the owner probe has the frame's shape and names the slot the user edits, on Dark+, dark16 and the
  terminal presets. Confirmed** (interpreted). All 376 slot channels coded, each code in the same class as the
  real resolved colour under both side tests (this agrees with the per-site rule of section 5.1 except for a
  palette-relative value that resolves light, which no preset has) and at least 7 steps from 33 painter
  constants.
  - Shape: real, value and owner frames equal in glyphs, flags, op count, op geometry, text, weight, alpha and
    tiles in every scene × preset × front end, except the theme-editor tab and maths on Dark 2026 GUI (404
    cells; section 5.2). No `== .default` branch changed geometry.
  - Coverage: kept `.default` or ANSI elements with an owner: GUI Dark+ 184,202 of 184,217, dark16 207,090 of
    207,105, darkPlus and dark2026Term 197,268 of 197,283, goals scene all; terminal Dark+ 86,663 of 86,742,
    dark16 104,806 of 104,885, darkPlus 97,408 of 97,487. The rest are colours the terminal's program draws
    and the tab hover pill (known sites).
  - Inclusion `owner(k) ⊆ changed(k)`: 0 violations over 16 to 25 sampled channels per preset and front end,
    every owning kept channel on Dark+ GUI (44), dark16 GUI (76), dark16 terminal (66) and darkPlus terminal
    (48), and 14 to 45 channels per preset on the goals scene; no nudge changed shape.
  - Agreement with the value probe held, with palette-relative owners included (section 5.3).
  - Findings the design takes in: the status bar as drawn (section 5.3), owners that are intermediate
    `.default` slots and reach larger than ownership (sections 5.3, 5.5), the `| .rgb` formula sites
    (section 5.2), every preset reaching `View/Editor.lean:256` (5 cells on the Dark 2026 workbench; on Dark+,
    darkPlus and Light+ an edit of `diag.info` changes 125 elements and owns 120; section 5.2), and maths
    re-theming to TeX source (question 3).
- **P2: compiled, the designer's steps fit the budget at the GUI reference size. Confirmed at load ≤ 33; not
  met at load 41 to 43** (compiled). Workbench at 900 × 686, five runs of two rounds, n = 40 (run 1) or 60
  (runs 2 to 5) per row, 30 for the all-scenes job; every measured stretch held `/tmp/ideil-timing.lock`.
  Section 10's table gives runs 2 to 5 (load 18 to 33). Run 4 (load 19.5), round 1, median/p95 ms: keystroke
  1.21/1.24, colour edit 1.07/1.15, re-theme + render + compose 0.89/0.99, real + value probe 2.46/2.76,
  real + both probes 4.05/4.42 (3.64/3.78 on Dark+ GUI), ten scenes 36.49/38.20. Ratios to the keystroke frame
  match the interpreted ones of E3 for the step rows; the all-scenes job is about 30 keystroke frames. Run 1
  (load 41 to 43) failed every p95 budget (section 10). The resolve, decode, pair rule and re-score timed are
  the experiment's own.
- **P3: depth checks can attribute elements by position at 256 and 16 colours. Confirmed in the terminal;
  refuted for the GUI frame** (interpreted). Every scene, preset and front end of P1 rendered with the real spec
  at 256 and 16 colours and compared with truecolour:
  - terminal: same shape everywhere; every slot-attributed element equals `Ansi.quantize` of its slot's value,
    at 256 colours with no exception, at 16 colours except the border swap (82 cells on the P1 scenes, 16 on
    the goals scene, 27 on the other four; Dark 2026 and Dark Modern);
  - GUI: positions line up and slot-attributed elements match except the same swap (Dark 2026 at 16: 208,457
    of 208,463), but Light 2026 and Light+ change shape in the palette and key-reference scenes (47 and 216
    key-cap ops change alpha and colour, `PxPick.lean:135-137`), the `| .rgb` blends change source, and
    constants and the terminal panel's colours are never reduced. This is why depth is a terminal check in
    every front end (section 6.4).

### 14.3 What is still untested

- The product's own `Screen.resolve`, lean decode, owner decode, pair rule and re-score: P2 timed the
  experiment's versions. Its pair rule paired text and icon ops with a rect op only, without the fallback to the
  cell beneath. The owner job's figure is a difference of two measured rows, not a measurement of its own.
- The all-scene re-score from provenance (`Pair.ratio` over every scene's pairs on a colour edit): designed, not
  timed or built.
- The reach (section 5.5): its cost and its equality with the inclusion test's `changed(k)` on composed
  frames; the experiment computed `changed(k)` only as a test oracle.
- The jobs as plain data: rebuilding scenes in the runner, the shape-digest merge of the owner column, and that
  a job answer wakes the GUI loop for a frame.
- The `guiCells` front end: no frame was probed under `IDEIL_PX_CHROME=off`.
- The side-test rule of section 5.1 on a theme whose `editor.bg` or `tabActiveBg` is palette-relative and
  light: no preset has one; argued from the code.
- The provenance rewrite of `View/Editor.lean:256`: written from the code and from P1's counts, not built.
- Channels that own nothing in the scenes were not nudged; explicit `.rgb` channels were sampled 5 per preset.
- Sites no scene reached: `PxIcons.sliderUnblend` (no scroll slider at `nowMs` 0), the `PxSide` validation
  colours, the unfocused-window shell of `PxFrame`, `IdeilGui/Loop.lean:455`.
- The ten planned scenes as such: both experiments used `R6B5aHit` scenes and their own; TH13's scenes, region
  tables and the peek scene were not built.
- Anything on FE9's layout: every size, minimum and pointing result here is on the layout before FE9.
- Composition into the designer (FE9b's embeds, FE11's `translate`): no composed designer frame was probed.
- The hover-mix aliasing rule of section 5.1: arithmetic on `PxTabs.lean:158-160`, not observed in a frame.
- The terminal at depth was modelled by `Ansi.quantize` on `Screen` cells; `Ansi.frame` and a real terminal
  were not run.
- No quiet machine was available; the lowest load measured is 18.
- Main has moved past `56e9ebcc` (`8d51e991`, `e048fb13`); nothing was re-run there. The change touching the
  drawing is in `View/Editor.lean`: a marker for bidirectional and invisible characters in the warning colour
  (a cell and, in the GUI, a box decoration, `:265-271`), not probed; the `:256` branch is at `:258`.

## 15 Risks

- **New colour branches.** No `== .default` branch changed geometry in 36 scenes × 8 presets, but code that
  lands later can: a branch that changes geometry, matches `| .rgb` or tests a side breaks the shape, owner or
  side tests. TH12's painter rule and the known-site and side-test tables keep this visible; the tests fail
  rather than mislead.
- **The Feel chain is long.** The designer needs FE9b (TH5), FE12 (TH6, TH7) and FE11 (TH15); until TH15 the GUI
  shows the terminal rendition in main, which must not be released.
- **FE9's layout moves the numbers.** The reference size, both grids and the minimums are re-measured by TH13 on
  FE9's layout; the designer's layout constants may need to change if the preview shrinks.
- **Contention.** Compiled costs fit with room at load ≤ 33 and fail at load above 40 (section 10). The
  product's decode and pair rule may be heavier than the experiment's; the owner probe is already in a job, and if
  the value probe misses 10 ms it moves there too, the preview then naming nothing until the job returns.
- **Owner and reach differ.** A click selects the first slot consulted; an edit of a fallback slot reaches more.
  The card's "follows" text, its "via" rows, `g` and the reach outlines show this; a user may still expect a
  click on an identifier to select `editor.text` (question 5).
- **Colour-blindness view** has no matrices until question 4 is answered; TH7 ships the view switched off
  until then.
- **Maths in the host window** turns to TeX source on every live re-theme until new bitmaps arrive
  (question 3).
- **The background jobs** depend on the GUI waking for a job result as it does for search results; read from
  code, not run.
- **Hot files.** FE9b in the `PxFrame.lean` chain; TH5 on `App/Jobs.lean` beside the EN/TR/BP chain and on
  `ThemeEditor.lean` beside FE13; digest row 25 regenerated by TH5, TH6 and TH15.
- **Terminal contrast** is not measurable for terminal-palette presets unless question 2 adds the terminal
  query, and the query depends on the terminal answering.
- **Narrow windows** hide regions of the preview by the app's own rules (question 1).
- **Blends, alpha, constants, `| .rgb` formula sites and program colours** are labelled, not attributed.
- **Depth in the GUI** shows the terminal rendition, not the GUI window; the GUI itself never draws at reduced
  depth.
- **Test churn.** About twenty existing theme tests pin today's sample; TH5 and TH6 rewrite them.
- **Terminal hover** depends on the terminal sending motion reports.

## 16 Objections considered

| Objection | Severity | Answer |
|---|---|---|
| Rendering the preview in `ThemeEditor.draw`, `RunTheme` or `prepareFrame` is an import cycle | blocker | `kick` lives above `PxFrame` and runs at the end of `update`; cached types import no `State` (sections 2, 4.3) |
| Scene ids and sizes declared next to `Scene` pull `State` into `ColorPicker` | major | `Scene/Id.lean` holds them and imports no `State`; import-closure guards in TH13, TH14 and TH5 (section 4) |
| A job cannot carry `State` or `Screen` (`AppJob` derives `Repr`, `BEq`) | major | jobs carry plain data and rebuild the scenes; answers are `AppMsg`s with an owner column or pairs (section 4.3) |
| A colour edit cannot re-score other scenes' pairs without their frames | major | `Pair.ratio` resolves from provenance under the current spec (section 4.2) |
| A synthetic layout leaves title, status and overlay painters at host positions | blocker | the scene is composed in its own layout and its ops are moved (section 7.1) |
| Shape or skeleton gates do not prove colour branches (`View/Editor.lean:256`, `edgeFg`) | major | per-element substitution is the gate; `:256` is rewritten to recolour by provenance, keeping every preset's frames (section 5.2) |
| Dense codes alias blends | major | spaced lattice, an allocator rule against hover-mix aliases, substitution (section 5.1) |
| Resolving the terminal frame replaces the user's terminal colours | major | only the GUI resolves; the terminal keeps palette-relative cells (sections 4.3, 9) |
| Live resize skips the reducer, so a size-keyed cache goes stale | major | `kick` runs in `liveResize` (TH15): real render during the drag, probes after it |
| A cells-only GUI stage measures terminal pairs | major | the GUI measures the composed GUI scene from TH14 on; the cell rendition is display-only and not released |
| The full oracle matrix is too slow for the quick gate | major | quick: two presets per test; the full matrix in `accept.sh` (section 8.2) |
| TH5 collides with FE13 on the wheel arm | major | one at a time, written into §4.2 (section 12) |
| About twenty tests pin today's sample | major | listed under TH5 and TH6 and rewritten with their intent kept |
| Hover feedback outside `PxChrome.ops` draws no frame | major | probe line and outlines come from `PxThemeSample.ops` (section 5.4) |
| `Screen.resolve` in `Ideil/UI` cannot import `IdeilGui/Palette.lean` | major | the palette code moves to `Ideil/UI/ThemePalette.lean`; the old module re-exports it |
| The embed hook cannot carry a `Screen` inside `PxLayout` | minor | `embeds` is a parameter of `PxFrame.screen` (FE9b) |
| Script targets chosen by the decode make the end-to-end check circular | minor | targets from the scene's region table; expected slots from the oracle fixture |
| `ChromeOp.shift` with `Nat` cannot express negative offsets | minor | `translate` takes `Int` and drops ops outside the clip; no pan |
| An FFI op counter needs hot-file edits | minor | pure cap test against Lean constants; the caps need no raise (E2) |
| Reverse video as a terminal outline inverts the colours being judged | minor | underline |
| Digest row 25 is rewritten by FE12 and by TH packages | minor | regenerate-at-merge rule (section 12) |

## 17 Questions for the owner

1. **A window too narrow for the whole sample.** With the side bar shown, a window below about 1,320 points
   wide (on today's layout) leaves the preview under the 780 points the workbench needs, and the app's own rule
   hides the explorer in the preview. Recommended: show the app as it would look at that size, say so in the
   probe line, and let `v` give the preview the full width. Alternatives: lay the scene out at the reference
   size and pan it inside a smaller box; or hide the host's side bar while the designer is open.
2. **Terminal colours.** In the terminal, presets built on the terminal's own palette (dark16, the terminal
   presets) draw almost everything in colours IDEiL does not know, so their contrast cannot be measured.
   Recommended: ask the terminal for its colours at start-up (most modern terminals answer) and measure against
   them, falling back to "not measurable" (TH16). Alternatives: report those pairs as not measurable only; or
   let the user enter the terminal's 18 colours by hand. VS Code's integrated terminal draws with its theme's
   own `terminal.ansi*` colours, so the question does not arise there.
3. **Maths in the window while a theme is edited.** The designer re-themes the real window live, and a
   formula's bitmap is cached under a key that contains its ink colour (`Ideil/UI/MathImg.lean:80-84`), so on
   every colour edit (each step of a slider drag) the window's formulas show their TeX source until new bitmaps
   arrive. Seen in probe frames (404 cells on Dark 2026 GUI), read from the code for the live window, not
   observed in the app. Recommended: keep drawing a formula's previous bitmap until the bitmap for the new
   colour arrives, a change in the maths cache lookup made in the TX chain (TX4 owns `MathImg.lean`).
   Alternatives: re-render formulas only when a drag ends; or accept the flicker.
4. **Where the colour-blindness matrices come from.** The decided Check page simulates colour blindness, but TH1
   left the matrices out because the published Machado, Oliveira and Fernandes values come without stated
   terms. Recommended: derive the matrices from first principles by the published Viénot, Brettel and Mollon
   method, with every numeric input's source and terms recorded (TH17, size S). Alternatives: the owner clears
   the Machado matrices' terms and they are added as data; or ship the Check page without the view this round.
   VS Code has no colour-blindness view of its own.
5. **What a click on the preview selects.** The record selects the owner, the first slot the drawing code
   consulted (an identifier on Dark 2026 selects `token.ident`, which follows `editor.text`), so the edit
   changes exactly what was clicked; `g` then selects the slot it follows. Recommended: that. Alternative:
   select the drawn value (`editor.text`), whose edit also changes every other slot that follows it, with `g`
   going the other way. VS Code's "Inspect Editor Tokens and Scopes" shows the token's scope chain and the rule
   that colours it, without a click-to-edit.

## Not verified

- Every cost figure: compiled ones (section 10) were taken at load 18 to 33 with no quiet machine, on the
  experiment's own resolve, decode, pair rule and re-score, which the product does not have yet; the owner
  job's figure is a difference of two rows; the reach, the all-scene re-score from provenance, the frame with
  nothing changed and live resize were not timed.
- The product code of FE9b and TH5 to TH17: none of it exists; every claim about it is a design, checked only
  where the experiments built a stand-in.
- The import placements of section 4 (`Scene/Id.lean`, `Paint/Types.lean`, `ThemePreview/Cache.lean`, the job
  constructors in `State/Cmd.lean` and `AppMsg.lean`, the opaque scene handle): reasoned from the `import` lines
  at `56e9ebcc` and `e048fb13`, not built.
- That every type a job or answer carries derives `Repr` and `BEq` (`ThemeSpec`, `Ansi.Caps` and `UiMetrics` do;
  `PxGeom` does; TH2's `FrontEnd` does; `Pair` and `Color` inside `Source.fixed` were not checked by building).
- The reach: that `Paint.nudge` with a code of the same sides changes exactly what a user's edit of that slot
  changes, beyond the inclusion check of P1 (which looked at owned elements only).
- The side-test rule on a light palette-relative `editor.bg` or `tabActiveBg`; no preset has one.
- The provenance rewrite of `View/Editor.lean:256` keeping every preset's frames byte-identical: argued from the
  code and P1's counts; not built.
- Channels that own nothing in the scenes; sites no scene reached (section 14.3).
- The `guiCells` front end, and every figure on FE9's layout.
- The ten planned scenes as such, their region tables and the peek scene; the designer's composed frames
  (FE9b's embeds, FE11's `translate`).
- FE9's final shape: read in its worktree at `5e9989c9`, still running. TH2's interface: read at main `2ed307db` and
  in its worktree before the merge; not built against.
- The terminal at depth through `Ansi.frame` and a real terminal; only `Ansi.quantize` on cells was checked.
- Whether a GUI user accepts the terminal rendition as the depth view; this is a design choice, not a measured
  fact.
- Anything at main `8d51e991` or later, including the invisible-character marker in `View/Editor.lean`.
- The designer's header, tray and hint heights used for the preview size are taken from the mock-up, not from a
  layout the code produces.
- The terminal reference size 96 × 28, the wide and narrow terminal thresholds and the `v` swap were not laid
  out.
- That `pt` survives inside `themeEditorMouse`: shown by event equality and identical reducer results, not by a
  trace inside the function.
- That the terminals IDEiL supports answer OSC 4, 10 and 11 queries or send motion reports.
- That the keys `s`, `S`, `b`, `c`, `q`, `P` and `g` are free in the designer's key map.
- That a source with clear terms exists for every numeric input TH17 needs; not checked.
- What VS Code shows in "Inspect Editor Tokens and Scopes", cited from memory of the product, not re-read.
- The 41 not-drawn slots: taken from the "Not drawn yet" markers and TH2's table, not checked against every
  painter.
- The maths behaviour of question 3 in the running app.
- The mock-up was read as markup, not viewed in a browser.
