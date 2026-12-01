/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The Window" =>
%%%
tag := "window"
htmlSplit := .never
%%%

IDEiL's window is laid out the way VS Code's is, so most of it will look familiar: a title row
across the top, a narrow activity bar and the side bar on the left, the editor in the middle, the
infoview on the right and the panel below; the status bar along the bottom is hidden until you ask
for it ({menu}[View ▸ Status Bar]). This chapter names the
parts, shows how to arrange them, and describes the tools that work everywhere: the command
palette, the context menus, the dialogs and the notifications.

:::annotated IdeilManual.Figures.Shots.windowTour
The window on a small project: the cursor is inside a proof, so the infoview shows its goal; the
Problems tab lists the file's warning and error, which the editor also shows inline.
:::

Every part reacts to the mouse, and everything the mouse can do can also be done from a menu,
the command palette or the keyboard. The terminal editor draws the same parts with characters;
{ref "tui"}[The Terminal Editor] lists the differences.

# The Title Row
%%%
tag := "command-bar"
%%%

The row at the top of the window (the macOS title bar, with the window's three buttons at its
left) holds, from left to right:

: The {kbd}[≡] button

  Opens the menus as a pop-up menu: the same menus as the menu bar, which is useful in full
  screen and in the terminal editor, where there is no menu bar.

: The arrows ← and →

  {cmd}[Go Back] and {cmd}[Go Forward] through the places you jumped from (see
  {ref "navigation"}[Navigating Code]); dimmed when there is nowhere to go.

: The command center

  The box in the middle shows the active file and the folder (`Basic.lean — my-project`). A
  click opens {cmd}[Go to File…]; type `>` first to search commands instead (see
  {ref "palette"}[The Command Palette]).

: The layout buttons

  At the right, three buttons show or hide the side bar, the panel and the infoview. A button
  is bright while its part is shown.

# The Activity Bar and the Side Bar
%%%
tag := "activity-bar"
%%%

The activity bar is the column of icons at the far left. Its buttons:

* *Explorer* shows or hides the side bar with the file tree ({kbd}[Cmd-B]);
* *Search* opens {cmd}[Search: Find in Files…] (see {ref "find-in-files"}[Searching Files]);
* *Source Control* opens the git menu; its badge counts the changed files (see
  {ref "git"}[Source Control]);
* *Blueprint* runs {cmd}[Blueprint: Open] (see {ref "blueprint"}[Blueprints]);
* *Documentation* opens the documentation (this manual and the Lean Language Reference) in a web
  tab, or brings its tab forward on the page it shows
  ({cmd}[Help: Documentation], see {ref "help-menu"}[The Help Menu]);
* the gear at the bottom opens the *Manage* menu: {menu}[Command Palette…],
  {menu}[Keyboard Shortcuts], {menu}[Color Theme…] and {menu}[Color Theme Editor]. The palette
  command for the same menu is {cmd}[Manage…].

The side bar shows the folder's files (the {ref "explorer"}[Explorer]) and, below them, the
*Outline* of the active file (see {ref "outline"}[The Outline and Breadcrumbs]). The line
between them is a sash: drag it to give the Outline any height (each part keeps at least its header
and one row), double-click it to give the Outline back its automatic height. The height is kept
while the Outline is folded and in the folder's session. Hovering over an icon-only control shows
its name in a tooltip.

# Arranging the Window
%%%
tag := "window-layout"
%%%

: Showing and hiding

  {kbd}[Cmd-B] shows or hides the side bar, {kbd}[Cmd-J] the panel, {kbd}[Cmd-Shift-Enter] the
  infoview ({kbd}[F9] in the terminal). The same commands are in the {menu}[View] menu and on the
  layout
  buttons of the title row.

: Sizes

  Drag the border between two parts to resize them: the side bar's right edge, the infoview's
  left edge, the line between the editor and the panel, or the line between two editor groups.
  In the app the parts have VS Code's smallest sizes: the side bar and the infoview 170 points
  wide, an editor group 220 points wide and 70 high, the panel 77 points high. A border stops
  there, with one exception: dragged well past the side bar's smallest width (85 points further
  left), the border closes the side bar, and opens it again when you drag back without letting
  go. A border moves as far as the pointer does from where you pressed it, wherever on the border
  you pressed. Two editor groups keep their proportion when the window changes size. In the app
  the panel opens at a third of the window's height as it was when the window opened, and keeps
  that height when the window changes size, until you set its height by dragging.
  A double click on a border puts it back (the side bar 28 columns, the infoview 40, the panel
  its automatic height, two groups half and half). {cmd}[Sidebar: Wider] and
  {cmd}[Sidebar: Narrower] move the side bar's edge by two columns (from the command palette in the
  app, which, as VS Code, has no key for them: {kbd}[Cmd-Shift-Left] selects to the line's start
  there; in the terminal {kbd}[Ctrl-Shift-Right] and {kbd}[Ctrl-Shift-Left]), and
  {cmd}[Infoview: Wider] and {cmd}[Infoview: Narrower] (no key in the app either; in the terminal
  {kbd}[Ctrl-Alt-Left] and {kbd}[Ctrl-Alt-Right]) the infoview's.

: The focus

  The *focus* is the part that receives the keys: the editor, the side bar, the infoview or the
  panel. Click a part to focus it, or press {kbd}[F6] to move the focus to the next part and
  {kbd}[Shift-F6] back. {kbd}[Esc] in the side bar, the infoview or a list of the panel gives the
  keys back to the editor (in the Terminal tab {kbd}[Esc] belongs to the shell; {kbd}[F6] leaves
  it).

: Small windows

  In the app a window resize works as in VS Code. The editor takes the change, so the text
  stays where it is and the side bar and the infoview keep their widths. Once every editor group
  is at its smallest width, the side bar gives way, down to its smallest width, and then the
  infoview. In a window smaller than that, nothing is hidden: the parts keep their smallest sizes
  and the right-hand ones are cut off at the window's edge. A part that gave way keeps its new
  width when the window grows again; drag its border to widen it.

  In the terminal, when the window is too small for every part, IDEiL hides them in this order:
  the panel, then the side bar, then the infoview, so that the text keeps enough room. They come
  back when the window grows.

IDEiL remembers the sizes and which parts are shown, and restores them the next time; see
{ref "settings"}[Settings and Files].

# The Panel
%%%
tag := "panel"
%%%

The panel below the editor has a tab for each tool:

: Problems

  Every diagnostic of the open files and the errors of the last build. {kbd}[Cmd-Shift-M]
  ({kbd}[F10]
  in the terminal) opens it; see {ref "diagnostics"}[Diagnostics].

: Build

  The output of `lake build` and of blueprint builds, with a {menu}[Cancel] button while a build
  runs; see {ref "lake-build"}[Building the Project].

: Terminal

  A shell in the project's folder; see {ref "terminal-panel"}[The Terminal Panel].

: Search

  The results of {cmd}[Search: Find in Files…], one group per file.

: References

  The answer of {cmd}[Find All References].

: Audit, Sorries, Scratchpad

  The Comparator audit, the project's `sorry`s and the Lean scratchpad; see
  {ref "lean"}[Working with Lean].

Click a tab to show it. In a list tab, {kbd}[Up] and {kbd}[Down] move the selection and
{kbd}[Enter] (or a click on a row) jumps to the place it names. The buttons at the right of the
panel's header maximise the panel (the editor gets out of the way) and close it; a tab's own
buttons, such as the Terminal's {menu}[+] and the Build tab's {menu}[⟳], sit there too. In a
narrow window the tabs that would run into those buttons move into an overflow menu, as in VS Code:
a `...` button after the last tab lists them, and a row shows its tab (the active tab is always
shown as a tab itself).

{kbd}[Cmd-J] hides the panel, or shows it again on the tab it showed last.

# The Status Bar
%%%
tag := "status-bar"
%%%

IDEiL hides the status bar unless you ask for it: {menu}[View ▸ Status Bar], or {cmd}[View: Toggle
Status Bar Visibility] in the palette, shows it, and the same command hides it again. The choice is
kept in your settings (`statusBarVisible`, VS Code's `workbench.statusBar.visible`); a settings file
without that line, such as one an earlier version wrote, keeps the bar hidden. VS Code shows its
status bar by default; IDEiL keeps the window quieter. The terminal UI follows the same setting and
gives the freed row to the editor.

:::shot "tabs" "Two Lean tabs: Lemmas.lean not in front, with its dim dot; Basic.lean in front"
:::

While the bar is hidden, nothing it showed is lost:

* Each Lean file's tab shows its check state after its name: a count in the error colour (and the
  name in that colour) when it has errors, in the warning colour when it has only warnings, `✓✓`
  in the success colour only when it checked clean, is saved, and con-leche accepted that
  same text (the verified re-check), a dim dash (`–`, not a
  tick) when Lean's elaborator reported no errors or warnings and con-leche has not accepted
  this text (unsaved changes, the re-check not run yet or switched off),
  `⟳` while it is checked (on the tab you are looking at also while IDEiL confirms what an
  ended check rests on; on another tab only while its engine itself says it is checking),
  a clock while the verified re-check is
  still running, an error mark (and the name in the error colour) when the re-check
  rejected it, an unverified mark in the warning colour when the re-check gave no verdict
  (it declined the file, gave no answer, or ended without one), a slashed circle
  when its engine stopped, a shield in restricted mode, a changed mark (`Δ` in the terminal UI)
  when its text changed after its last check while it was not shown (Replace in Files, a reload
  from disk; it is checked when you show it), a question mark (`?`) when no running engine stands
  behind what it showed (an import was built again, the project's toolchain or lakefile changed,
  its engine ended, does not answer or started again by itself, its second check had not ended
  when you left it, no engine is kept for it, or the same file is open in another tab; it is
  checked again when you show it), the same question mark
  (`L?` in the terminal UI) when the file was checked without the project's settings because Lake
  gave no answer for it (its hover says why), and a lock on a
  read-only file. The double tick is the only tick, and only the tab you are working in shows
  it (or the dash): a tab that is not in front, and the tab shown in the editor
  group without the focus, show a dim dot (`·`) after the name where they had no errors or
  warnings when they were last in front (an unsaved tab's larger dot is at its right edge, where
  its close button goes). What such a tab keeps: its error and warning counts, the re-check's
  rejection (`K✗`), `?`, `Δ`, `⊘` and `L?`; a tick, a dash, the clock of the re-check
  and the unverified mark (`K-`) all become the dot, and come back, once confirmed, when the tab is
  shown. Each tab says what
  its file's engine said of it and of its text as it is now when IDEiL last read the engines
  (several times a second; {ref "marks-editor"}[What the Marks Mean] has the bounds):
  `✓✓` only for a check of its
  current text, never for another file's or an earlier version's, and never for something the bar
  would have qualified. Resting the pointer on the tab shows the
  state in words with the engine and check items and the engine's workers and their
  memory. In the terminal UI the tab bar shows the same marks (`⊗2`, `K✗`, `⚠1`, `K⟳`, `K-`, `–`,
  `✓✓`, `⟳`, `Δ`, `?`, `L?`, `✗`, `⊘`, `RO`), and with one file the message line shows the
  mark beside the {kbd}[F1] hint.
* Messages appear as notifications at the lower right (on the message line in the terminal UI). A
  build says when it starts and ends; a search in files that ends while its results are not shown
  says so ("Search finished: 12 results").
* A blueprint site that is behind its sources puts a badge on the Blueprint button of the activity
  bar, whether or not the site is open: the number of stale chapters (`!` when every chapter is), in
  the error colour after a failed rebuild; its hover says the site's state.
* The problems of every file are in {menu}[View ▸ Problems]; the branch is in the Source Control
  button's hover and the {menu}[Git] menu; the sorry count in {menu}[Blueprint ▸ Sorry Tracker]; the
  language in {cmd}[Change Language Mode]; the engine's workers in
  {cmd}[Lean: Show Engine Workers]; restricted mode also shows its banner under the title row.
* The cursor position, the indentation, the encoding and the line ending are shown only on the bar.

The bar shows the state of the file and of the tools that work on it. Every item is also a button:

: `⑂ main`

  The git branch. A click opens the git menu: {menu}[Commit…], {menu}[Stash],
  {menu}[Diff with HEAD], {menu}[Refresh].

: `⊗ 1 ⚠ 2`

  The number of errors and warnings in the open files. A click opens the Problems tab.

: `▤ blueprint`

  Shown in a project with a blueprint: its state (fresh, stale, building). A click opens the
  blueprint, or, while it is stale or building, a menu to rebuild it; see
  {ref "blueprint-freshness"}[Keeping the Blueprint Fresh].

: `? 3 sorries`

  The number of `sorry`s in the project, once the Sorry Tracker has run. A click opens it.

: The file name

  A click opens a menu: {menu}[Reveal in Sidebar], {menu}[Copy Path] and, for a file you can
  edit, {menu}[Revert].

: `Ln 12, Col 5`

  The cursor's position. A click opens {cmd}[Go to Line…].

: The engine

  The Lean engine of the file and its state: `idle` when it states the file checked, `⟳`
  checking, `✗` failed, `○` not responding. A click restarts it. See
  {ref "engine-status"}[Elaboration and the Engine].

: The check label

  The second checker's verdict after a save (`check: con-leche ✓ N`, pending, declined, no
  answer). A click opens a menu with {menu}[Restart Engine] and {menu}[Build Project].

: `2 fixes`

  The number of code actions Lean offers on the cursor's line. A click opens
  {cmd}[Quick Fix…].

: `Spaces: 2`, `UTF-8`, `LF`, `{} Lean 4`

  The file's indentation, encoding, line ending and language. A click on the language opens
  {cmd}[Change Language Mode]. The items at the right are dropped first when the window is
  narrow.

On an image tab the right side shows the zoom, the picture's size and the file's size instead.
An image made by PILean, a Lean image library that writes the declaration behind each picture
into its file, shows that declaration on the tab's bottom row: "Generated by `Name` —
`File.lean:12`", the start of its fingerprint and whether a `manifest.json` beside the file lists
it with the same contents and source record (matches its manifest, stale, source differs from its
manifest, not in manifest, invalid manifest, no manifest; for a file reached through a link out of
the open folder, manifest not read). The picture, the size and the verdict are all of one read of
the file; when the file changes on disk the tab shows "checking…" and reads it again, and a file
that no longer reads as a picture leaves the tab open with the reason. A click on
the row, or
`g`, goes to the declaration in the open workspace; the file, repository and commit recorded in
the image are only shown.

The row also gives the figure's standing as the file records it: "linked theorem: T (recorded in
the file; not re-checked by IDEiL)" when the figure's build linked it to the theorem or theorems
`T` (the file says `linked`, or `proved` as PILean's earlier releases wrote it), or "illustration
(recorded in the file)" when no theorem is linked to it; any other value is shown quoted, as a
standing IDEiL does not know. That is the file's own claim, and the
manifest must record the same standing (a manifest that records another makes the verdict "source
differs from its manifest"); IDEiL checks no theorem. A standing that is not well formed makes
the record no record at all. When the workspace's built blueprint site has a page for the figure
(`Figures/<name>/`), the row ends with " · p: figure page", and `p` on the image tab opens that
page through {cmd}[Blueprint: Open]; without such a page the key says why not.

An image tab opens at once and reads its file in the background: until then its bottom row says
`a.png checking…` and no picture is drawn. When the file is not a picture IDEiL can show, the tab
closes and the message line says why: "Not opened: x.png is not a readable image", "… is not a
regular file (a pipe, a device or a socket)", "… is a directory", "… is a symbolic link that leads
nowhere", "… is too large to open" (above 64 MiB). A text file is read the same careful way: a
pipe, a device, a directory, a link loop or a file above 256 MiB opens as an empty tab that cannot
be saved, with the reason on the message line, and never makes the window wait.

# Notifications and Dialogs
%%%
tag := "notifications"
%%%

Messages — a file saved, a build finished, a command that cannot run here — appear as a
notification at the bottom right of the window, with an icon for their kind. A long message wraps
onto as many lines as the window has room for above the status bar; in a window too short for all
of it a message whose meaning rests on a qualification shows a short form that says the
qualification first, any other ends its last line with `…`, and the notification's hover shows the
whole message whenever the notification does not. {cmd}[Notifications: Show Recent Messages]
lists the recent messages whole, the newest first. A
notification stays until a newer one replaces it, {kbd}[Esc] in the editor clears it, or you press
its close button; several can stack. The diagnostic at the cursor is not
repeated there: the error lens and the Problems tab show it.

A question that needs an answer opens a dialog in the middle of the window: closing a tab with
unsaved changes, quitting with unsaved tabs, saving over a file that changed on disk, replacing
in many files, deleting a file. {kbd}[Left], {kbd}[Right] and {kbd}[Tab] move between the
buttons, {kbd}[Enter] presses the selected one, {kbd}[Esc] cancels, and a click presses a
button. While a dialog is open the rest of the window does not react. In the app a dialog wraps
its text to its width (a word too long for a line is broken between its characters) and grows
with it, up to the window's height less 20 points above and below; a longer text scrolls with the
wheel and shows a slider. Tables in a dialog (Verify This Build's groups) keep their columns.

# Overlays
%%%
tag := "overlays"
%%%

The quick pick (the command palette, Go to File, Go to Symbol, the theme and language lists, the
prompts that ask for a name), the context menus, the hover and the completion list float over
the editor. They share a few rules: a click on a row picks it, the wheel scrolls a long list,
{kbd}[Esc] or a click outside closes the overlay without doing anything, and a click outside also
acts on what was clicked (a click in the text closes the palette and places the cursor).

While an overlay or a dialog is open, web pages in tabs are hidden behind it, so they never cover
it.

# The Command Palette
%%%
tag := "palette"
%%%

{kbd}[Cmd-Shift-P] (or {kbd}[F1]) opens the command palette: every command by name, with its keys
at the right. Type to filter: the letters you type must appear in the command's name in order,
not necessarily next to each other (`tgsb` finds {cmd}[View: Toggle Sidebar]); matches at the
start of words count most. {kbd}[Up] and {kbd}[Down] move the selection and {kbd}[Enter] runs the
command.

:::annotated IdeilManual.Figures.Shots.palette
The command palette: typing `toggle` keeps the commands whose names contain those letters, each
with its key.
:::

The commands you ran from the palette or the menu bar come first, newest at the top, marked as
recently used. A {kbd}[×] on such a row forgets it, and a right click in the palette offers
{menu}[Clear recently used] ({cmd}[Palette: Clear Recently Used]) and, on a recently used row,
{menu}[Forget]. The list is kept between runs.

The same box serves other lists. In {cmd}[Go to File…] ({kbd}[Cmd-P]) a first character changes
what it searches:

: `>`

  Commands, as in the palette.

: `@`

  The declarations of the active file, as in {cmd}[Go to Symbol in File…].

: `:`

  A line number: `:120` goes to line 120.

# Going to a Line
%%%
tag := "go-to-line"
%%%

{kbd}[Ctrl-G] ({cmd}[Go to Line…]; the Control key in the app, as in VS Code for Mac, where
{kbd}[Cmd-G] finds the next match) asks for a line number, with an optional column (`120:4`). The
editor shows the line while you type; {kbd}[Enter] goes there, {kbd}[Esc] returns to where you
were. The jump is recorded, so {cmd}[Go Back] returns.

# Context Menus
%%%
tag := "context-menus"
%%%

A right click opens a menu of what makes sense at that place; {kbd}[Shift-F10] opens the one of
the text at the cursor. The most useful ones:

: In the text

  {menu}[Cut], {menu}[Copy] and {menu}[Paste]; on a name: {menu}[Go to Definition],
  {menu}[Show Hover], {menu}[Find All References], {menu}[Rename Symbol] and
  {menu}[Open Documentation]; {menu}[Quick Fix…] when Lean offers fixes on the line;
  {menu}[Toggle Line Comment]; in a Markdown file, the preview; in a project with a blueprint,
  {menu}[Reveal in Blueprint]; {menu}[Select All]. The cursor moves to the click first, unless
  the click is inside the selection, which is kept.

: On a tab

  {menu}[Close], {menu}[Close Others], {menu}[Close to the Right], {menu}[Close Saved],
  {menu}[Close All], {menu}[Save], {menu}[Open to the Side], {menu}[Move to Other Group],
  {menu}[Copy Path], {menu}[Reveal in Sidebar], {menu}[Revert], {menu}[Diff with HEAD],
  {menu}[Compare With…]; a web tab adds {menu}[Move to New Window].

: In the Explorer

  {menu}[New File…], {menu}[New Folder…], {menu}[Rename…], {menu}[Delete…],
  {menu}[Reveal in Sidebar], {menu}[Copy Path], {menu}[Refresh]; on a folder also
  {menu}[Open as Workspace].

: In the panel

  On a row, {menu}[Jump]; anywhere, {menu}[Hide Panel]; in the Terminal also {menu}[Copy],
  {menu}[Paste] and {menu}[Kill Shell].

: In the infoview

  {menu}[Pin / Unpin] and {menu}[Toggle Infoview].

: On the status bar and the title row

  The status bar's menu has the panel's tabs and {menu}[Key Reference]; the command center's has
  {menu}[Command Palette…], {menu}[Go to File…], {menu}[Go to Symbol…] and
  {menu}[Go to Line…].

{kbd}[Up], {kbd}[Down] and {kbd}[Enter] work in a context menu as in any list; any other key
closes it and does what it does in the editor.

# Zoom
%%%
tag := "zoom"
%%%

The editor's font is Menlo at 12 points. {kbd}[Cmd-=] makes it one point larger, {kbd}[Cmd--]
one point smaller (between 6 and 40 points) and {menu}[View ▸ Reset Zoom] returns to 12 (VS
Code's {kbd}[Cmd-0] focuses its side bar); the whole window
follows, and the panes keep their sizes; every pane scrolled to part of a line keeps showing the
same line. On an image tab the same keys zoom the image instead.
Zoom is a feature of the app; a terminal has its own font size.

# Scrollbars
%%%
tag := "scrollbars"
%%%

The editor, the file tree, the infoview and the panel have overlay scrollbars at their right
edge, as in VS Code. A dragged slider follows the pointer exactly, point by point. A press in the
track above or below the slider scrolls so that the slider is centred on the press, and holding
the button then drags it, as VS Code does by default (`editor.scrollbar.scrollByPage` off); it
does not move by a page. This holds for every scroll bar of the app: the editor groups, the
Explorer, the infoview, the Problems, Search and References tabs, the build output, a Markdown
preview, the OUTLINE section, the Key Reference, a hover and the completion list. In the terminal
editor the sliders move by rows. The wheel
scrolls everything, including the lists of the overlays; with a trackpad or a wheel that tilts,
the editor also scrolls sideways. As in VS Code, a wheel notch scrolls 50 points and a trackpad
1.25 points for each point your fingers move, every notch counts however fast you turn the wheel,
and {kbd}[Option] with the wheel scrolls five times as far, in the terminal panel too. A file in
the editor scrolls point by point, not a line at a time, so the top and the bottom line can show
in part; a key brings the line with the cursor back in whole. So do the file tree, the panel's
lists, the quick pick, a hover, the infoview, a diff, a Markdown preview (its toolbar stays put),
the Welcome page, the OUTLINE section, the Key Reference and the scratchpad, and their sliders move
with them; a click on a row shown in part acts on that row. The OUTLINE section shows its slider
while the pointer is over it. Their keys still move by whole rows (the Key Reference's arrows and
pages, the scratchpad's {kbd}[Page Up] and {kbd}[Page Down]). The build output and the Library
page scroll point by point too; the terminal panel scrolls a line at a time. The wheel
scrolls the part of the window under the pointer, also the editor group without the focus, and
leaves the focus where it is. In a list (the
panel's, the quick pick's, the Welcome page, the theme designer's, the Library page) the wheel
moves the view and leaves the selected row where it is; a press on a row selects it without moving
the list, and a key that selects a row out of view brings it into view. A press that arrives
together with wheel turns acts on the row that was drawn under the pointer. Turning the wheel
while you drag a selection in the editor extends the selection to the text under the pointer.
{cmd}[View: Toggle Scrollbars] ({menu}[View ▸ Scrollbars]) hides or shows them.

The editor keeps its scroll position for everything that neither moves the cursor nor changes the
text: showing or hiding the side bar, the panel, the infoview or the Problems tab, {kbd}[Esc],
Copy without a selection, dragging a divider, resizing the window. A typed character, a cursor
move, a switch of tab or group and a jump bring the cursor into view; the find bar always shows
the match it goes to.

# Smooth Scrolling
%%%
tag := "smooth-scrolling"
%%%

With smooth scrolling on, the app eases a scroll to where it goes instead of jumping there, as VS
Code does with `editor.smoothScrolling`: a mouse-wheel notch, and in the editor {kbd}[Page Up],
{kbd}[Page Down], a jump (Go to Line, a search hit, the end of the file) and any key that moves
the view, glide there in an eighth of a second, quickly at first and slowing at the end. A notch
during the glide adds to it without a jump back. Scrolling with a trackpad, a click on a scroll
bar and the terminal panel are never eased (your fingers already move the view smoothly). A click
during a glide lands on what is drawn under the pointer, and a glide ends with its pane or
document: closing a popup or switching tabs during one leaves no position nobody chose. It is
off unless you switch it on: {cmd}[View: Toggle Smooth Scrolling] in the command palette switches
it, and the choice is kept (`smoothScrolling` in {ref "settings"}[the settings file]).
