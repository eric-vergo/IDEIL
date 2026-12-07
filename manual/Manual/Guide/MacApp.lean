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

IDEiL.app is a native Mac application. It has these features:

* a real menu bar
* the file dialogs of the system
* Retina drawing
* full screen
* the Dock
* Open With of the Finder
* web views from WebKit.

This chapter covers what is specific to the app. {ref "install"}[Getting Started] explains how to
install it.

# What the App Needs
%%%
tag := "mac-install"
%%%

The app contains IDEiL itself, but it does not contain Lean. IDEiL itself is the editor, the engine
worker, its fonts and icons, the fonts of KaTeX for the math preview, and this manual. Like `lake`,
the app uses the toolchains that elan manages in `~/.elan`. Lean 4.36.0 must be installed there. If
elan is missing, the app says so in a dialog and quits.

When the app starts, it puts these folders first on its `PATH`:

* the `bin` of the own toolchain of IDEiL
* `~/.elan/bin`
* the `bin` of Homebrew.

Thus the `lake` and `git` that the app runs are the ones that your shell finds. The app runs
nothing to find them.

The app is signed ad hoc and not notarized. The first time that you open a copy that you downloaded
or built on another Mac, you must give it permission. {ref "install"}[Install the App] describes
how. On recent macOS versions, use *System Settings ▸ Privacy & Security ▸ Open Anyway*. On older
versions, use a right click and {menu}[Open].

# Opening Files from the Finder and the Shell
%%%
tag := "mac-open"
%%%

IDEiL.app declares `.lean` files and folders as documents that it can open. Thus you have these
ways to open them:

* Drop a folder or a `.lean` file on the Dock icon of the app, or choose
  {menu}[Open With ▸ IDEiL] in the Finder.
* In a shell, run `open -a IDEiL MyProject/` to open a folder, or `open -a IDEiL Basic.lean` to
  open a file.

A document that you send to the running app opens in its window. A folder becomes the workspace. A
file opens in a tab, with its project if no folder is open yet.

To pass options or environment variables, start the executable of the app directly, or use the own
flags of `open`:

```
open -a IDEiL --env IDEIL_ENGINE=external ~/src/my-project
/Applications/IDEiL.app/Contents/MacOS/IDEiL --engine external ~/src/my-project Main.lean
```

If you start the app from the Finder, it has no folder until you open one. If you start it from a
shell with a folder or files, it works as the terminal editor does with the same arguments.

# The Menu Bar
%%%
tag := "mac-menus"
%%%

The menu bar has the application menu. Then it has {menu}[File], {menu}[Edit], {menu}[View],
{menu}[Go], {menu}[Lean], {menu}[Git], {menu}[Blueprint], {menu}[Terminal], {menu}[Window] and
{menu}[Help]. Each command menu item shows the key of its command. If you choose the item, it does
exactly what the key does. The macOS items belong to the system:

: {menu}[IDEiL]

  * {menu}[About IDEiL] (the version and the credits)
  * {menu}[Hide IDEiL] ({kbd}[Cmd-H])
  * {menu}[Hide Others] ({kbd}[Cmd-Option-H])
  * {menu}[Show All]
  * {menu}[Quit IDEiL] ({kbd}[Cmd-Q]), which asks first about unsaved changes.

: {menu}[Window]

  * {menu}[Minimize] ({kbd}[Cmd-M])
  * {menu}[Zoom]
  * {menu}[Bring All to Front].

  macOS adds {menu}[Enter Full Screen] to the View menu.

{ref "menu-map"}[The Menus] lists every entry of every menu.

# The Help Menu
%%%
tag := "help-menu"
%%%

: {menu}[Help ▸ Documentation] — {cmd}[Help: Documentation]

  This command opens the documentation in a web tab beside your code. The tab shows a page that
  lists this manual and the Lean book that comes with the app. This book is *The Lean Language
  Reference* for Lean 4.36.0, with its authors, its license and its source.

  All of it is part of the app and is served from your machine. Thus it works offline. The search
  box at the top of every page of the manual or the Reference finds pages and declarations by name.
  The *Open in Scratchpad* link after each example of the Reference puts the code of the example
  into the Scratchpad. Links to other sites (the Lean tutorials, the source of a book) open in
  your browser.

  While the tab of the documentation is open, the command selects that tab and stays on the page
  that the tab shows. The *Documentation* button of the activity bar does the same. In the
  terminal editor, the documentation opens in the viewer window or your browser.

: {menu}[Help ▸ Proved Properties] — {cmd}[Help: Proved Properties]

  This command opens the first page of the Proved Properties chapter directly. In a released app,
  the release writes each page of this chapter from the verdict of the proofs check. Each page shows
  each theorem, its statement as Lean printed it, its docstring and its axioms. The statement is in
  a box with the caption "Statement, as Lean printed it". Lean can leave out implicit arguments,
  arguments that have their default value, and universe levels. The docstring is in a different
  box with the caption "Description by the authors. Not checked." The pages hold no script, and the
  app runs no script in them.

  The web tab draws the mark only on the chapter pages of the release's own bundle, and in no other
  build. The release writes the digest of the chapter into the program `IDEiL` of its bundle. When
  the pages in the bundle of the running program have this digest, the app keeps them in memory and
  opens them at an address that serves only these pages. On these pages, the toolbar of the tab
  shows a check mark and the words "Written by this build from its proof check". The app draws this
  mark itself. It does not draw it on another page, on an error page, in a bundle of a checkout, in
  a test bundle, in a development build or with {env}`IDEIL_DOCS`. In these builds, the command
  opens the chapter as an ordinary page of the documentation, with no mark. A page can show a check
  mark in its own content. Only the mark in the toolbar row of the tab is the mark of the app. The
  other pages of the manual are documentation, not checked claims. Another page can show a link
  with the same name that goes to a different page. Thus use this command, and look for the mark in
  the toolbar.

: {menu}[Help ▸ Library] — {cmd}[Help: Library]

  This command gives access to Lean books and games to read or download
  ({ref "library"}[The Library]).

: {menu}[Help ▸ Key Reference] — {cmd}[Help: Key Reference]

  This command shows every command that has a key, with its keys, as a list over the window.
  {kbd}[Up], {kbd}[Down] and the wheel scroll the list. {kbd}[Esc] or a click outside the list
  closes it. The {ref "key-reference"}[Key Reference] chapter has the same table for the app and
  the terminal.

: {menu}[Help ▸ Verify This Build] — {cmd}[Help: Verify This Build]

  This command checks the app against the records of what went into it and what came out, file by
  file. It says if the app matches the records ({ref "verify-this-build"}[Verify This Build]).

: {menu}[Help ▸ About IDEiL] — {cmd}[Help: About IDEiL]

  This command shows the version. In the menu of the app, it is the About panel of macOS, with the
  credits.

macOS adds a search field at the top of the Help menu that finds menu items by name.

# The Window
%%%
tag := "mac-window"
%%%

The title of the window is the name of the active file. The title is `Basic.lean • — IDEiL` while
the file has unsaved changes. The title bar and the title row of IDEiL are one band, as in VS Code.
`IDEIL_TITLEBAR=native` keeps the standard macOS title bar instead.

Drag any edge or corner to resize the window, also the top ones. Where the pointer turns into a
resize arrow, a press resizes the window, as in any app. Elsewhere on the title row, a press moves
the window. A double click zooms the window, or minimizes it, as set in System Settings.

The window redraws at every step while you resize it, at the refresh rate of the display. The panes
keep their proportions. The editor keeps its scroll, as the editor of VS Code does. The text stays
where it is, unless the window grows past the room that the lines on screen must have. Then the
lines move to fill the window. The cursor can end up outside the view until you move it.

Full screen works as in any app. Use the green button or {menu}[View ▸ Enter Full Screen].

The app draws with the GPU at the resolution of the display. The editor text is Menlo, or the font
that {env}`IDEIL_GUI_FONT` names. The rest of the window uses the UI font of the system, as in
VS Code.
