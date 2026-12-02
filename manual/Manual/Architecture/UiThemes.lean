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

Each color that IDEiL draws comes from one value in the state, the theme. A theme is data: a style
for each of 190 named *slots*. A theme can be written to a text file, edited in a tab and generated
from the themes of VS Code. IDEiL turns it into the record that the views draw with. This chapter
describes the three layers (the record, the slots and specs, the generated VS Code tables) and the
theme editor. The {ref "themes"}[Themes] chapter of the User Guide describes them from the side of
the user.

# The Theme Record
%%%
tag := "arch-ui-themes-record"
%%%

{name}`Ideil.UI.Theme` is what the views and painters read. It has a {name}`Ideil.Term.Style` for
each role, and a few functions (the style of a token, of a diagnostic, of a message). The roles
include these:

* the editor text, the selection, the current line and the gutter
* each token kind and each semantic kind
* the diagnostics by severity
* the tab bar, the status bar, the panel and the pop-ups
* the find matches
* the backgrounds and borders of the chrome, and other roles.

The state holds one theme for all tabs and panes ({name Ideil.UI.State.theme}`State.theme`). A
change of theme replaces it, and asks both shells to paint everything again.

The default of the terminal, {name Ideil.UI.Theme.dark}`Theme.dark`, keeps the colors of the
terminal for the text and background of the editor. Thus the text of IDEiL has the colors that the
user chose for the terminal. For
the diagnostics, it uses the sixteen ANSI colors, which the terminal tests read back as color names.
Colors that come from VS Code are written in 24-bit RGB. The terminal layer quantizes them to what
the terminal can show ({ref "arch-term-ansi"}[Terminal Output]).

# Slots and Specs
%%%
tag := "arch-ui-themes-slots"
%%%

{name}`Ideil.UI.ThemeSlot` is the list of named color roles. They are grouped as the theme editor
lists them:

* the editor
* tokens and semantic tokens
* the chrome
* the infoview and the panel
* diagnostics and git
* the sixteen ANSI colors of the terminal panel.

A {name}`Ideil.UI.ThemeSpec` gives each slot a style, and has a name and the corner radius of the
GUI. {name}`Ideil.UI.Theme.ofSpec` builds the record from a spec for the capabilities of the
terminal. It quantizes colors for 16-color and 256-color terminals. Slots that carry only a color
use one component (the background of the `*Bg` slots, the foreground of the line colors). The order
of the constructors is the order of the editor. Thus a slot that is added later goes at the end of
its group, and no file is numbered again.

Each slot also carries the metadata of the theme designer, {name}`Ideil.UI.ThemeSlot.info`. IDEiL
reads this metadata from the painters, not from the docstrings. The metadata has these items:

* the tab of the designer ({name}`Ideil.UI.ThemeSlot.Tab`) and the subheading in it. Palette and
  Check hold no slot. Each slot is on one of Editor, Syntax, Workbench, Widgets, Status and Git,
  Info and Panel or Terminal, by what it paints.
* if the colors paint text, a mark (a line, a border, an icon, a caret) or a surface
  ({name}`Ideil.UI.ThemeSlot.Paints`). This sets the contrast target.
* the surfaces that a foreground is drawn on, the usual one first
* the front ends that draw the slot ({name}`Ideil.UI.ThemeSlot.FrontEnd`): the GUI with its pixel
  chrome, the GUI in cells, and the terminal.

A slot counts as drawn in a front end when one of its painters reads it. This includes a read as the
fallback of another slot that a theme leaves `default`. Seventeen slots are not drawn in any front
end yet ({ref "arch-ui-themes-drawn"}[Slots Waiting for a Feature]). Slots are indexed by their
position in {name}`Ideil.UI.ThemeSlot.all`, and the metadata adds no index.

A spec has a text format ({name}`Ideil.UI.ThemeSpec.toLines`, {name}`Ideil.UI.ThemeSpec.ofLines`),
with one `key = value` for each line. A style is colors and flags:

* a color is `#rrggbb`, `idx:N`, `std:N`, `bright:N` or `default`
* a bare color is the foreground, and `fg:` and `bg:` give either one
* the flags are `bold italic underline reverse`.

The reader ignores unknown keys and words. Missing slots keep the style of the base spec. Thus a
theme file still reads when an older IDEiL wrote it, or when a person wrote three lines by hand. For
each complete spec, the format round-trips.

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

The presets are specs:

* Dark+, the default of the terminal. It is *projected* from {name Ideil.UI.Theme.dark}`Theme.dark`,
  so the record built from the preset is the hand-written record, field for field.
* the GUI variant of Dark+
* a 16-color theme
* Light+
* three themes built from the tables of VS Code: Dark 2026 (the default of the GUI), Dark Modern and
  Light 2026
* a terminal variant of Dark 2026 that keeps the editor colors of the terminal
* the own themes of IDEiL, IDEiL Dark and IDEiL Light, derived from a recipe
  ({ref "arch-ui-themes-recipes"}[Rules and Recipes]).

The preset that a shell starts with depends on what the shell can show
({name}`Ideil.UI.State.darkPreset`). It is Dark 2026 in the GUI and on a truecolor terminal, Dark+
on 256 colors, and the 16-color theme on 16 colors. A `theme.conf` file, or {env}`IDEIL_THEME`,
names another preset.

# Rules and Recipes
%%%
tag := "arch-ui-themes-recipes"
%%%

A {name}`Ideil.UI.ThemeRecipe` is a theme as a design, not as a list. It has these parts:

* twelve seed colors ({name}`Ideil.UI.ThemeRules.Seed`). These are the background, one for each
  mode, and eleven hues picked in the native mode of the recipe.
* three controls (contrast, tint, spread)
* overrides for each mode
* pinned slots
* links.

{name}`Ideil.UI.ThemeRules.rule` gives each slot a written rule for its foreground and its
background ({name}`Ideil.UI.ThemeRules.Rule`). A rule is one of these:

* a step of the neutral ladder. Each step is a WCAG contrast ratio from the editor background.
* a neutral text tier, solved on each surface that the slot is drawn on
* a seed in a tier. Where the seed meets its target in its native mode, it stays exactly as picked.
  If not, only its lightness moves, and it keeps its own contrast.
* a solid fill that carries white text
* the tint of a seed at a ladder step
* a link to another slot
* the default color.

A tier ({name}`Ideil.UI.ThemeRules.Tier`) has a design ratio and a minimum. The minimum is the WCAG
2 value: 4.5 for text and 3 for marks (7 and 4.5 under the high-contrast control).

{name}`Ideil.UI.ThemeRecipe.derive` evaluates the table into a full spec in either mode. It does the
backgrounds first, then the foregrounds along the links. An override replaces the full style of a
slot. Text on a tinted surface is solved against the ladder step of the tint (a neutral slightly
harder than any tint of that step). Thus a change of a seed changes exactly the slots that the seed
feeds ({name}`Ideil.UI.ThemeRules.feeds`), and does not change the text around them.

{name}`Ideil.UI.ThemeRecipe.fit` goes in the other direction:

1. It gets the seeds from their anchor slots.
2. It gets the controls from a grid search.
3. It adds the fewest overrides (and links to equal slots) so that a derive reproduces the spec
   exactly.

For a recipe in normal form, a fit of its derived spec gives the recipe back. IDEiL Dark and IDEiL
Light are the default recipe in its two modes. The VS Code presets stay exact, and become recipes
only through Fit.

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

The edits that the designer offers are functions on recipes:

* {name}`Ideil.UI.ThemeRecipe.setOverride` and {name}`Ideil.UI.ThemeRecipe.reset`.
* {name}`Ideil.UI.ThemeRecipe.pin`. The current value in both modes becomes an override that Fix
  never moves.
* {name}`Ideil.UI.ThemeRecipe.link?`. It refuses a link that makes a cycle.
* {name}`Ideil.UI.ThemeRecipe.fixOn`, the one-click Fix of one measured pair. It changes only the
  lightness of the ink. It uses the lightness nearest the surface that meets the target on the same
  side, and if there is none, on the other side. A {name}`Ideil.UI.ThemeRecipe.FixResult` tells what
  it did, or why it did not.
* {name}`Ideil.UI.ThemeRecipe.fixJointOn` (Fix all). It fixes all the measured pairs of one ink
  together, with the nearest lightness that meets all its surfaces, on any side of each.
* {name}`Ideil.UI.ThemeRecipe.fixJointIn`, the same for the own colors of the declared pairs.
* {name}`Ideil.UI.ThemeRecipe.pair`. It solves the overrides of the other mode again from the
  overrides of this mode.
* {name}`Ideil.UI.ThemeRecipe.pairUp`. It generates the other mode, and the recipe becomes a pair
  (`paired`).

`pairUp` first does `pair`. Then it takes each foreground of a declared pair that meets its target
in the shown mode. It moves that foreground in lightness only, and never on a pin (`fixJointIn`). It
stops when all such pairs of the foreground also meet their targets in the other mode.

A seed other than the background belongs to both modes. A background, and an override, belong to one
mode. In the mode in which a hue was not picked, the hue keeps the contrast that it has on the
background of its own mode. Thus that background reaches both modes.

`theme.conf` keeps the recipe as `#@` lines after the slot lines
({name}`Ideil.UI.ThemeRecipe.toLines`, {name}`Ideil.UI.ThemeRecipe.ofLines`). A reader that does not
know these lines skips them as comments. {name}`Ideil.Project.ThemeFile.toText` writes the slot
lines in full, as without a recipe, and then the lines of the recipe.
{name}`Ideil.Project.ThemeFile.ofText` reads both into {name}`Ideil.Project.ThemeFile.Contents`.

The slot lines stay authoritative. A slot line that disagrees with what the recipe derives becomes
an override, and its slot is listed as edited outside ({name}`Ideil.Project.ThemeFile.reconcile`).
The digest line is an exception. It is the last `#@` line of the file,
`#@ digest = <slots> <recipe>` ({name}`Ideil.Project.ThemeFile.digestLine`). It holds a 64-bit
FNV-1a digest of the slot colors, and one of the recipe lines, as Save wrote them.

The digest line can show that only the recipe lines were edited by hand. Then the recipe wins, the
theme is derived from it, and nothing becomes an override
({name Ideil.Project.ThemeFile.Contents.recipeEdited}`Contents.recipeEdited`). When both sides
changed, the slot lines win, and the launch message says that both were edited
({name Ideil.Project.ThemeFile.Contents.bothEdited}`Contents.bothEdited`). A file without the line,
or with a line that IDEiL does not understand, loads as if a slot line was edited.

IDEiL rejects a `#@` line, by its number, in these cases. The rest of the file still loads.

* The line is too long.
* The line holds a control, direction-changing or invisible character
  ({name}`Ideil.Project.ThemeFile.hostileChar`).
* The line comes after the line cap.
* IDEiL does not understand the line.

Without the `#@ recipe 1` line, a file has no recipe, and its `#@` lines are plain comments.

These commands save the theme:

* Save in the designer ({name}`Ideil.Project.ThemeFile.saveHome` with the recipe of the designer).
  It writes the slot lines, the full recipe and the digest line. The full recipe is the seeds of
  both modes, the controls, the overrides of both modes, the pins, the links, both names and the
  radius.
* *Preferences: Save Theme* outside the designer. It writes the same lines. It uses the recipe of
  the designer when a designer tab holds one
  ({name Ideil.UI.State.designerRecipe?}`State.designerRecipe?`). If not, it uses the recipe that
  the designer opens with and saves ({name}`Ideil.Project.ThemeFile.saveRecipeFor`, through
  {name}`Ideil.Project.ThemeFile.save`).
* That recipe is the own recipe of the file when its slot lines are the theme. If not, it is a fit,
  calculated off the main thread.

At start-up, IDEiL reads the theme file one time, through the bounded reader
({name}`Ideil.Project.ThemeFile.atLaunch`). This read gives the start theme, the Custom entry, the
launch message, and if the pair follows the appearance
({name}`Ideil.Project.ThemeFile.followOfText`). IDEiL reads the recipe when the designer opens.

Two `#@` lines are for the pair: `#@ pair = on` (both modes designed) and `#@ follow = on` (the pair
follows the macOS appearance). A recipe of one mode writes neither line. Thus its file is the same,
byte for byte, as a file without these two lines.

The theme in use can be the pair of the file, in the mode in which it was not saved. Then the
designer takes the recipe of the file in that mode ({name}`Ideil.Project.ThemeFile.designerRecipe`).
A file whose pair follows starts to follow at launch (from `atLaunch`). The file is derived only
when its lines say so.

{name}`Ideil.UI.ThemeRules.failuresOnTab` counts the declared pairs below their target for each page
of the designer.

# Generated from VS Code
%%%
tag := "arch-ui-themes-vscode"
%%%

The colors of the VS Code presets are not typed in. {file}`scripts/gen-theme-vscode.py` reads a
vendored snapshot of these sources:

* the built-in themes of VS Code
* its color registry (the defaults of keys that a theme does not set)
* the grammar of the Lean 4 extension.

It writes {api}`Ideil.UI.ThemeVsCode`. For each preset, there is one
{name}`Ideil.UI.ThemeVsCode.Row` for each slot. A row has these values:

* the VS Code key behind the slot (or a TextMate scope for a token color)
* the value as VS Code writes it
* where the value came from
* the value that IDEiL uses.

VS Code colors can have an alpha channel, and a terminal cell cannot blend. Thus each alpha color is
*pre-blended* onto the base color of the slot:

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

The `theme-sync` stage of the QA suite generates the file again from the snapshot, and fails on any
difference. Thus nobody can edit the tables by hand and make them different from their source. The
color table of {file}`docs/THEMES.md` is generated from the same rows.

# VS Code Theme Files
%%%
tag := "arch-ui-themes-vscode-files"
%%%

The slot map of the generator is emitted with the tables ({name}`Ideil.UI.ThemeVsCode.keyMap`). For
each slot, the map has these items:

* the foreground and background keys
* the own font flags of the slot
* the key of the surface that the slot is drawn on
* for a token slot, generic scope stacks to use as fallbacks.

The same map reads and writes VS Code color theme files at run time.
{api}`Ideil.Project.ThemeImport` is in the Project layer, because it parses JSON with the parser of
Lean, which the UI core cannot import. Its import is one pure function of the text of the file and
the texts of the files that it includes ({name}`Ideil.Project.ThemeImport.ofTexts`).

{name}`Ideil.Project.ThemeImport.load` reads those files first. It uses these limits, which keep an
untrusted file harmless:

* a size cap, and no read past the cap
* `include` only to `.json` files below the own folder of the theme
* no `..` and no absolute path
* no link followed
* at most four files deep
* no cycle.

The text reader takes out comments and trailing commas before the JSON parser sees the text. It
refuses nesting deeper than 64 levels. It reads a long number, or a number with an exponent, as 0.

The import maps the colors in these ways:

* A color with alpha is blended with {name Ideil.UI.ThemeVsCode.blend}`ThemeVsCode.blend` over the
  surface of the slot, as for the presets.
* A token slot takes the best `tokenColors` rule for its scope stack under the TextMate order of VS
  Code, then its fallbacks.
* A key that the file leaves unset leaves the slot `.default`.

The keys of the restricted-mode banner (`banner.background`, `banner.foreground`,
`banner.iconForeground`) map to the slots `banner` and `bannerIcon`. The presets of VS Code leave
these slots default, and the two themes of IDEiL link them to the list selection.

{name}`Ideil.UI.Banner.colors` then follows the active selection of the list, as the registry
defaults of VS Code do. In each case, it keeps the notice readable (4.5:1, white or black if not).
{name}`Ideil.UI.Banner.iconColor` gives the color of the shield (3:1), and
{name}`Ideil.UI.Banner.style` gives the style of the terminal UI. The import reports its counts in
{name}`Ideil.UI.ThemeImportReport`.

The import runs as a job ({name Ideil.UI.AppJob.importTheme}`AppJob.importTheme`). Its answer starts
the preview of the theme designer ({api}`Ideil.UI.ThemeEditor.Import`). The imported spec becomes
the theme in use, and {name Ideil.UI.ThemeEditorState.importing?}`ThemeEditorState.importing?` keeps
the theme that it replaced. During the preview, {name Ideil.UI.ThemePreview.kick}`ThemePreview.kick`
starts no recipe job, and keeps the recipe of the designer.

Thus Cancel is only a `setTheme` of the kept spec. A close of the tab, or a theme set from another
place, does the same. Accept drops the recipe. Thus the recipe job of the next step fits the
imported theme off the main thread, as for any theme set from outside the designer.

{name}`Ideil.Project.ThemeImport.exportText` writes these parts:

* `colors`, from the first slot in the order of the map that sets each plain key
* one `tokenColors` rule for each scope stack
* an `ideil` section with the exact style of each slot that the VS Code part cannot carry. These are
  the slots whose import of that part is different.

Dark 2026 needs no such section. Dark+ needs one for its reverse-video bars. For each preset, an
import of an export gives back the theme, slot for slot, and a second export gives the same bytes.

# The Theme Editor
%%%
tag := "arch-ui-themes-editor"
%%%

*Preferences: Color Theme Editor* opens the theme designer, "preview first"
({api}`Ideil.UI.ThemeEditor`). The designer is a read-only tab whose buffer holds one line for each
slot. The line of the caret and `Ln N` are the selected slot. The tab is drawn in cells in each
front end. Its regions ({name}`Ideil.UI.ThemeEditor.regions`) are these:

* two header rows: the toolbar, then the filter field and the page pills with their `●` and `✗`
  counts
* a list column of 39 cells, with the rows of the current page and the card of the selection under
  its row
* the preview next to the list, with a probe line under it
* a tray of seeds and the ladder
* a hint row.

The preview can be smaller than 60 × 16 cells (640 points in the GUI). Then the list fills the body,
and `v` swaps the list for the preview.

The toolbar keeps one row at each width ({api}`Ideil.UI.ThemeEditor.Header`). It takes the steps of
{name}`Ideil.UI.ThemeEditor.squeezes` in a fixed order until it fits. Each step shortens an item or
removes the least important item, and no step cuts a word. The steps are:

1. The seeds and overrides counts go.
2. The terminal note becomes shorter.
3. Undo, Redo, Cancel and Follow macOS go (their keys stay).
4. The Contrast control goes (`C` stays).
5. The word Mode goes.
6. The note becomes shorter again.
7. `● edited` becomes `●`.
8. The name of the theme loses whole words from its end (a group in parentheses as one word), with
   `…`.
9. The note and the name go.

In the GUI, each part is measured in the UI font and gets at least that many cells. Thus no text is
cut with an ellipsis, and no text goes into the next part. The line of an imported theme loses whole
items of its summary from the end, then the file, then the name.

The filter (`/`, the field at the start of the pills row,
{name Ideil.UI.ThemeEditorState.filter}`ThemeEditorState.filter`) works on each page
({name}`Ideil.UI.ThemeEditor.pageRows`). It keeps the rows in which one of these contains the typed
text:

* the slot key, the heading, the group or the VS Code key
* the name or group of the seed
* on the Check page, the ink, surface or place of the failure.

The pills count what the filter keeps, but the total in the toolbar stays the total of the theme.
While the filter takes typing, text goes to it. Enter or an arrow ends the typing, and Esc or the
`×` of the field clears it.

The Contrast control (`C`, {name}`Ideil.UI.State.stepContrast`) is the level of the recipe. The
rules solve for its targets. The counts, the Check page, `f`, `a` and the card judge against them.
Fit keeps the level (`keepContrast` of {name Ideil.UI.ThemeRecipe.fit}`ThemeRecipe.fit`).

The designer never draws the preview. {name}`Ideil.UI.ThemePreview.kick` runs at the end of the step
of the reducer, and does nothing unless the designer is the active tab. It does these steps:

1. It builds the visible sample scene one time for each scene and size
   ({ref "arch-ui-themes-scenes"}[Sample Scenes]).
2. It gives the scene the edited theme.
3. It draws the scene with the own `render` of the app.
4. It decodes the frame with the value probe ({ref "arch-ui-themes-provenance"}[Paint Provenance]).
5. It stores the frame and the map in the cache of the designer
   ({name}`Ideil.UI.ThemePreview.Cache`).

The cache is plain data that names no `State`. Closures reach the built scene
({name}`Ideil.UI.ThemePreview.Port`).

A draw copies the cached cells, and keeps the palette-relative colors. It underlines the reach of
the selection. The reach is the elements that change when only the selection is nudged. These are
the elements of the channels of the selection, and of the values that follow those channels through
links ({name}`Ideil.UI.ThemePreview.reachChannels`, from {name}`Ideil.UI.ThemeRecipe.readsCh` and
{name}`Ideil.UI.ThemeRecipe.followers`). The key of the reach records them
({name Ideil.UI.ThemePreview.ReachKey.follow}`ReachKey.follow`).

Two pure jobs run off the main thread:

* {name Ideil.UI.AppJob.themeOwner}`AppJob.themeOwner` decodes the owner column of the visible
  scene. IDEiL merges the answer only into a map of the same shape, while its owner key is current.
* {name Ideil.UI.AppJob.themeProbe}`AppJob.themeProbe` measures the pairs of each scene at the
  reference size of the front end in use. IDEiL keeps them while their probe keys are current.

A color edit that changes neither key scores each pair again from its provenance, and draws nothing.

Three things keep a step of the designer in its budget. The budget is 4 ms for an edit, and 10 ms
for the probes of a new value key. It is the same at 2560 × 1440 points and at 1440 × 900. The three
things are:

* The reach of the selection is drawn in place when only the selection changed.
* The scenes that were shown before at the visible size are *parked* with their port and cache.
* The failing pairs are calculated one time for each step.

The same step can already draw the frame again (another scene, a map decoded again, a color edit
with a new value key). Then IDEiL asks a fourth job for the reach,
{name Ideil.UI.AppJob.themeReach}`AppJob.themeReach` ({name}`Ideil.UI.ThemePreview.runReach`). The
outlines stay pending until the answer comes back. {name}`Ideil.UI.ThemePreview.reachMsg` keeps the
answer only for the selection, scene and key that it was made for.

The parked scenes ({name}`Ideil.UI.ThemePreview.park`) are at most the ten scenes. The Check page
shows a scene again when it moves between failures. Then IDEiL draws the parked scene under the
current theme, and keeps its map while the keys hold.

IDEiL keeps the failing pairs with the digest of their inputs
({name Ideil.UI.ThemeEditorState.failsMemo}`ThemeEditorState.failsMemo`,
{name}`Ideil.UI.ThemeEditor.failuresKey`). A derive solves each distinct rule and surface one time
({name}`Ideil.UI.ThemeRecipe.memoOf`). It shares the solves over
{name}`Ideil.UI.ThemeRecipe.memoTasks` tasks. The result is the same as when it solves them one by
one.

In the GUI with pixel chrome, the preview is the scene composed by the own pipeline of the app. In
this case, `kick` does these steps:

1. It lays the scene out at the size of the preview in points, with the cell metrics and UI metrics
   of the window ({name}`Ideil.UI.ThemePreview.previewSize`).
2. It draws the scene with `render` and {name Ideil.UI.PxFrame.screen}`PxFrame.screen`.
3. It decodes the scene in scene points.
4. It keeps the scene resolved with the own palette of the scene
   ({name Ideil.UI.ThemePreview.Cache.shown}`Cache.shown`).

{name}`Ideil.UI.Draw.frame` is the window as one pure function. The GUI shell uses it as `screenOf`,
in its loop and in a live resize. It embeds the preview through the `embeds` of
{name Ideil.UI.PxFrame.screen}`PxFrame.screen` ({name}`Ideil.UI.Draw.designerEmbed`). The embed has
the preview rectangle in points, and the host cell rectangle from the first cell of the preview.
Thus the two corners agree.

The ops of the scene are moved with {name Ideil.Term.ChromeOp.translate}`ChromeOp.translate`. Its
cells are written with {name Ideil.UI.PxFrame.blitCells}`PxFrame.blitCells`, and the cells of the
designer under it stay empty. The resolve with the palette of the scene keeps one palette of the
backend for each frame. Thus a scene in other colors than the window is drawn in its own colors,
while each host pixel keeps the colors of the window.

A live resize runs the live step of `kick`. The scene is composed again at the new size. Its probes,
reach and jobs wait for the next step of the reducer. A pointer action subtracts the origin of the
preview from the point of the event, and asks {name Ideil.UI.Paint.SlotMap.at?}`SlotMap.at?`.

A frame of the designer stays far below the stores of the GUI. The op store has space for
{name}`Ideil.UI.Draw.opStore` ops at the start, and grows to {name}`Ideil.UI.PxFrame.opMax`. The
text of a usual frame is less than {name}`Ideil.UI.Draw.textPool` bytes, and the store takes up to
{name}`Ideil.UI.PxFrame.poolMax`. The tiles are {name}`Ideil.UI.Draw.tileStore`. A test keeps each
scene below 3,000 ops, 48 KiB of text and 48 tiles.

In the terminal and in the GUI drawn in cells, the preview is the cells of the scene, copied with
their palette-relative colors.

A click on the preview selects the slot that controls the element, that is, its owner. Before the
owner job answers, the click selects the slot whose value is drawn. `g` selects the value that the
slot follows. Edits change the recipe of the theme ({ref "arch-ui-themes-recipes"}[Recipes]). They
derive again only the slots that they can reach ({name}`Ideil.UI.ThemeEditor.rederive`).

Two more jobs keep the slow keys of the designer off the main thread. The work of each theme job
runs in its task (`IO.lazyPure`), never in the step that starts it.

{name Ideil.UI.AppJob.themeWork}`AppJob.themeWork` runs {name}`Ideil.UI.ThemeRecipe.work`. This is
`pairUp` and a full derive for the edits that {name}`Ideil.UI.ThemeRecipe.heavy` names. These edits
are the Mode switch, the generation of the other mode, Follow macOS and the contrast level. The job
uses these parts:

* {name Ideil.UI.ThemeEditorState.work?}`ThemeEditorState.work?` holds the edit that is in
  preparation.
* {name Ideil.UI.State.startWork}`State.startWork` starts it.
* `drainPending` applies the keys pressed during the job, in order, after its answer.
* `workMsg` drops a stale answer by `workKey`.

{name Ideil.UI.AppJob.themeMap}`AppJob.themeMap` ({name}`Ideil.UI.ThemePreview.runMap`) decodes the
value probe off the main thread. It does this for a scene that was not shown yet, or after a change
of the value key. The job uses these parts:

* The preview is drawn immediately
  ({name Ideil.UI.ThemePreview.Cache.mapPending}`Cache.mapPending`).
* The answer is taken by `mapDigest`
  ({name Ideil.UI.ThemeEditorState.mapWant?}`ThemeEditorState.mapWant?`, `mapMsg`).
* A press made during the job is kept (`pickWant?`, made by
  {name Ideil.UI.State.pickPending}`State.pickPending`). It selects when the map arrives.

The recipe comes from a third job, {name Ideil.UI.AppJob.themeRecipe}`AppJob.themeRecipe`. `kick`
starts it when the designer shows a theme without a current recipe. The runner of the job gets the
recipe in one of these ways:

* When the theme in use is the theme of the file, it reads the recipe of the theme file
  ({name}`Ideil.Project.ThemeFile.designerRecipe`). One derive reconciles it with the slot lines.
* If not, it takes the own recipe of a preset that has a native recipe, or it fits the theme
  ({name}`Ideil.UI.ThemeSpec.designRecipe`, about 150 ms).

IDEiL keeps the answer, {name Ideil.UI.AppMsg.themeRecipe}`AppMsg.themeRecipe`, only while the theme
that it was made for is still the theme in use ({name}`Ideil.UI.State.recipeMsg`). Until the answer
comes, the source column of the list says `preset`. An edit is kept as data
({name}`Ideil.UI.ThemeRecipe.Edit`, with the colors of a picker drag as one edit). It is applied, in
order, when the recipe arrives. IDEiL does the same with a Save.

The hint row names one time the slots whose line was edited outside the designer. No key of the
designer derives the full theme on the main thread:

* Edits derive again what they reach.
* Fix and undo read the spec that the designer holds.
* A pin calculates the value of its other mode for that slot only
  ({name}`Ideil.UI.ThemeRecipe.styleAt`).

Each edit gives the full window the new theme immediately. Undo, redo and Cancel keep the theme with
its recipe. The designer shows no toast, and its messages go to its hint row.

The Mode switch (`m`, the `Dark|Light` of the toolbar, {name}`Ideil.UI.State.showMode`) is an edit.
It shows the recipe in the other mode, derived in full and applied immediately. When the recipe is
not a pair yet, the switch first generates the other mode (`pairUp`). `o` generates the other mode
again ({name Ideil.UI.ThemeRecipe.Edit.generate}`ThemeRecipe.Edit.generate`).

The Pair view (`P`, the control of the tray) splits the preview region in two parts of the same size
({name}`Ideil.UI.ThemeEditor.pairRects`). The dark mode is on the left. The shown mode keeps
{name Ideil.UI.ThemeEditor.Regions.preview}`Regions.preview` (the pointer actions, the probe line
and the reach). The other mode is in {name Ideil.UI.ThemeEditor.Regions.other}`Regions.other`.

{name}`Ideil.UI.ThemePreview.otherStep` of `kick` draws the scene of the same port with the theme of
the other mode. {name}`Ideil.UI.ThemeEditor.otherSpec` keeps the spec of that mode with the inputs
of the recipe for it ({name}`Ideil.UI.ThemeEditor.inputsFor`). It derives the spec again only where
these inputs changed ({name}`Ideil.UI.ThemeEditor.changedIn`,
{name}`Ideil.UI.ThemeEditor.rederiveSet`).

In the GUI with pixel chrome, the second preview is resolved with the palette of the other mode. It
is embedded as a second frame ({name}`Ideil.UI.Draw.designerEmbeds`), at the size of the first
preview. In the other front ends, its cells are copied into the second region. The tiles of an embed
are cut to its own points, and also to its host cell rectangle
({name}`Ideil.UI.PxFrame.embedTiles`). The grid of a scene can be wider than the points at which it
is composed. Without this cut, a tile of the left scene can go over the right scene.

The macOS appearance that IDEiL follows is state of the app, not of the designer. It has two parts:

* {name}`Ideil.UI.ThemeFollow`: on or off, and a {name}`Ideil.UI.ThemeChoice` for each appearance. A
  choice is a theme, or a recipe shown in the mode of that appearance.
* {name Ideil.UI.State.sysLight?}`State.sysLight?`, the appearance that IDEiL read last.

While the follow setting is on, the GUI loop reads the appearance of the system, at most two times
each second ({name}`IdeilGui.appearanceEvents`,
{name IdeilGui.Backend.systemLight}`Backend.systemLight`). {file}`c/ideil_gui_appear.c` reads the
`AppleInterfaceStyle` of the global preferences, and only reads it. A change joins the events of the
step as {name Ideil.UI.AppMsg.appearance}`AppMsg.appearance`.

{name}`Ideil.UI.State.followSystem` then applies the matching theme. On the tab of the designer that
holds the pair, it uses the Mode switch. If not, it uses the theme of the choice, and each designer
tab that held the pair keeps it in the new mode. The appearance of the window (title bar, web views)
follows the theme.

As in VS Code, a theme that the user picks by hand during the follow becomes the choice for the
current appearance ({name}`Ideil.UI.State.applyTheme`). The command that turns the follow on takes
the pair in use (IDEiL Dark or Light, or a pair of the designer). If there is none, it keeps the
choices, which are Dark 2026 and Light 2026 until the user picks one. A test script simulates the
appearance with the step `appearance light|dark` ({api}`IdeilGui.Script`). This step answers the
read of the loop, and the setting of the system never changes.

The color picker ({name}`Ideil.UI.Picker`) holds a color as hue, saturation and lightness. Thus an
RGB edit round-trips exactly, and a gray keeps its hue. The picker has a hue strip, a saturation and
lightness grid, RGB and hex fields, the style flags, and OK, Cancel and Default. It works by
keyboard, mouse and wheel. It opens in the list column on the selected value (`Enter` on its card).
A save writes the theme file.

In the GUI, the designer is laid out and driven in cells as in the terminal. The pixel chrome draws
each part exactly over the cells that it stands for. Thus presses, the wheel and the pointing hand
keep the cell rules. The `cellAt?` of {api}`Ideil.UI.PxThemeEd` answers nothing, and the canvas
layer of the hit map gives the cell under the point.

{api}`Ideil.UI.PxThemeEd` draws these parts:

* the buttons of the toolbar
* the page pills with their `●N` and `✗N` counts
* the list rows in the UI font
* the card as a widget with its controls
* the seed chips of the tray, and the ladder with its ratios
* the hint row.

The counts and the ratios of the list are calculated one time for each frame (`RatioTable`). This is
one pass over the measured pairs, not one pass for each row.

{api}`Ideil.UI.PxPicker` draws the color picker and the OKLCH strips of the card. There are strips
for lightness, chroma and hue. Each strip is a band of the colors that the component reaches while
the other components stay the same. A press on a strip sets the component, and `◂ ▸` nudge it. The
mouse arm of `ThemeEditor/Keys.lean` handles these presses.

{api}`Ideil.UI.PxThemeSample` draws the pixel layer of the preview, in scene points over the
embedded scene:

* the probe line. It follows `s.hoverPt`. Because it is in
  {name Ideil.UI.PxChrome.ops}`PxChrome.ops`, a pointer move over the preview draws a frame.
* a frame of 1 point around the element under the pointer
* outlines of 1 point around each box of the reach of the selection.

The page pills measure their row with the counts
({name Ideil.UI.ThemeEditor.pills.form}`pills.form`). They show full labels, short labels, or only
the current page between `◂` and `▸`.

The tab of the designer has no editor scrollbar, because its list scrolls itself. In the terminal,
the list scrolls by rows. In the GUI, it scrolls by points, as each list of the app does
({api}`Ideil.UI.RowScroll`). The list keeps the first row and the points of it that are scrolled out
({name Ideil.UI.ThemeEditorState.wheelSub}`ThemeEditorState.wheelSub`). The rows and the card are
drawn moved up by these points.

A press stands for the drawn row under its point, which includes the row shown in part at the foot.
The pointing hand reads the same row from the point of the pointer.

The named targets of the designer ({name Ideil.UI.PxThemeEd.targets}`PxThemeEd.targets`) are these:

* `theme.button:<label>`, `theme.tab:<n>`, `theme.slot:<key>` and `theme.row:seed:<key>`
* `theme.card`, `theme.card.close` and `theme.card.button:<label>`
* `theme.strip:<L|C|h>` (with `.minus`, `.plus`), `theme.seed:<key>` and `theme.ladder:<step>`
* `theme.probe` and `theme.hint`
* on the Check page, `theme.check:<i>`, `theme.check.fix:<i>` and
  `theme.check.button:<depth|fixall|fit>`
* `theme.mode:dark` and `theme.mode:light` of the Mode switch, and `theme.follow`
* `theme.pair` of the tray, and `theme.preview.other` of the Pair view
* `theme.preview:<region>`. The region comes from the region table of the visible scene
  ({name Ideil.UI.Scene.regionsOf}`Scene.regionsOf`), never from the decode. `status bar` is
  `theme.preview:status`.

The probe key `themeslot` names the selection, as the probe line does.

The GUI backend takes its own palette from the theme ({ref "arch-gui-render-palette"}[The Palette]).
The palette has the default text and background, the clear color, the cursor and the sixteen ANSI
colors.

# The Check Page
%%%
tag := "arch-ui-themes-check"
%%%

{api}`Ideil.UI.ThemeCheck` builds page 9 of the designer on the measured pairs
({ref "arch-ui-themes-provenance"}[Paint Provenance]). It is a pure module below the state of the
designer. A measured pair is *judged* against its WCAG 2 target
({name Ideil.UI.Paint.Role.target}`Paint.Role.target`). The ink of a mark slot in cells, a border or
a guide, is a line at 3:1 ({name Ideil.UI.Paint.cellRole}`Paint.cellRole`).

A pair is not judged when the theme does not decide it
({name Ideil.UI.ThemeCheck.kindOf}`ThemeCheck.kindOf`). That is the case for these sides:

* a side that the program in the terminal chose. These are the colors of its output, and a surface
  in an ANSI color (the background swatches that it writes).
* ink drawn in the color of its own surface
* a color that the drawing code calculates
* a fixed color outside the theme
* the own colors of the terminal.

IDEiL knows the own colors of the terminal only when the terminal answered its start-up query.
{name Ideil.UI.ThemeCheck.termColours?}`ThemeCheck.termColours?` holds the answer. `Pair.ratio` and
{name Ideil.UI.ThemeCheck.colours?}`ThemeCheck.colours?` take it as `term?`.

The Check list ({name Ideil.UI.ThemeCheck.failuresOf}`ThemeCheck.failuresOf`) has two parts:

* the judged pairs below their target, distinct by paints and role, worst first
* then the declared pairs ({name Ideil.UI.ThemeRules.failures}`ThemeRules.failures`) of the slots
  that no front end draws, shadows apart.

The `✗N` of the page pills counts the failures of the list whose ink belongs to a slot of the page.
Thus the counts, the list and Fix agree.

Fix ({name Ideil.UI.ThemeCheck.preview}`ThemeCheck.preview`,
{name Ideil.UI.ThemeRecipe.fixOn}`ThemeRecipe.fixOn`) starts from the measured colors. It moves the
channel that the element really draws. The ink of a reversed cell is the background of its slot, so
Fix moves that background ({name Ideil.UI.ThemeRecipe.inkIn}`ThemeRecipe.inkIn`, `setInk`). Fix
changes the slot that owns the ink. Thus an owner at `.default` becomes an override, and the row
says so before Fix applies it.

Fix all ({name Ideil.UI.ThemeCheck.joint}`ThemeCheck.joint`,
{name Ideil.UI.ThemeRecipe.fixJointOn}`ThemeRecipe.fixJointOn`) takes each failing ink one time. It
takes all the judged pairs that the ink draws (failing or not) and its declared failures. Then it
solves one lightness for all of them. It leaves an ink that no single lightness can fix, and the
page tells why ({name Ideil.UI.ThemeCheck.Report.apart}`ThemeCheck.Report.apart`, `reason?`).

The report ({name Ideil.UI.ThemeCheck.Report}`ThemeCheck.Report`) has the list, the Fix of each
failure, and the notes about what is not judged. {name Ideil.UI.ThemeCheck.kick}`ThemeCheck.kick`
builds it. This function runs after {name Ideil.UI.ThemePreview.kick}`ThemePreview.kick` at the end
of the step of the reducer. It runs only while the page is shown, and only when the spec, the probe
keys, the recipe or the depth changed.

Depth (`q`) is the terminal rendition in each front end ({api}`Ideil.UI.ThemeCheck.Depth`). The job
{name Ideil.UI.AppJob.themeDepth}`AppJob.themeDepth` does these steps:

1. It builds each scene for the terminal at its reference size.
2. It decodes the truecolor real frame with both probes into its map.
3. It draws the real spec at 256 or 16 colors.
4. It attributes each element by position through the map.
5. It measures each element with the color that the depth draws
   ({name Ideil.Term.Ansi.quantize}`Ansi.quantize`). The first sixteen entries are the
   `terminal.ansi*` colors of the theme.

An element whose color is not the quantized value of the slot that the map names is the 16-color
border swap. It has the label "16-colour fallback". The preview shows the rendition of the visible
scene at that depth (drawn on the step, one render). Its caption is "as a 256-colour terminal shows
it". No GUI frame is measured at reduced depth, because the GUI never quantizes. There is no view
for color blindness, and `c` says so.

# Sample Scenes
%%%
tag := "arch-ui-themes-scenes"
%%%

The theme designer shows and measures ten built-in states of the full app
({name}`Ideil.UI.Scene.Id`):

* the workbench
* search
* a context menu
* a hover
* completion
* a dialog
* the terminal
* a diff
* the split editor
* Markdown.

{name}`Ideil.UI.Scene.all` holds them in that order. Each {name}`Ideil.UI.Scene.Scene` has these
parts:

* a title
* its minimum sizes
* the regions that it exists for
* a builder from the UI metrics and a size ({name}`Ideil.UI.Scene.Size`: a cell grid, or the
  geometry of a GUI window).

A builder starts from the defaults of the `State` record, never from the state of the user. It does
these steps:

1. It adds its documents, explorer, diagnostics, goals, panels and overlays, by plain fields and by
   the own commands of the reducer ({name}`Ideil.UI.Scene.Build.run`).
2. It lays the state out at the size.
3. It settles the state as the shell does before a frame ({name}`Ideil.UI.Scene.Build.settle`). The
   clock, the pointer, the hover delay, the fading scrollbars and the tooltip are frozen.

Nothing reads a file or a clock. Thus a scene that is built two times draws the same frame. Also, a
scene does not depend on the theme. {name}`Ideil.UI.Scene.themed` gives a built scene a new theme
with `setTheme` only. This gives the same frame as a new preparation of the scene.

The scene library is below the top step of the reducer (`update`). Commands go through
{name Ideil.UI.Command.run}`Command.run`, so the step that refreshes the preview of the designer can
import the library.

The identities and sizes of the scenes are in the module of {name}`Ideil.UI.Scene.Id`, which imports
no `State`. Thus the state of the designer can hold them, and so can the provenance types (below).
`Screen` has no equality, and {name}`Ideil.UI.Scene.frameDigest` and
{name}`Ideil.UI.Scene.sameFrame` compare frames.

{name}`Ideil.UI.Scene.regionsOf` names the regions of a laid-out state, largest first. These are the
cards and panes, each text line of the editor, and then the open overlays. They are in window points
with pixel chrome, and in cells if not. {name}`Ideil.UI.Scene.regionAt?` names a place by the most
specific region that contains it.

Each scene is measured at the reference size ({name}`Ideil.UI.Scene.refSize`). In the GUI, it is the
preview rectangle that the layout of the designer gives in a 1440 × 900 window
({name}`Ideil.UI.Scene.refPreview`). The window has the default font and shows the side bar. This is
the area of the theme editor tab less these parts:

* a list column of 40 cells (with its divider)
* two header rows, four tray rows, one hint row and one probe row.

The result is 887 × 648 points, with a host cell rectangle of 122 × 36 cells. A scene laid out as
its own window at that size has a grid of 114 × 32 to 115 × 34 cells, in the host rectangle. In the
terminal and in the GUI drawn in cells, the reference size is 96 × 28 cells.

The minimum sizes of a scene ({name}`Ideil.UI.Scene.Scene.fits`) are where each region that it
exists for is present and in the window, for each axis. The workbench needs 613 points at a height
of 900, and 183 points at a width of 1440. In the terminal, it needs 100 × 13 cells (the explorer
needs 100 columns). The point layout hides no pane when there is not enough room. Thus, in a
narrower window, the panes go past the right edge, and the explorer does not close.

# Paint Provenance
%%%
tag := "arch-ui-themes-provenance"
%%%

IDEiL reads what paints each element of a scene from the own drawing code of the app, never from a
second copy of its rules. The scene is drawn three times, and the frames are compared element by
element (cells and pixel-chrome ops, never pixels). There are two probes:

* The *value probe* ({name}`Ideil.UI.Paint.valueProbe`) gives each explicit `.rgb` slot channel a
  unique code color. It keeps each `.default`, each palette-relative color and each flag.
* The *owner probe* ({name}`Ideil.UI.Paint.ownerProbe`) codes each slot channel.

The codes ({name}`Ideil.UI.Paint.codes`) have these properties:

* They are on a coarse lattice, away from each constant that the painters draw.
* No two codes mix to a third under the hover tint of the tab.
* The drawing code tests some channels for light or dark ({name}`Ideil.UI.Paint.sideSites`). A code
  of such a channel answers the test as the real color does.

Thus the probe frames have the shape of the real frame: the same glyphs, flags, op geometry, text
and tiles ({name}`Ideil.UI.Paint.shapeError?`).

{name}`Ideil.UI.Paint.decode` names the value that is drawn ({name}`Ideil.UI.Paint.Source`). A code
decodes to its slot channel. IDEiL accepts it only if the real value of that channel, resolved as
the GUI backend resolves it, reproduces the real element (substitution). If not, the element is a
known site ({name}`Ideil.UI.Paint.KnownSite`). The known sites are these:

* the hover tint of the tab
* the lighter band of the hover
* the unblend of the scroll slider
* translucent ops
* shadows
* constants
* the colors of the program in the terminal
* `readable`. This is the white or black that the text of a control gets when the theme gives it no
  text color. {name}`Ideil.UI.ThemePalette.controlText` chooses by
  {name}`Ideil.UI.ThemePalette.readableOn` and `controlRatio`.

An outline can be drawn apart from the fill under its center. Its surface is what is under the
middle of its left edge. The line of a frame is judged on the cell under the middle of its left
edge.

In the GUI, the colors are resolved with the palette of the backend. For this reason, the palette is
in the UI core ({name}`Ideil.UI.ThemePalette.ofTheme`, {name}`Ideil.Term.Screen.resolve`). The
terminal compares colors as they are, because its own palette is not known.

{name}`Ideil.UI.Paint.decodeOwners` names the owner. This is the first slot that the drawing code
consulted, whose edit takes the element over. On Dark 2026, an identifier is drawn as `editor.text`
and owned by `token.ident`. In the GUI, the status band is the window shell, `chrome.titleBar`.

The result is a {name}`Ideil.UI.Paint.SlotMap`. It gives these items:

* what paints a point or a cell
* the regions that a slot owns
* the foreground and background pairs that the scene really draws
  ({name}`Ideil.UI.Paint.SlotMap.pairs`).

The contrast of a pair is calculated from its provenance under the current spec
({name}`Ideil.UI.Paint.Pair.ratio`). Thus a color edit that changes neither probe key
({name}`Ideil.UI.Paint.valueKey`, {name}`Ideil.UI.Paint.ownerKey`) scores each pair again without a
draw. The places where an edit of a slot shows are measured, not read from owners. The scene is
drawn with only that slot nudged ({name}`Ideil.UI.Paint.nudge`), and the frames are compared
({name}`Ideil.UI.Paint.diffBoxes`).

The terminal draws some sides in its own colors. These are `termDefault` and `termAnsi`, and, in the
terminal, a slot whose value is the default or one of the 16 entries. Such a side has a color only
when the terminal answered the start-up query ({ref "arch-term-input"}[Input Decoding]).
{name Ideil.UI.State.termColors?}`State.termColors?` holds the default foreground and background of
the terminal and its 16 entries, as palette words. An entry without an answer is 0.

The designer gives this value to {name}`Ideil.UI.Paint.Pair.ratio` as `term?`, in the terminal only
({name}`Ideil.UI.ThemeEditor.renditionTerm`). The pair scoring in `kick` folds it into the key under
which the ratios were scored. Thus the answer scores each pair again when it arrives. The scoring
also records if a ratio exists only because of the answer
({name}`Ideil.UI.Paint.Pair.termMeasured`). The card, the probe line and the toolbar then mark those
figures with {name}`Ideil.UI.ThemeEditor.termMark`. Without an answer, they stay not measurable.

The information diagnostic of the editor colors again the cells whose foreground no earlier layer
set (no token color, abbreviation or formula error). It decides by where the color came from, not by
a comparison with the color of the editor text. Thus a token with exactly the color of the text
keeps its color, and the substitution of the decode holds on each theme.

# Slots Waiting for a Feature
%%%
tag := "arch-ui-themes-drawn"
%%%

The theme file, the designer and the VS Code mapping know each VS Code color role that IDEiL maps.
This includes the roles of elements that IDEiL does not have. A slot is drawn where its element
exists. The default behavior of VS Code is the reference for when it shows
({file}`docs/design/theme-designer.md`). These elements exist:

* the outline of the current line. In the GUI, it shows while nothing is selected. Where the theme
  gives the line a background, it is in the own color of the line, as in the presets of VS Code.
* the active indent guide
* the outline of the bracket pair
* the other occurrences of the selected text
* the selection of an editor without the focus
* the blanks of the selection, shown as `·` in the GUI
* the hovered word
* the changed text in a diff line
* the default colors, selection and block cursor of the terminal panel
* the git colors of the file tree
* the section headers of the side bar
* the error, warning and prominent items of the status bar
* the scroll shadow of the editor
* the group separators of the context menu
* the group labels of the quick pick.

Each of these elements is in a built-in scene. Thus the preview of the designer shows it, and a
click on it names it. Painters take these colors from the theme by slot, never by a comparison of
colors. An outline that a theme leaves unset is drawn in the color of the surface under it. Thus the
shape of the frame does not depend on the theme, and the pairs skip ink drawn in the color of its
own surface.

Seventeen slots wait for a feature that IDEiL does not have. They stay undrawn, because a part of a
feature is worse than none. These slots are for:

* the peek view (five slots)
* sticky scroll
* code lens
* rulers
* the symbol-occurrence highlight of the language server
* dropdown controls (two slots)
* the header of the notification center
* hint diagnostics
* ignored files in the explorer
* the borders that VS Code draws only in its classic layout. These are the borders of the title bar,
  of the status bar and of the active item of the activity bar. IDEiL follows the modern layout, in
  which VS Code hides them.

# Testing
%%%
tag := "arch-ui-themes-tests"
%%%

The unit suite checks these properties:

* the round trip of each preset through the text format
* that the projected Dark+ is equal to the hand-written record
* the quantization for small terminals
* the blending
* the color conversions of the picker, and its keys
* the generated Markdown table against {file}`docs/THEMES.md`.

The GUI suite checks these properties of the slots:

* The tabs of the designer partition the slots.
* Each foreground has a surface.
* The undrawn slots are the ones that {file}`docs/THEMES.md` lists.
* Each slot that a pixel painter reads counts as drawn by the GUI.

For recipes, the GUI suite checks these properties:

* Each slot has a rule, and the links make no cycle.
* Fit then derive reproduces each preset exactly, and derive then Fit returns the recipe.
* The `#@` lines round-trip.
* Each declared pair of IDEiL Dark and IDEiL Light meets its target.
* A change of one seed changes exactly the slots that it feeds.
* The Fix.

For the theme file, it checks these properties:

* Print then parse is the identity on the recipe.
* A file without recipe lines reads unchanged.
* An edited slot line wins.
* Hostile `#@` lines are rejected one by one.

For the recipe of the designer, it checks these properties:

* The recipe comes from its job, with stale answers dropped and earlier edits and saves applied.
* Save and a restart keep the seeds, pins, links and overrides (also through the pty harness).
* Fix on seeded pairs reaches the target or says that it cannot, by lightness only and never on a
  pin.
* `a` leaves no failure on the pages of Dark 2026 that Fix can remove.
* The cost on the main thread of each key and click of the designer, under the timing lock.

For the Check page, it checks these properties:

* The list is the judged failing measured pairs, worst first, then the declared pairs.
* `a` leaves nothing on the pages of Dark 2026 that Fix all can fix, and says why for what it
  leaves.
* Fix on a default color and on a reversed cell.
* The 16-color fallback label.
* The depth view in the pixel GUI.
* IDEiL Dark and IDEiL Light have no failure in any front end.
* The page by mouse.

For the pair, it checks these properties:

* A generated mode meets each target that the shown mode meets, in both directions, for the fit of
  each preset. With a pinned surface, only what no lightness can meet next to it is lost.
* A pair and its follow flag survive the file, and a file without them reads as one mode.
* The previews of the Pair view are one scene with the theme of each mode.
* An edit of what only one mode has does not change the other preview. A shared seed changes it as a
  full derive does.
* The second embed changes no host cell or tile, and no embedded tile goes past its embed.
* The read of the loop applies the matching mode, and reads nothing while the follow is off.
* A pick by hand during the follow (the rule of VS Code).

{file}`tests/scenarios/theme_pair.txt` and the hidden {file}`tests/gui/theme_pair_follow.txt` (with
the `prefers-color-scheme` of a web page) do the same steps.

For VS Code theme files, it checks these properties:

* the reader for comments and trailing commas
* the counts and colors of a synthetic fixture, calculated by hand. The fixture has an include in a
  subfolder, alpha blending, token rules by prefix and through the fallbacks, and `.default` where
  unset.
* Each preset survives export and import slot for slot, and a second export gives the same bytes.
* Hostile includes, links, big files and deep nesting are refused.
* the refusals of the export
* the commands and their path picks
* the preview. It is shown before it is accepted, with no recipe job during the preview. Cancel, a
  close of the tab and a theme picked in another place leave everything as it was. Accept gives the
  fitted recipe exactly.

{file}`tests/scenarios/theme_import.txt` and the hidden {file}`tests/gui/theme_import.txt` (with
`theme_import_restart.txt`) do the same steps. The fuzz target `theme-import` checks the import on
hostile files: no panic, no request outside the folder, and export then import is the identity. The
fuzz stage reads random and hostile `#@` lines and full theme files. The `theme-sync` gate generates
the VS Code tables again, and GUI scripts check colors in real frames.

For the sample scenes, it checks these properties:

* Each scene builds two times to the same frame in both front ends.
* The reference size, and the grids in the host rectangle.
* Each minimum size against its neighbor below.
* A new theme on a built scene is equal to a new preparation, for some presets.
* The terminal scene draws all sixteen ANSI foregrounds.
* Each scene renders at 80 × 24.
* The import closures of the scene identities and of the color picker hold no `State` module.

For provenance, it checks these properties on the ten scenes and on the full windows of the matrix
of the hit path. It checks them in the GUI with and without pixel chrome, and in the terminal.

* The probe frames keep the shape of the real frame.
* Each attributed element passes substitution, and each other element is a known site.
* Each element drawn in a kept default or ANSI color has an owner.
* An element that a slot owns changes when only that slot is nudged.
* The elements that a nudge changes are exactly those that the value map gives that slot.
* The slots measured as drawn are the slots of {name Ideil.UI.ThemeSlot.drawnIn}`ThemeSlot.drawnIn`
  (apart from a table of states that no scene shows).
* The terminal at 256 and 16 colors shows the quantized slot colors.
* The ratio of a pair from provenance is equal to the ratio of a new render.
* The information recolor changes no frame of any preset ({file}`tests/digests/frame-digests.txt`).

The stub suite runs the guards. As units of its shards, it also runs the provenance checks on the
quick-gate presets of each test. These are `ThProv.runAll` and the suites of the designer in
{file}`LeanTests/Gui.lean`. `IDEIL_THEME_SUITES_ONLY=1` runs them alone. The `th-provenance` row of
{file}`scripts/accept.sh` runs them on each preset.

For the header, it checks these properties ({file}`LeanTests/ThHeader.lean`,
{file}`tests/scenarios/theme_designer_header.txt`, the hidden {file}`tests/gui/theme_header.txt`):

* From 80 to 200 columns, and in the GUI from 640 to 2560 points, each toolbar item is drawn whole.
* A wider window never shows less.
* The filter and the Contrast control work by keys and presses.

It also checks each budget at both sizes, under the timing lock ({file}`LeanTests/ThBudget.lean`).

# Modules
%%%
tag := "arch-ui-themes-modules"
%%%

: {api}`Ideil.UI.Theme`, {api}`Ideil.UI.ThemeSlot`, {api}`Ideil.UI.ThemeSpec`

  * the record that the views draw with, and the severities
  * the slots, their groups, keys and designer metadata
  * specs, the presets and the text format.

: {api}`Ideil.UI.ThemeVsCode`

  The generated VS Code tables.

: {api}`Ideil.UI.ThemeRules`, {api}`Ideil.UI.ThemeRecipe`

  * the rule table, seeds, ladder and tiers, and the declared contrast pairs
  * recipes, derive, Fit, the edits, the `#@` lines and the own presets of IDEiL.

: {api}`Ideil.UI.ThemeEditor`, {api}`Ideil.UI.ColorPicker`, {api}`Ideil.UI.RunTheme`

  * the theme designer tab and its drawing
  * the color picker and the state of the designer
  * the theme commands and the default preset of the shells.

: {api}`Ideil.Project.ThemeImport`, {api}`Ideil.UI.ThemeImportReport`,
  {api}`Ideil.UI.ThemeEditor.Import`

  * VS Code color theme files, read and written through the slot map
  * the counts of an import, and the import that the designer previews
  * the import preview of the designer, Accept and Cancel.

: {api}`Ideil.UI.ThemeEditor.Layout`, {api}`Ideil.UI.ThemeEditor.Edit`,
  {api}`Ideil.UI.ThemeEditor.Pages`, {api}`Ideil.UI.ThemeEditor.Preview`,
  {api}`Ideil.UI.ThemeEditor.List`, {api}`Ideil.UI.ThemeEditor.Card`,
  {api}`Ideil.UI.ThemeEditor.Header`, {api}`Ideil.UI.ThemeEditor.Tray`,
  {api}`Ideil.UI.ThemeEditor.Keys`

  * the regions of the designer
  * its edits (recipe, partial derive, undo)
  * pages and counts
  * the preview, the pointer actions and the probe line
  * the list column, the card and the header
  * the tray and the hint row
  * keys and mouse.

: {api}`Ideil.UI.ThemeCheck`, {api}`Ideil.UI.ThemeCheck.Depth`, {api}`Ideil.UI.ThemeEditor.Check`

  * the contrast check (which pairs are judged, the Check list, Fix and Fix all, the report, with no
    `State`)
  * the work of the depth job, the step of the Check page and the depth answer
  * the rows, keys and Fix of the Check page.

: {api}`Ideil.UI.ThemePreview.Cache`, {api}`Ideil.UI.ThemePreview.Kick`

  * the cache of the preview (no `State`)
  * the step of the reducer that fills it, and the work and answers of the owner and pair jobs.

: {api}`Ideil.UI.Scene.Id`, {api}`Ideil.UI.Scene.Build`, {api}`Ideil.UI.Scene`

  * the identities, sizes, boxes and frame digests of the scenes (no `State`)
  * the pure building steps
  * the scene table, the regions, the reference size, the minimum sizes and the new themes.

: {api}`Ideil.UI.Scene.Workbench`, {api}`Ideil.UI.Scene.Search`, {api}`Ideil.UI.Scene.Menu`,
  {api}`Ideil.UI.Scene.Hover`, {api}`Ideil.UI.Scene.Completion`, {api}`Ideil.UI.Scene.Dialog`,
  {api}`Ideil.UI.Scene.Terminal`, {api}`Ideil.UI.Scene.Diff`, {api}`Ideil.UI.Scene.Split`,
  {api}`Ideil.UI.Scene.Markdown`

  One builder for each scene.

: {api}`Ideil.UI.Paint.Types`, {api}`Ideil.UI.Paint.Probe`, {api}`Ideil.UI.Paint.Decode`,
  {api}`Ideil.UI.Paint.Pairs`, {api}`Ideil.UI.ThemePalette`

  * paint provenance: the types that the state of the designer holds (no `State`)
  * the probe specs and their codes, the decode, the owner column and the reach
  * the pairs and their ratios
  * the GUI palette.

: {api}`Ideil.UI.PxThemeEd`, {api}`Ideil.UI.PxPicker`, {api}`Ideil.UI.PxThemeSample`

  * the designer in pixels over its cells: toolbar, pills with their counts, list, card, tray and
    hint row
  * the picker and the OKLCH strips of the card
  * the probe line and the outlines of the preview.

: {api}`Ideil.UI.Draw.Frame`, {api}`Ideil.UI.Draw.Embed`

  * the frame of the window as one pure function, with the store sizes of the GUI
  * the preview of the designer as an embedded frame.
