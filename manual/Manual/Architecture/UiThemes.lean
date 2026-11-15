/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import IdeilGui.Loop
import IdeilGui.Backend
import Ideil.UI.App
import Ideil.UI.Scene
import Ideil.UI.Paint.Pairs
import Ideil.UI.Draw.Frame

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Themes" =>
%%%
tag := "arch-ui-themes"
htmlSplit := .never
%%%

Every colour IDEiL draws comes from one value in the state, the theme. A theme is data: a style for
each of 190 named *slots*, which can be written to a text file, edited in a tab, generated from VS
Code's own themes, and turned into the record the views draw with. This chapter describes the
three layers — the record, the slots and specs, the generated VS Code tables — and the theme editor;
the User Guide's {ref "themes"}[Themes] chapter describes them from the user's side.

# The Theme Record
%%%
tag := "arch-ui-themes-record"
%%%

{name}`Ideil.UI.Theme` is what the views and painters read: a {name}`Ideil.Term.Style` per role
(the editor text, the selection, the current line, the gutter, each token kind, each semantic kind,
the diagnostics by severity, the tab bar, the status bar, the panel, the pop-ups, the find matches,
the chrome's backgrounds and borders, …) and a few functions (the style of a token, of a
diagnostic, of a message). The state holds one theme for every tab and pane
({name Ideil.UI.State.theme}`State.theme`), and switching themes replaces it and asks both shells to repaint everything.

The terminal's default, {name Ideil.UI.Theme.dark}`Theme.dark`, keeps the terminal's own colours for the editor's text and
background, so IDEiL looks at home in any terminal, and uses the sixteen ANSI colours for the
diagnostics, which the terminal tests read back as colour names. Colours are written in 24-bit RGB
where they come from VS Code, and the terminal layer quantises them to what the terminal can show
({ref "arch-term-ansi"}[Terminal Output]).

# Slots and Specs
%%%
tag := "arch-ui-themes-slots"
%%%

{name}`Ideil.UI.ThemeSlot` is the list of named colour roles, grouped as the theme editor lists
them: the editor, tokens, semantic tokens, the chrome, the infoview, the panel, diagnostics, git
and the terminal panel's sixteen ANSI colours. A {name}`Ideil.UI.ThemeSpec` gives every slot a
style, a name and the GUI's corner radius; {name}`Ideil.UI.Theme.ofSpec` builds the record from a
spec for the terminal's capabilities, quantising colours for 16- and 256-colour terminals. Slots
that only carry a colour use one component (the background of the `*Bg` slots, the foreground of
the line colours), and the constructor order is the editor's order, so a slot added later is
appended to its group without renumbering a file.

Each slot also carries the theme designer's metadata, {name}`Ideil.UI.ThemeSlot.info`, read off
the painters rather than the docstrings: the designer's tab ({name}`Ideil.UI.ThemeSlot.Tab`; Palette
and Check hold no slot, every slot is on one of Editor, Syntax, Workbench, Widgets, Status and Git,
Info and Panel or Terminal, by what it paints) and the subheading inside it; whether the colours
paint text, a mark (a line, a border, an icon, a caret) or a surface
({name}`Ideil.UI.ThemeSlot.Paints`), which sets the contrast target; the surfaces a foreground is
drawn on, the usual one first; and the front ends that draw it
({name}`Ideil.UI.ThemeSlot.FrontEnd`: the GUI with its pixel chrome, the GUI in cells, the
terminal). A slot counts as drawn in a front end when one of its painters reads it, also as the
fallback of another slot a theme leaves `default`; 17 slots are drawn nowhere yet
({ref "arch-ui-themes-drawn"}[Slots Waiting for a Feature]). Slots are
indexed by their position in {name}`Ideil.UI.ThemeSlot.all`; the metadata adds no index.

A spec has a text format ({name}`Ideil.UI.ThemeSpec.toLines`, {name}`Ideil.UI.ThemeSpec.ofLines`):
one `key = value` per line, a style being colours and flags — `#rrggbb`, `idx:N`, `std:N`,
`bright:N` or `default`, a bare colour being the foreground, `fg:` and `bg:` for either, and the
flags `bold italic underline reverse`. Unknown keys and words are ignored and missing slots keep
the base spec's style, so a theme file written by an older IDEiL, or by hand with three lines,
still reads. For every complete spec the format round-trips.

```lean (name := uiThemeTextEx)
open Ideil.UI in
#eval do
  let sp := ThemeSpec.ofLines #["name = Mine",
    "token.keyword = #FF0000 bold", "bogus = 1",
    "editor.selection = fg:default bg:#264F78"]
  for (l : String) in sp.toLines do
    if l.startsWith "token.k" || l.startsWith "name" then
      IO.println l
  IO.println (ThemeSpec.ofLines sp.toLines == sp)
```

```leanOutput uiThemeTextEx
name = Mine
token.keyword = #FF0000 bold
true
```

The presets are specs: Dark+ (the terminal's default, *projected* from {name Ideil.UI.Theme.dark}`Theme.dark`, so that
building the record from the preset gives the hand-written record back field for field), its GUI
variant, a 16-colour theme, Light+, and three built from VS Code's tables — Dark 2026 (the GUI's
default), Dark Modern and Light 2026 — plus a terminal variant of Dark 2026 that keeps the
terminal's own editor colours, and IDEiL's own IDEiL Dark and IDEiL Light, derived from a recipe
({ref "arch-ui-themes-recipes"}[Rules and Recipes]). Which preset a shell starts with depends on
what it can show ({name}`Ideil.UI.State.darkPreset`): Dark 2026 in the GUI and on a truecolour
terminal, Dark+ on 256 colours, the 16-colour theme on 16. A `theme.conf` file, or {env}`IDEIL_THEME`,
names another.

# Rules and Recipes
%%%
tag := "arch-ui-themes-recipes"
%%%

A {name}`Ideil.UI.ThemeRecipe` is a theme as a design rather than a list: twelve seed colours
({name}`Ideil.UI.ThemeRules.Seed`: the background, one per mode, and eleven hues picked in the
recipe's native mode), three controls (contrast, tint, spread), overrides per mode, pinned slots and
links. {name}`Ideil.UI.ThemeRules.rule` gives every slot a written rule for its foreground and its
background ({name}`Ideil.UI.ThemeRules.Rule`): a step of the neutral ladder, each a WCAG contrast
ratio from the editor background; a neutral text tier solved on every surface the slot is drawn
on; a seed in a tier, kept exactly as picked where it meets its target in its native mode and
otherwise moved in lightness only, keeping its own contrast; a solid fill that carries white
text; a seed's tint at a ladder step; a link to another slot; the default colour. A tier
({name}`Ideil.UI.ThemeRules.Tier`) has a design ratio and a minimum, the minimum being WCAG 2's 4.5
for text and 3 for marks (7 and 4.5 under the high contrast control).

{name}`Ideil.UI.ThemeRecipe.derive` evaluates the table into a full spec in either mode,
backgrounds first, then foregrounds along the links; an override replaces a slot's whole style. Text
on a tinted surface is solved against the tint's ladder step (a neutral slightly harder than any
tint of that step), so changing a seed changes exactly the slots it feeds
({name}`Ideil.UI.ThemeRules.feeds`) and leaves the text around them alone.
{name}`Ideil.UI.ThemeRecipe.fit` goes the other way: the seeds from their anchor slots, the controls
from a grid search, then the fewest overrides (and links to equal slots) so that deriving
reproduces the spec exactly; for a recipe in normal form, fitting its derived spec gives the recipe
back. IDEiL Dark and IDEiL Light are the default recipe in its two modes; the VS Code presets stay
exact and become recipes only through Fit.

```lean (name := uiThemeRecipeEx)
open Ideil.UI in
#eval do
  let r := ThemeRecipe.ideil
  for m in [ThemeRules.ThemeMode.dark, .light] do
    let sp := r.derive m
    let st := sp.get .tokKeyword
    IO.println s!"{sp.name}: {ThemeSpec.styleStr st}"
  let back := (ThemeRecipe.ofLines r.toLines).1
  IO.println (back == some r)
```

```leanOutput uiThemeRecipeEx
IDEiL Dark: #FF7B72
IDEiL Light: #89000E
true
```

The edits the designer offers are functions on recipes: {name}`Ideil.UI.ThemeRecipe.setOverride`,
{name}`Ideil.UI.ThemeRecipe.reset`, {name}`Ideil.UI.ThemeRecipe.pin` (the present value in both
modes becomes an override that Fix never moves), {name}`Ideil.UI.ThemeRecipe.link?` (refused when it
would make a cycle), {name}`Ideil.UI.ThemeRecipe.fixOn` (the one-click Fix of one measured pair:
the ink's lightness only, the lightness nearest the surface that meets the target on its own
side, else on the other side; a {name}`Ideil.UI.ThemeRecipe.FixResult` says what it did or why it
could not),
{name}`Ideil.UI.ThemeRecipe.fixJointOn` (Fix all: every measured pair of one ink fixed together: the
nearest lightness that meets all its surfaces, whichever side of each),
{name}`Ideil.UI.ThemeRecipe.fixJointIn` (the same for the declared pairs' own colours),
{name}`Ideil.UI.ThemeRecipe.pair` (the other mode's overrides re-solved from this mode's) and
{name}`Ideil.UI.ThemeRecipe.pairUp` (the other mode generated: `pair`, then, in lightness only and
never on a pin, every foreground of a declared pair that meets its target in the shown mode moved
until all its such pairs meet theirs in the other mode too, `fixJointIn`; the recipe becomes a pair,
`paired`). A seed other than the background belongs to both modes; a background, and an override,
to one; the hues keep in the mode they were not picked in the contrast they have on the background
of their own mode, so that background reaches both.
The recipe is kept in `theme.conf` as `#@` lines after the slot lines
({name}`Ideil.UI.ThemeRecipe.toLines`, {name}`Ideil.UI.ThemeRecipe.ofLines`); a reader that does not
know them skips them as comments. {name}`Ideil.Project.ThemeFile.toText` writes the slot lines in
full, as without a recipe, then the recipe's lines; {name}`Ideil.Project.ThemeFile.ofText` reads
both into {name}`Ideil.Project.ThemeFile.Contents`. The slot lines stay authoritative: a slot line
that disagrees with what the recipe derives becomes an override and its slot is listed as edited
outside ({name}`Ideil.Project.ThemeFile.reconcile`), unless the file's last `#@` line, the digest
line `#@ digest = <slots> <recipe>` ({name}`Ideil.Project.ThemeFile.digestLine`: a 64-bit FNV-1a
digest of the slot colours and one of the recipe lines as Save wrote them), shows that only the
recipe lines were edited by hand: then the recipe wins, the theme is derived from it and nothing
becomes an override ({name Ideil.Project.ThemeFile.Contents.recipeEdited}`Contents.recipeEdited`); when both sides changed the slot lines win and the
launch message says both were edited ({name Ideil.Project.ThemeFile.Contents.bothEdited}`Contents.bothEdited`). A file without the line, or with one
that is not understood, loads as if a slot line had been edited. A `#@` line that is too long, holds
a control,
direction-changing or invisible character ({name}`Ideil.Project.ThemeFile.hostileChar`), comes past
the line cap or is not understood is rejected by its number, and the rest of the file still loads;
without the `#@ recipe 1` line a file has no recipe and its `#@` lines are plain comments.
What is saved: the designer's Save ({name}`Ideil.Project.ThemeFile.saveHome` with the designer's
recipe) writes the slot lines and the whole recipe (seeds of both modes, controls, the overrides of
both modes, pins, links, both names, the radius) and the digest line; *Preferences: Save Theme*
outside the designer writes the same: the designer's recipe when a designer tab holds one
({name Ideil.UI.State.designerRecipe?}`State.designerRecipe?`), else the recipe the designer would open with and save
({name}`Ideil.Project.ThemeFile.saveRecipeFor`, through {name}`Ideil.Project.ThemeFile.save`: the
file's own recipe when its slot lines are the theme's, else a fit, off the main thread). Start-up
reads the theme file once, through the bounded reader ({name}`Ideil.Project.ThemeFile.atLaunch`:
the start theme, the Custom entry, whether the pair follows the appearance,
{name}`Ideil.Project.ThemeFile.followOfText`, and the launch message); the recipe is read when the
designer opens.
Two `#@` lines are new with the pair: `#@ pair = on` (both modes designed) and `#@ follow = on`
(the pair follows the macOS appearance); a recipe of one mode writes neither, so its file is
byte for byte as before. When the theme in use is the file's pair in the mode it was not saved in,
the designer takes the file's recipe in that mode ({name}`Ideil.Project.ThemeFile.designerRecipe`),
and a file whose pair follows starts following at launch (from `atLaunch`; the file is derived
only when its lines say so).
{name}`Ideil.UI.ThemeRules.failuresOnTab` counts the declared pairs below their target per designer
page.

# Generated from VS Code
%%%
tag := "arch-ui-themes-vscode"
%%%

The colours of the VS Code presets are not typed in. {file}`scripts/gen-theme-vscode.py` reads a vendored
snapshot of VS Code's built-in themes, its colour registry (the defaults of keys a theme does not
set) and the Lean 4 extension's grammar, and writes {api}`Ideil.UI.ThemeVsCode`: per preset, one
{name}`Ideil.UI.ThemeVsCode.Row` per slot with the VS Code key behind it (or a TextMate scope for a
token colour), the value as VS Code writes it, where it came from, and the value IDEiL uses. VS Code
colours may have an alpha channel and a terminal cell cannot blend, so each alpha colour is
*pre-blended* onto the slot's base colour:

```lean (name := uiThemeVsEx)
open Ideil.UI in
#eval do
  for (r : ThemeVsCode.Row) in ThemeVsCode.dark2026Rows do
    if r.slot == ThemeSlot.selection then
      IO.println s!"{r.slot.key}: {r.bgKey} = {r.bg}"
      IO.println s!"  blended onto {r.base}: {r.bgOut}"
```

```leanOutput uiThemeVsEx
editor.selection: editor.selectionBackground = #276782DD
  blended onto #121314: #245C73
```

The QA suite's `theme-sync` stage regenerates the file from the snapshot and fails on any
difference, so the tables cannot be edited by hand and drift from their source; the colour table
of {file}`docs/THEMES.md` is generated from the same rows.

# VS Code Theme Files
%%%
tag := "arch-ui-themes-vscode-files"
%%%

The generator's slot map is emitted with the tables ({name}`Ideil.UI.ThemeVsCode.keyMap`: each
slot's foreground and background keys, its own font flags, the key of the surface it is drawn on
and, for a token slot, generic scope stacks to fall back on), and the same map reads and writes VS
Code colour theme files at run time. {api}`Ideil.Project.ThemeImport` is in the Project layer
because it parses JSON with Lean's parser, which the UI core may not import. Its import is one pure
function of the file's text and the texts of the files it includes
({name}`Ideil.Project.ThemeImport.ofTexts`); {name}`Ideil.Project.ThemeImport.load` reads those
files first, with the limits that keep an untrusted file harmless (a size cap read no further than
the cap, `include` only to `.json` files below the theme's own folder, no `..`, no absolute path, no
link followed, at most four files deep, no cycle), and the text reader takes out comments and
trailing commas, refuses nesting deeper than 64 levels and reads a long number, or one with an
exponent, as 0 before the JSON parser sees it. A colour with alpha is blended with
{name Ideil.UI.ThemeVsCode.blend}`ThemeVsCode.blend` over the slot's surface, as the presets are; a token slot takes the best
`tokenColors` rule for its scope stack under VS Code's TextMate ordering, then its fallbacks; a key
the file leaves unset leaves the slot `.default`. The restricted-mode banner's keys
(`banner.background`, `banner.foreground`, `banner.iconForeground`) map to the slots `banner` and
`bannerIcon`, which VS Code's presets leave default (IDEiL's two themes link them to the list
selection): {name}`Ideil.UI.Banner.colors` then follows the list's active selection, as VS Code's
registry defaults do, and in every case keeps the notice readable (4.5:1, white or black
otherwise); {name}`Ideil.UI.Banner.iconColor` and {name}`Ideil.UI.Banner.style` give the shield's
colour (3:1) and the terminal UI's style. The counts it reports are
{name}`Ideil.UI.ThemeImportReport`.

The import runs as a job ({name Ideil.UI.AppJob.importTheme}`AppJob.importTheme`); its answer starts the theme designer's preview
({api}`Ideil.UI.ThemeEditor.Import`): the imported spec becomes the theme in use and
{name Ideil.UI.ThemeEditorState.importing?}`ThemeEditorState.importing?` remembers the theme it replaced. Meanwhile {name Ideil.UI.ThemePreview.kick}`ThemePreview.kick` issues
no recipe job and keeps the designer's recipe, so Cancel (or closing the tab, or a theme set from
elsewhere) is a `setTheme` of the remembered spec and nothing else; Accept drops the recipe, so the
next step's recipe job fits the imported theme off the main thread, as for any theme set from
outside the designer.

{name}`Ideil.Project.ThemeImport.exportText` writes `colors` from the first slot in the map's order
that sets each plain key, one `tokenColors` rule per scope stack, and an `ideil` section with the
exact style of every slot the VS Code part cannot carry (the slots whose import of that part
differs). Dark 2026 needs no such section; Dark+ needs one for its reverse-video bars. Importing an
export gives back the theme slot for slot, and a second export the same bytes, for every preset.

# The Theme Editor
%%%
tag := "arch-ui-themes-editor"
%%%

*Preferences: Color Theme Editor* opens the theme designer, "preview first": a read-only tab whose
buffer holds one line per slot (the caret's line and `Ln N` are the selected slot), drawn in cells
in every front end ({api}`Ideil.UI.ThemeEditor`). Its regions ({name}`Ideil.UI.ThemeEditor.regions`)
are two header rows (the toolbar; the filter field and the page pills with their `●` and `✗`
counts), a 39-cell list column with the current page's rows and the selection's card under its
row, the preview beside it with a probe line under it, a tray of seeds and the ladder, and a hint
row. When the preview would be smaller than 60 × 16 cells (640 points in the GUI) the list fills
the body and `v` swaps it for the preview.

The toolbar keeps one row at every width ({api}`Ideil.UI.ThemeEditor.Header`): it takes the steps
of {name}`Ideil.UI.ThemeEditor.squeezes` in a fixed order until it fits, each shortening an item or
dropping the least important one, and never cuts a word: the seeds and overrides counts go; the
terminal note shortens; Undo, Redo, Cancel and Follow macOS go (their keys stay); the Contrast
control goes (`C` stays); the word Mode goes; the note shortens again; `● edited` becomes `●`; the
theme's name loses whole words from its end (a parenthesised group as one), with `…`; then the
note and the name go. In the GUI each part is measured in the UI font and given at least that many
cells, so no text is ellipsised or runs into the next. An imported theme's line loses whole items
of its summary from the end, then the file, then the name.

The filter (`/`, the field at the start of the pills row; {name Ideil.UI.ThemeEditorState.filter}`ThemeEditorState.filter`) keeps, on every
page, the rows whose slot key, heading, group or VS Code key, whose seed's name or group, or on the
Check page whose failure's ink, surface or place contains the typed text
({name}`Ideil.UI.ThemeEditor.pageRows`); the pills count what it keeps, while the toolbar's total
stays the theme's. While it takes typing, text goes to it; Enter or an arrow ends the typing and
Esc or the field's `×` clears it. The Contrast control (`C`, {name}`Ideil.UI.State.stepContrast`)
is the recipe's level: the rules solve for its targets and the counts, the Check page, `f`, `a` and
the card judge against them; Fit keeps it ({name Ideil.UI.ThemeRecipe.fit}`ThemeRecipe.fit`'s `keepContrast`).

The preview is never drawn by the designer. {name}`Ideil.UI.ThemePreview.kick` runs at the end of
the reducer's step (it does nothing unless the designer is the active tab): it builds the visible
sample scene once per scene and size ({ref "arch-ui-themes-scenes"}[Sample Scenes]), re-themes it
with the edited theme, draws it with the app's own `render`, decodes it with the value probe
({ref "arch-ui-themes-provenance"}[Paint Provenance]) and stores frame and map in the designer's
cache ({name}`Ideil.UI.ThemePreview.Cache`, plain data that names no `State`; the built scene is
reached through closures, {name}`Ideil.UI.ThemePreview.Port`). Drawing copies the cached cells,
palette-relative colours kept, and underlines the selection's reach: the elements that change when
it alone is nudged, which are those of the selection's channels and of the values that follow them
through links ({name}`Ideil.UI.ThemePreview.reachChannels`, from
{name}`Ideil.UI.ThemeRecipe.readsCh` and {name}`Ideil.UI.ThemeRecipe.followers`; the reach's key
records them, {name Ideil.UI.ThemePreview.ReachKey.follow}`ReachKey.follow`). Two pure jobs run off the main thread: {name Ideil.UI.AppJob.themeOwner}`AppJob.themeOwner` decodes
the visible
scene's owner column, merged only into a map of the same shape while its owner key is current, and
{name Ideil.UI.AppJob.themeProbe}`AppJob.themeProbe` measures the pairs of every scene at the reference size of the front end in
use, kept while their probe keys are current. A colour edit that changes neither key re-scores every
pair from its provenance without drawing anything.

Three things keep a designer step inside its budget (4 ms for an edit, 10 ms for the probes of a new
value key, at 2560 × 1440 points as at 1440 × 900). The selection's reach is drawn in place when
only the selection changed; when the same step already drew the frame again (another scene, a map
decoded again, a colour edit with a new value key) it is asked of a fourth job,
{name Ideil.UI.AppJob.themeReach}`AppJob.themeReach` ({name}`Ideil.UI.ThemePreview.runReach`), and the outlines stay pending until
the answer comes back ({name}`Ideil.UI.ThemePreview.reachMsg` keeps it only for the selection,
scene and key it was made for). The scenes shown before at the visible size are *parked* with their
port and cache ({name}`Ideil.UI.ThemePreview.park`, at most the ten scenes), so showing one again,
as the Check page does when it moves between failures, draws it under the theme of the moment and
keeps its map while the keys hold. The failing pairs are computed once per step and kept with the
digest of their inputs ({name Ideil.UI.ThemeEditorState.failsMemo}`ThemeEditorState.failsMemo`, {name}`Ideil.UI.ThemeEditor.failuresKey`).
A derive solves each distinct rule and surface once ({name}`Ideil.UI.ThemeRecipe.memoOf`) and
shares the solves out over {name}`Ideil.UI.ThemeRecipe.memoTasks` tasks; the result is the same as
solving them one by one.

In the GUI with pixel chrome the preview is the scene composed by the app's own pipeline: `kick`
lays the scene out at the preview's size in points with the window's cell metrics and UI metrics
({name}`Ideil.UI.ThemePreview.previewSize`), draws it with `render` and {name Ideil.UI.PxFrame.screen}`PxFrame.screen`, decodes
it in scene points, and keeps it resolved with the scene's own palette ({name Ideil.UI.ThemePreview.Cache.shown}`Cache.shown`).
{name}`Ideil.UI.Draw.frame`, the window as one pure function (the GUI shell's `screenOf`, in its
loop and in a live resize), embeds it through {name Ideil.UI.PxFrame.screen}`PxFrame.screen`'s `embeds`
({name}`Ideil.UI.Draw.designerEmbed`: the preview rectangle in points and the host cell rectangle
from the preview's first cell, so the two corners agree); the scene's ops are moved with
{name Ideil.Term.ChromeOp.translate}`ChromeOp.translate`, its cells written with {name Ideil.UI.PxFrame.blitCells}`PxFrame.blitCells`, the designer's cells under it
left empty. Resolving with the scene's palette keeps the backend's one palette per frame: a scene
in other colours than the window is drawn in its own while every host pixel keeps the window's. A
live resize runs `kick`'s live step: the scene is composed again at the new size, and its probes,
reach and jobs wait for the reducer's next step. Pointing subtracts the preview's origin from the
event's point and asks {name Ideil.UI.Paint.SlotMap.at?}`SlotMap.at?`. A designer frame stays far below the GUI's stores (the op
store and its text pool start at {name}`Ideil.UI.Draw.opStore` ops and
{name}`Ideil.UI.Draw.textPool` bytes and grow to {name}`Ideil.UI.PxFrame.opMax` and
{name}`Ideil.UI.PxFrame.poolMax`; the tiles are {name}`Ideil.UI.Draw.tileStore`): a test keeps
every scene's below 3,000 ops, 48 KiB of text and 48 tiles. In the terminal and the GUI drawn in
cells the preview is the scene's cells, copied with their palette-relative colours.

A click on the preview selects the slot that controls the element (its owner; before the owner job
answers, the slot whose value is drawn); `g` selects the value it follows. Edits change the theme's
recipe ({ref "arch-ui-themes-recipes"}[Recipes]) and re-derive only the slots they can reach
({name}`Ideil.UI.ThemeEditor.rederive`).
Two more jobs keep the slow designer keys off the main thread, and every theme job's work runs
inside its task (`IO.lazyPure`), never in the step that starts it. {name Ideil.UI.AppJob.themeWork}`AppJob.themeWork` runs
{name}`Ideil.UI.ThemeRecipe.work`: `pairUp` and a whole derive for the edits
{name}`Ideil.UI.ThemeRecipe.heavy` names (the Mode switch, generating the other mode, Follow macOS,
the contrast level); {name Ideil.UI.ThemeEditorState.work?}`ThemeEditorState.work?` holds the edit being prepared, {name Ideil.UI.State.startWork}`State.startWork`
starts it, `drainPending` applies the keys pressed meanwhile in order after its answer, and
`workMsg` drops a stale answer by `workKey`. {name Ideil.UI.AppJob.themeMap}`AppJob.themeMap`
({name}`Ideil.UI.ThemePreview.runMap`) decodes the value probe off the main thread for a scene not
shown yet or after a value-key change: the preview is drawn at once ({name Ideil.UI.ThemePreview.Cache.mapPending}`Cache.mapPending`), the
answer is taken by `mapDigest` ({name Ideil.UI.ThemeEditorState.mapWant?}`ThemeEditorState.mapWant?`, `mapMsg`), and a press made meanwhile
is kept (`pickWant?`, made by {name Ideil.UI.State.pickPending}`State.pickPending`) and selects when the map arrives.

The recipe comes from a third job, {name Ideil.UI.AppJob.themeRecipe}`AppJob.themeRecipe`, which `kick` issues when the designer
shows a theme without a current recipe: the runner reads the theme file's recipe when the theme in
use is the file's ({name}`Ideil.Project.ThemeFile.designerRecipe`, one derive to reconcile it with
the slot lines), else takes a recipe-native preset's own or fits the theme
({name}`Ideil.UI.ThemeSpec.designRecipe`, about 150 ms). Its answer, {name Ideil.UI.AppMsg.themeRecipe}`AppMsg.themeRecipe`, is kept
only while the theme it was made for is still the one in use ({name}`Ideil.UI.State.recipeMsg`).
Until then the list's source column says `preset`, and an edit is kept as data
({name}`Ideil.UI.ThemeRecipe.Edit`, a picker drag's colours as one) and applied, in order, when the
recipe arrives; so is a Save. Slots whose line was edited outside the designer are named once on
the hint row. No designer key derives the whole theme on the main thread: edits re-derive what they
reach, Fix and undo read the spec the designer holds, and a pin computes its other mode's value for
that slot alone ({name}`Ideil.UI.ThemeRecipe.styleAt`).
Every edit re-themes the whole window live; undo, redo and Cancel keep the theme with its recipe.
The designer raises no toast: its messages go to its hint row.

The Mode switch (`m`, the toolbar's `Dark|Light`, {name}`Ideil.UI.State.showMode`) is an edit:
the recipe shown in the other mode, derived whole and applied live, generated first
(`pairUp`) when the recipe is not a pair yet; `o` generates the other mode again
({name Ideil.UI.ThemeRecipe.Edit.generate}`ThemeRecipe.Edit.generate`). The Pair view (`P`, the tray's control) splits the preview region in
two of the same size ({name}`Ideil.UI.ThemeEditor.pairRects`: the dark mode's on the left), the
shown mode's keeping {name Ideil.UI.ThemeEditor.Regions.preview}`Regions.preview` (pointing, the probe line and the reach) and the other's in
{name Ideil.UI.ThemeEditor.Regions.other}`Regions.other`. `kick`'s {name}`Ideil.UI.ThemePreview.otherStep` draws the same port's scene themed
with the other mode: {name}`Ideil.UI.ThemeEditor.otherSpec` keeps that mode's spec with the
recipe's inputs for it ({name}`Ideil.UI.ThemeEditor.inputsFor`) and derives it again only where
they changed ({name}`Ideil.UI.ThemeEditor.changedIn`, {name}`Ideil.UI.ThemeEditor.rederiveSet`).
In the GUI with pixel chrome it is resolved with the other mode's palette and embedded as a second
frame ({name}`Ideil.UI.Draw.designerEmbeds`), at the first preview's size; elsewhere its cells are
copied into the second region. An embed's tiles are cut to its own points as well as to its host
cell rectangle ({name}`Ideil.UI.PxFrame.embedTiles`): a scene's grid can be wider than the points it
is composed at, and a tile of the left scene would otherwise run over the right one.

Following the macOS appearance is state of the app, not of the designer:
{name}`Ideil.UI.ThemeFollow` (on, and a {name}`Ideil.UI.ThemeChoice` per appearance: a theme, or a
recipe shown in that appearance's mode) and {name Ideil.UI.State.sysLight?}`State.sysLight?`, the appearance last read. The GUI
loop reads the system's appearance while following is on, at most twice a second
({name}`IdeilGui.appearanceEvents`, {name IdeilGui.Backend.systemLight}`Backend.systemLight`, {file}`c/ideil_gui_appear.c`: the global
preferences' `AppleInterfaceStyle`, read only), and a change joins the step's events as
{name Ideil.UI.AppMsg.appearance}`AppMsg.appearance`; {name}`Ideil.UI.State.followSystem` applies the matching theme: on the
designer's tab holding the pair through its Mode switch, else the choice's theme, with any designer
tab that held the pair keeping it in the new mode. The window's appearance (title bar, web views)
follows the theme. As in VS Code, a theme picked by hand while following becomes the
choice for the present appearance ({name}`Ideil.UI.State.applyTheme`); following turned on from the
command takes the pair in use (IDEiL Dark or Light, or a designer's pair) and otherwise keeps the
choices, Dark 2026 and Light 2026 until one is picked. A test script simulates the appearance with
the step `appearance light|dark` ({api}`IdeilGui.Script`), which answers the loop's read; the system's
setting is never touched.

The colour picker ({name}`Ideil.UI.Picker`) holds a colour as hue, saturation and lightness, so that
an RGB edit round-trips exactly and a grey keeps its hue: a hue strip, a saturation and lightness
grid, RGB and hex fields, the style flags and OK, Cancel and Default, by keyboard, mouse and wheel.
It opens in the list column on the selected value (`Enter` on its card). Saving writes the theme
file.

In the GUI the designer is laid out and driven in cells as in the terminal, and the pixel chrome
draws every part over exactly the cells it stands for, so presses, the wheel and the pointing hand
keep the cell rules ({api}`Ideil.UI.PxThemeEd`'s `cellAt?` answers nothing; the canvas layer of the
hit map gives the cell under the point). {api}`Ideil.UI.PxThemeEd` draws the toolbar's buttons, the
page pills with their `●N` and `✗N` counts, the list rows in the UI font, the card as a widget with
its controls, the tray's seed chips and the ladder with its ratios, and the hint row; the counts and
the list's ratios are computed once per frame (`RatioTable`: one pass over the measured pairs
instead of one per row). {api}`Ideil.UI.PxPicker` draws the colour picker and the card's OKLCH
strips (lightness, chroma and hue, each a band of the colours the component reaches with the
others kept; a press on a strip sets the component, `◂ ▸` nudge it, in the mouse arm of
`ThemeEditor/Keys.lean`). {api}`Ideil.UI.PxThemeSample` draws the preview's pixel layer: the probe
line, which follows `s.hoverPt` (being inside {name Ideil.UI.PxChrome.ops}`PxChrome.ops`, a pointer move over the preview
draws a frame), a 1 point frame around the element under the pointer, and 1 point outlines around
every box of the selection's reach, in scene points over the embedded scene. The page pills
measure their row
with the counts ({name Ideil.UI.ThemeEditor.pills.form}`pills.form`: full labels, short ones, or the current page alone between `◂`
and `▸`). The designer's tab has no editor scrollbar: its list scrolls itself, in the GUI by
points as every list of the app ({api}`Ideil.UI.RowScroll`: the first row and the points of it
scrolled out, {name Ideil.UI.ThemeEditorState.wheelSub}`ThemeEditorState.wheelSub`; the rows and the card drawn moved up by them; a press
stands for the drawn row under its point, the row shown in part at the foot included, and the
pointing hand reads the same row from the pointer's point), in the terminal by rows.

The designer's named targets ({name Ideil.UI.PxThemeEd.targets}`PxThemeEd.targets`) are `theme.button:<label>`, `theme.tab:<n>`,
`theme.slot:<key>`, `theme.row:seed:<key>`, `theme.card`, `theme.card.close`,
`theme.card.button:<label>`, `theme.strip:<L|C|h>` (with `.minus`, `.plus`), `theme.seed:<key>`,
`theme.ladder:<step>`, `theme.probe`, `theme.hint`, on the Check page `theme.check:<i>`,
`theme.check.fix:<i>` and `theme.check.button:<depth|fixall|fit>`, the Mode switch's
`theme.mode:dark` and `theme.mode:light`, `theme.follow`, the tray's `theme.pair`, the Pair view's
`theme.preview.other`, and `theme.preview:<region>`, taken from the
visible scene's region table ({name Ideil.UI.Scene.regionsOf}`Scene.regionsOf`, never from the decode; `status bar` is
`theme.preview:status`). The probe key `themeslot` names the selection as the probe line does.

The GUI backend takes its own palette from the theme — the default text and background, the clear
colour, the cursor and the sixteen ANSI colours ({ref "arch-gui-render-palette"}[The Palette]).

# The Check Page
%%%
tag := "arch-ui-themes-check"
%%%

The designer's page 9 is built on the measured pairs ({ref "arch-ui-themes-provenance"}[Paint
Provenance]) by {api}`Ideil.UI.ThemeCheck`, a pure module below the designer's state. A measured
pair is *judged* against its WCAG 2 target ({name Ideil.UI.Paint.Role.target}`Paint.Role.target`; a mark slot's ink in cells, a
border or a guide, is a line at 3:1, {name Ideil.UI.Paint.cellRole}`Paint.cellRole`) unless the theme does not decide it
({name Ideil.UI.ThemeCheck.kindOf}`ThemeCheck.kindOf`): a side the terminal's program chose (its output's colours, and a surface in
an ANSI colour, the background swatches it writes), ink drawn in its own surface's colour, a colour
the drawing code computes, a fixed colour outside the theme, or the terminal's own colours, which
IDEiL knows only when the terminal answered its start-up query ({name Ideil.UI.ThemeCheck.termColours?}`ThemeCheck.termColours?` holds the
answer, and `Pair.ratio` and {name Ideil.UI.ThemeCheck.colours?}`ThemeCheck.colours?` take it as `term?`). The Check list
({name Ideil.UI.ThemeCheck.failuresOf}`ThemeCheck.failuresOf`) is the judged pairs below their target, distinct by paints and role,
worst first, then the declared pairs ({name Ideil.UI.ThemeRules.failures}`ThemeRules.failures`) of the slots no front end draws,
shadows apart. The page pills' `✗N` count the list's failures whose ink belongs to a slot of the
page, so the counts, the list and Fix agree.

Fix ({name Ideil.UI.ThemeCheck.preview}`ThemeCheck.preview`, {name Ideil.UI.ThemeRecipe.fixOn}`ThemeRecipe.fixOn`) starts from the colours measured and moves the
channel the element actually draws: a reversed cell's ink is its slot's background, so Fix moves
that ({name Ideil.UI.ThemeRecipe.inkIn}`ThemeRecipe.inkIn`, `setInk`); the owner of the ink is the slot changed, which turns a
`.default` owner into an override, said on the row before it is applied. Fix all
({name Ideil.UI.ThemeCheck.joint}`ThemeCheck.joint`, {name Ideil.UI.ThemeRecipe.fixJointOn}`ThemeRecipe.fixJointOn`) takes each failing ink once, with every judged pair
it draws (failing or not) and its declared failures, and solves one lightness for all of them; an
ink no single lightness can fix is left, and the page says why ({name Ideil.UI.ThemeCheck.Report.apart}`ThemeCheck.Report.apart`,
`reason?`). The report ({name Ideil.UI.ThemeCheck.Report}`ThemeCheck.Report`: the list, each failure's Fix and the notes on what is
not judged) is built by {name Ideil.UI.ThemeCheck.kick}`ThemeCheck.kick`, which runs after {name Ideil.UI.ThemePreview.kick}`ThemePreview.kick` at the end of the
reducer's step, only while the page is shown and when the spec, the probe keys, the recipe or the
depth changed.

Depth (`q`) is the terminal rendition in every front end ({api}`Ideil.UI.ThemeCheck.Depth`): the
job {name Ideil.UI.AppJob.themeDepth}`AppJob.themeDepth` builds every scene for the terminal at its reference size, decodes the
truecolour real frame with both probes into its map, draws the real spec at 256 or 16 colours,
attributes each element by position through the map and measures it with the colour that depth
draws ({name Ideil.Term.Ansi.quantize}`Ansi.quantize`; the first sixteen entries the theme's `terminal.ansi*` colours). An
element whose colour is not the quantised value of the slot the map names is the 16-colour border
swap, labelled "16-colour fallback". The preview shows the visible scene's rendition at that depth
(drawn on the step, one render), captioned "as a 256-colour terminal shows it". No GUI frame is
measured at reduced depth: the GUI never quantises. There is no colour-blindness view (the owner's
decision); `c` says so.

# Sample Scenes
%%%
tag := "arch-ui-themes-scenes"
%%%

The theme designer previews and measures ten built-in whole-app states
({name}`Ideil.UI.Scene.Id`: the workbench, search, a context menu, a hover, completion, a dialog,
the terminal, a diff, the split editor and Markdown). {name}`Ideil.UI.Scene.all` holds them in that
order; each {name}`Ideil.UI.Scene.Scene` has a title, its minimum sizes, the regions it exists for,
and a builder from the UI metrics and a size ({name}`Ideil.UI.Scene.Size`: a cell grid, or a GUI
window's geometry). A builder starts from the `State` record defaults, never from the user's state,
adds its documents, explorer, diagnostics, goals, panels and overlays by plain fields and by the
reducer's own commands ({name}`Ideil.UI.Scene.Build.run`), lays the state out at the size, and
settles it as the shell does before a frame, with the clock, the pointer, the hover delay, the
fading scrollbars and the tooltip frozen ({name}`Ideil.UI.Scene.Build.settle`). Nothing reads a
file or a clock, so a scene built twice draws the same frame, and a scene is independent of the
theme: {name}`Ideil.UI.Scene.themed` re-themes a built scene with `setTheme` alone, which gives the
frame preparing it again would. The scene library sits below the reducer's top step
(`update`): commands go through {name Ideil.UI.Command.run}`Command.run`, so the step that will refresh the
designer's preview can import it.

The scenes' identities and sizes live in {name}`Ideil.UI.Scene.Id`'s module, which imports no
`State`, so the designer's state can hold them (and so can the provenance types, below);
`Screen` has no equality, and {name}`Ideil.UI.Scene.frameDigest` and
{name}`Ideil.UI.Scene.sameFrame` compare frames. {name}`Ideil.UI.Scene.regionsOf` names the regions
of a laid-out state, largest first (the cards and panes, every text line of the editor, then the
open overlays), in window points with pixel chrome and in cells otherwise;
{name}`Ideil.UI.Scene.regionAt?` names a place by the most specific region containing it.

The reference size is where every scene is measured ({name}`Ideil.UI.Scene.refSize`). In the GUI it
is the preview rectangle the designer's layout gives in a 1440 × 900 window with the default font
and the side bar shown: the theme editor tab's area less a 40-cell list column (with its divider)
and two header, four tray, one hint and one probe row ({name}`Ideil.UI.Scene.refPreview`): 887 ×
648 points, a host cell rectangle of 122 × 36 cells. Laid out as its own window at that size, a
scene has a grid of 114 × 32 to 115 × 34 cells, inside the host rectangle. In the terminal and the
GUI drawn in cells it is 96 × 28 cells. A scene's minimum sizes ({name}`Ideil.UI.Scene.Scene.fits`)
are where every region it exists for is present and inside the window, per axis: the workbench
needs 613 points at a height of 900 and 183 at a width of 1440, 100 × 13 cells in the terminal
(where the explorer needs 100 columns). The point layout hides no pane for lack of room, so in a
narrower window the panes run past the right edge rather than the explorer closing.

# Paint Provenance
%%%
tag := "arch-ui-themes-provenance"
%%%

What paints each element of a scene is read from the app's own drawing code, never from a second
copy of its rules: the scene is drawn three times and the frames are compared element by element
(cells and pixel-chrome ops, never pixels). The *value probe* ({name}`Ideil.UI.Paint.valueProbe`)
gives every explicit `.rgb` slot channel a unique code colour and keeps every `.default`,
palette-relative colour and flag; the *owner probe* ({name}`Ideil.UI.Paint.ownerProbe`) codes every
slot channel. The codes ({name}`Ideil.UI.Paint.codes`) lie on a coarse lattice away from every
constant the painters draw, no two of them mix to a third under the tab hover tint, and a code of a
channel the drawing code tests for light or dark ({name}`Ideil.UI.Paint.sideSites`) answers the
test as the real colour does, so the probe frames have the real frame's shape: the same glyphs,
flags, op geometry, text and tiles ({name}`Ideil.UI.Paint.shapeError?`).

{name}`Ideil.UI.Paint.decode` names the value that is drawn ({name}`Ideil.UI.Paint.Source`): a code
decodes to its slot channel and is accepted only if the real value of that channel, resolved as the
GUI backend resolves it, reproduces the real element (substitution); otherwise the element is a
known site ({name}`Ideil.UI.Paint.KnownSite`: the tab hover tint, the hover's lightened band, the
scroll slider's unblend, translucent ops, shadows, constants, the terminal program's colours, and
`readable`: the white or black a control's text gets when the theme gives it no text colour,
{name}`Ideil.UI.ThemePalette.controlText` choosing by {name}`Ideil.UI.ThemePalette.readableOn` and
`controlRatio`). The surface of an outline drawn apart from the fill under its centre is what lies
under the middle of its left edge, and a frame's line is judged on the cell under the middle of its
left edge. In
the GUI the colours are resolved with the backend's palette, which lives in the UI core for this
({name}`Ideil.UI.ThemePalette.ofTheme`, {name}`Ideil.Term.Screen.resolve`); the terminal compares
colours as they are, its own palette unknown. {name}`Ideil.UI.Paint.decodeOwners` names the owner,
the first slot the drawing code consulted, whose edit takes the element over: on Dark 2026 an
identifier is drawn as `editor.text` and owned by `token.ident`; in the GUI the status band is the
window shell, `chrome.titleBar`. The result is a {name}`Ideil.UI.Paint.SlotMap`: what paints a point
or a cell, the regions a slot owns, and the foreground/background pairs the scene really draws
({name}`Ideil.UI.Paint.SlotMap.pairs`), whose contrast is computed from their provenance under the
current spec ({name}`Ideil.UI.Paint.Pair.ratio`), so a colour edit that changes neither probe key
({name}`Ideil.UI.Paint.valueKey`, {name}`Ideil.UI.Paint.ownerKey`) re-scores every pair without
drawing. Where an edit of a slot shows is measured, not read from owners: the scene is drawn with
that slot alone nudged ({name}`Ideil.UI.Paint.nudge`) and diffed ({name}`Ideil.UI.Paint.diffBoxes`).

A side the terminal draws in its own colours (`termDefault`, `termAnsi`, and in the terminal a
slot whose value is the default or one of the 16 entries) has a colour only when the terminal
answered the start-up query ({ref "arch-term-input"}[Input Decoding]): {name Ideil.UI.State.termColors?}`State.termColors?` holds
its default foreground and background and 16 entries as palette words, an unanswered entry 0, and
the designer passes it to {name}`Ideil.UI.Paint.Pair.ratio` as `term?` in the terminal only
({name}`Ideil.UI.ThemeEditor.renditionTerm`). The pair scoring in `kick` folds it into the key the
ratios were scored under, so the answer re-scores every pair when it arrives, and notes whether
any ratio exists only thanks to it ({name}`Ideil.UI.Paint.Pair.termMeasured`); the card, the probe
line and the toolbar then mark those figures {name}`Ideil.UI.ThemeEditor.termMark`. Without an
answer they stay not measurable.

The editor's information diagnostic recolours the cells whose foreground no earlier layer set (no
token colour, abbreviation or formula error), by where the colour came from rather than by
comparing it with the editor text's, so a token coloured exactly as the text keeps its colour and
the decode's substitution holds on every theme.

# Slots Waiting for a Feature
%%%
tag := "arch-ui-themes-drawn"
%%%

The theme file, the designer and the VS Code mapping know every VS Code colour role IDEiL maps, also
those of elements IDEiL does not have. A slot is drawn where the element exists, with VS Code's
default behaviour as the reference for when it shows (the decision record on the undrawn slots in
{file}`docs/decisions/`): the current line's outline (in the GUI, while nothing is selected, in the line's
own colour where the theme gives the line a background, as VS Code's presets do), the active indent
guide, the bracket pair's outline, the other occurrences of the selected text, the selection of an
editor without the focus, the selection's blanks shown as `·` in the GUI, the hovered word, the
changed text inside a diff line, the terminal panel's default colours, selection and block cursor,
the file tree's git colours, the side bar's section headers, the status bar's error, warning and
prominent items, the editor's scroll shadow, the context menu's group separators and the quick
pick's group labels. Every one is in a built-in scene, so the designer's preview shows it and a
click there names it. Painters take these colours from the theme by slot, never by comparing
colours; an outline a theme leaves unset is drawn in the colour of the surface under it, so the
frame's shape does not depend on the theme, and the pairs skip ink drawn in its own surface's
colour.

Seventeen slots wait for a feature IDEiL does not have, and stay undrawn rather than paint a
half-feature: the peek view (five slots), sticky scroll, code lens, rulers, the language server's
symbol-occurrence highlight, dropdown controls (two), the notification centre's header, hint
diagnostics, ignored files in the explorer, and the borders VS Code draws only in its classic layout
(the title bar's, the status bar's and the active activity bar item's; IDEiL follows the modern
layout, where VS Code hides them).

# Testing
%%%
tag := "arch-ui-themes-tests"
%%%

The unit suite checks the round trip of every preset through the text format, that the projected
Dark+ equals the hand-written record, the quantisation for small terminals, the blending, the
picker's colour conversions and its keys, and the generated Markdown table against {file}`docs/THEMES.md`;
the GUI suite checks that the designer's tabs partition the slots, that every foreground has a
surface, that the undrawn slots are the ones {file}`docs/THEMES.md` lists, and that every slot a pixel
painter reads counts as drawn by the GUI. For recipes it checks that every slot has a rule and the
links make no cycle, that Fit then derive reproduces every preset exactly and derive then Fit
returns the recipe, that the `#@` lines round-trip, that every declared pair of IDEiL Dark and IDEiL
Light meets its target, that changing one seed changes exactly the slots it feeds, and the Fix; for
the theme file, that print then parse is the identity on the recipe, that a file without recipe
lines reads unchanged, that an edited slot line wins and that hostile `#@` lines are rejected one by
one; for the designer's recipe, that it comes from its job with stale answers dropped and earlier
edits and saves applied, that Save and a restart keep the seeds, pins, links and overrides (also
through the pty harness), that Fix on seeded pairs reaches the target or says it cannot, by
lightness alone and never on a pin, that `a` leaves no failure on Dark 2026's pages that Fix could
remove, and the main thread's cost of every designer key and click under the timing lock. For the
Check page it checks that the list is the judged failing measured pairs worst first and then the
declared ones, that `a` leaves nothing on Dark 2026's pages that Fix all could fix and says why for
what it leaves, Fix on a default colour and on a reversed cell, the 16-colour fallback label, the
depth view in the pixel GUI, that IDEiL Dark and IDEiL Light have no failure in any front end, and
the page by mouse. For the pair it checks that a generated mode meets every target the shown mode
meets, both ways, for the fit of every preset (with a pinned surface, only what no lightness can
meet beside it is lost), that a pair and its follow flag survive the file and a file without them
reads as one mode, that the Pair view's previews are one scene themed with each mode, that an edit
of what one mode has leaves the other preview alone and a shared seed changes it as a whole derive
would, that the second embed changes no host cell or tile and no embedded tile runs past its embed,
that the loop's read applies the matching mode and reads nothing while following is off, and a hand
pick while following (VS Code's rule); {file}`tests/scenarios/TH9_theme_pair.txt` and the hidden
{file}`tests/gui/th9_pair_follow.txt` (a web page's `prefers-color-scheme` included) drive the same. For
VS Code theme files it checks the comment and trailing-comma reader, a synthetic fixture's counts
and colours worked out by hand (an include in a subfolder, alpha blending, token rules by prefix and
through the fallbacks, `.default` where unset), that every preset survives export and import slot
for slot and a second export is the same bytes, that hostile includes, links, big files and deep
nesting are refused, the export's refusals, the commands and their path picks, and the preview:
shown before it is accepted, no recipe job meanwhile, Cancel, closing the tab and a theme picked
elsewhere leaving everything as it was, Accept with the fitted recipe exact;
{file}`tests/scenarios/TH8_theme_import.txt` and the hidden {file}`tests/gui/th8_import.txt` (with
`th8_import_restart.txt`) drive the same, and the fuzz target `theme-import` checks the import on
hostile files (no panic, nothing asked for outside the folder, export then import the identity). The
fuzz stage reads random and hostile `#@` lines and whole theme files. The `theme-sync` gate
regenerates the VS Code tables, and GUI scripts check colours in real frames. For the sample scenes
it checks that each one builds twice to the same frame in both front ends, the reference size and
the grids inside the host rectangle, every minimum size against its neighbour below, that re-theming
a built scene equals preparing it again for several presets, that the terminal scene draws all
sixteen ANSI foregrounds, that every scene renders at 80 × 24, and that the import closures of the
scene identities and of the colour picker hold no `State` module. For provenance it checks, on the
ten scenes and the hit-path matrix's whole windows, in the GUI with and without pixel chrome and in
the terminal: that the probe frames keep the real frame's shape, that every attributed element
passes substitution and everything else is a known site, that every element drawn in a kept default
or ANSI colour has an owner, that an element a slot owns changes when that slot alone is nudged,
that the elements a nudge changes are exactly those the value map gives that slot, that the slots
measured as drawn are {name Ideil.UI.ThemeSlot.drawnIn}`ThemeSlot.drawnIn`'s (apart from a table of states no scene shows), that the
terminal at 256 and 16 colours shows the quantised slot colours, that a pair's ratio from provenance
equals a fresh render's, and that every preset's frames are unchanged by the information recolour
({file}`tests/th/frame-digests.txt`). The stub suite runs the guards and, as units of its shards, the
provenance checks on each test's quick-gate presets (`ThProv.runAll` and the designer's suites in
{file}`LeanTests/Gui.lean`; `IDEIL_TH_ONLY=1` runs them alone); the `th-provenance` row of
{file}`scripts/accept.sh` runs them on every preset. For the header it checks that from 80 to 200 columns,
and in the GUI from 640 to 2560 points, every toolbar item is drawn whole and a wider window never
shows less; the filter and the Contrast control by keys and presses ({file}`LeanTests/ThHeader.lean`,
{file}`tests/scenarios/TH18_theme_header.txt`, the hidden {file}`tests/gui/th18_header.txt`); and every budget
at both sizes under the timing lock ({file}`LeanTests/ThBudget.lean`).

# Modules
%%%
tag := "arch-ui-themes-modules"
%%%

: {api}`Ideil.UI.Theme`, {api}`Ideil.UI.ThemeSlot`, {api}`Ideil.UI.ThemeSpec`

  The record the views draw with and the severities; the slots, their groups, keys and designer
  metadata; specs, the presets and the text format.

: {api}`Ideil.UI.ThemeVsCode`

  The generated VS Code tables.

: {api}`Ideil.UI.ThemeRules`, {api}`Ideil.UI.ThemeRecipe`

  The rule table, seeds, ladder and tiers, the declared contrast pairs; recipes, derive, Fit, the
  edits, the `#@` lines and IDEiL's own presets.

: {api}`Ideil.UI.ThemeEditor`, {api}`Ideil.UI.ColorPicker`, {api}`Ideil.UI.RunTheme`

  The theme designer tab and its drawing; the colour picker and the designer's state; the theme
  commands and the shells' default preset.

: {api}`Ideil.Project.ThemeImport`, {api}`Ideil.UI.ThemeImportReport`,
  {api}`Ideil.UI.ThemeEditor.Import`

  VS Code colour theme files read and written through the slot map; the counts of an import and
  the import the designer previews; the designer's import preview, Accept and Cancel.

: {api}`Ideil.UI.ThemeEditor.Layout`, {api}`Ideil.UI.ThemeEditor.Edit`,
  {api}`Ideil.UI.ThemeEditor.Pages`, {api}`Ideil.UI.ThemeEditor.Preview`,
  {api}`Ideil.UI.ThemeEditor.List`, {api}`Ideil.UI.ThemeEditor.Card`,
  {api}`Ideil.UI.ThemeEditor.Header`, {api}`Ideil.UI.ThemeEditor.Tray`,
  {api}`Ideil.UI.ThemeEditor.Keys`

  The designer's regions; its edits (recipe, partial re-derive, undo); pages and counts; the
  preview, pointing and the probe line; the list column; the card; the header; tray and hint row;
  keys and mouse.

: {api}`Ideil.UI.ThemeCheck`, {api}`Ideil.UI.ThemeCheck.Depth`, {api}`Ideil.UI.ThemeEditor.Check`

  The contrast check (which pairs are judged, the Check list, Fix and Fix all, the report; no
  `State`); the depth job's work, the Check page's step and the depth answer; the Check page's
  rows, keys and Fix.

: {api}`Ideil.UI.ThemePreview.Cache`, {api}`Ideil.UI.ThemePreview.Kick`

  The preview's cache (no `State`); the reducer's step that fills it, the owner and pair jobs'
  work and their answers.

: {api}`Ideil.UI.Scene.Id`, {api}`Ideil.UI.Scene.Build`, {api}`Ideil.UI.Scene`

  The scenes' identities, sizes, boxes and frame digests (no `State`); the pure building steps;
  the scene table, the regions, the reference size, the minimum sizes and re-theming.

: {api}`Ideil.UI.Scene.Workbench`, {api}`Ideil.UI.Scene.Search`, {api}`Ideil.UI.Scene.Menu`,
  {api}`Ideil.UI.Scene.Hover`, {api}`Ideil.UI.Scene.Completion`, {api}`Ideil.UI.Scene.Dialog`,
  {api}`Ideil.UI.Scene.Terminal`, {api}`Ideil.UI.Scene.Diff`, {api}`Ideil.UI.Scene.Split`,
  {api}`Ideil.UI.Scene.Markdown`

  One builder per scene.

: {api}`Ideil.UI.Paint.Types`, {api}`Ideil.UI.Paint.Probe`, {api}`Ideil.UI.Paint.Decode`,
  {api}`Ideil.UI.Paint.Pairs`, {api}`Ideil.UI.ThemePalette`

  Paint provenance: the types the designer's state holds (no `State`), the probe specs and their
  codes, the decode, the owner column and the reach, the pairs and their ratios; the GUI palette.

: {api}`Ideil.UI.PxThemeEd`, {api}`Ideil.UI.PxPicker`, {api}`Ideil.UI.PxThemeSample`

  The designer in pixels over its cells: toolbar, pills with their counts, list, card, tray and hint
  row; the picker and the card's OKLCH strips; the preview's probe line and outlines.

: {api}`Ideil.UI.Draw.Frame`, {api}`Ideil.UI.Draw.Embed`

  The window's frame as one pure function, with the GUI's store sizes; the designer's preview as
  an embedded frame.
