/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.App
import Ideil.UI.Layout.Points
import Ideil.UI.Panel

/-!
# The frame trace

With `IDEIL_GUI_TRACE=1` every drawn frame of the GUI logs one `ft` line on stderr (live frames
during a window resize also with `IDEIL_GUI_LIVE_LOG=1`): when the frame's step started, when the
idle wait before it woke, when the Lean side handed the frame to the backend and when the backend
returned, the layout as drawn (the cell, the editor text's left x, the side bar card's width, the
infoview's width, the scroll position, the caret) and the wheel events the reducer got. The C
side adds its own lines (`c/ideil_gui_trace.c`): `ftc` per frame (the work's end, the swap, the
poll's start, the frame call's end, the arrival of the frame's first input at its GLFW
callback), `fwh` per GLFW scroll event and `ft-clock` once. `scripts/trace-stats.py` turns a
trace into the parity metrics' figures (frame rates, input to swap, scroll distances, the
resize's layout stability).

The format, version 1. Each line is a tag and `key=value` words; a reader ignores keys it does not
know, later versions only add keys at the end of a line. Times are nanoseconds of the monotonic
clock `IO.monoNanosNow` reads (the C side reads the same clock, `CLOCK_MONOTONIC_RAW`); `0` is
"none"; lengths are window points (the cell's in hundredths of a point).

```
ft v=1 n=<frame> k=main|live t0=<step start> tw=<idle wake> tl=<Lean side done> te=<backend done>
   win=<w>x<h> grid=<cols>x<rows> cell=<w>x<h> tx=<text x> ed=<card x>:<card w>
   side=<side bar w> info=<infoview w> sl=<scrollLine> sc=<scrollCol> cl=<caret line>
   cc=<caret col> ev=<events> wv=<vertical wheel events> wh=<horizontal> wrem=<remainder>
   sp=<scroll position> lp=<pane scroll position> gw=<editor groups' width>
   why=<causes>
fi v=1 t=<return of an idle wait> ms=<its longest wait> woke=<1: an event ended it, 0: timed out>
```

`why` lists what asked for the frame, comma-separated (`-`: nothing named): the pacing flags
(`due`, `fade`, `want`, `answer`) and the causes the loop noted (`Ideil.UI.noteCause`): an event's
kind (`key`, `mouse`, `resize`, `focus`, `close`, `job` for a background job's answer), and
`engine:<fields>` (the fields an engine poll's update set, `EngineUpdate.tag`) or `goals`.

`wv` and `wh` list the frame's wheel events as signed hundredths of a step (`+` down / right;
`+0` and `-0`: a step of unknown size, as a scripted `wheel` step sends), `-` for none; `wrem` is
the wheel's carried remainder in signed points (`WheelState.acc`, `remField`: what the surface
that took the last event has travelled less than its whole rows); `sp` is the editor's scroll
position in hundredths of a point (`State.scrollPos`: `sl` rows of the cell height and the part of
a row below them, which a text tab with pixel chrome scrolls by); `lp` is the scroll position in
hundredths of a point of the pane or list the last wheel event scrolled (`paneField`: the tree, a
panel list, the quick pick, the hover, the infoview, Welcome, the completion list, the build
output, the Library page, the OUTLINE section, the key reference, the scratchpad), `-` when that
was the editor or nothing; `gw` is the width in points of the editor groups (the left group's,
`groupsField`): the editor card less its border points, the width Code-OSS gives its editor part and
holds at 220 before the side bar shrinks (`-` without pixel chrome). A main frame's `ftc` line
comes right before its `ft` line. A main frame's `t0` is taken right after its step's event poll
(`Backend.gatherInput`), so the live frames of a resize inside that poll are not counted as the
frame's work.

## Main definitions

* `geom`, `line`: one frame's fields and line (pure).
* `noteStep`, `noteWake`, `emitMain`, `emitLive`: what `IdeilGui.Loop` calls.

## References

* `scripts/trace-stats.py`: the reader, with the C lines and the figures it computes.
* `docs/decisions/WP7-FE1-trace.md`: why the frame's end was taken apart and which clock.
-/

namespace IdeilGui.FrameTrace

open Ideil.Core Ideil.Term Ideil.UI

/-- `IDEIL_GUI_TRACE=1`: every drawn frame is traced. -/
initialize mainOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1"
/-- `IDEIL_GUI_TRACE=1` or `IDEIL_GUI_LIVE_LOG=1`: the live frames of a resize are traced. -/
initialize liveOn : Bool ← return (← IO.getEnv "IDEIL_GUI_TRACE") == some "1" ||
  (← IO.getEnv "IDEIL_GUI_LIVE_LOG") == some "1"

/-- What the trace gathers between two drawn frames. -/
structure Pending where
  /-- The start of the step that draws the frame (ns). -/
  t0 : Nat := 0
  /-- The last idle wait's wake since the previous drawn frame (ns; 0: none). -/
  wake : Nat := 0
  /-- The events the reducer got since the previous drawn frame. -/
  events : Nat := 0
  /-- The vertical wheel events (`wheelToken`). -/
  wv : Array String := #[]
  /-- The horizontal wheel events. -/
  wh : Array String := #[]
deriving Inhabited

/-- The gathered fields of the next frame. -/
initialize pending : IO.Ref Pending ← IO.mkRef {}
/-- The frames traced so far (main and live). -/
initialize frameNo : IO.Ref Nat ← IO.mkRef 0

/-- A wheel event as `(vertical, signed hundredths of a step)`; `none` for other events. -/
def wheelToken (e : Event) : Option (Bool × String) :=
  match e with
  | .mouse m =>
    match m.kind with
    | .wheelDown => some (true, s!"+{m.amount}")
    | .wheelUp => some (true, s!"-{m.amount}")
    | .wheelRight => some (false, s!"+{m.amount}")
    | .wheelLeft => some (false, s!"-{m.amount}")
    | _ => none
  | _ => none

/-- `p` with a step's start `t0` and its events. -/
def Pending.note (p : Pending) (t0 : Nat) (evs : Array Event) : Pending :=
  evs.foldl (init := { p with t0, events := p.events + evs.size }) fun p e =>
    match wheelToken e with
    | some (true, t) => { p with wv := p.wv.push t }
    | some (false, t) => { p with wh := p.wh.push t }
    | none => p

/-- The frame's layout fields as drawn: window, grid, the editor text's left x, the editor card,
the side bar card's width, the infoview's width, the scroll position and the caret. Without pixel
chrome the point fields are `-` or 0. -/
def geom (st : State) (l : Layout) : String :=
  let c := st.buf.cursor
  let (win, tx, ed, side, info) := match l.px with
    | some p =>
      let tile := p.tiles.find? fun (t : PxTile) => t.name == "infoview"
      let info := (tile.map (p.tileRect · |>.w)).getD 0
      (s!"{p.geom.winW}x{p.geom.winH}", p.colX l.text.x, s!"{p.editor.x}:{p.editor.w}",
        p.sidebar.w, info)
    | none => ("-", 0, "-", 0, 0)
  let cell := (st.pxGeom.map fun g => s!"{g.cellW}x{g.cellH}").getD "-"
  s!"win={win} grid={st.cols}x{st.rows} cell={cell} tx={tx} ed={ed} side={side} info={info} \
    sl={st.scrollLine} sc={st.scrollCol} cl={c.line} cc={c.col}"

/-- A list field: the words joined by commas, `-` when empty. -/
def listField (ws : Array String) : String := if ws.isEmpty then "-" else ",".intercalate ws.toList

/-- The wheel's carried remainder (`WheelState.acc`) as signed points with two decimals. -/
def remField (st : State) : String :=
  let a := st.wheel.acc
  let n := a.natAbs * 100 / Wheel.unitsPerPt
  let c := n % 100
  s!"{if a < 0 then "-" else "+"}{n / 100}.{if c < 10 then "0" else ""}{c}"

/-- The scroll position in hundredths of a point of the pane or list surface the last wheel event
scrolled (`WheelState.at?`), as the GUI draws it with pixel chrome (the rows above the first shown,
by their heights, and the part of a row); `-` for the editor and the other surfaces. -/
def paneField (st : State) : String :=
  let pick := match st.overlay with
    | some (.quickPick q) => some ((q.scroll * Wheel.pickRowPt + q.scrollSub) * 100) | _ => none
  let pos : Option Nat := match st.wheel.at? with
    | some .tree =>
      let rs := st.tree.rows
      some (((List.range st.tree.scroll).foldl (fun a i => a + FileTree.rowPt rs i) 0 +
        PxSide.treeSub st) * 100)
    | some .panelList =>
      -- the window drawn (the wheel's view, else the one that holds the selection), counted in
      -- display rows: a Search or References list's file rows count too
      match (layout st).px, st.panel.listPos with
      | some p, some _ =>
        let (_, (t, sub), _) := PxScroll.listWindow st p
        some ((t * VsM.rowH + sub) * 100)
      | _, _ => none
    | some .pick => pick
    | some .completion => st.completion?.map fun c =>
      (c.scroll * max 1 ((st.pxGeom.map (·.cellH)).getD 100 / 100) + c.scrollSub) * 100
    | some .panelBuild =>
      let body := st.buildBodyRows (layout st).panel.h
      some (st.build.firstLine body * st.rowHund + st.build.subShown body)
    | some .library =>
      let h := (Library.area (layout st)).h
      let rs := Library.rows st.library
      let t := Library.top st h
      some (((List.range t).foldl (fun a j => a + PxLibrary.scrollH rs j) 0 +
        Library.subShown st h) * 100)
    | some .hover => st.hover?.map (·.scrollPt * 100)
    | some .help => some ((st.helpScroll * Wheel.helpRowPt + st.helpSub) * 100)
    | some .scratch =>
      -- counted down from the oldest row, as the other surfaces' (the scratchpad keeps its
      -- position up from the newest)
      let b := ScratchState.bodyRect (layout st).panel (Panel.buttonRows .scratch)
      let n := b.h - min b.h 1
      let sc := st.scratch
      some (sc.maxScroll n * st.rowHund - min (sc.maxScroll n * st.rowHund)
        (sc.scroll * st.rowHund + sc.subShown n))
    | some .outline =>
      let l := layout st
      let body := (Chrome.outlineRect st l).h - 1
      some ((Chrome.outlineScroll st body * VsM.rowH + PxSide.outlineSub st l) * 100)
    | some .infoview => some (st.cur.info.scroll * st.rowHund + st.cur.info.subShown)
    | some .welcome =>
      let l := layout st
      let h := (Welcome.area l).h
      let rs := Welcome.rows st
      let t := Welcome.top st h
      some (((rs.extract 0 t).foldl (fun a r => a + Welcome.advancePt r) 0 +
        Welcome.subShown st h) * 100)
    | _ => none
  (pos.map toString).getD "-"

/-- The editor groups' width in points (the left group's when the editor is split): the editor
card less its border points (`Layout.Points.panes`); `-` without pixel chrome. -/
def groupsField (st : State) : String :=
  match st.pxGeom with
  | some g => toString (Layout.Points.panes (st.pointInput st.layoutPrefs g)).left
  | none => "-"

/-- One frame's `ft` line (frame `n`, `live` or main, the gathered `p`, the Lean side's end `tl`,
the backend's `te`, the layout fields `g`, the wheel's remainder `wrem`, the editor's scroll
position `sp`, the pane's `lp`, the editor groups' width `gw`). -/
def line (n : Nat) (live : Bool) (p : Pending) (tl te : Nat) (g : String) (wrem := "-")
    (sp := "-") (lp := "-") (gw := "-") (why := "-") : String :=
  s!"ft v=1 n={n} k={if live then "live" else "main"} t0={p.t0} tw={p.wake} tl={tl} te={te} {g} \
    ev={p.events} wv={listField p.wv} wh={listField p.wh} wrem={wrem} sp={sp} lp={lp} gw={gw} \
    why={why}"

/-- The trace clock when main frames are traced, else 0. -/
def stamp : IO Nat := if mainOn then IO.monoNanosNow else pure 0

/-- A step began at `t0` and read `evs` (main frames traced only). -/
def noteStep (t0 : Nat) (evs : Array Event) : IO Unit := do
  if mainOn then pending.modify (·.note t0 evs)

/-- The idle wait of up to `ms` returned; `woke`: an event ended it. Each wait is one `fi` line
(`woke=1`: an event ended it, `0`: it timed out), so a trace counts the loop's wakes while it
draws nothing. -/
def noteWake (woke : Bool) (ms : Nat := 0) : IO Unit := do
  if !mainOn then return
  let t ← IO.monoNanosNow
  IO.eprintln s!"fi v=1 t={t} ms={ms} woke={if woke then 1 else 0}"
  if woke then pending.modify fun p => { p with wake := t }

/-- A main frame of `st` (layout `l`) was drawn; `tl`: when the Lean side handed it over;
`flags`: what the pacing decision saw (`due`, `fade`, `want`, `answer`), joined with the causes
the loop noted (`Ideil.UI.takeCauses`) into the `why` field (`-`: none named). -/
def emitMain (st : State) (l : Layout) (tl : Nat) (flags : Array String := #[]) : IO Unit := do
  if !mainOn then return
  let te ← IO.monoNanosNow
  let p ← pending.modifyGet (·, {})
  let n ← frameNo.modifyGet fun n => (n + 1, n + 1)
  let why := listField (flags ++ (← takeCauses))
  IO.eprintln
    (line n false p tl te (geom st l) (remField st) (toString st.scrollPos) (paneField st)
      (groupsField st) why)

/-- A live frame of `st` (layout `l`) was drawn, started at `t0`, handed over at `tl`. -/
def emitLive (st : State) (l : Layout) (t0 tl : Nat) : IO Unit := do
  if !liveOn then return
  let te ← IO.monoNanosNow
  let n ← frameNo.modifyGet fun n => (n + 1, n + 1)
  IO.eprintln
    (line n true { t0 } tl te (geom st l) (remField st) (toString st.scrollPos) (paneField st)
      (groupsField st))

/-- The trace clock when live frames are traced, else 0. -/
def liveStamp : IO Nat := if liveOn then IO.monoNanosNow else pure 0

/-- The Lean side's clock line, right after the window opened (the C side printed its own while
opening it; the two should be within a few milliseconds). -/
def clockLine : IO Unit := do
  if mainOn then IO.eprintln s!"ft-clock v=1 src=lean t={← IO.monoNanosNow}"

end IdeilGui.FrameTrace
