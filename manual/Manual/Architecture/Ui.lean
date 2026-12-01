/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta
import Ideil.UI.App

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "The User Interface" =>
%%%
tag := "arch-ui"
htmlSplit := .never
%%%

`Ideil.UI` is the editor itself: all that a person sees and does. It is written one time, and two
front ends show it. Its core is pure. It has about 230 modules, which do these tasks:

* hold the state of the editor
* change events into a new state and a list of requests
* describe each frame as data.

Some modules on top of the core are not pure. One is the loop that the two shells share, which does
the requests. Another is the engine bridge, which connects the editor to an engine. This chapter is
the map of the user interface. Each chapter after it is about one part.

# Two Front Ends, One Core
%%%
tag := "arch-ui-two"
%%%

The terminal editor `ideil` draws the editor in character cells with escape sequences. The macOS app
`ideil-gui` draws the *same cells* with its own renderer. Over them, it draws a layer of *pixel
chrome*: tabs, the side bar, the status bar, pop-ups and widgets. The app draws this layer in window
points, so that it looks like VS Code.

The two front ends run the same reducer on the same state. Thus a feature written for one works in
the other. Pure functions calculate the extra layer of the GUI from the same state. Each point of
the layer stands for a cell of the grid, so the mouse rules of the reducer serve the two front ends.

```
            ┌────────── pure: the Ideil.UI core ──────────┐
 key, mouse,│ Event ─▶ update ─▶ State′ ─▶ prepareFrame ─▶ │
 tick, job  │            │                  render: cells │
 answer ───▶│            ▼                  + px chrome   │
            │        Array Cmd                    │       │
            └────────────┼────────────────────────┼───────┘
                         ▼                        ▼
            shell loop: runs the Cmds,   Screen ─▶ escape codes
            jobs, engine bridge (IO)     (ideil) or pixels (GUI)
```

The rule that makes this work is the rule of {ref "arch-overview-reducer"}[The Pure Reducer]: the
user interface does no effect. An effect is a value of {name}`Ideil.UI.Cmd` that the shell runs,
and its result comes back as an event.

# The Parts
%%%
tag := "arch-ui-parts"
%%%

: {ref "arch-ui-state"}[State and Events]

  The {name}`Ideil.UI.State` record and its documents. What the reducer gets
  ({name}`Ideil.Term.Event`, {name}`Ideil.UI.AppMsg`) and what it asks for ({name}`Ideil.UI.Cmd`,
  {name}`Ideil.UI.AppJob`). The updates of the engine. The settings and sessions as the user
  interface sees them.

: {ref "arch-ui-reducer"}[The Reducer and Commands]

  {name}`Ideil.UI.State.update`, and the order in which it gives a key, a mouse event or an answer
  to the parts of the editor. The closed list of commands, their handlers and the key map. Menus,
  context menus and the quick pick.

: {ref "arch-ui-editing"}[Editing and Navigation],
  {ref "arch-ui-workspace"}[Around the Editor]

  The features of the editor, one by one. Each is a small part of pure state and the reducer code
  around it. These are find, diagnostics, the navigation that the engine supplies and the
  infoview. They are also the file tree, git, search, the tabs of the panel, the special tabs and
  the blueprint.

: {ref "arch-ui-views"}[Layout and Cell Views]

  Where each pane goes, in cells. The functions that draw the state into a `Screen`. The caches
  that keep a frame cheap.

: {ref "arch-ui-chrome"}[Pixel Chrome and Hit Testing]

  The layer of the GUI in window points, and how IDEiL composes it with the cells. The hit map of
  each frame, which changes a point back into a cell. The named targets, and the view models.

: {ref "arch-ui-themes"}[Themes], {ref "arch-ui-math"}[Math Preview]

  Themes as data, and the VS Code colors from which they are generated. Formulas in comments and
  Markdown shown as rendered math, from the scanner to the drawn glyphs and paths.

: {ref "arch-ui-shell"}[The Shell Loop and the Engine Bridge]

  The modules on top that are not pure: the loop that the two shells share, the jobs, and the
  bridge to the engines.

The shell of the GUI itself (its backend, frame loop, input, rendering and web views) has its own
chapters. They start with {ref "arch-gui"}[The GUI Shell].

# How the Modules Are Arranged
%%%
tag := "arch-ui-arrangement"
%%%

The file names of the core follow its import order. The import order follows from one fact: the
state record holds the state of each feature. Thus the *data* of a feature must be below the
record, and its *behavior*, which reads and writes the full state, must be above it.

```
  Find, Panel, FileTree, QuickPick, … a feature's state and pure
              │                       helpers (no State)
  State (State/Record and its parts)  the record, its accessors
              │
  VM/Find → CellFind → VM/CellHit     view models, cell painters
              │                       and the cell hit map
  RunCore, RunNav, … → Run → Update   the reducer
              │
  View (View/*)                       the cell views
              │
  PxTabs, PxSide, … → PxChrome        the pixel chrome
              │
  PxFrame → PxTargets → VM/Hit        composition, named targets,
                                      the hit map
```

Thus a feature usually has up to three modules. For example, {api}`Ideil.UI.Find` holds the state of
the find bar and its search. {api}`Ideil.UI.RunPanel` holds the keys and commands that change it,
and {api}`Ideil.UI.PxFind` holds its pixel widget.

The `Run` modules are the *command handlers*. {api}`Ideil.UI.Update` puts them together into the
reducer. A view that uses the helpers of a handler is drawn in the module of the handler or above
it. For this reason, some cell painters are in `Run` modules. The toolbar of the image tab is drawn
in {api}`Ideil.UI.RunImage`, and the toolbar of the web tab in {api}`Ideil.UI.RunWebTab`.

Three conventions apply in all places:

* Each function of the core is a function of its arguments. Time is the `nowMs` of the state, which
  the clock tick sets. Sizes come in through {name Ideil.Term.Event.resize}`Event.resize`. The
  measurements of the GUI are fields that the GUI shell sets before a frame. Examples are the cell
  size in points and the advances of the UI font.
* The core imports nothing of the `Lean` library, and nothing of the engines or the project
  services. Where it uses their data (diagnostics, goals, symbols, locations), it has its own
  mirror types ({name}`Ideil.UI.Diag`, {name}`Ideil.UI.UILocation`, {name}`Ideil.UI.UISymbol`, …).
  The engine bridge converts. The layer gate enforces this
  ({ref "arch-overview-layers"}[The Layers]).
* The docstring of a module names the design notes behind it. The docstring of each declaration
  tells what it is for. The {ref "api-reference"}[API Reference] shows them.

# A First Example
%%%
tag := "arch-ui-example"
%%%

You can control all of the interface without a terminal or a window. Here, a state with one
document gets the key that opens the command palette, three characters of a query, and Enter. The
reducer does the filter of the palette, its selection and the command that it runs.

```lean (name := uiFirstEx)
open Ideil.Core Ideil.Term Ideil.UI in
#eval do
  let s := State.ofDoc { buf := .ofString "def x := 1" }
  let (s, _) := s.update (.key (.fn 1))
  let type (s : State) c := (s.update (.key (.char c))).1
  let s := "dup".toList.foldl type s
  let (s, cmds) := s.update (.key .enter)
  IO.println (s.buf.toString.replace "\n" " / ")
  IO.println (cmds.map reprStr)
```

```leanOutput uiFirstEx
def x := 1 / def x := 1
#[Ideil.UI.Cmd.docChanged, Ideil.UI.Cmd.setTitle "IDEiL - untitled.lean*"]
```

F1 opened the palette, `dup` selected *Duplicate Line*, and Enter ran it. The two commands ask the
shell to tell the engine about the edit and to change the window title.
