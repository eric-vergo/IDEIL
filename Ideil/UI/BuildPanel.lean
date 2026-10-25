import Ideil.Core.Buffer
import Ideil.Term.Screen

/-!
# Build panel (WP-05)

A bottom pane under the editor (and goals pane), above the message line:

```
| editor ...                                   | goals |
|-- Build: exit 1 in 0.9 s, 1 error (Ctrl-E next, Esc hides) --|
| ✖ [4/5] Building Lakeproj.Bad                               |
| error: Lakeproj/Bad.lean:6:8: Unknown identifier ...        |
| message line                                                |
| status bar                                                  |
```

`Data` is owned by the engine bridge (it runs `lake build` and parses the
output, `Ideil.Project.Build`); `visible` and `sel` belong to the reducer.
The pane takes a third of the rows (at most 10; 8 at 80x24) and is not drawn
below 12 rows.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

/-- A located build message, resolved against the open file by the bridge. -/
structure BuildEntry where
  /-- `file:line:col` as printed by Lake (relative to the workspace root). -/
  label : String
  /-- 1-based line, 0-based column (Lean's message format). -/
  line : Nat
  col : Nat
  isError : Bool
  /-- The message is about the file open in the editor. -/
  inOpenFile : Bool
  /-- Index into `BuildData.lines`. -/
  outLine : Nat
  deriving Repr, Inhabited, BEq

structure BuildData where
  lines : Array String := #[]
  entries : Array BuildEntry := #[]
  running : Bool := false
  /-- Header text, e.g. `running 1.2 s` or `exit 1 in 0.9 s, 1 error`. -/
  summary : String := ""
  deriving Repr, Inhabited, BEq

structure BuildPanel where
  data : BuildData := {}
  visible : Bool := false
  /-- Entry last jumped to (Ctrl-E). -/
  sel : Option Nat := none
  deriving Repr, Inhabited

namespace BuildPanel

/-- Rows taken by the pane in a terminal with `rows` rows (0 when hidden). -/
def height (p : BuildPanel) (rows : Nat) : Nat :=
  if !p.visible || rows < 12 then 0 else min 10 (rows / 3)

/-- Next entry to jump to: errors first; warnings only when there are no errors. -/
def nextEntry (p : BuildPanel) : Option Nat := Id.run do
  let es := p.data.entries
  let pick := if es.any (·.isError) then fun (e : BuildEntry) => e.isError else fun _ => true
  let start := match p.sel with | some i => i + 1 | none => 0
  for k in [0:es.size] do
    let i := (start + k) % es.size
    if pick es[i]! then return some i
  return none

/-- Draw into rows `[top, top + h)` over the full width. -/
def draw (scr : Screen) (p : BuildPanel) (top h cols : Nat) : Screen := Id.run do
  if h == 0 then return scr
  let mut scr := scr
  let hdrStyle : Style := { reverse := true, bold := true }
  scr := scr.fill top 0 cols { ch := ' ', style := hdrStyle }
  let nErr := (p.data.entries.filter (·.isError)).size
  let keys := if p.data.running then "Esc hides"
    else if nErr > 0 then "Ctrl-E next error, Esc hides" else "Ctrl-B rebuild, Esc hides"
  scr := scr.putStr top 0 s!" Build: {p.data.summary}  ({keys})" hdrStyle cols
  let body := h - 1
  let lines := p.data.lines
  let selLine? := p.sel.bind fun i => (p.data.entries[i]?).map (·.outLine)
  -- tail of the output, or a window that shows the selected entry
  let first := match selLine? with
    | some l => if l + body > lines.size then lines.size - min body lines.size else l - min l (body / 2)
    | none => lines.size - min body lines.size
  let errLines := p.data.entries.filter (·.isError) |>.map (·.outLine)
  for i in [0:body] do
    let li := first + i
    if h : li < lines.size then
      let style : Style :=
        if selLine? == some li then { reverse := true }
        else if errLines.contains li then { fg := Color.red }
        else {}
      scr := scr.putStr (top + 1 + i) 0 lines[li] style cols
  return scr

end BuildPanel

end Ideil.UI
