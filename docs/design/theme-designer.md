# Themes and the theme designer

Every colour IDEiL draws comes from one value in the state, the theme. A theme is data: a style for each of 190
named *slots*, which can be written to a text file, generated from VS Code's own themes, derived from a short
*recipe* of seeds and rules, and edited in the *theme designer*, a tab that previews the whole app as the app
itself draws it and measures the contrast of every colour pair the app really draws. This note covers the theme
model, the designer, and the machinery that tells the designer which slot paints what (*paint provenance*).

Where the parts live:

- The model: `Ideil/UI/Theme.lean` (the record the views read), `Ideil/UI/ThemeSlot.lean` (the slots and their
  metadata), `Ideil/UI/ThemeSpec.lean` (specs, presets, the text format), `Ideil/UI/ThemeVsCode.lean`
  (generated VS Code tables), `Ideil/Core/Color.lean` (the colour science), `Ideil/UI/ThemeRules.lean` and
  `Ideil/UI/ThemeRecipe.lean` (rules, recipes, derive, Fit, the edits), `Ideil/Project/ThemeFile.lean`
  (`theme.conf` with its recipe lines), `Ideil/UI/RunTheme.lean` (the commands and the default preset).
- The designer: `Ideil/UI/ThemeEditor.lean` and `Ideil/UI/ThemeEditor/*.lean`, the colour picker and the
  designer's state in `Ideil/UI/ColorPicker.lean`, the preview's cache and step in `Ideil/UI/ThemePreview/`,
  the pixel layer in `Ideil/UI/PxThemeEd.lean`, `PxPicker.lean`, `PxThemeSample.lean`.
- The sample scenes: `Ideil/UI/Scene.lean`, `Ideil/UI/Scene/*.lean`.
- Paint provenance: `Ideil/UI/Paint/Types.lean`, `Probe.lean`, `Decode.lean`, `Pairs.lean`, and the GUI palette
  in `Ideil/UI/ThemePalette.lean`.
- The Check page: `Ideil/UI/ThemeCheck.lean`, `Ideil/UI/ThemeCheck/Depth.lean`, `Ideil/UI/ThemeEditor/Check.lean`.
- The compositor: `Ideil/UI/Draw/Frame.lean`, `Ideil/UI/Draw/Embed.lean`.
- VS Code theme files: `Ideil/Project/ThemeImport.lean`, `Ideil/UI/ThemeImportReport.lean`,
  `Ideil/UI/ThemeEditor/Import.lean`.
- The terminal's colours: `Ideil/Term/ColorQuery.lean` and the decoder's string arm in `Ideil/Term/Input.lean`.
- The generator and its gate: `scripts/gen-theme-vscode.py`, `vendor/vscode-theme/`.

The maintainers' reference (presets, file format, keys, metadata, recipe lines) is `docs/THEMES.md`; the
architecture chapter is `manual/Manual/Architecture/UiThemes.lean`; the user guide's chapter is
`manual/Manual/Guide/Themes.lean`. The default theme, Dark 2026, and where its values come from are in
`chrome.md`.

## The problem

1. One theme must serve two front ends (the macOS app, which draws 24-bit colour with alpha in its pixel chrome,
   and the terminal editor, which may have 16, 256 or 24-bit colour) and every tab and pane at once.
2. VS Code's themes are the reference. Their colours must be taken from VS Code's published defaults, not typed
   in, and a VS Code update must not change IDEiL silently.
3. A user designing a theme should see the whole app, not a sample text, and point at any element to find the
   slot that controls it. That answer must come from the app's own drawing code, not from a second description
   of it that can drift.
4. Contrast must be measured on the pairs the app really draws, judged against WCAG 2 targets, and fixable with
   one key, changing as little as possible.
5. A theme should be designable as a few seed colours with rules, in a light and a dark mode at once, and any
   existing theme (VS Code's included) must be turnable into such a recipe without changing a colour.
6. `theme.conf` must stay readable by an IDEiL that knows nothing of recipes, and a hand edit of either part must
   be understood. A theme file, a VS Code theme file and a terminal's answers are untrusted input.
7. The designer must stay responsive: a colour edit adds at most a few milliseconds to a step, also at
   2560 × 1440 points.

## The design

### The theme as data

`Ideil.UI.Theme` is the record the views and painters read: a `Style` per role and a few functions (a token's
style, a diagnostic's, a message's). The state holds one theme for every tab and pane (`State.theme`); a theme
change replaces it and asks both shells to repaint everything.

`ThemeSlot` is the list of named colour roles in groups (Editor, Tokens, Semantic, Chrome, Infoview, Panel,
Diagnostics, Git, Terminal); its constructor order is the file's and the designer's order, so a slot added later
is appended to its group. A `ThemeSpec` gives every slot a style, a name and the GUI's corner radius;
`Theme.ofSpec` builds the record for the terminal's capabilities, quantising colours for 16- and 256-colour
terminals (`Ansi.quantize`; the GUI and 24-bit terminals keep them). Colour-only slots read one component: the
background of the `*Bg` slots, the foreground of the line colours. When `editor.text` has explicit colours (Light+
for instance), `Screen.fillDefaults` paints every cell still at the default colours with them, so no pane shows
the terminal's own background.

The text format (`ThemeSpec.toLines`, `ofLines`) is one `key = value` per line; a style is colours (`#rrggbb`,
`idx:N`, `std:N`, `bright:N`, `default`) and flags (`bold italic underline reverse`). Unknown keys and words are
ignored and missing slots keep the base spec's style, so an old or three-line file still reads; for every
complete spec `ofLines ∘ toLines` is the identity.

The presets are specs. Dark+ is *projected* from the hand-written `Theme.dark` (`ThemeSpec.ofTheme`), so building
the record from the preset gives the hand-written record back field for field, and no colour value exists twice.
Dark 2026, Dark Modern and Light 2026 are built from the generated VS Code tables, plus the terminal's variant of
Dark 2026 and IDEiL's own IDEiL Dark and IDEiL Light, which are a recipe derived in its two modes. Which preset a
shell starts with depends on what it can show (`State.darkPreset`); `theme.conf` or `IDEIL_THEME` names another.

### Slot metadata

`ThemeSlot.info` gives every slot, on one line of one match, what the designer needs: its tab
(`ThemeSlot.Tab`: Editor, Syntax, Workbench, Widgets, Status and Git, Info and Panel, Terminal; Palette and Check
hold no slot), its subheading, what it paints (`Paints`: text, a mark, a surface, text or a mark on its own
surface), the surfaces its foreground is drawn on (the usual one first), and the front ends that draw it
(`FrontEnd`: the GUI with its pixel chrome, the GUI in cells with `IDEIL_PX_CHROME=off`, the terminal). One table
with projections keeps all facts about a slot in one place. Text and marks are distinguished because their WCAG
targets differ (4.5:1 and 3:1). Three front ends are needed because the painters differ between all three: the
pixel chrome replaces the cell tab strip, the panel edge and the find edge; the GUI in cells keeps them; the
terminal draws its own borders. A slot read only as the fallback of another (`chrome.tabActiveBg` under an unset
`chrome.widget`) counts as drawn, since a theme that leaves the first slot `default` shows it. The facts were read
off the painters, not the docstrings, and the GUI suite re-checks the pixel half: every slot a `Px*` painter or the
palette reads must count as drawn there.

### The colour core

`Ideil/Core/Color.lean` is pure arithmetic in the Core layer (no `Lean.*` import), so every layer above can use it:
8-bit sRGB (`Rgb`, three `UInt8`, so "inside 0..255" holds by construction), linear light, OKLab and OKLCH,
gamut mapping by CSS Color 4's chroma reduction (a bounded loop of at most 64 halvings, the result clamped into
`[0, 1]`, so it is inside sRGB for every input, `NaN` included), the WCAG 2 luminance and contrast ratio, and
`solveL`: for a hue and chroma, the lightness whose *rounded 8-bit* colour reaches a contrast target against a
background, on a given side of it (`Dir.lighter`, `Dir.darker`; `Dir.toward` picks the side with more room). The
bisection keeps the invariant that the end farther from the background meets the target, so `Solved.ok` always
meets it after rounding, and `Solved.unreachable` names the side's extreme with its ratio. `Rgb.hex` writes
`#RRGGBB` in upper case, as the theme file does; hex is parsed only by the theme file's own parser.

The module holds the machinery for simulating colour-vision deficiencies (`Mat3`, `simulateWith`) but no matrices:
`cvdMatrix?` answers `none` for every kind, because the published matrices come without stated terms of use.
The designer has no colour-blindness view; its `c` key says so.

### Rules, recipes, derive and Fit

A `ThemeRecipe` is a theme as a design: twelve seeds (`ThemeRules.Seed`: the background, one per mode, and
eleven hues, among them the accent, error, warning, info, success and the token colours), three controls
(`contrast` Normal or High, `tint`, `spread`), overrides per mode, pins and links. `ThemeRules.rule` gives every
slot a written rule for its foreground and its background (`Rule`): a step of a neutral ladder (`Step`, each a
WCAG ratio from the background, scaled by `spread`), a neutral text tier (`Tier`, with a design ratio and a WCAG
minimum) solved on every surface the slot is drawn on, a seed in a tier, a solid fill that carries white text, a
seed's tint at a ladder step, a link to another slot, a fixed colour, the default, or one rule per mode. The
targets are contrast ratios rather than fixed lightness steps because a step's contrast would otherwise change
with the background.

- **Seeds are exact.** Each seed has an anchor slot (`Seed.anchor`) whose rule keeps it as picked wherever it
  meets its target in the recipe's native mode, so Fit reads a seed off its anchor and derive-then-fit gives the
  seeds back exactly. In the other mode a seed keeps its hue and chroma and its lightness is solved so that it
  keeps the contrast it had on the native background, so one recipe gives both modes.
- **Text on a tinted surface** is solved against the tint's ladder step times 1.05, a neutral at least as hard as
  any tint of that step, so a change of a seed's hue changes exactly the slots it feeds (`ThemeRules.feeds`) and
  not the text around them.
- **Out of reach.** Where a design ratio cannot be met but white (or black) meets the minimum, the colour is solved
  to 97 % of the extreme's ratio, keeping its hue.
- **Edits** are functions on recipes: an override is a slot's whole style in one mode; a pin captures the present
  value in both modes as overrides that Fix never moves; a link makes a slot follow another's colours, refused when
  it would make a cycle (`link?`); reset removes the override and the pin.
- **Derive** (`ThemeRecipe.derive`) evaluates the table into a full spec in either mode, backgrounds first, then
  foregrounds along the links. It solves each distinct rule and surface once (`memoOf`) and shares the solves over
  `memoTasks` (4) tasks; the result is the same as solving them one by one.
- **Fit** (`ThemeRecipe.fit`) turns any spec into a recipe: seeds from the anchors, controls by a coordinate search
  over a grid starting from the defaults (depending only on the seeds and the spec, so fitting is idempotent), then
  overrides, backgrounds first, in link order, so a slot that follows an overridden slot needs none; a link to an
  equal slot replaces an override where it reproduces the slot exactly; a last pass overrides whatever still
  differs. `derive (fit sp m) m` equals `sp.complete` on each of the ten presets it is tested on
  (`LeanTests/ThRecipe.lean`); the last pass is there to make it hold for every spec, which is not proved. The shipped VS Code presets fit to 110 to 144
  overrides, IDEiL Dark to none. Fit keeps the contrast level it was asked with.
- **IDEiL Dark and IDEiL Light** are the default recipe in its two modes. Every declared pair of both (each
  foreground against every surface `surfaces` lists) meets its target, except the two shadows, which no colour
  below a dark background can make 3:1. Lines, guides and borders reach 3:1 there, so they are more visible than
  VS Code's.

### The recipe in `theme.conf`

The recipe is kept as `#@` lines after the full slot lines; a reader that does not know them skips them as
comments (`docs/THEMES.md`, "Theme recipes", has the grammar). The slot lines stay authoritative, because an IDEiL
that knows no recipe, or a hand edit, writes only them:

- **Load** (`ThemeFile.ofText`, `reconcile`): a slot line that disagrees with what the recipe derives in its shown
  mode becomes an override (seeds kept, no link inferred) and its slot is listed as edited outside; an override
  of a surface can move a slot solved on it, so reconciling repeats (at most four passes) until the recipe
  derives the slot lines exactly. Re-fitting the whole recipe would move seeds for one edited line; dropping
  the recipe would lose the design for one colour; both were rejected.
- **The digest line** `#@ digest = <slots> <recipe>`, the last `#@` line, holds two 64-bit FNV-1a digests: of the
  slot colours and of the recipe's lines as printed (`ThemeFile.digestLine`). It tells three cases apart without a
  derive: only the recipe edited (the recipe wins, the theme is derived from it, `Contents.recipeEdited`), only the
  slots edited (they win as overrides), both edited (the slots win and the launch message says so,
  `Contents.bothEdited`). A missing or unreadable digest means "edited". The line is written only when the
  reconciled recipe derives exactly the slot lines, so an unedited file is never taken for an edited one.
- **Hostile lines** are rejected by the file reader, before the recipe reader sees them, each by its number in one
  launch message: longer than `maxRecipeLine` (512) characters, holding a control character (C0, DEL, C1), a line
  or paragraph separator or a bidirectional or invisible character (`hostileChar`), past `maxRecipeLines` (4096),
  or not understood. Names are cleaned on read and on write (`cleanName`: those characters removed, at most
  `maxName` (256) characters), so a name typed in the designer reads back the same. Without `#@ recipe 1` a file
  has no recipe and its `#@` lines are plain comments.
- **Reading and writing**: start-up reads the file once through the settings folder's bounded reader (a regular
  file, at most 4 MiB, UTF-8, links resolved first; otherwise `theme.conf not read: <why>; the default theme is
  used`) and does not derive; the recipe is read when the designer opens. Save writes the slot lines, then the
  whole recipe and the digest, to a temporary file beside it, flushed and renamed into place, mode 0600. The
  designer's Save and *Preferences: Save Theme* write the same: the recipe a designer tab holds for the theme in
  use, else the one the designer would open with (`ThemeFile.saveRecipeFor`: the file's own when its slot lines are
  the theme's, else a fit, in the save job). `IDEIL_THEME=off` writes nothing.
- A recipe made in both modes adds `#@ pair = on`; one that follows the macOS appearance `#@ follow = on`; a recipe
  of one mode writes neither, so its file is byte for byte that of a one-mode recipe.

### The designer

*Preferences: Color Theme Editor* opens a read-only tab whose buffer holds one line per slot (the caret's line is
the selection), drawn in cells in every front end. Its regions (`ThemeEditor.regions`) are a toolbar row and a row
of page pills with their `●N` (slots the last edit changed on that page) and `✗N` (contrast problems) counts, a
39-cell list column with the selection's card under its row, the preview beside it with a probe line under it,
a tray of seeds and the ladder, and a hint row. Below a 60 × 16-cell preview (640 points in the GUI) the list
fills the body and `v` swaps it for the preview. The keys are listed in `docs/THEMES.md`; in the GUI
`PxThemeEd` draws every part over exactly the cells it stands for, so presses, the wheel and the pointing hand
keep the cell rules, and its list scrolls by points.

- **The toolbar keeps one row at every width** (`ThemeEditor.squeezes`): a fixed order of steps, each shortening an
  item or dropping the least important one (the counts; the terminal note; Undo, Redo, Cancel and Follow macOS,
  whose keys stay; the Contrast control, `C` stays; the word Mode; `● edited` to `●`; the name loses whole words
  with `…`; then the note and the name). In the GUI each part is measured in the UI font, so no text is ellipsised
  or overlaps.
- **The filter** (`/`) keeps, on every page, the rows whose slot key, heading, group or VS Code key (a seed's name
  or group; a Check failure's ink, surface or place) contains the text; the pills count what it keeps.
- **The Contrast control** is the recipe's level: the rules solve for its targets, and the counts, the Check page,
  Fix and the card judge against it. Normal is text 4.5:1, large text and marks 3:1; High is text 7:1, large
  text and marks 4.5:1.
- **The colour picker** holds a colour as hue, saturation and lightness in floating point, so an RGB step
  round-trips exactly (with whole-percent HSL a ±1 step can round back to the same colour) and a grey keeps its
  hue: a hue strip, a saturation and lightness grid, RGB and hex fields, the flags, OK, Cancel and Default, by
  keyboard, mouse and wheel. The card adds OKLCH strips (`PxPicker`). A picker's live edits share one undo entry.
- **Pointing**: a click on the preview selects the slot that controls the element (its owner, below; until the
  owner job answers, the slot whose value is drawn); `g` goes to the value it follows. The selection's *reach*, the
  elements that change when it alone is nudged, is outlined in the preview.
- **Edits re-derive only what they reach** (`ThemeEditor.rederive`): a seed's users, or the edited slot, closed
  under what a slot is read from (the rule table's and the recipe's links, the surfaces its text is solved on). A
  test compares the partial result with a whole derive for every seed and a set of slot edits.
- **The recipe comes from a job** (`AppJob.themeRecipe`) whenever the designer shows a theme without one: the
  theme file's recipe when the theme in use is the file's, else IDEiL Dark's or Light's own, else a fit. Its
  answer is kept only while that theme is still in use. Until it arrives, every edit is kept as data
  (`ThemeRecipe.Edit`, a picker drag as one) and applied in order when it does, and so is a Save. The designer's
  messages go to its hint row, never to a toast.

### Sample scenes

The preview and the measurements use ten built-in whole-app states (`Scene.Id`: workbench, search, a context
menu, a hover, completion, a dialog, the terminal, a diff, the split editor, Markdown). A builder starts from the
`State` record's defaults, never from the user's state, adds documents, an explorer, diagnostics, goals, panels and
overlays through plain fields and the reducer's own commands (`Command.run`, so the scene library sits below the
reducer's top step and the designer's step can import it), lays the state out at a size and settles it with the
clock, the pointer, the hover delay, the slider fades and the tooltip frozen. Nothing reads a file or a clock, so a
scene built twice draws the same frame, and `Scene.themed` re-themes a built scene with `setTheme` alone. A
scene's identity module imports no `State`, so the designer's state and the provenance types can hold it.
`Scene.regionsOf` names the regions of a laid-out state, largest first (cards, panes, each text line, the open
overlays), so the most specific region containing a point names it (`Scene.regionAt?`).

The reference size (`Scene.refSize`) is where every scene is measured. In the GUI it is the preview rectangle the
designer's layout gives in a 1440 × 900 window with the default font and the side bar shown: 887 × 648 points, a
host rectangle of 122 × 36 cells; laid out as its own window there, a scene has a grid of 114 × 32 to 115 × 34
cells. In the terminal and the GUI in cells it is 96 × 28 cells. A scene *fits* a size when every region it exists
for is present, not empty and inside the window; its minimum per axis is the size from which it fits at every
larger size up to the reference (the workbench: 613 points wide at a height of 900, 183 high at a width of 1440;
100 × 13 cells in the terminal, where the explorer needs 100 columns). The point layout hides no pane for lack of
room, so below the minimum the panes run past the window's right edge.

### Paint provenance

What paints each element of a scene is read from the app's own drawing code: the scene is drawn three times and
the frames are compared element by element (cells and chrome ops, never pixels). This is the only description of
which slot paints what, so there is no second description to drift from the painters.

- **The value probe** (`Paint.valueProbe`) gives every explicit `.rgb` slot channel a unique code colour and keeps
  every `.default`, palette-relative colour and flag. **The owner probe** (`Paint.ownerProbe`) codes every slot
  channel.
- **The codes** (`Paint.codes`) are allocated once, one per slot channel, on a coarse lattice (21 values per
  channel) at a distance from every constant the painters draw; no two mix to a third under the tab hover tint. A
  channel the drawing code tests for light or dark (`Paint.sideSites`) gets one code per answer of the test, so a
  probe frame takes the real frame's branches. The probe frames therefore have the real frame's *shape*: the same
  glyphs, flags, op geometry, text and tiles (`Paint.shapeError?`, checked).
- **The decode** (`Paint.decode`) names the value drawn (`Paint.Source`): a code decodes to its slot channel and is
  accepted only if the real value of that channel, resolved as the GUI backend resolves it, reproduces the real
  element (*substitution*). Anything else must be a known site (`Paint.KnownSite`: the tab hover tint, the hover's
  lightened band, the slider's unblend, translucent ops, shadows, constants, the terminal program's colours, and
  `readable`, the white or black a control's text gets when the theme gives it none, `ThemePalette.controlText`).
  In the GUI colours are resolved with the backend's palette, which lives in the UI core for this
  (`ThemePalette.ofTheme`, `Screen.resolve`); the GUI's text cursor, drawn in the palette's cursor word, is an
  element of its own. The terminal compares colours as they are.
- **The owner** (`Paint.decodeOwners`) is the first slot the drawing code consulted for an element, the slot
  whose edit takes the element over: on Dark 2026 an identifier is drawn in `editor.text`'s value and owned by
  `token.ident`; in the GUI the status band is the window shell, `chrome.titleBar`. Owner and value differ wherever
  a slot is left `default` and another's value shows through; the designer selects the owner on a click, because
  editing it is what changes the element. An owner is `pending`, a slot, a known site, or none; a palette-relative
  colour no code reaches is the terminal program's only inside the terminal panel's body.
- **The map** (`Paint.SlotMap`) holds one paint per element in a fixed order (per cell its background and
  foreground, then the colour ops, then the cell GUI's decorations, then the GUI's cursor), with the cells' ink and
  the ops' boxes, roles and passes, so the owner column merges by position. It answers what paints a point
  (`SlotMap.at?`; a stroke answers only on its line, not over the rectangle it frames), the regions a slot owns,
  and the foreground/background **pairs** the scene really draws (`SlotMap.pairs`; ink drawn in its own surface's
  colour is no pair). A pair's contrast is computed from its provenance under the current spec (`Pair.ratio`), so
  a colour edit that changes neither probe key (`Paint.valueKey`, `ownerKey`) re-scores every pair without drawing.
- **The reach** is measured, not read from owners: the scene is drawn with one slot nudged (`Paint.nudge`) and
  diffed (`Paint.diffBoxes`, which compares palettes too, since a nudge of `editor.text` or an ANSI slot
  changes the GUI palette rather than the frame's colours). Channels that own nothing are nudged in groups and
  a group that changes something outside the known sites is bisected; a group could hide a channel only through
  a branch that ignores it when another is explicit, and every such branch (`bgOr`, `fgOr`) reads the other
  channel, which the group's diff then shows.
- **The information diagnostic's recolour** sets a per-character flag in the layers that set a foreground (a token
  colour, the pending abbreviation, a formula's error) and recolours only where it is unset, rather than comparing
  the token's colour with the editor text's, which is an equality the decode cannot see through.

What is checked about provenance, on the ten scenes and the whole windows of the hit-path matrix, in the GUI with
and without pixel chrome and in the terminal (`LeanTests/ThProv.lean`): the probe frames keep the real frame's
shape; every attributed element passes substitution and everything else is a known site; every element drawn in
a kept default or ANSI colour has an owner; an element a slot owns changes when that slot alone is nudged; the
elements a nudge changes are exactly those the value map gives that slot; the slots measured as drawn are
`ThemeSlot.drawnIn`'s, apart from an exact table of states no scene shows (pointer or focus states, a semantic
token, a stale infoview, a slot hidden at the terminal's reference size), so a scene that starts reaching an
excepted slot fails until the table follows; a pair's ratio from provenance equals a fresh render's; and every
preset's frames are unchanged by the information recolour (`tests/digests/frame-digests.txt`). The quick run takes
each check's quick presets; `IDEIL_THEME_FULL=1` (the `th-provenance` row of `scripts/accept.sh`) takes every preset.

### Drawing the slots nothing painted

The theme file, the designer and the VS Code mapping know every VS Code role IDEiL maps, also those of elements
IDEiL lacks. A slot is drawn wherever the element exists, with VS Code's default behaviour as the reference for
when it shows: the cursor line's outline, the active indent guide, the bracket pair's outline, the other
occurrences of a one-line selection, an unfocused editor's selection, the selection's blanks as `·` in the GUI, the
hovered word, the changed text inside a diff line, the terminal panel's colours, selection and block cursor, the
file tree's git colours, the side bar's section headers, the status bar's error, warning and prominent items, the
editor's scroll shadow, the menu's separators and the quick pick's group labels. Each is in a built-in scene, so
the preview shows it and a click names it (`LeanTests/ThDraw.lean`).

When a preset shows the cursor line's outline is VS Code's rule applied in the data, not in the painter
(`ThemeVsCode.drawsLineBorder`: a table whose line background is set and whose border is the registry default
leaves the slot unset). The painter always draws the outline while nothing is selected, in the colour of the
surface under it when the slot is unset. A painter that tested for `.default` could never be named by a click,
because the owner probe makes every slot explicit, and leaving the box out would change the frame's shape between
the real and the probe frames.

Seventeen slots wait for a feature IDEiL does not have and stay undrawn rather than paint a half-feature: the peek
view (five slots), sticky scroll, code lens, rulers, the language server's symbol-occurrence highlight, dropdown
controls (two), the notification centre's header, hint diagnostics, ignored files in the explorer, and the three
borders VS Code draws only in its classic layout (IDEiL follows the floating-panels layout, where VS Code hides
them). `docs/THEMES.md` lists them; their docstrings say "Not drawn yet."

### The compositor

In the GUI with pixel chrome the preview is the scene composed by the app's own pipeline: `ThemePreview.kick`
lays the scene out at the preview's size in points with the window's cell and UI metrics (always focused, since a
scene is frozen), draws it with `render` and `PxFrame.screen`, decodes it in scene points, and keeps both the
frame as drawn (`Cache.frame`, palette-relative colours and the `reverse` flag kept, which the decode and the probe
line read) and its copy resolved with the scene's own palette (`Cache.shown`, resolved once per refresh).
`Draw.frame`, the window as one pure function (the GUI shell's `screenOf`, in its loop and in a live resize),
embeds that copy (`Draw.designerEmbed`): the scene's ops moved with `ChromeOp.translate`, its cells written with
`PxFrame.blitCells`, the host's tiles cut around them (`pixel-chrome.md` describes embeds). Resolving with the
scene's palette keeps the backend's one palette per frame: a scene in other colours than the window is drawn in its
own, while every host pixel keeps the window's. A live resize composes the scene again and nothing else; its
probes, reach and jobs wait for the reducer's next step. A designer frame stays far below the GUI's stores (a
test keeps every scene below 3,000 ops, 48 KiB of text and 48 tiles; `Draw.opStore`, `Draw.textPool` and
`Draw.tileStore` mirror the C sources' `#define`s, and a test reads them). In the terminal and the GUI in cells
the preview is the scene's cells, copied with their palette-relative colours.

### Jobs and budgets

The designer's budgets, enforced by `LeanTests/ThBudget.lean` at 1440 × 900 and 2560 × 1440 points under the timing
lock (median and p95, compiled): a colour edit adds 4 ms to the step, the probes of a new value key 10 ms, the
selection's reach 4 ms, a live resize's frame 4 ms, the pixel ops of a pointer move 0.5 ms. What keeps it there:

- `AppJob.themeOwner` decodes the visible scene's owner column off the main thread, merged only into a map of the
  same shape while its owner key is current; `AppJob.themeProbe` measures every scene's pairs at the reference
  size, kept while their probe keys are current.
- `AppJob.themeMap` decodes the value probe off the main thread for a scene not shown yet or after a value-key
  change; the preview is drawn at once (`Cache.mapPending`) and a press made meanwhile selects when the map
  arrives.
- The reach is drawn in place when only the selection changed; when the step already drew the frame again it is
  asked of `AppJob.themeReach`, and the outlines stay pending (none drawn) until the answer, which is kept only for
  the selection, scene and key it was made for. So no step pays for both, and an outline never names the wrong
  slot.
- Scenes shown before at the visible size are *parked* with their port and cache (`ThemePreview.park`, at most the
  ten), so the Check page's moves between scenes draw a parked scene under the theme of the moment.
- `AppJob.themeWork` runs `pairUp` and whole derives for the heavy edits (`ThemeRecipe.heavy`: the Mode switch,
  generating the other mode, Follow macOS, the contrast level); keys pressed meanwhile are applied in order after
  its answer. Every theme job's work runs inside its task (`IO.lazyPure`), never in the step that starts it.
- No designer key derives the whole theme on the main thread: edits re-derive what they reach, Fix and undo read
  the spec the designer holds, and a pin computes its other mode's value for that slot alone
  (`ThemeRecipe.styleAt`, equal to `derive`'s for every slot in both modes).
- The failing pairs are computed once per step, keyed by the digest of their inputs (`ThemeEditorState.failsMemo`).

### The Check page and contrast

Page 9 is built on the measured pairs by `ThemeCheck`, a pure module below the designer's state. A measured pair is
*judged* against its WCAG 2 target (`Paint.Role.target`) unless the theme does not decide it
(`ThemeCheck.kindOf`): a side the terminal's program chose (its output's colours, and a surface in an ANSI colour,
the background swatches it writes), ink drawn in its own surface's colour, a colour the drawing code computes (a
blend, a tint, an alpha), a fixed colour outside the theme, or the terminal's own colours when the terminal did not
answer. Those are listed as information, never counted, never fixed. Judging the program's pairs too would leave
every theme with failures nobody can act on (the editor text cannot meet both its background and bright ANSI
swatches). The ANSI colours as text on the terminal's background stay judged; that pair is the theme's.

- A mark slot's ink in cells (a border, a guide) is judged as a line at 3:1 (`Paint.cellRole`), as the same border
  is in pixels.
- The Check list (`ThemeCheck.failuresOf`) is the judged pairs below target, distinct by paints and role, worst
  first, then the declared pairs (`ThemeRules.failures`) of slots that no front end draws and no measured pair
  covers, shadows apart (a shadow is a depth cue, not a mark to read). The pills' `✗N`, the list, the card and Fix
  read the same judgement, so their numbers agree.
- **Fix** (`f`, `ThemeRecipe.fixOn`) starts from the colours measured and moves the channel the element actually
  draws (for a reversed cell, its slot's background; `inkIn`, `setInk`), in lightness only, never on a pin: the
  lightness nearest the surface that meets the target on the ink's own side, else on the other side, else nothing
  moves and the hint row says what white and black reach. The ink's owner is the slot written, so a `.default`
  owner becomes an override, which the row says before Fix is pressed.
- **Fix all** (`a`, `ThemeRecipe.fixJointOn`) takes each failing ink once with every judged pair it draws (failing
  or not) and solves one lightness for all of them, on whichever side of each surface; fixing pair by pair could
  undo one fix with the next. An ink no single lightness can fix is left and the page says why.
- **Depth** (`q`, `ThemeCheck.Depth`, `AppJob.themeDepth`): every scene's terminal rendition at 256 or 16 colours,
  attributed by position through the 24-bit map and measured in the colours that depth draws (the first sixteen
  entries the theme's ANSI colours, or the terminal's answer). An element whose colour is not the quantised
  value of its slot is labelled "16-colour fallback". No GUI frame is measured at reduced depth: the GUI never
  quantises. Fix works on the 24-bit colours and says so at a reduced depth.
- **Fit to theme** (`F`) refits the recipe to the theme as it is, in the recipe job, keeping the colours.

### The light and dark pair, and following the appearance

`ThemeRecipe.pairUp` generates the other mode: `pair` (each override's lightness re-solved for the contrast it had,
pins copied), then, in lightness only and never on a pin, every foreground of a declared pair that meets its target
in the shown mode is moved until all such pairs meet theirs in the other mode too (`fixJointIn`). `pair` alone
keeps a ratio against one surface, so a slot drawn on several surfaces of different lightness in the other mode
would miss a target. The one case it cannot meet is a pinned surface (a dark gutter pinned into a light mode).
The first Mode switch (`m`) of a one-mode recipe generates the other mode and the recipe becomes a pair; `o`
generates it again. A generated mode's name swaps Dark and Light unless that gives a built-in theme's name,
else adds the mode in parentheses. The Pair view (`P`) shows the same scene themed with each mode side by side
(the dark one left); the other mode's spec is kept with the recipe's inputs for it and derived again only where
they changed (`ThemeEditor.inputsFor`, `changedIn`, `rederiveSet`), and in the GUI it is a second embed
resolved with that mode's palette. Pointing, the probe line and the reach stay on the shown mode's preview.

Following the macOS appearance is state of the app (`ThemeFollow`, a `ThemeChoice` per appearance). While it is on,
the GUI loop reads the system appearance at most twice a second (`IdeilGui.appearanceEvents`,
`c/ideil_gui_appear.c`: the global preferences' `AppleInterfaceStyle`, read only, in plain C over CoreFoundation).
IDEiL sets the application's appearance itself so the title bar follows the theme, so the application's effective
appearance would report IDEiL's own choice; hence the preference is read. As in VS Code, the choices default to
Dark 2026 and Light 2026, and a theme picked by hand while following becomes the choice for the present
appearance. The terminal editor does not follow.

### VS Code theme import and export

The generator emits its slot map with the tables (`ThemeVsCode.keyMap`: each slot's foreground and background
keys, its own flags, the key of its surface, and for a token slot generic scope stacks to fall back on), and the
same map reads and writes VS Code colour theme files at run time (`Ideil/Project/ThemeImport.lean`, in the Project
layer because it parses JSON with Lean's parser, which the UI core may not import).

- **Import** is one pure function of the file's text and the texts of the files it includes (`ofTexts`); `load`
  reads them with limits that keep an untrusted file harmless: `include` only to `.json` files below the theme's
  folder, no absolute path, no `..`, no link in any component, at most four deep, no cycle, at most
  `maxFileBytes` (2 MiB) per file read no further than the cap; the text reader removes comments and trailing
  commas, refuses nesting deeper than `maxDepth` (64) and reads a number longer than 32 characters or with an
  exponent as 0 before the JSON parser sees it. Alpha colours are blended over the slot's surface as the presets
  are; token slots take the best `tokenColors` rule for their scope stack under VS Code's TextMate ordering, then
  the fallbacks; an unset key leaves the slot `default`.
- **The preview**: the imported spec becomes the theme in use while it is shown (as VS Code's Color Theme pick
  previews the theme under the selection), and `ThemeEditorState.importing?` remembers the theme it replaced. No
  recipe job is issued meanwhile, so Cancel, closing the tab or a theme set elsewhere is a `setTheme` of the
  remembered spec and nothing else. Accept drops the recipe, so the next step's recipe job fits the imported theme
  off the main thread. Link inference is not applied after that fit, since links would move colours away from the
  imported values.
- **Export** (`exportText`) writes `colors` and `tokenColors` and an `ideil` object holding the exact style of the
  slots the VS Code part cannot carry (two slots on one key with different colours, alpha keys, slots without a
  key, `reverse`, the radius); VS Code ignores the object, IDEiL's import reads it, so an export imports back slot
  for slot and a second export gives the same bytes, for every preset. Dark 2026 needs no `ideil` object. Export
  writes only the file named, refuses a path that is not `.json`, the theme file in use and an existing file
  that is not a colour theme, asks before replacing a colour theme ("`<name>` already exists. Replace it?", Cancel
  selected), and writes beside and renames over, mode 0600, so a failed write leaves the old file whole and a
  symbolic link at the path is replaced while the file it points to is left as it is.

### Asking the terminal for its colours

Pairs drawn in the terminal's own colours can be measured only if IDEiL knows them. The terminal editor asks once,
when raw mode is on: OSC 10 and 11 (default foreground and background) and OSC 4 for the 16 palette entries,
followed by a device-attributes request (`CSI c`). Terminals answer in order, so the attributes answer means every
colour answer that is coming has arrived and closes the window early; otherwise it closes after
`ColorQuery.limitMs` (500 ms). Start-up does not wait: the first frame is drawn at once and the normal input loop
takes the answers as they come. Answers are parsed strictly (`rgb:` forms only, bodies of at most `maxBody` bytes)
and change nothing but the stored colours (`State.termColors?`; an entry not answered is 0, which no answered
colour is, since an answer has alpha `0xFF`). Nothing is asked when either end is not a terminal, inside a
multiplexer (`TMUX`, `STY`, a `TERM` of `screen…` or `tmux…`), with `TERM=dumb` or with
`IDEIL_TERM_COLORS=off`; the app never asks. A multiplexer's answer would describe its own idea of the colours,
and its attributes answer is not ordered with the outer terminal's colour answers.

An answer is never typed into the editor: the decoder swallows every string control sequence whole (OSC, DCS, APC,
PM, SOS) up to BEL, ST, CAN or SUB, an `ESC` inside the string included, discarding its bytes as they come, and
keeps a string open across read timeouts until 5 s of silence (`Input.stringQuietMs`, the bracketed paste's
number). A quit while the attributes answer is outstanding reads the rest of the window before raw mode is left.
When the answer arrives it re-scores every pair, and figures that exist only thanks to it are marked "measured
against your terminal's colours" (`ThemeEditor.termMark`).

### The theme gate against a vendored snapshot

`scripts/gen-theme-vscode.py` is split in two halves with a vendored snapshot between them, so the product never
follows the machine it is built on:

- **The snapshot** `vendor/vscode-theme/vscode-<version>.json` holds, for each of the five presets and each key the
  slot mapping uses (the foreground, background and base keys, token scopes with their font style, `lean4:` and
  `alpha:` keys), the value as VS Code writes it and its source, plus the VS Code version, the extraction date, the
  origin and the Lean 4 extension's version; one key per line, sorted, so two versions diff line by line. The slot
  mapping and the blending stay in the script: the snapshot is VS Code's data, the mapping is IDEiL's.
- **The product** is the snapshot named by `PRODUCT` (`vscode-1.146.0.json`). `--check` builds the Lean file from
  it and diffs, reading nothing outside the repository, so it gives the same answer on every machine and after
  every VS Code update. Taking a new VS Code release is a commit that changes `PRODUCT` (and the goldens when
  colours change), never a side effect. `vscode-1.145.2.json` holds the release before it (rebuilt from the generated Lean file), for `--diff`.
- **The extractor** (`--refresh`, `--diff-installed`, `--diff A B`) is not part of the gate. It reads VS Code's
  bundled theme files, colour registry and git extension; it resolves the minified bundle's names structurally
  (the registering function as the one called with known keys first, the colour class as the identifier most used
  with `fromHex`, the transforms from their bodies and from the evaluator's switch), relying on property names,
  which are not minified. Anything it does not know stops with one line naming the theme, the key, its default
  expression and the construct. It reports changes slot by slot as visible (blended colour or flags) or raw only.
- **The self-test** (`--self-test`, run with `--check` as the `theme-sync` stage of `scripts/qa.sh`) extracts a
  hand-written miniature install (`tests/fixtures/theme-vscode/`, which holds no VS Code file) and checks values
  worked out by hand, then renames every minified identifier and permutes the evaluator's operation numbers and
  requires the same values, requires each of six unknown constructs to end in that one-line error, and requires the
  product snapshot to round-trip through the snapshot writer.

`docs/THEMES.md`'s Dark 2026 table is generated from the same rows, and a test compares it with the file.

## Alternatives considered

- **Presets as the source and the hand-written record derived from them.** Rejected for the projection: the record
  existed and every `{} : Theme` in the code is Dark+, so projecting keeps every frame and no value twice.
- **Five separate matches of metadata per slot.** The same facts spread over five places; rejected for one table.
- **Two front ends (GUI and terminal).** `panel.edge` and `panel.findEdge`, drawn only by the GUI in cells,
  would be neither drawn nor undrawn; rejected.
- **Channels as `Nat` triples; colour science in the Term layer.** Out-of-range channels would be representable,
  and the UI's recipe code would import a terminal module for colour arithmetic; rejected.
- **Solving in floating point and checking after rounding.** Rounding can push the colour below target, and the
  repair loop that follows has no simple invariant; rejected for deciding on the rounded colour.
- **Seeds as hue and chroma only.** Rounding loses a seed's exact hue, so Fit could not return the recipe;
  rejected.
- **A full grid search in Fit, or a search from the base recipe's controls.** The first costs five times the
  derives; the second was not idempotent; rejected for the coordinate search from the defaults.
- **A sidecar recipe file beside `theme.conf`.** Not taken: one file keeps the theme and its design together, and
  the slot lines keep older readers working.
- **Filtering hostile `#@` lines inside the recipe's line reader.** Rejected: the limits are a property of
  reading a file someone else may have written, so they belong to the file reader.
- **A content version counter or a hash as the designer's cache key.** A forgotten writer would show stale data; a
  hash costs the content on every check. The probe keys are digests of exactly the inputs a probe reads.
- **Recording a per-cell slot map while drawing, or a second copy of the painters' rules.** Recording would
  thread a slot buffer through every layer of the editor row; a second copy drifts. Rejected for drawing with
  probes.
- **One render per channel per probe in the reach.** About a hundred times the cost for the same verdicts; rejected
  for grouped nudges with bisection.
- **The painter testing whether the line background is default before drawing the outline.** No click could then
  name the border (the owner probe makes every slot explicit) and the probe frames would change shape; rejected for
  VS Code's rule in the data.
- **Fit on the main thread at the first edit, or edits applied before the recipe arrives.** The fit costs about
  150 ms; applying edits first would need a rebase of the fitted recipe and two undo entries per edit. Rejected for
  the recipe job and the queue of edits.
- **Running the probes in the background above some preview size, or drawing the Pair view's second preview a step
  late.** With the exact speed-ups (one pass in `Theme.ofSpec`, the palette read in place, the solver's memo) both
  fit their budgets, so the frame after an edit is exact in both previews; rejected.
- **The preview drawing the imported theme while the window keeps the old one.** A second theme would have to be
  threaded through the preview, its probes, the counts and the pair job; rejected for previewing the theme in use.
- **A lossy export.** Rejected for the `ideil` object, so an export round-trips.
- **Following links in an include path when the target stays inside the folder.** Refusing any link is simpler to
  state and to check; no real theme needs one.
- **Reading the application's effective appearance, or the appearance-changed notification.** The first reports
  IDEiL's own choice; the second needs Objective-C to wake the idle wait. Rejected for reading the preference.
- **Waiting at start-up for the terminal's answers, or holding every bare `ESC` while an answer is
  outstanding.** The first delays the first frame; the second delays the Esc key for a whole session with a
  silent terminal.
- **Re-pinning the extractor to the minified names of one release, or skipping the gate when the installed version
  differs.** The first breaks at the next release and ties the gate to the machine; the second lets the product
  change silently on the next regenerate. Vendoring the raw theme files and the whole registry bundle was rejected
  too: the derived values with their sources are what IDEiL uses and what a version diff must show.
- **Judging every measurable pair on the Check page.** Rejected (above): the program's own colours are not the
  theme's to fix.
- **Moving the surface instead of the foreground in Fix.** Not done: Fix moves foregrounds only.
- **A colour-blindness view.** Not built; the matrices' terms of use are not stated.

## Measurements

Where a figure below names no machine or no date, it was not recorded. All were taken on compiled test builds under the timing lock, with
the one-minute load average noted.

- **The designer's keys** (November 2026, load 10.8): every designer key and click 1.3 to 4.7 ms median on the main
  thread, worst p95 4.9 ms (`a` fixing the Terminal page); the first colour edit 1.05 ms median with the recipe
  present, 0.01 ms while it is being prepared. A fit on the main thread measured 152 ms median. Reading a Dark 2026
  `theme.conf` at start-up: 0.85 ms median without a recipe, 0.93 ms with one.
- **The provenance pipeline** (date not recorded; the workbench at 887 × 648 points, Dark 2026 with one
  explicit slot changed per run, 40 runs, load 12.3): real render and composition, value probe with its render
  and composition, and the decode 3.59 ms median, 3.98 ms p95 (budget 10 ms); the owner job (owner probe, its
  render and composition, the real render, the owner decode) 2.67 ms median, 3.06 ms p95 (budget 10 ms).
- **Budgets at 2560 × 1440 points** (date not recorded, load 17): the probes on a value-key change 5.3 ms (budget
  10), the Pair view's nudge 2.1 ms (budget 4), the selection's reach drawn in place 2 ms, a move between
  failures in parked scenes 1.2 ms after the first visit. `Theme.ofSpec` 0.005 ms; `Screen.resolve` of 270 × 62
  cells 0.27 ms; a whole derive about 2.3 ms with the memo of distinct solves and about 1.5 ms with the solves
  shared over four tasks.
- **The terminal's colour query** (date not recorded; pseudo-terminal, medians of three launches, load 8 to 27):
  first screen 0.287 s with the query off, 0.286 s with a terminal that does not answer, 0.244 to 0.252 s with one
  that answers. The query does not delay the first frame.

## What is tested and what is proved

Tested (the stub suite runs from `LeanTests/Gui.lean`; `IDEIL_THEME_SUITES_ONLY=1` runs the theme checks alone):

- The model: `LeanTests/Dark2026Theme.lean` (generated tables, presets, the text format's round trip, the generated
  table in `docs/THEMES.md`), `LeanTests/ThColor.lean` (the colour core), `LeanTests/ThRecipe.lean` (every slot
  has a rule, no link cycle, Fit then derive reproduces every preset, derive then Fit returns the recipe, the
  `#@` lines round-trip, IDEiL's pairs meet their targets, a seed changes exactly what it feeds, Fix),
  `LeanTests/ThFile.lean` (the file with its recipe, hostile lines, the digest cases),
  `LeanTests/BannerSlots.lean`, `LeanTests/FollowAppearance.lean`.
- The designer: `LeanTests/ThDesigner.lean`, `LeanTests/ThRecipeJobs.lean`, `LeanTests/ThHeader.lean`,
  `LeanTests/ThPixel.lean`, `LeanTests/ThemeDesignerMouse.lean`, `LeanTests/ThemeDesignerRegressions.lean`,
  `LeanTests/ThemeSampleMarks.lean`, `LeanTests/ThFixes.lean`, `LeanTests/ThBudget.lean` (the budgets at both
  sizes).
- Scenes, provenance, drawing and composition: `LeanTests/ThScenes.lean` (each scene builds twice to the same
  frame, the reference size, every minimum against its neighbour, re-theming equals preparing again, the import
  closures hold no `State`), `LeanTests/ThProv.lean` (above), `LeanTests/ThDraw.lean` (each slot drawn and
  named by a click), `LeanTests/ThCompose.lean` (the embed changes no host cell, op or tile; the store sizes
  against the C sources), `tests/digests/frame-digests.txt`, `tests/digests/screen-digests.txt`.
- The Check page and the pair: `LeanTests/ThCheck.lean`, `LeanTests/ThPair.lean`.
- VS Code files and the terminal: `LeanTests/ThImport.lean`, `LeanTests/ThTermColors.lean`,
  `tests/pty/test_colour_query.py`, the fuzz targets in `LeanTests/Fuzz/Theme.lean` and `LeanTests/Fuzz/Term.lean`.
- Through the real binaries: the terminal scenarios `tests/scenarios/72_theme_editor.txt`, `86_theme_mouse.txt`,
  `129_theme_designer.txt`, `133_save_theme_outside_designer.txt`, `134_theme_recipe_hand_edit.txt`,
  `135_export_theme_replace.txt`, `theme_recipe_restart.txt`, `theme_check_depth16.txt`, `theme_import.txt`,
  `theme_pair.txt`, `theme_designer_header.txt`, `theme_fixes.txt`; the GUI flows
  `tests/gui/theme_mouse.txt`, `check_mouse.txt`, `theme_import.txt`, `theme_export.txt`, `theme_import_restart.txt`,
  `theme_pair_follow.txt`, `theme_slots.txt`, `theme_header.txt`, and the theme designer's golden
  (`tests/gui/golden.sh`).
- The gate: `scripts/gen-theme-vscode.py --check --self-test` (`theme-sync` in `scripts/qa.sh`).

Proved (`proofs/`):

- `proofs/IdeilProofs/Core/Color.lean`: `solveL_ok_meets` (an `ok` answer meets the target, decided on the rounded
  8-bit colour, so it holds once written as hex), `solveL_ok_colour` (it is the requested hue and chroma at the
  reported lightness, or the side's extreme), `solveL_unreachable` (an `unreachable` answer names the extreme),
  `hex_toList` (`Rgb.hex` is `#` and six upper-case hex digits). The statements are about the Boolean the code
  computes (`meets`); that `contrast` is the WCAG ratio, that the search finds the lightness nearest the
  background, and the gamut mapping's properties are not proved. `solveL` keeps its written loop so that these
  proofs stand.
- `proofs/IdeilProofs/UI/ThemeRecipe.lean`: `fixOn_pinned`, `fixJointOn_pinned` (Fix answers `pinned` on a pin),
  `fixOn_fixed`, `fixJointOn_fixed` (a Fix that moved an ink gives an 8-bit colour that meets the target on every
  surface asked for, at the old ink's hue and chroma or white or black), `fixOn_keeps_pins`,
  `fixJointOn_keeps_pins`, `setInk_rest`, `setInk_override_self`, `setInk_override_of_ne` (the only change is
  the shown mode's override of one slot's ink channel).
- `proofs/IdeilProofs/UI/ThemeRules.lean`: `other_other`, `inMode_ne_dual`, `inMode_inMode` (modes form a pair;
  resolving a rule for a mode leaves no mode-dependent rule, and resolving twice is resolving once).
- `proofs/IdeilProofs/UI/ThemeSlot.lean`: `tab_not_virtual` (no slot on the Palette or Check page),
  `surface_of_usesFg` (every foreground drawn on other slots' surfaces names a surface).
- `proofs/IdeilProofs/Project/ThemeFile.lean`: `cleanName_no_hostile`, `cleanName_length_le` (a cleaned theme name
  holds no hostile character and is at most `maxName` characters).
- `proofs/IdeilProofs/Term/ColorQuery.lean`: `reply_color_bounds` (an accepted answer names one of the 18 store
  entries and comes from a body of at most `maxBody` bytes). That an answer is never typed is a property of the
  input decoder, tested, not proved.

Not proved and trusted: that provenance's decode attributes every element correctly (it is checked on the scenes
and windows listed above, for the presets each run takes), that derive and Fit round-trip (tested on the presets),
the import's JSON handling, and the drawing code itself.

## Known limits

1. **Provenance is checked on the scenes and windows IDEiL builds.** A state no scene is in is covered only by the
   exception table's statement that it is not measured; the minimum sizes are measured at the default cell
   metrics.
2. **Contrast is WCAG 2's ratio** on 8-bit colours. No APCA, no colour-blindness view, and the Check page does not
   judge the terminal program's own colours.
3. **Fix moves lightness only** and never moves a surface; an ink drawn on surfaces no one lightness satisfies is
   left, with the reason.
4. **The other mode cannot meet a pinned surface's pairs**; only those pairs are lost when a pair is generated.
5. **Unset keys of an imported VS Code theme stay `default`**, where VS Code would show its registry default.
6. **The terminal's colours are measured only when the terminal answers**; inside tmux or GNU screen IDEiL does not
   ask, and those pairs stay not measurable. An answer split after its leading `ESC` by a 50 ms read timeout can
   still produce one Esc key (its rest is never typed); with a terminal that never answers, Alt-] typed alone waits
   for the next key for the session.
7. **The VS Code values are one release's** (1.146.0) until a new snapshot is adopted by a commit.
8. **The macOS appearance is polled**, at most twice a second, so a change shows within about half a second; the
   terminal editor does not follow it.
9. **Seventeen slots are not drawn** until IDEiL has their features.
