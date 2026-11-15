/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Themes" =>
%%%
tag := "themes"
htmlSplit := .never
%%%

IDEiL's colours come from a *theme*: a style for each of its 190 colour roles, from the syntax
colours of Lean to the selection, the status bar and the terminal's sixteen colours. It ships the
themes of VS Code — Dark 2026, its current default, among them — so the window looks the way a VS
Code user expects, and it has an editor for making your own. A theme applies at once to every tab
and pane.

# Choosing a Theme
%%%
tag := "theme-presets"
%%%

{cmd}[Preferences: Color Theme…] ({menu}[View ▸ Color Theme…], or the Manage menu of the
activity bar's gear) lists the themes, the current one marked; {kbd}[Enter] or a click applies
the selected one. Each theme also has its own command in the {menu}[View] menu:

:::table +header
* * Theme
  * Command
  * Notes
* * Dark 2026
  * {cmd}[Preferences: Dark 2026 Theme (Reset)]
  * VS Code's default dark theme, and IDEiL's default in the app and on a terminal with 24-bit
    colour
* * Dark Modern
  * {cmd}[Preferences: Dark Modern Theme]
  * VS Code's previous default
* * Dark+
  * {cmd}[Preferences: Dark+ Theme]
  * the classic VS Code dark theme; the default on a 256-colour terminal
* * Dark (16 colours)
  * {cmd}[Preferences: Dark 16-Colour Theme]
  * for terminals with only the 16 basic colours, where it is the default
* * Light+
  * {cmd}[Preferences: Light Theme]
  * the classic VS Code light theme
* * Light 2026
  * {cmd}[Preferences: Light 2026 Theme]
  * VS Code's current light theme
* * IDEiL Dark
  * {cmd}[Preferences: IDEiL Dark Theme]
  * IDEiL's own dark theme, made from a few seed colours by written rules (below)
* * IDEiL Light
  * {cmd}[Preferences: IDEiL Light Theme]
  * the same seeds and rules in the light mode
* * Custom
  * {cmd}[Preferences: Custom Theme (theme.conf)]
  * your theme file, read again from disk
:::

The VS Code themes are exact copies of VS Code's colours. IDEiL Dark and IDEiL Light are built
differently: from twelve *seed* colours (the background, an accent, four status colours and six
syntax colours) and a written rule for every colour role, each solved for contrast. Every text
colour in them reaches at least 4.5:1 against every surface it is drawn on, and every line and
icon at least 3:1 (WCAG 2), in both modes; the light mode comes from the same seeds as the dark one.

In the app, the window's title bar and the web pages (blueprints, this manual) follow the theme:
a light theme gives them macOS's light appearance, a dark one the dark appearance.

# Following the macOS Appearance
%%%
tag := "theme-follow"
%%%

{cmd}[Preferences: Follow macOS Appearance] ({menu}[View ▸ Follow macOS Appearance], or the last
row of the Color Theme list) makes the window app follow the system: while macOS is dark it shows
the dark theme, while macOS is light the light one, and it changes as soon as the system does
(within half a second), the title bar and the web pages with it. Run the command again to stop.
This is VS Code's `window.autoDetectColorScheme`:

* On IDEiL Dark or IDEiL Light, or on a theme made in the theme designer as a light and dark pair,
  the two themes are that pair's two modes. Otherwise they are Dark 2026 and Light 2026, as in
  VS Code, until you choose others.
* While it is on, a theme you choose by hand becomes the theme for the appearance macOS has now
  (the Color Theme list says which: "Color Theme for the macOS dark appearance"); the theme for the
  other appearance stays. VS Code does the same with its "preferred dark" and "preferred light"
  themes.
* In the theme designer, {kbd}[Shift-M] or its {menu}[Follow macOS] button follows the
  appearance with the pair you are designing; saving the theme keeps that, and IDEiL follows the
  appearance from its next start.
* Once switched on, following stays on across launches until you switch it off, and IDEiL
  remembers the theme for each appearance, as VS Code keeps `window.autoDetectColorScheme` and
  its preferred themes in its settings: the settings folder's `config` file holds
  `autoDetectColorScheme`, `preferredDarkColorTheme` and `preferredLightColorTheme`. A theme is
  remembered by its name in the Color Theme list (an edited theme that is not saved has none, and
  the last name stays).

IDEiL only reads the system's appearance; it never changes it. The terminal `ideil` does not
follow it (the command says so there).

:::callout "note"
Choosing a theme changes the colours for this session. To keep a theme, save it with
{cmd}[Preferences: Save Theme]: IDEiL writes it to `~/.config/ideil/theme.conf` and starts with
it from then on.
:::

# VS Code Themes
%%%
tag := "theme-vscode"
%%%

IDEiL reads and writes VS Code colour theme files, the `.json` files a VS Code colour theme
extension ships (comments allowed, as VS Code allows them).

{cmd}[Preferences: Import VS Code Color Theme…] ({menu}[View ▸ Import VS Code Color Theme…], or
{kbd}[Shift-I] in the theme designer) asks for a theme file (the Open panel in the app, a path
prompt in the terminal) and opens it in the theme designer as a preview: the whole window shows the
imported theme, and the designer's toolbar says what the import found:

* *keys read*: the entries of the file's `colors`, `tokenColors` rules and IDEiL entries that gave
  IDEiL a colour; *ignored*: the rest (colour keys IDEiL has no role for, values that are not
  colours, rules that match none of Lean's syntax);
* *slots set*: the colour roles the file coloured; *at default*: the roles it leaves unset, which
  keep the default colour (in the terminal, the terminal's own colours) rather than one IDEiL
  invents;
* *contrast problems*: the pairs the Check page lists for the imported theme, measured on its
  scenes; the count reads `contrast problems …` until they are measured.

{kbd}[Enter] or {menu}[Accept] makes it the theme you are editing (its seeds and rules are fitted
in the background, so the designer's tools work on it); {kbd}[Esc] or {menu}[Cancel] puts back the
theme you had, exactly as it was. While the preview is shown only the pages, the rows and the
scenes can be looked at. An accepted theme is kept like any other: {cmd}[Preferences: Save Theme]
(or {kbd}[Ctrl-S] in the designer) writes it to your theme file.

What is read:

* colours written `#RGB`, `#RGBA`, `#RRGGBB` or `#RRGGBBAA`; a colour with transparency is mixed
  over the surface it is drawn on, as VS Code shows it;
* the syntax colours from `tokenColors`, matched to Lean's syntax as VS Code matches them (the most
  specific scope wins); where a theme has no rule for one of Lean's scopes, a related general one
  is used (`keyword.control` for keywords, `support.function` for functions);
* `include`, the base theme a file extends, when it is a `.json` file in the theme's own folder or
  below it, at most four files deep.
* `banner.background`, `banner.foreground` and `banner.iconForeground`, the colours of the banner
  that says a folder is in restricted mode. A theme that sets none of them (every built-in theme)
  shows the banner in the colours of the list's active selection, as VS Code does; a text colour
  that is too faint on the banner's background (below 4.5:1) is replaced by white or black, an
  icon colour below 3:1 by the text's. The designer's Workbench page lists the two roles
  (`chrome.banner`, `chrome.bannerIcon`) and its Check page measures the banner's pair.

A theme file is only data: nothing in it is run. IDEiL refuses an `include` that leads outside the
theme's folder (an absolute path, `..`, a link), a file over 2 MiB and a file nested too deeply,
and a damaged file gives one message and changes nothing.

{cmd}[Preferences: Export Color Theme for VS Code…] ({menu}[View ▸ Export Color Theme for VS
Code…], or {kbd}[Shift-E] in the designer) writes the theme in use as a VS Code colour theme file:
the path prompt offers a name made from the theme's (`dark-2026-color-theme.json`), and you can type
another path. The offered name is selected, so typing replaces it, and an absolute path typed after
it replaces the whole text. The file has VS Code's `colors` and `tokenColors`; where VS Code has no
key for one of IDEiL's roles, or two of IDEiL's roles share one key with different colours, the
role's exact style goes into an `ideil` section that VS Code ignores, so importing the file again
gives back the same theme. Export writes only the file you name: never your theme file, and an
existing file only when it is a colour theme already, and only after you answer the question
"`<name>` already exists. Replace it?" with {menu}[Replace] ({menu}[Cancel] is selected). When the
path is a symbolic link, the link is replaced by the new file and the file it points to is left as
it is; the question says so.

:::callout "note"
The colours of an imported theme are its author's; check the theme's licence before you pass on
a theme exported from it.
:::

# The Theme Editor
%%%
tag := "theme-editor"
%%%

{cmd}[Preferences: Color Theme Editor] ({menu}[View ▸ Color Theme Editor]) opens the *Color
Theme* tab, the theme designer. Most of it is a preview of the whole app — explorer, editor with
diagnostics, infoview, problems and status bar, or one of nine other built-in scenes — drawn by the
app's own code with the theme you are editing, so it looks exactly like the real thing. On the left
is a list of the current page; along the bottom the tray shows the theme's seed colours and its
ladder of surfaces with their contrast against the background. Every change shows at once in the
preview and in every other tab.

:::shot "theme-editor" "The Color Theme designer: the page's list, the preview, the tray"
The theme designer: the current page's values on the left, the preview of the app on the right.
:::

: The header

  The toolbar's first row holds {menu}[Undo], {menu}[Redo], {menu}[Cancel] and {menu}[Save], the
  theme's name with `● edited` once you changed it, the {menu}[Mode] switch, {menu}[Follow macOS]
  (in the window), the Contrast control and the theme's counts (`12 seeds · 3 overrides · 2 ✗`).
  When the tab is narrow the row keeps to one line by dropping and shortening items in a fixed
  order, never cutting a word in half: first the seeds and overrides counts, then Undo, Redo, Cancel
  and Follow macOS (their keys {kbd}[z], {kbd}[Shift-Z] and {kbd}[Shift-M] still work), then the
  Contrast control ({kbd}[Shift-C] still works) and the word Mode; at the very narrowest
  `● edited` becomes `●` and the theme's name loses words from its end. The second row starts with
  the filter, then the page pills.

: Pages

  {kbd}[1] to {kbd}[9] (or the bracket keys `[` and `]`) show the pages: Palette (the seeds),
  Editor, Syntax, Workbench, Widgets, Status and Git, Info and Panel, Terminal, and Check. Each
  page's pill shows how many contrast problems it has (`✗3`; `…` while the scenes are being
  measured) and how many of its values the last edit changed (`●2`).

: Finding a value

  {kbd}[/] (or a click on the filter at the start of the pills row) takes typed text: every page
  then lists only the rows that contain it, ignoring case — a value's key (`token.keyword`), its
  heading or group, its VS Code key (`editorCursor.foreground`), a seed's name, and on the Check
  page a problem's colour, surface or place. The pills count what the filter keeps; the toolbar's
  total stays the whole theme's. When the filter hides the selected value, the selection moves to
  the first value it keeps on the page (and the line under the preview follows), so the keys act on
  a row you see. {kbd}[Enter] or an arrow key ends the typing and keeps the filter; {kbd}[Esc] or
  the filter's `×` clears it.

: Choosing a value

  Move with {kbd}[Up] and {kbd}[Down], or click a row (click a page's pill to show the page, a
  seed in the tray to select the seed). The line under the preview says what paints the element
  under the pointer as you move over it: `token.ident · follows editor.text · on editor.text bg`,
  the contrast and its target; in the window the element is framed. A click on the preview selects
  the value that controls what you clicked (a keyword, an identifier, the status bar…). {kbd}[g]
  goes to the value it follows. {kbd}[t] and {kbd}[Shift-T] step through the preview's regions in
  reading order, {kbd}[Enter] selects the one stepped to, {kbd}[b] switches between its text and
  its background. {kbd}[s] and {kbd}[Shift-S] show the next or previous scene. Where the selection
  paints, the preview underlines it, and in the window outlines it too; the outline also covers
  the values that follow the selection through a link (the interpolation braces follow the
  keyword colour, for instance), since an edit of the selection changes them as well. A scene not
  shown before, and the preview after a mode switch, are drawn at once; pointing works when their
  map of what paints where arrives a moment later, and a click made meanwhile selects then.

: The card

  {kbd}[Enter] opens the selection's card under its row: its value, where it comes from (a rule of
  the theme's recipe, an override, a pin, a link), and its contrast against every surface it is
  drawn on, with a place for each (`on editor.selection · 3.94✗ · editor, line 9`); rows marked
  `via` are drawn through a value that follows this one. Its last rows hold its controls, which you
  can click: `Enter colour`, `r reset`, `p pin`, `l link`, `g source`, `f fix`. {kbd}[Esc] (or the
  card's close button in the window) closes it. In the window the card also shows the colour's
  OKLCH lightness, chroma and hue as three strips: click a strip to set that value, or its `◂ ▸`
  to nudge it.

: Changing a colour

  {kbd}[Enter] on the card (or its {menu}[Colour…] button) opens the colour picker on the
  selection. The picker has a hue strip, a saturation and lightness grid, R, G, B and hex fields,
  and the flags. Click or drag on the strip and the grid, use the arrow keys ({kbd}[Shift] for
  finer steps), the wheel, the `◂ ▸` buttons of the fields, or type six hex digits. {menu}[OK]
  ({kbd}[Enter]) keeps the colour, {menu}[Cancel] ({kbd}[Esc]) puts back the one the picker opened
  with, {menu}[Default] uses the default colour of the terminal or window. On the Palette page the
  picker changes a seed, and every value made from it follows.

: Fixing contrast

  {kbd}[f] fixes the selected value's worst contrast problem by changing its lightness only, until
  it meets its target; a pinned value never moves. When the value
  cannot reach the target on its own side of the surface (black text on a dark background), Fix
  moves it to the other side and says so; when no lightness reaches the target on that surface,
  the bottom row says so and what white and black would reach. {kbd}[a] fixes every problem on the
  page at once, each value against all the surfaces it is drawn on, so that a fix keeps the pairs
  that were fine. A problem never stops you from saving. For a value drawn reversed (its
  background is the text's colour, as in a reversed status bar), Fix changes the colour that is
  actually drawn. When the value has no colour of its own (it shows the editor's text, say), Fix
  gives it one, an override, and the Check page says so before you press it.

: The Check page

  Page 9 lists every contrast problem of the theme, worst first: each pair of a colour drawn on a
  surface in the scenes that is below its target, then, marked `declared`, the pairs of values no
  scene draws yet. Each problem has two lines: the contrast now and after Fix (`2.34 → 4.54`) with
  the value, then the surface, where in which scene it is seen, and a {menu}[Fix] button; a third
  line says why Fix would leave it alone (pinned, no lightness reaches the target on that surface,
  or no single lightness meets all its surfaces). {kbd}[Up] and {kbd}[Down] move through the
  problems (the preview shows the problem's scene, and outlines where its value paints), {kbd}[f]
  or {menu}[Fix] fixes the selected one, {kbd}[a] or {menu}[a Fix all] fixes them all, and
  {kbd}[Enter] shows the value on its own page with its card. {kbd}[Shift-F] or {menu}[F Fit]
  turns the theme into seeds and overrides again from its colours as they are now (the colours do
  not change; {kbd}[z] takes the old design back). Below the problems the page lists what it does
  not judge: colours the terminal's program chose for its output, outlines drawn in their own
  fill's colour, fixed colours that are not part of the theme, colours the app blends, and, in a
  terminal, the pairs drawn in the terminal's own colours ("12 pairs use your terminal's own
  colours"), which IDEiL cannot measure. IDEiL Dark and IDEiL Light have no problem on this page.
  There is no colour-blindness view; {kbd}[c] says so.

: The contrast level

  The toolbar's Contrast control (`Contrast ◂ Normal ▸`, or {kbd}[Shift-C]) chooses the targets the
  theme is held to, from WCAG 2.2: *Normal* asks 4.5:1 for text and 3:1 for large text and marks
  (lines, borders, guides, icons, the caret); *High* asks 7:1 for text and 4.5:1 for large text
  and marks. A press switches between them. The theme's rules solve for the level you choose, so
  IDEiL Dark and IDEiL Light become higher-contrast themes at once, and the counts, the Check page,
  {kbd}[f], {kbd}[a] and the card judge against it; Fit keeps it. IDEiL Dark and IDEiL Light have
  no contrast problem at High either. Save writes it as `#@ contrast = high`.

: Colour depth

  {kbd}[q] (or the {menu}[q 24-bit] control on the Check page) shows the preview as a terminal
  with 256 colours draws it, then with 16, then back to full colour; the line under the preview
  says "as a 256-colour terminal shows it". The Check page then lists the problems at that depth,
  measured on the colours such a terminal draws (the theme's own ANSI colours for the first
  sixteen), and names the values a 16-colour terminal draws in another colour (the borders, which
  become grey: "16-colour fallback"). This is always the terminal's picture, in the window too,
  since only a terminal draws with fewer colours. Fix works on the full colours: {kbd}[q] back to
  them first.

: Rules, pins and links

  {kbd}[r] resets the value to its rule, {kbd}[p] pins it (Fix leaves it alone), {kbd}[l] links it
  to the value it follows, or unlinks it. {kbd}[i] and {kbd}[u] toggle italic and underline;
  {kbd}[d] and {kbd}[Shift-D] set the foreground or the background to the default.

: Undo, Cancel, Save

  {kbd}[z] and {kbd}[Shift-Z] (or {menu}[Undo] and {menu}[Redo]) undo and redo, one edit at a
  time: a pin, and a link that changes no colour, are steps of their own. {menu}[Cancel]
  returns to the theme you opened the designer with. {menu}[Save] (or {kbd}[Cmd-S] in the tab, or
  {cmd}[Preferences: Save Theme]) writes the theme to `~/.config/ideil/theme.conf`; nothing is
  written before. It writes every colour and the design they were made from: the seeds, the
  contrast level, the overrides, the pins and the links. When IDEiL starts again with that file, the
  designer shows them as you left them. An edited theme is called `<theme> (edited)`. The
  designer's messages appear on its bottom row.

: Preparing the design

  A theme that was not made in the designer (a VS Code theme) is first turned into seeds and
  overrides that give exactly the same colours. That takes a moment and happens in the background
  as the designer opens; until it is done the list's source column says `preset`. Edits and a
  Save you make meanwhile are kept and applied, in order, as soon as it is ready.

  The edits that change the whole theme are prepared in the background too: the {menu}[Mode]
  switch, {kbd}[o], {kbd}[Shift-C] and {menu}[Follow macOS] generate the other mode or derive the
  theme again off the main thread. Until the theme changes, the bottom row says
  `<edit>: being prepared…`; keys pressed meanwhile are applied after it, in order, and {kbd}[z]
  before it is done takes the edit back.

: Dark and light

  The toolbar's {menu}[Mode] switch shows which mode of the theme you are editing, `Dark` or
  `Light`. {kbd}[m] (or a click on the other side) shows and edits the other mode, in the preview
  and in the whole window. A theme made in one mode gets its other mode the first time you switch:
  each colour you changed keeps its hue and keeps the contrast it had, solved again against the
  other mode's background, a pinned colour is copied as it is, and every contrast target the first
  mode meets is met in the other one too. From then on you edit the two modes like one: a seed's
  colour belongs to both modes (the backgrounds and your changes to single values belong to one).
  {kbd}[o] generates the other mode again from the one you are editing, replacing what you had
  changed there; {kbd}[z] undoes it. Save keeps both modes.

: Both modes side by side

  {kbd}[Shift-P] (or the tray's {menu}[Pair] button) shows the scene twice, the dark mode on the
  left and the light mode on the right, each in its own colours; the line under the previews says
  which one you are editing. Pointing and the outlines work on that one; the other shows what an
  edit does to the other mode. {kbd}[Shift-P] again shows one preview. The previews need the
  window to be wide enough for two; below that one preview is shown and the bottom row says "Pair:
  needs a wider window to show the scene in both modes (P again: one preview)": the view stays on
  and shows both once the window is wide enough.

: The tray

  Along the bottom, the tray shows the theme's seed colours as chips (a click selects the seed;
  Palette lists them too) and its *ladder*: the neutral surfaces from the background `S0` through
  the side bar and panels (`S1`), popups (`S2`), the current line (`S3`), hovered and selected rows
  (`S4`, `S5`) to the scrollbar's steps and the shadows, each with its contrast against the
  background underneath. The ladder is made from the background seed: change the background and
  every surface follows at the same distances. At the tray's end is the {menu}[Pair] control.

: The preview's size

  {kbd}[v] hides the list so the preview gets the whole width. When the window is too small for
  both, the list fills the tab and {kbd}[v] shows the preview instead. The page pills shorten their
  names, or show one page between `◂` and `▸`, when the row is too narrow for all of them. In the
  window the preview is the app itself, drawn at the preview's size by the same code that draws
  the window, in its fonts, icons and controls; pointing names exactly what you point at, and the
  places an edit of the selection would change are outlined. Resizing the window lays the preview
  out again as you drag.

: The terminal's own colours

  In the terminal, some themes (Dark (16 colours), and the terminal's default foreground and
  background under any theme) draw with the terminal's own colours, which only the terminal
  knows. When `ideil` starts it asks the terminal for them, once: its default foreground and
  background and its 16 palette colours. It does not wait for the answer; the answer arrives
  within half a second or is ignored. Contrast figures that could only be computed with those
  colours then say "measured against your terminal's colours" (on the card, on the line under the
  preview, and after the counts in the toolbar), and the page counts include them. A terminal
  that does not answer leaves those figures "not measurable". Nothing is asked when the output is
  not a terminal, inside tmux or GNU screen (which answer for themselves, or not at all), or with
  `IDEIL_TERM_COLORS=off`; the window app never asks.

# The Theme File
%%%
tag := "theme-file"
%%%

`~/.config/ideil/theme.conf` is plain text, one `key = value` per line, with `#` comments; you can
edit it by hand and load it with {cmd}[Preferences: Custom Theme (theme.conf)]:

```
name = My Theme
radius = 6
token.keyword = #569CD6 bold
editor.selection = fg:default bg:#264F78
chrome.status = reverse
```

`name` is the theme's name and `radius` the corner radius of the app's rounded boxes in points.
Every other key is a colour role (the theme editor shows each role's key) and its value a style:
a colour alone for the foreground, `fg:` and `bg:` for both, and any of the flags `bold`,
`italic`, `underline`, `reverse`. A colour is `#rrggbb`, `idx:N` (the 256-colour palette),
`std:N` or `bright:N` (the 16 basic colours, `N` from 0 to 7), or `default`. Roles the file does
not mention keep Dark+'s colours; a line IDEiL cannot read is skipped, and IDEiL says once at
start which line was the first one skipped.

A theme file can also hold the theme's recipe (the seeds, controls, overrides, pins and links it was
made from, for both the light and the dark mode), as lines that start with `#@` after the colour
lines. The designer's Save writes them, and {cmd}[Preferences: Save Theme] outside the designer
writes the same recipe as the designer's Save would. A program that does not know these lines reads
them as comments and still gets every colour.

The last `#@` line, `#@ digest = <slots> <recipe>`, holds two digests: one of the colour lines and
one of the recipe lines, as Save wrote them. At the next start they tell IDEiL which side you
edited by hand:

- you edited only a recipe line (a seed, the contrast level, a tint): the recipe wins and the
  theme is derived from it; nothing becomes an override;
- you edited a colour line: the colour lines win, IDEiL keeps your value as an override of the
  recipe, and the designer says so on its bottom row the next time it opens;
- you edited both: the colour lines win, as above, and the start-up message says that both were
  edited.

A file without the digest line is read as if a colour line had been edited. A `#@` line that is
damaged, too long or holds control characters is skipped and counted in the start-up message; the
rest of the theme still loads. A theme made as a light and dark pair says so with `#@ pair = on`,
and one that
follows the macOS appearance with `#@ follow = on`; the colour lines are those of the mode you saved
in. A file without these lines holds a theme's colours only.

Buttons, the lit segment of the {menu}[Mode] switch, badges and the quick pick's selected row
draw their text white or black, whichever reads better, when the theme gives no text colour for
them.

{env}`IDEIL_THEME` chooses the theme at start: unset, the theme file if there is one; `light` for
Light+; `dark` for the default dark theme; a path for another theme file (read at start, written
by Save); `off` for the default with no file read or written. In a terminal with fewer colours,
24-bit colours are mapped to the nearest the terminal has.
