/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer
import Ideil.Term.Screen
import Ideil.UI.Theme

/-!
# Build panel

A bottom pane under the editor (and the goals pane), above the message line:

```
| editor ...                                   | goals |
|-- Build: exit 1 in 0.9 s, 1 error (Ctrl-E next, Esc hides) --|
| ✖ [4/5] Building Lakeproj.Bad                               |
| error: Lakeproj/Bad.lean:6:8: Unknown identifier ...        |
| message line                                                |
| status bar                                                  |
```

The engine bridge owns `Data`. It runs `lake build` and parses the output
(`Ideil.Project.Build`). `visible` and `sel` belong to the reducer. The pane takes a third of the
rows (at most 10, and 8 at 80x24). It is not drawn below 12 rows.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- A build message with a location, which the bridge resolves against the open file. -/
structure BuildEntry where
  /-- `file:line:col` as Lake prints it (relative to the workspace root). -/
  label : String
  /-- 1-based line, 0-based column (the message format of Lean). -/
  line : Nat
  /-- 0-based column (the message format of Lean). -/
  col : Nat
  /-- True if the message is an error, false if it is a warning. -/
  isError : Bool
  /-- True if the message is about the file open in the editor. -/
  inOpenFile : Bool
  /-- Index into `BuildData.lines`. -/
  outLine : Nat
  /-- The file that the entry is about, as the bridge resolved it. It is the exact `doc.path` of an
  open tab when the file is open, else the absolute path. `""` means unknown (use `inOpenFile`). -/
  file : String := ""
  deriving Repr, Inhabited, BEq

/-- The kind of the run of the panel (the UI mirror of `Ideil.Project.BuildKind`). -/
inductive BuildKind
  /-- `lake build`. -/
  | lake
  /-- `lake exe vbp build`: the blueprint site. -/
  | blueprint
  /-- The build and serve of the blueprint. -/
  | blueprintServe
  deriving Repr, BEq, Inhabited

/-- The output of a build run as the engine bridge collects it. -/
structure BuildData where
  /-- The output lines, in order. -/
  lines : Array String := #[]
  /-- The located messages parsed from `lines`. -/
  entries : Array BuildEntry := #[]
  /-- True if the run did not end. -/
  running : Bool := false
  /-- The header text, for example `running 1.2 s` or `exit 1 in 0.9 s, 1 error`. -/
  summary : String := ""
  /-- The kind of the run (the summary starts with `vbp build:` or `vbp serve:`). -/
  kind : BuildKind := .lake
  deriving Repr, Inhabited, BEq

/-- True if `l` is a `vbp build --verbose` progress line (`Blueprint: starting …`, `Blueprint:
finished … in Nms`). The panel draws these lines dimmed. -/
def BuildData.isProgress (d : BuildData) (l : String) : Bool :=
  d.kind != .lake && l.trimAscii.toString.startsWith "Blueprint: "

/-- The Build panel: the output of the run (from the bridge) and the view state of the reducer. -/
structure BuildPanel where
  /-- The output of the last run. -/
  data : BuildData := {}
  /-- True if the pane is shown. -/
  visible : Bool := false
  /-- The entry of the last jump (Ctrl-E). -/
  sel : Option Nat := none
  /-- The first output line shown. `none` follows the tail (or the selected entry). -/
  scroll : Option Nat := none
  /-- (GUI) The hundredths of a point of the first line shown that the wheel scrolled out above
  the body, while `scroll` is set (`subShown`). The value is less than the height of the line. The
  Output view of VS Code scrolls by pixels. -/
  scrollSub : Nat := 0
  deriving Repr, Inhabited

namespace BuildPanel

/-- The rows that the pane takes in a terminal with `rows` rows (0 when hidden). -/
def height (p : BuildPanel) (rows : Nat) : Nat :=
  if !p.visible || rows < 12 then 0 else min 10 (rows / 3)

/-- The next entry to jump to. Errors come first, and warnings only when there are no errors. -/
def nextEntry (p : BuildPanel) : Option Nat := Id.run do
  let es := p.data.entries
  let pick := if es.any (·.isError) then fun (e : BuildEntry) => e.isError else fun _ => true
  let start := match p.sel with | some i => i + 1 | none => 0
  for k in [0:es.size] do
    let i := (start + k) % es.size
    if pick es[i]! then return some i
  return none

/-- The first output line shown in a body of `body` rows. It is `scroll` when set (clamped), else
a window that shows the selected entry, else the tail. -/
def firstLine (p : BuildPanel) (body : Nat) : Nat :=
  let n := p.data.lines.size
  let maxFirst := n - min body n
  match p.scroll with
  | some f => min f maxFirst
  | none =>
    let selLine? := p.sel.bind fun i => (p.data.entries[i]?).map (·.outLine)
    match selLine? with
    | some l => if l + body > n then maxFirst else l - min l (body / 2)
    | none => maxFirst

/-- The hundredths of a point by which the first line shown is scrolled out, in a body of `body`
rows. It is `scrollSub` while `scroll` is set above the deepest first line (where the body shows
full lines), and 0 in other cases. -/
def subShown (p : BuildPanel) (body : Nat) : Nat :=
  let n := p.data.lines.size
  match p.scroll with
  | some f => if f < n - min body n then p.scrollSub else 0
  | none => 0

/-- Draws the pane at column `x`, row `top`, `cols` wide and `h` rows high. It draws these parts:

* the header row (` Build: <summary>` and the keys);
* the output from `firstLine` on;
* the line of the selected entry and the error lines, highlighted;
* blueprint progress lines, dimmed. -/
def draw (scr : Screen) (p : BuildPanel) (x top cols h : Nat) (th : Theme := Theme.dark)
    (nextKey : String := "Ctrl-E") (buildKey : String := "F7") : Screen := Id.run do
  if h == 0 then return scr
  let mut scr := scr
  let hdrStyle := th.panelHeader
  scr := scr.fill top x cols { ch := ' ', style := hdrStyle }
  let nErr := (p.data.entries.filter (·.isError)).size
  let keys := if p.data.running then "Esc hides"
    else if nErr > 0 then s!"{nextKey} next error, Esc hides" else s!"{buildKey} rebuild, Esc hides"
  scr := scr.putStr top x s!" Build: {p.data.summary}  ({keys})" hdrStyle cols
  let body := h - 1
  let lines := p.data.lines
  let selLine? := p.sel.bind fun i => (p.data.entries[i]?).map (·.outLine)
  let first := p.firstLine body
  let errLines := p.data.entries.filter (·.isError) |>.map (·.outLine)
  for i in [0:body] do
    let li := first + i
    if h : li < lines.size then
      let style : Style :=
        if selLine? == some li then th.panelSel
        else if errLines.contains li then th.panelError
        else if p.data.isProgress lines[li] then th.dim
        else {}
      scr := scr.putStr (top + 1 + i) x lines[li] style cols
  return scr

end BuildPanel

end Ideil.UI
