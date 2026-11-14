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

Some parts of the macOS app are native AppKit and WebKit objects that the cell grid cannot draw:
the menu bar, the Open dialogs, the web views that show blueprints, the manual and other pages, and
the offscreen web view that typesets math. For each, the reducer keeps the data and says what
should be there; the shell tells the native side what changed; and what the native side has to say
comes back as an event. This chapter describes the four, and the rules IDEiL applies to the links in
its web pages.

# Native Menus
%%%
tag := "arch-gui-native-menus"
%%%

The menu bar is data ({name}`IdeilGui.Menu.menus`): the command menus of the shared menu tree
({ref "arch-ui-reducer-menus"}[Menus, Context Menus and the Quick Pick]) with AppKit's own
application menu (About, Hide, Quit) and Window menu around them. Once the window is open the shell
sends the C side one line per entry ({name}`IdeilGui.Menu.encode`): the menu, the title, a *key
spec* and an id — the entry's index, or for a native item the selector AppKit sends to the
responder chain. A choice is queued by the native side, read by the frame loop and delivered as
`AppMsg.command`, which the reducer runs as a menu command (closing whatever modal state is open
first).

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

The example leaves out the id, which is the entry's position and moves whenever a menu gains an
entry. A key spec is one modifier character — `'0'` plus Cmd 1, Shift 2, Option 4, Control 8 — and
the key: Cmd-Z, Cmd-Shift-Z, and Go Back's Control-minus and Control-Shift-minus. The labels come
from the key map ({ref "arch-ui-keymap"}[The Key Map]), so a menu never shows a key that does
something else. The command menus' key equivalents are *shown only*: the menus' delegate claims
none of them, so the key still reaches the editor through the window's key events and is handled
by the reducer in context — Cmd-V in the find bar pastes into the query, not into the text. Chords
and the keys macOS keeps for itself get no equivalent. The application and Window menus keep their
native equivalents (Cmd-H, Cmd-Q, Cmd-M), and *About IDEiL* is the native About panel with the
bundle's Credits.

# Dialogs and Documents
%%%
tag := "arch-gui-native-dialogs"
%%%

*Open Folder* and *Open File* show the native open panel. The reducer asks with a synchronous job,
`AppJob.pickPath` (the panel blocks on the user anyway), the native side runs it on the main thread,
and the answer — a path, a cancel, or `unsupported` for a backend without dialogs — comes back as
`AppMsg.pathPicked`; with `unsupported` the reducer shows its own path prompt
({ref "arch-ui-workspace-root"}[The Workspace]). Documents sent to the running app (an `open`
command, a drop on the Dock icon, *Open With*) arrive through the same queue discipline, as
`AppMsg.openPaths`.

# Web Tabs
%%%
tag := "arch-gui-web"
%%%

A web tab is a `WKWebView` that covers the tab's page rectangle. The reducer keeps the tabs as data
and lists, in each frame's `Screen.webs`, the rectangle each visible page covers
({ref "arch-ui-workspace-tabs"}[Special Tabs]); the views themselves belong to the backend, one per
tab id, each in a host view placed above the window's GL view. After each presented frame,
{name}`IdeilGui.webSync` compares the state with what it told the native side last time (a
{name}`Ideil.UI.WebSync` record kept in the shell) and sends only the difference, in a fixed order:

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

With pixel chrome a page's rectangle comes from the tile that shows its cells, otherwise from its
cells and the font's metrics. The *holes* are the regions where IDEiL's own pixel overlays — a
toast, a menu, the quick pick, a dialog — lie over a docked page; the native side masks the page
there, so an overlay drawn by the editor is never hidden behind a native view. Detaching moves the
same view, with its page state, into a window of its own, and docking moves it back. Each call is
one line in the stub's log, so the order above is what the tests pin.

The toolbar shows a page of IDEiL's own sites by its path in the site (`WebLocation.shown`: the
tab remembers the base of the site it was opened on, `http://127.0.0.1:<port>/<token>/`), so the
server's token never appears there; the tab keeps the real address for history, reload and Open in
Browser, and any other page shows its whole address. The path and the fragment are shown
percent-decoded (`WebLocation.forDisplay`), each part raw when its escapes are malformed, are not
UTF-8 or would show a control, direction-changing or invisible formatting character (the
zero-width space and joiners, the word joiner and U+2061 to U+2064, the byte-order mark, the soft
hyphen); the escapes of `/`, `?`, `#` and `%` stay, so the text names the same page. The status
messages about these pages (opening, failed loads, the served blueprint, the terminal's viewer)
go through the same function
(`State.siteShown`, which knows the served blueprint and every tab's site).

The native side reports back as web events — a load finished (with the URL actually shown), the
page's title, its history (whether back and forward are possible), a load that failed (shown as a
local error page), a link to another site — which the reducer receives as `AppMsg.webEvent` and
applies to the tab's data. The host view keeps what the page receives (keys, clicks, scrolls) from
reaching the editor's view, and routes Cmd keys between the page, the menu bar and IDEiL. Find in a
page uses WebKit's own find, and scripts that IDEiL writes (the blueprint's stale banner, a reload
that keeps the scroll position) are run in the page by `AppJob.webTabEval`.

# Links in the Pages
%%%
tag := "arch-gui-web-links"
%%%

IDEiL's pages link back into the editor with two URL schemes, `lean:` (a declaration, or a source
position) and `ideil:` (a file of the app's own source, from the manual's API pages). The
navigation delegate cancels every such navigation and reports it: as a jump when WebKit marks it a
*link activation* that the *user* initiated (a WebKit that does not answer that question counts
as "no"), as `blocked` otherwise — a location change, a synthetic click on a link the script made,
a new window. The decision is Lean's (`WebGate` in `Ideil.UI.WebPolicy`, pure): a jump acts only
when IDEiL itself recorded a pointer press in that page within the last two seconds, and the press
is used up by the jump. The press comes from the page's host view, which reports every left press
that lands in the page (the `focus` event), so WebKit's own judgement is a second check, not the
only one. Links to
other sites go through the same gate, with a per-tab limit of three in ten seconds. A scripted
GUI's `web <id> click` step sends a press of its own before its click, as a user's hand would; its
`eval` step is a page script and sends none. The terminal's viewer applies the same gate to the
jumps it passes on.

The events wait in a queue of 64 in plain C (`c/ideil_gui_webq.c`) until the next frame; what a
page can cause in bulk (navigations, links to other sites, refused jumps) takes at most 48 places,
so a page that floods the queue cannot push out the loads, titles, presses and jumps that keep the
tab's state true.

What a `lean:source/<path>:<line>:<col>` link may open is decided in Lean
({ref "arch-sites-links"}[Between the Code and the Site]): the path must be relative, without a
`..` part, a leading `~`, a backslash or a NUL, and name a `.lean` file, after its
percent-encoding is decoded; it is looked for under the open folder, under a top-level folder of
it, and in the packages Lake has checked out, and a candidate counts only if it exists and lies
inside its base once symbolic links are resolved. Anything else is reported as not found and
opens nothing.

A link to another site opens in the system's browser rather than in the tab
(`IDEIL_WEB_EXTERNAL=tab` keeps it in the tab, for tests), after a press as above, and every page
IDEiL shows is marked
with a `data-lean-links` attribute, which the blueprint's and the manual's pages use to show their
links into the editor only inside IDEiL.

# The Math Renderer
%%%
tag := "arch-gui-math"
%%%

Formulas are typeset by KaTeX in one `WKWebView` that is in no window at all: nothing the app's
window lists could meet it, nothing can give it the keyboard or a click, and its snapshots work
without a screen. It loads the bundled KaTeX page once, with a non-persistent data store and a
content-security policy that allows only the page's own script, style sheet and fonts, so the
renderer is offline by construction (KaTeX's commands that would load a URL are off).

The frame loop hands it the formulas the reducer asks for ({ref "arch-ui-math-bitmaps"}[Bitmaps])
and never waits. The native side takes up to sixteen at a time: one asynchronous script call
typesets the batch, waits until the fonts have loaded (measured before, a formula would be too
narrow), and returns each formula's rectangle and baseline; then all their snapshots are taken at
once, at the display's pixel density, each cropped to its ink and stored in the in-memory image
store under its key. The answers wake the idle wait, the loop polls them into the state, and the
next frame lays the formulas out at their real size. A key the store still holds is answered at
once without typesetting, and a bitmap the store evicted is reported lost and asked for again.
`IDEIL_KATEX=off` keeps the Unicode approximation. Since math is laid out in Lean
({ref "arch-ui-math-lean"}[Math Laid Out in Lean]) the web view draws only the formulas LeAnTeX
does not: those with a character KaTeX has no metrics for, and those it rejects (with
`IDEIL_MATH_ENGINE=katex`, all of them).

# Testing
%%%
tag := "arch-gui-native-tests"
%%%

The menu bar's lines, key specs and their round trip through the key map, and `webSync`'s calls for
every change of the tabs (opened, switched, covered by an overlay, detached, docked, closed) are
pinned by the stub suite. The GUI scripts drive web tabs with page actions and queries, including a
page whose own script tries to follow `lean:` links (every attempt must be reported and none
followed), and `scripts/mac-menu-check.sh` reads the real menu bar of the bundled app.

# Modules
%%%
tag := "arch-gui-native-modules"
%%%

: {api}`IdeilGui.Menu`

  The menu bar as data, its key specs and its encoding for the native side.

: {api}`IdeilGui.WebSync`

  The web tabs' native views following the reducer's tabs after each frame.
