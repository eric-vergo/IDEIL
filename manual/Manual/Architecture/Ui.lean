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

`Ideil.UI` is the editor itself: everything a person sees and does, written once and shown by two
front ends. Its core is pure — about 150 modules that hold the editor's state, turn events into a
new state and a list of requests, and describe each frame as data — and on top of it sit a few
modules that are not: the loop the two shells share, which carries out the requests, and the
engine bridge, which connects the editor to an engine. This chapter is the map of the user
interface; the chapters after it take one part each.

# Two Front Ends, One Core
%%%
tag := "arch-ui-two"
%%%

The terminal editor `ideil` draws the editor in character cells with escape sequences. The macOS
app `ideil-gui` draws the *same cells* with its own renderer and, over them, a layer of *pixel
chrome*: tabs, the side bar, the status bar, pop-ups and widgets drawn in window points so that
they look like VS Code's. Both run the same reducer on the same state, so a feature written for
one works in the other. The GUI's extra layer is computed from the same state by pure functions,
and every point of it stands for a cell of the grid, so the reducer's mouse rules serve both.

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

The rule that makes this work is the one {ref "arch-overview-reducer"}[The Pure Reducer] states:
the user interface performs no effect. An effect is a value of {name}`Ideil.UI.Cmd` that the shell
runs, and its result comes back as an event.

# The Parts
%%%
tag := "arch-ui-parts"
%%%

: {ref "arch-ui-state"}[State and Events]

  The {name}`Ideil.UI.State` record and its documents, what the reducer is fed
  ({name}`Ideil.Term.Event`, {name}`Ideil.UI.AppMsg`) and what it asks for ({name}`Ideil.UI.Cmd`,
  {name}`Ideil.UI.AppJob`), the engine's updates, and the settings and sessions as the user
  interface sees them.

: {ref "arch-ui-reducer"}[The Reducer and Commands]

  {name}`Ideil.UI.State.update` and the order in which it offers a key, a mouse event or an
  answer to the parts of the editor; the closed list of commands, their handlers and the key map;
  menus, context menus and the quick pick.

: {ref "arch-ui-editing"}[Editing and Navigation],
  {ref "arch-ui-workspace"}[Around the Editor]

  The editor's features one by one, each a small piece of pure state and the reducer code around
  it: find, diagnostics, the engine-backed navigation, the infoview; the file tree, git, search,
  the panel's tabs, the special tabs, the blueprint.

: {ref "arch-ui-views"}[Layout and Cell Views]

  Where every pane goes, in cells; the functions that draw the state into a `Screen`; the caches
  that keep a frame cheap.

: {ref "arch-ui-chrome"}[Pixel Chrome and Hit Testing]

  The GUI's layer in window points, how it is composed with the cells, the per-frame hit map that
  turns a point back into a cell, the named targets, and the view models.

: {ref "arch-ui-themes"}[Themes], {ref "arch-ui-math"}[Math Preview]

  Themes as data and the VS Code colours they are generated from; formulas in comments and
  Markdown shown as rendered math, from the scanner to the drawn glyphs and paths.

: {ref "arch-ui-shell"}[The Shell Loop and the Engine Bridge]

  The impure modules on top: the loop the two shells share, the jobs, and the bridge to the
  engines.

The GUI's own shell — its backend, frame loop, input, rendering and web views — has chapters of its
own, starting with {ref "arch-gui"}[The GUI Shell].

# How the Modules Are Arranged
%%%
tag := "arch-ui-arrangement"
%%%

The core's file names follow its import order, and the import order follows from one fact: the
state record holds every feature's state, so a feature's *data* must sit below the record and its
*behaviour*, which reads and writes the whole state, above it.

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

So a feature usually has up to three modules: {api}`Ideil.UI.Find` holds the find bar's state and
its search, {api}`Ideil.UI.RunPanel` the keys and commands that change it, and
{api}`Ideil.UI.PxFind` its pixel widget. The `Run` modules are the *command handlers*;
{api}`Ideil.UI.Update` puts them together into the reducer. A view that needs a handler's helpers is
drawn in the handler's module or above it, which is why some cell painters live in `Run` modules
(the image tab's toolbar is drawn in {api}`Ideil.UI.RunImage`, the web tab's in
{api}`Ideil.UI.RunWebTab`).

Three conventions hold everywhere:

* Every function of the core is a function of its arguments. Time is the state's `nowMs`, set by
  the clock tick; sizes come in through {name Ideil.Term.Event.resize}`Event.resize`; the GUI's
  measurements (the cell size in
  points, the UI font's advances) are fields the GUI shell sets before a frame.
* The core imports nothing of the `Lean` library and nothing of the engines or the project
  services. Where it needs their data — diagnostics, goals, symbols, locations — it has its own
  mirror types ({name}`Ideil.UI.Diag`, {name}`Ideil.UI.UILocation`, {name}`Ideil.UI.UISymbol`, …),
  and the engine bridge converts. The layer gate enforces this
  ({ref "arch-overview-layers"}[The Layers]).
* A module's docstring names the decision records behind it, and each declaration's docstring
  says what it is for; the {ref "api-reference"}[API Reference] shows them.

# A First Example
%%%
tag := "arch-ui-example"
%%%

The whole interface can be driven without a terminal or a window. Here a state with one document
receives the key that opens the command palette, three characters of a query and Enter; the
palette's filtering, its selection and the command it runs are all the reducer's.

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

F1 opened the palette, `dup` selected *Duplicate Line*, Enter ran it; the two commands ask the
shell to tell the engine about the edit and to retitle the window.
