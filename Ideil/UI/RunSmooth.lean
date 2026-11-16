/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.Run
import Ideil.UI.Panel

/-!
# Smooth scrolling in the reducer

With the `smoothScrolling` setting on and pixel chrome (`State.smoothOn`), the reducer eases what
VS Code eases with `editor.smoothScrolling`, observed in the pinned copy
(`docs/decisions/WP7-FE17-smooth-scrolling.md`), over 125 ms on VS Code's curve
(`Ideil.UI.SmoothScroll`):

* **A mouse-wheel notch** (the classifier's physical wheel; a trackpad's precise deltas are never
  eased) over a surface that scrolls by points (`easedSurface`). Over the focused editor the
  notch's target is worked out from the target of an ease in progress (VS Code's future position)
  and the view eases from where it is drawn (`EditorRun`). Over the other surfaces the notch's
  distance is posted frame by frame as wheel events of whole points (`Mouse.easedPt`) through the
  surface's own wheel arm (`WheelRun`), so each keeps its clamp and its rows; a notch during an
  ease adds to what is left of it.
* **In the editor, a key or a command that scrolls** (Page Up / Page Down, a caret moved off the
  view, Go to Line and its preview, a search hit): the key is handled at the target of an ease in
  progress, and the view eases from where it is drawn to the new position.

Not eased (VS Code neither): a press on the scroll bar's track, a thumb drag, a press, a resize,
the terminal. Switching the setting off ends every ease at its target.

**An ease belongs to one surface and one document.** A press during an ease hits what is drawn:
the shell's tick only marks the eases due, and they advance after the batch's events
(`easeFrame`, through `State.afterEvents`), so a press in the batch meets the state the shell
mapped it with. When something other than the ease moves the editor (a press revealing a line, a
resize), the ease ends where it is. When the editor's document is no longer the one shown (another
tab, the other group, a closed tab), its ease ends at its target on that document, as VS Code
finishes each editor's animation on its own scrollable. A wheel run ends when its surface closes
(the reducer routes its point to no surface or another) or shows another document or tab
(`surfaceOwner`): nothing is posted then, so a run never scrolls what it was not started on; an
editor group's document is moved by what was left of the run.

While an ease runs the shell draws every refresh (`Ideil.UI.App.Loop`, `IdeilGui.Loop.present`),
and nothing more once it is over. With the setting off every event goes straight to the reducer
(`smoothStep`), so nothing changes.

## Main definitions

* `State.smoothOn`, `State.easedSurface`, `State.scrollMark`, `State.surfaceOwner`.
* `State.smoothStep`: the reducer's entry for an event with the eases; `State.easeFrame`: the eases
  advanced after a batch of events.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term SmoothScroll

namespace State

/-- Whether scrolls are eased: the setting is on and the GUI draws pixel chrome. -/
def smoothOn (s : State) : Bool := s.smoothScroll && s.pxGeom.isSome

/-- Whether a wheel notch over surface `sf` is eased: the surfaces that scroll by points (the
editors, the infoview, the build output, the panel's lists, the Explorer, Welcome, the pickers,
the completion list, the hover, the Library page, the OUTLINE section, the key reference, the
scratchpad). -/
def easedSurface (sf : Wheel.Surface) : Bool :=
  match sf with
  | .editor _ | .infoview | .panelBuild | .panelList | .tree | .welcome | .pick | .completion
  | .hover | .library | .outline | .help | .scratch => true
  | _ => false

/-- What surface `sf`'s scroll position is made of (a posted frame that leaves it unchanged has
reached the surface's end). -/
def scrollMark (s : State) (sf : Wheel.Surface) : List Nat :=
  let o (x : Option Nat) : List Nat := match x with | some v => [1, v] | none => [0]
  match sf with
  | .editor g =>
    if g == s.activeGroup then [s.scrollLine, s.scrollSub]
    else (s.otherCur?.map fun d => [d.scrollLine, d.scrollSub]).getD []
  | .infoview => [s.cur.info.scroll, s.cur.info.subShown]
  | .panelBuild => o s.build.scroll ++ [s.build.scrollSub]
  | .panelList =>
    (match s.panel.listView with | some (_, a, b) => [1, a, b] | none => [0]) ++
      (match s.panel.listPos with | some (a, b) => [a, b] | none => [])
  | .tree => [s.tree.scroll, s.tree.scrollSub]
  | .welcome => (match s.welcomeTop? with | some (a, b) => [1, a, b] | none => [0]) ++
      [s.welcomeSub]
  | .pick => match s.overlay with
    | some (.quickPick q) => [q.scroll, q.scrollSub] | _ => []
  | .completion => (s.completion?.map fun c => [c.scroll, c.scrollSub]).getD []
  | .hover => (s.hover?.map fun h => [h.scrollPt]).getD []
  | .library => (match s.library.top? with | some (a, b) => [1, a, b] | none => [0]) ++
      [s.library.sub]
  | .outline => o s.outlineScroll? ++ [s.outlineSub]
  | .help => [s.helpScroll, s.helpSub]
  | .scratch => [s.scratch.scroll, s.scratch.scrollSub]
  | _ => []

/-- What surface `sf` shows, as far as an ease over it is concerned: the document of an editor
group or of the infoview, the panel's tab; `""` for the other surfaces (a run over one of them ends
when the reducer no longer routes its point to it). -/
def surfaceOwner (s : State) (sf : Wheel.Surface) : String :=
  match sf with
  | .editor g | .editorCols g =>
    if g == s.activeGroup then s.doc.path.toString
    else (s.otherCur?.map (·.doc.path.toString)).getD ""
  | .infoview => s.doc.path.toString
  | .panelList => s!"{repr s.panel.tab}"
  | _ => ""

/-- The focused editor's document, as an ease names it (its group and path: closing a tab before
it moves its index, not the document). -/
private def edKey (s : State) : Nat × System.FilePath := (s.activeGroup, s.doc.path)

/-- The focused editor at `p` hundredths of a point. -/
private def atPos (s : State) (p : Nat) : State := s.setScrollPos (p / s.rowHund) (p % s.rowHund)

/-- The focused editor's ease, while it belongs to the document shown. -/
private def edRun? (s : State) : Option EditorRun :=
  s.smooth.editor?.filter fun r => (r.group, r.path) == s.edKey

/-- `s` with `f` applied to the tab of `path` in editor group `g` (the focused group's tabs or the
other group's). -/
private def modifyGroupDoc (s : State) (g : Nat) (path : System.FilePath)
    (f : EditorDoc → EditorDoc) : State :=
  let m (ds : Array EditorDoc) := ds.map fun d => if d.doc.path == path then f d else d
  if g == s.activeGroup then { s with docs := m s.docs }
  else { s with other? := s.other?.map fun o => { o with docs := m o.docs } }

/-- The tab of `path` in group `g` at position `p` (hundredths of a point), kept between its top
and its last line's top (the editor's deepest position), when it is still at `from?` (or always,
`none`): an ease whose document is no longer shown ends at its target, as VS Code finishes each
editor's animation on its own scrollable. -/
private def docAt (s : State) (g : Nat) (path : System.FilePath) (p : Int)
    (from? : Option Nat := none) : State :=
  let rh := s.rowHund
  s.modifyGroupDoc g path fun d =>
    if from?.any (· != d.scrollLine * rh + d.scrollSub) then d else
    let mx := (d.buf.lineCount - min d.buf.lineCount 1) * rh
    let p := min mx (max 0 p).toNat
    { d with scrollLine := p / rh, scrollSub := p % rh }

/-- `s` with the focused editor easing from `d` (where it is drawn) to `n` from `now`: the ease in
progress `r?` aimed again (VS Code's `combine`), else a new one; the editor is left at `d`. -/
private def easeEditor (s : State) (r? : Option EditorRun) (d n : Nat) : State :=
  let now := s.nowMs
  let e := match r? with
    | some r => r.ease.retarget d n now
    | none => { start := d, target := n, t0 := now, view := s.editorRows * s.rowHund }
  let (g, path) := s.edKey
  { s.atPos d with smooth := { s.smooth with editor? := some { ease := e, group := g, path,
                                                                last := d } } }

/-- The wheel event that posts `d` points (+ down / right) of a run whose notch was `m`: on the
notch's axis, `Mouse.easedPt` points, no other size. -/
def easedEvent (m : Mouse) (d : Int) : Mouse :=
  let vertical := m.kind == .wheelUp || m.kind == .wheelDown
  let kind := if vertical then (if d > 0 then MouseKind.wheelDown else .wheelUp)
    else if d > 0 then .wheelRight else .wheelLeft
  { m with kind, easedPt := d.natAbs, amount := 0, cross := 0 }

/-- Run `r`'s next `d` points posted through the reducer (`core`), when its surface is still there
and shows what it showed at the notch: the state after them, or `none` when the reducer routed the
point to no surface or another one (the surface closed: a popup gone, a pane hidden), or the surface
shows another document or tab (`surfaceOwner`). Nothing is posted then: a run never scrolls
something it was not started on. -/
def postRun (core : State → Event → State × Array Cmd) (s : State) (r : WheelRun) (d : Int) :
    Option (State × Array Cmd) :=
  if s.surfaceOwner r.sf != r.owner then none else
  let (s', c) := core { s with wheel := { s.wheel with at? := none } } (.mouse (easedEvent r.m d))
  if s'.wheel.at? == some r.sf then some (s', c) else none

/-- The focused editor's ease ended because its document is no longer the one shown (another tab,
the other group, the tab closed): that document put at the ease's target, unless something else
moved it since the ease's last frame. -/
private def endEditorAway (s : State) (r : EditorRun) : State :=
  s.docAt r.group r.path r.ease.target (some r.last)

/-- A wheel run whose editor group shows another document now: that document moved by what is left
of the run, as the run would have moved it. -/
private def endRunAway (s : State) (r : WheelRun) : State :=
  match r.sf with
  | .editor g =>
    let path : System.FilePath := r.owner
    let rh := s.rowHund
    let pos (ds : Array EditorDoc) : Option Nat :=
      (ds.find? (·.doc.path == path)).map fun d => d.scrollLine * rh + d.scrollSub
    let p? := if g == s.activeGroup then pos s.docs else s.other?.bind (pos ·.docs)
    match p? with
    | some p => s.docAt g path ((p : Int) + (r.ease.target - r.posted) * 100)
    | none => s
  | _ => s

/-- Every ease ended at its target: the editor at its ease's target (its document, when another is
shown now), each wheel run's remaining points posted at once where its surface is still there
(`postRun`). -/
def finishEases (core : State → Event → State × Array Cmd) (s : State) : State × Array Cmd :=
  Id.run do
  let mut s := s
  let mut cmds := #[]
  match s.smooth.editor? with
  | some r =>
    s := if (r.group, r.path) == s.edKey then s.atPos r.ease.target.toNat else s.endEditorAway r
  | none => pure ()
  let runs := s.smooth.runs
  s := { s with smooth := {} }
  for r in runs do
    let left := r.ease.target - r.posted
    if left != 0 then
      match s.postRun core r left with
      | some (s', c) => s := s'; cmds := cmds ++ c
      | none => if s.surfaceOwner r.sf != r.owner then s := s.endRunAway r
  return (s, cmds)

/-- The eases advanced to `now`: the editor at its ease's position (the ease ends at its target,
when another document is shown, on that document; and where it is when something else moved the
editor since its last frame); each wheel run's points due by now posted through its surface (the
run ends at its target; when a posted frame moved nothing, the surface's end; and when its surface
closed or shows another document, `postRun`, an editor group's document then moved by what is left
of the run). -/
def advanceEases (core : State → Event → State × Array Cmd) (s : State) (now : Nat) :
    State × Array Cmd := Id.run do
  let mut s := s
  let mut cmds := #[]
  match s.smooth.editor? with
  | some r =>
    if (r.group, r.path) != s.edKey then
      s := { s.endEditorAway r with smooth := { s.smooth with editor? := none } }
    else if s.scrollPos != r.last then
      s := { s with smooth := { s.smooth with editor? := none } }
    else
      let p := (SmoothScroll.step r.ease now).toNat
      s := s.atPos p
      let next : Option EditorRun :=
        if r.ease.over now then none else some { r with last := s.scrollPos }
      s := { s with smooth := { s.smooth with editor? := next } }
  | none => pure ()
  let mut keep := #[]
  for r in s.smooth.runs do
    let p := r.ease.pos now
    let d := p - r.posted
    if d == 0 then
      if !r.ease.over now then keep := keep.push r
      continue
    let before := s.scrollMark r.sf
    match s.postRun core r d with
    | none => if s.surfaceOwner r.sf != r.owner then s := s.endRunAway r
    | some (s', c) =>
      s := s'
      cmds := cmds ++ c
      if !r.ease.over now && s.scrollMark r.sf != before then
        keep := keep.push { r with posted := p }
  s := { s with smooth := { s.smooth with runs := keep } }
  return (s, cmds)

/-- The eases advanced to the clock of the tick that began the shell's batch (`SmoothState.due`),
after the batch's events (`State.afterEvents`, which the shells call once the batch is through the
reducer): the presses of a batch meet the state that was drawn, and the frame drawn after it shows
the eases at the tick's time. `s` itself when nothing is due. -/
def easeFrame (core : State → Event → State × Array Cmd) (s : State) : State × Array Cmd :=
  match s.smooth.due with
  | none => (s, #[])
  | some now => { s with smooth := { s.smooth with due := none } }.advanceEases core now

/-- A wheel notch `m` with the eases: over the focused editor (scrolling by points) the notch's
target is worked out from the target of the ease in progress and the editor eases there from where
it is drawn; over another surface that scrolls by points (`easedSurface`) its distance in whole
points becomes a wheel run (added to what is left of the surface's run in progress); anything else
as the reducer has it. -/
def wheelNotch (core : State → Event → State × Array Cmd) (s : State) (m : Mouse) :
    State × Array Cmd :=
  let (s2, c2) := core s (.mouse m)
  match s2.wheel.at? with
  | none => (s2, c2)
  | some sf =>
    if !easedSurface sf then (s2, c2) else
    if sf == .editor s.activeGroup && s.pixelScroll then
      let d := s.scrollPos
      let r? := s.edRun?
      let s1 := match r? with | some r => s.atPos r.ease.target.toNat | none => s
      let t := s1.scrollPos
      let (s3, c3) := core s1 (.mouse m)
      let n := s3.scrollPos
      if n == t then (match r? with | some _ => (s3.atPos d, c3) | none => (s3, c3))
      else (s3.easeEditor r? d n, c3)
    else
      let pts := (s.wheel.distance m).tdiv Wheel.unitsPerPt
      if pts == 0 then (s2, c2) else
      let now := s.nowMs
      let owner := s.surfaceOwner sf
      let old := s.smooth.runs.find? fun r => r.sf == sf && r.owner == owner
      let left := (old.map fun r => r.ease.target - r.posted).getD 0
      let run : WheelRun :=
        { sf, m, ease := { start := 0, target := left + pts, t0 := now }, owner }
      let runs := (s.smooth.runs.filter (·.sf != sf)).push run
      ({ s with wheel := s2.wheel, smooth := { s.smooth with runs } }, #[.redraw])

/-- A key or a command with the editor's ease: handled with the editor at the target of the ease
in progress (VS Code's future position); when it scrolls the editor of the same tab, the editor
eases from where it is drawn to the new position; a key that does not scroll leaves the ease
running. -/
def keyEase (core : State → Event → State × Array Cmd) (s : State) (e : Event) :
    State × Array Cmd :=
  let d := s.scrollPos
  let r? := s.edRun?
  let s1 := match r? with | some r => s.atPos r.ease.target.toNat | none => s
  let t := s1.scrollPos
  let (s2, c) := core s1 e
  if s2.edKey != s.edKey || !s2.pixelScroll || s2.pxGeom != s.pxGeom then
    ({ s2 with smooth := { s2.smooth with editor? := none } }, c)
  else
  let n := s2.scrollPos
  if n == t then (match r? with | some _ => (s2.atPos d, c) | none => (s2, c))
  else (s2.easeEditor r? d n, c)

/-- The reducer's step for event `e` (`core`: the reducer without the eases) with smooth
scrolling: with the setting off (or no pixel chrome) `core` itself, after any ease left from
before is ended at its target; otherwise the tick marks the eases due (`easeFrame` advances them
after the batch's events), a physical wheel notch and the editor's keys and commands ease
(`wheelNotch`, `keyEase`), and the rest goes to `core`. -/
def smoothStep (core : State → Event → State × Array Cmd) (s : State) (e : Event) :
    State × Array Cmd :=
  if !s.smoothOn then
    if !s.smooth.active then core s e else
    let (s, c) := s.finishEases core
    let (s, c2) := core s e
    (s, c ++ c2)
  else
  match e with
  | .tick now =>
    -- the eases advance after the batch's events (`easeFrame`)
    let (s, c) := core s e
    if !s.smooth.active then (s, c) else ({ s with smooth := { s.smooth with due := some now } }, c)
  | .mouse m =>
    if WheelState.isWheel m && m.easedPt == 0 && (m.amount == 0 || s.wheel.physical) then
      s.wheelNotch core m
    else core s e
  | .key .. | .app (.command _) =>
    let (s', c) := s.keyEase core e
    -- the setting switched off by this command: every ease at its target at once
    if s'.smoothScroll || !s'.smooth.active then (s', c) else
    let (s', c2) := s'.finishEases core
    (s', c ++ c2)
  | _ => core s e

end State

end Ideil.UI
