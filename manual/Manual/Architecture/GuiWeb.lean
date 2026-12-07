/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import IdeilGui.Menu
import IdeilGui.WebSync

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "Web Tabs and Native Integration" =>
%%%
tag := "arch-gui-native"
htmlSplit := .never
%%%

Some parts of the macOS app are native AppKit and WebKit objects that the cell grid cannot draw.
These are the menu bar, the Open dialogs, and the web views. The web views show blueprints, the
manual, the books and other pages. Web tabs are the only web views of the app. The own code of IDEiL
lays out and draws formulas ({ref "arch-ui-math-lean"}[Math Laid Out in Lean]). For each native
object, the work is in three parts:

* The reducer keeps the data and tells what must be there.
* The shell tells the native side what changed.
* What the native side must tell comes back as an event.

This chapter describes the three parts, and the rules that IDEiL applies to the links in its web
pages.

# Native Menus
%%%
tag := "arch-gui-native-menus"
%%%

The menu bar is data ({name}`IdeilGui.Menu.menus`). It holds the command menus of the shared menu
tree ({ref "arch-ui-reducer-menus"}[Menus, Context Menus and the Quick Pick]). Around them are the
application menu of AppKit itself (About, Hide, Quit) and the Window menu. After the window is open,
the shell sends the C side one line for each entry ({name}`IdeilGui.Menu.encode`). The line holds
the menu, the title, a *key spec* and an id. The id is the index of the entry or, for a native item,
the selector that AppKit sends to the responder chain.

The native side puts a choice in a queue. The frame loop reads it and delivers it as
{name Ideil.UI.AppMsg.command}`AppMsg.command`. The reducer runs it as a menu command, and first
closes any open modal state.

```lean (name := guiMenuEx)
open IdeilGui in
#eval do
  for (l : String) in Menu.encode do
    let names := ["Undo", "Redo", "Back", "Forward"]
    for n in names do
      let t := "\t" ++ n ++ "\t"
      if (l.splitOn t).length > 1 then
        -- leave out the id: it is the index and moves
        let f := l.splitOn "\t"
        IO.println (" | ".intercalate f.dropLast)
```

```leanOutput guiMenuEx
Edit | Undo | 1z
Edit | Redo | 3z
Go | Back | 8-
Go | Forward | :-
```

The example leaves out the id, which is the position of the entry and moves each time that a menu
gets an entry. A key spec is one modifier character, then the key. The modifier character is `'0'`
plus Cmd 1, Shift 2, Option 4 and Control 8. The example shows Cmd-Z, Cmd-Shift-Z, and the
Control-minus and Control-Shift-minus of Go Back. The labels come from the key map
({ref "arch-ui-keymap"}[The Key Map]). Thus a menu never shows a key that does something different.

The key equivalents of the command menus are *only shown*. The delegate of the menus claims none of
them. Thus the key still gets to the editor through the key events of the window, and the reducer
handles it in context. For example, Cmd-V in the find bar pastes into the query, not into the text.

Chords and the keys that macOS keeps for itself get no equivalent. The application and Window menus
keep their native equivalents (Cmd-H, Cmd-Q, Cmd-M). *About IDEiL* is the native About panel with
the Credits of the bundle.

# Dialogs and Documents
%%%
tag := "arch-gui-native-dialogs"
%%%

*Open Folder* and *Open File* show the native open panel. The reducer asks with a synchronous job,
{name Ideil.UI.AppJob.pickPath}`AppJob.pickPath`, because the panel blocks on the user in all cases.
The native side runs it on the main thread. The answer comes back as
{name Ideil.UI.AppMsg.pathPicked}`AppMsg.pathPicked`. It is a path, a cancel, or `unsupported` for a
backend without dialogs. With `unsupported`, the reducer shows its own path prompt
({ref "arch-ui-workspace-root"}[The Workspace]).

Documents sent to the running app arrive through the same queue rules, as
{name Ideil.UI.AppMsg.openPaths}`AppMsg.openPaths`. Examples are an `open` command, a drop on the
Dock icon, and *Open With*.

# Web Tabs
%%%
tag := "arch-gui-web"
%%%

A web tab is a `WKWebView` that covers the page rectangle of the tab. The reducer keeps the tabs as
data. In the {name Ideil.Term.Screen.webs}`Screen.webs` of each frame, it lists the rectangle that
each visible page covers ({ref "arch-ui-workspace-tabs"}[Special Tabs]). The views themselves are
part of the backend, one for each tab id. Each is in a host view above the GL view of the window.

After each presented frame, {name}`IdeilGui.webSync` compares the state with what it told the
native side the last time. It keeps this in a {name}`Ideil.UI.WebSync` record in the shell. It sends
only the difference, in a fixed order:

```
  1  a tab no longer live          webViewClose
  2  newly detached / docked       webViewDetach / webViewDock
     a new load sequence number    webViewLoad
  3  each shown page               webViewShow (new, or moved)
     shown before, not now         webViewHide
  4  a modal overlay opens         the window takes the keys;
                                   they go back when it closes
  5  the pixel overlays over it    webViewHoles (when changed)
```

With pixel chrome, the rectangle of a page comes from the tile that shows its cells. If not, it
comes from its cells and the metrics of the font. The *holes* are the regions where the own pixel
overlays of IDEiL are over a docked page. Examples are a toast, a menu, the quick pick and a dialog.
The native side masks the page there. Thus a native view never hides an overlay that the editor
draws.

Detach moves the same view, with its page state, into its own window, and dock moves it back. Each
call is one line in the log of the stub, so the tests fix the order above.

On the own sites of IDEiL, the toolbar is the slim row: `◀ ▶ ⟳` and `Lean`, with no address, and the
tab has no breadcrumbs ({name Ideil.UI.State.webSlim}`State.webSlim`). These sites are the
documentation server with the manual and the bundled books, and a blueprint or a generated site (by
{name Ideil.UI.WebSource.of}`WebSource.of`). Another is the site on which the tab was opened. Open
in Browser and Detach are commands of the View menu, the palette and the menu of the tab. An
external page, and an own page whose load failed, have the full toolbar.

The Proved Properties chapter's own origin is also an own site
({name Ideil.UI.State.chapterShown}`State.chapterShown`). Only a release has this origin. On its
pages, the slim row shows the mark `verified-filled` and the words of
{name Ideil.UI.chapterNote}`chapterNote` between `⟳` and `Lean`. The app draws this mark, and its
target is `web:chapter`. The mark shows only when the last load of the tab ended at the URL of one
of the chapter's pages ({name Ideil.UI.SiteState.chapterPages}`SiteState.chapterPages`). It does not
show while a load or a navigation is pending, after a failed load, or on any other URL of that
origin. A page can draw a check mark in its own content. Only the mark in the toolbar row is the
mark of the app. The tab's own back and forward buttons between the manual's origin and the
chapter's origin load the page in the tab ({name Ideil.UI.WebTab.histStep}`WebTab.histStep`).

The full toolbar shows a page of the own sites of IDEiL by its path in the site
({name Ideil.UI.WebLocation.shown}`WebLocation.shown`). The tab remembers the base of the site on
which it was opened, `http://127.0.0.1:<port>/<token>/`. Thus the token of the server never shows
there. The tab keeps the real address for history, reload and Open in Browser. All other pages show
their full address.

The path and the fragment are shown percent-decoded
({name Ideil.UI.WebLocation.forDisplay}`WebLocation.forDisplay`). Each part stays raw in these
cases:

* Its escapes are malformed, or are not UTF-8.
* It can show a control, direction-changing or invisible formatting character. Examples are the
  zero-width space and joiners, the word joiner, U+2061 to U+2064, the byte-order mark and the soft
  hyphen.

The escapes of `/`, `?`, `#` and `%` stay, so that the text names the same page. The status messages
about these pages go through the same function
({name Ideil.UI.State.siteShown}`State.siteShown`, which knows the served blueprint and the site of
each tab). These messages are about opening, failed loads, the served blueprint, and the viewer of
the terminal.

The native side reports back as web events:

* a finished load, with the URL really shown
* the title of the page
* its history, that is, if back and forward are possible
* a failed load, shown as a local error page
* a link to a different site. The reducer gets them as
  {name Ideil.UI.AppMsg.webEvent}`AppMsg.webEvent`, and applies them to the data of the tab.

The host view stops what the page gets (keys, clicks, scrolls) before it gets to the view of the
editor. It routes Cmd keys between the page, the menu bar and IDEiL. Find in a page uses the own
find of WebKit. {name Ideil.UI.AppJob.webTabEval}`AppJob.webTabEval` runs the scripts that IDEiL
writes in the page: the stale banner of the blueprint, and a reload that keeps the scroll position.

# Links in the Pages
%%%
tag := "arch-gui-web-links"
%%%

The pages of IDEiL link back into the editor with two URL schemes:

* `lean:`: a declaration, or a source position
* `ideil:`: a file of the own source of the app, from the API pages of the manual.

The navigation delegate cancels each such navigation and reports it:

* as a jump, when WebKit marks it as a *link activation* that the *user* started. A WebKit that does
  not answer that question counts as "no".
* as `blocked` in all other cases: a location change, a synthetic click on a link that the script
  made, a new window.

Lean makes the decision (`WebGate` in {api}`Ideil.UI.WebPolicy`, pure). A jump acts only when IDEiL
itself recorded a pointer press in that page in the last two seconds. The jump uses up the press.
The press comes from the host view of the page, which reports each left press that lands in the page
(the `focus` event). Thus the judgement of WebKit itself is a second check, not the only one.

Links to other sites go through the same gate, with a limit for each tab of three in ten seconds.
The `web <id> click` step of a scripted GUI sends its own press before its click, as the hand of a
user does. Its `eval` step is a page script, and sends no press. The viewer of the terminal applies
the same gate to the jumps that it passes on.

The events wait in a queue of 64 in plain C ({file}`c/ideil_gui_webq.c`) until the next frame. What
a page can cause in bulk takes at most 48 places: navigations, links to other sites, refused jumps.
Thus a page that floods the queue cannot push out the loads, titles, presses and jumps that keep
the state of the tab true.

Lean decides what a `lean:source/<path>:<line>:<col>` link can open
({ref "arch-sites-links"}[Between the Code and the Site]):

* After its percent-encoding is decoded, the path must be relative, and must name a `.lean` file.
  It must not have a `..` part, a leading `~`, a backslash or a NUL.
* IDEiL looks for it under the open folder, under a top-level folder of it, and in the packages
  that Lake checked out.
* A candidate counts only if it exists and is in its base after symbolic links are resolved.

IDEiL reports all other links as not found, and opens nothing.

A link to a different site opens in the browser of the system, not in the tab, after a press as
above. `IDEIL_WEB_EXTERNAL=tab` keeps it in the tab, for tests. IDEiL marks each page that it shows
with a `data-lean-links` attribute. The pages of the blueprint and of the manual use it to show
their links into the editor only in IDEiL.

# Testing
%%%
tag := "arch-gui-native-tests"
%%%

The stub suite fixes these items:

* the lines and key specs of the menu bar, and their round trip through the key map
* the calls of `webSync` for each change of the tabs: opened, switched, covered by an overlay,
  detached, docked, closed.

The GUI scripts control web tabs with page actions and queries. One of them is a page whose own
script tries to follow `lean:` links: IDEiL must report each attempt and follow none.
{file}`scripts/mac-menu-check.sh` reads the real menu bar of the bundled app.

# Modules
%%%
tag := "arch-gui-native-modules"
%%%

: {api}`IdeilGui.Menu`

  The menu bar as data, its key specs, and its encoding for the native side.

: {api}`IdeilGui.WebSync`

  The native views of the web tabs, which follow the tabs of the reducer after each frame.
