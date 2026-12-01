/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "The macOS App" =>
%%%
tag := "mac-app"
htmlSplit := .never
%%%

IDEiL.app is a native Mac application: a real menu bar, the system's file dialogs, Retina
drawing, full screen, the Dock, the Finder's Open With, and web views from WebKit. This chapter
covers what is particular to it; {ref "install"}[Getting Started] explains how to install it.

# What the App Needs
%%%
tag := "mac-install"
%%%

The app contains IDEiL itself (the editor, the engine worker, its fonts and icons, KaTeX's fonts
for the math preview, and this manual) but not Lean: like `lake`, it uses the toolchains elan
manages in `~/.elan`, and it needs Lean 4.36.0 installed there. If elan is missing, the app says so
in a dialog and quits. When it starts it puts IDEiL's own toolchain's `bin`, `~/.elan/bin` and
Homebrew's `bin` first on its `PATH`, so the `lake` and `git` it runs are the ones your shell would
find; it runs nothing to work this out.

The app is signed ad hoc and not notarised: the first time you open a copy downloaded or built on
another Mac, allow it as {ref "install"}[Install the App] describes
(*System Settings ▸ Privacy & Security ▸ Open Anyway* on recent macOS versions, a right click and
{menu}[Open] on older ones).

# Opening Files from the Finder and the Shell
%%%
tag := "mac-open"
%%%

IDEiL.app declares `.lean` files and folders as documents it can open, so:

* drop a folder or a `.lean` file on the app's Dock icon, or choose {menu}[Open With ▸ IDEiL]
  in the Finder;
* from a shell, `open -a IDEiL MyProject/` opens a folder and `open -a IDEiL Basic.lean` a file;
* a document sent to the running app opens in its window: a folder becomes the workspace, a file
  opens in a tab (with its project, when no folder is open yet).

To pass options or environment variables, start the app's executable directly, or use `open`'s
own flags:

```
open -a IDEiL --env IDEIL_ENGINE=external ~/src/my-project
/Applications/IDEiL.app/Contents/MacOS/IDEiL --engine external ~/src/my-project Main.lean
```

Started from the Finder, the app has no folder until you open one; started from a shell with a
folder or files, it works as the terminal editor does with the same arguments.

# The Menu Bar
%%%
tag := "mac-menus"
%%%

The menu bar has the application menu, then {menu}[File], {menu}[Edit], {menu}[View], {menu}[Go],
{menu}[Lean], {menu}[Git], {menu}[Blueprint], {menu}[Terminal], {menu}[Window] and {menu}[Help].
Each command menu item shows the key of its command, and choosing it does exactly what the key
does. The macOS items are the system's own:

: {menu}[IDEiL]

  {menu}[About IDEiL] (the version and the credits), {menu}[Hide IDEiL] ({kbd}[Cmd-H]),
  {menu}[Hide Others] ({kbd}[Cmd-Option-H]), {menu}[Show All], {menu}[Quit IDEiL]
  ({kbd}[Cmd-Q], which asks first about unsaved changes).

: {menu}[Window]

  {menu}[Minimize] ({kbd}[Cmd-M]), {menu}[Zoom], {menu}[Bring All to Front]; macOS adds
  {menu}[Enter Full Screen] to the View menu.

{ref "menu-map"}[The Menus] lists every entry of every menu.

# The Help Menu
%%%
tag := "help-menu"
%%%

: {menu}[Help ▸ Documentation] — {cmd}[Help: Documentation]

  Opens the documentation in a web tab beside your code: a page that lists this manual and the
  Lean books that come with the app (*The Lean Language Reference* for Lean 4.36.0, with its
  authors, its licence and its source). All of it is part of the app and served from your
  machine, so it works offline; the search box at the top of every page of the manual or the
  Reference finds pages and declarations by name, and the *Open in Scratchpad* link after each of
  the Reference's examples puts its code into the Scratchpad. Links to other sites (the Lean
  tutorials, a book's source) open in your browser. While the documentation's tab is open, the
  command (and the *Documentation* button of the activity bar) brings that tab forward on the page
  it shows. In the terminal editor it opens in the viewer window or your browser.

: {menu}[Help ▸ Library] — {cmd}[Help: Library]

  Lean books and games to read or download ({ref "library"}[The Library]).

: {menu}[Help ▸ Key Reference] — {cmd}[Help: Key Reference]

  Every command that has a key, with its keys, as a list over the window; {kbd}[Up],
  {kbd}[Down] and the wheel scroll it, {kbd}[Esc] or a click outside closes it. The
  {ref "key-reference"}[Key Reference] chapter has the same table for the app and the terminal.

: {menu}[Help ▸ Verify This Build] — {cmd}[Help: Verify This Build]

  Checks the app against the records of what went into it and what came out, file by file, and
  says whether it matches ({ref "verify-this-build"}[Verify This Build]).

: {menu}[Help ▸ About IDEiL] — {cmd}[Help: About IDEiL]

  The version. In the app's menu it is macOS's About panel, with the credits.

macOS adds a search field at the top of the Help menu that finds menu items by name.

# The Window
%%%
tag := "mac-window"
%%%

The window's title is the active file's name (`Basic.lean • — IDEiL` while it has unsaved changes).
The title
bar and IDEiL's title row are one band (as in VS Code); `IDEIL_TITLEBAR=native` keeps the
standard macOS title bar instead. Drag any edge or corner to resize the window, the top ones too:
where the pointer turns into a resize arrow the press resizes, as in any app; elsewhere on the
title row a press moves the window and a double click zooms it (or minimises it, as set in System
Settings). The window redraws at every step while you resize it, at the display's refresh rate,
and the panes keep their proportions. The editor keeps its scroll, as VS Code's does: the text
stays where it is, unless the window grows past what the lines on screen need (then they move back
to fill it), and the cursor may end up outside the view until you move it. Full screen (the
green button, or {menu}[View ▸ Enter Full Screen]) works as in
any app.

The app draws with the GPU at the display's resolution; the editor text is Menlo (or the font
{env}`IDEIL_GUI_FONT` names), the rest of the window the system's UI font, as in VS Code.
