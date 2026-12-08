/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.RunCore
import Ideil.UI.Image

/-!
# Image tabs: open, zoom, keys and mouse

* `openImageChecking` opens a read-only tab of kind `DocKind.image info` (buffer: one empty line, no
  engine, no git marks). The tab shows "checking…" when the shell reads the header of the file in a
  task. This is `App.Files.syncImageProbes`, for a command, the command line and the session.
  `imageProbedMsg` takes the answer: the picture, or the tab closes and the message line tells why.
  The causes are an unknown header, a FIFO, a device, a directory or a link loop. `openImageDoc`
  opens a tab from a header that was already read (for the tests).
* The editor area (gutter and text, `area`) has a toolbar on its first row (`buttons`:
  `[Fit] [1:1] [+] [−]` and the `fit`/`150%` indicator). The status line `a.png 2×3 PNG 75 B` is on
  its last row, or the lines of a generated image are on its last rows (`State.imageLines`), and
  the image is between them (`State.imageRect`). The GUI draws the texture there
  (`View.images`). The terminal draws a centered `[image 2×3 PNG]` box (`View.drawImage`).
* Zoom: `zoomIn`, `zoomOut` and `zoomReset` (Cmd-=, Cmd-− and Cmd-0 in the GUI). On an image tab,
  `IdeilGui.Loop.zoomEvents` leaves these keys to the reducer. Also `imageFit`, `imageActual`, the
  toolbar, the wheel over the image, and the keys `+`/`=`, `-`, `1` and `f` (Esc closes the tab).
  The steps are `Image.steps`.

## References

* `docs/design/images-and-figures.md`: the design of the image tab.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace RunImage

/-- The editor area of an image tab: gutter and text. -/
def area (l : Layout) : Rect := ⟨l.gutter.x, l.text.y, l.gutter.w + l.text.w, l.text.h⟩

/-- Where the image goes: the text columns between the toolbar row and the `info` rows at the
bottom of the area (the status row, or the lines of a generated image: `State.imageInfoRows`). -/
def imageRect (l : Layout) (info : Nat := 1) : Rect :=
  if l.text.h < 2 + info || l.text.w == 0 then {}
  else ⟨l.text.x, l.text.y + 1, l.text.w, l.text.h - 1 - info⟩

/-- The most rows at the bottom of an image tab `h` rows high for the lines of a generated image
(`ImageSource.lines`): at most `8`, and at least three rows stay for the picture when there is
room. There is one row from two rows up, and none below. -/
def infoBudget (h : Nat) : Nat := if h < 2 then 0 else max 1 (min 8 (h - 4))

/-- A zoom action of the toolbar, the keys and the wheel. -/
inductive Action
  /-- Fit the image to the area. -/
  | fit
  /-- Actual size (100 %). -/
  | actual
  /-- One zoom step in (`Image.steps`). -/
  | zoomIn
  /-- One zoom step out. -/
  | zoomOut
deriving Repr, BEq, Inhabited

/-- The toolbar: (column offset from `l.text.x`, label, action). -/
def buttons : Array (Nat × String × Action) :=
  #[(0, "[Fit]", .fit), (6, "[1:1]", .actual), (12, "[+]", .zoomIn), (16, "[−]", .zoomOut)]

/-- The column offset of the `fit` / `150%` indicator. -/
def indicatorCol : Nat := 21

/-- The toolbar button under a cell. -/
def buttonAt (l : Layout) (col row : Nat) : Option Action :=
  if row != l.text.y || col < l.text.x || l.text.h == 0 then none else
  (buttons.find? fun (bx, label, _) =>
    l.text.x + bx ≤ col && col < l.text.x + bx + label.length && bx + label.length ≤ l.text.w).map
      (·.2.2)

/-- The scale after `a` from `pct`. -/
def scaleAfter (a : Action) (pct : Nat) : Nat :=
  match a with
  | .fit => 0
  | .actual => 100
  | .zoomIn => Image.zoomIn pct
  | .zoomOut => Image.zoomOut pct

end RunImage

namespace State

/-- The lines under the picture of the active image tab when its file carries a source record
(`ImageSource.lines`), for the layout `l`. The GUI measures them in points of its text font in the
pane without its margins. The terminal measures them in cells. The value is empty for another
tab, without a record, and when IDEiL reads the file or cannot read it. -/
def imageLines (s : State) (l : Layout) : ImageSource.Lines :=
  match s.cur.kind with
  | .image info =>
    match info.checking, info.unreadable, info.source with
    | none, none, some src =>
      let budget := RunImage.infoBudget (RunImage.area l).h
      match l.px with
      | some p =>
        let (x0, _) := p.cellPt p.tiles l.text.x l.text.y
        let x1 := p.colX (l.text.x + l.text.w)
        src.lines (s.uiMetrics.widthPt 12 400) (x1 - min x1 x0 - min (x1 - min x1 x0) 12) budget
      | none => src.lines String.length l.text.w budget
    | _, _, _ => {}
  | _ => {}

/-- The number of rows at the bottom of the area of the active image tab that are not the picture:
the lines of `imageLines`, and at least the one status row. -/
def imageInfoRows (s : State) (l : Layout) : Nat := max 1 (s.imageLines l).size

/-- Where the picture of the active image tab goes (`RunImage.imageRect` above its
`imageInfoRows`). -/
def imageRect (s : State) (l : Layout) : Rect := RunImage.imageRect l (s.imageInfoRows l)

/-- A read-only image tab for `path` (`displayName` is what the status bar shows). -/
def imageDoc (path : System.FilePath) (info : ImageInfo) (displayName : String := path.toString) :
    EditorDoc :=
  { buf := Buffer.ofLines #[""], doc := { path, displayName, existed := true },
    readOnly := true, kind := .image info, gitHunks := some #[] }

/-- `a.png 2×3 PNG 75 B`. -/
def imageMessage (path : System.FilePath) (info : ImageInfo) : String :=
  s!"{path.fileName.getD path.toString} {info.sizeText}"

/-- Opens the image `path` (header `info?`, `bytes` on disk) in a read-only tab, or focuses the tab
that has it. `none` (a header that IDEiL cannot read) opens nothing, and says so. -/
def openImageDoc (s : State) (path : System.FilePath) (info? : Option ImageInfo) (bytes : Nat)
    (displayName : String := path.toString) : State × Array Cmd :=
  let name := path.fileName.getD path.toString
  match info? with
  | none => s.say s!"Not opened: {name} is not a readable image"
  | some info =>
    let info := { info with bytes }
    let message := imageMessage path info
    let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
    -- the group that already shows the image, if any
    let s := (s.toGroupWith (·.doc.path == path)).1
    match s.docs.findIdx? (·.doc.path == path) with
    | some i => ({ s with active := i, focus := .editor, message }, #[.docSwitched])
    | none =>
      -- a split group's blank tab gives its place
      if s.isSplit && s.docs.size == 1 && s.cur.isBlank then
        ({ s with docs := #[imageDoc path info displayName], active := 0, focus := .editor,
                  message }, #[.docSwitched]) else
      ({ s with docs := s.docs.push (imageDoc path info displayName), active := s.docs.size,
                focus := .editor, message }, #[.docSwitched])

/-- A read-only image tab for `path`, whose file the probe `id` still reads (`ImageInfo.checking`).
It shows "checking…" and no picture until the answer of the probe. -/
def checkingImageDoc (path : System.FilePath) (id : Nat) (displayName : String := path.toString) :
    EditorDoc :=
  imageDoc path { w := 0, h := 0, format := "", checking := some id } displayName

/-- Opens the image `path` in a read-only tab that waits for the probe `id` (`checkingImageDoc`).
The shell starts the probe (`App.Files.syncImageProbes`). If a tab has the image, this focuses that
tab, and reads its file again with that probe.

This function reads nothing. The file can be anything (a FIFO, a device, a very large file). Its
answer comes back as `AppMsg.imageProbed` (`imageProbedMsg`). -/
def openImageChecking (s : State) (path : System.FilePath) (id : Nat)
    (displayName : String := path.toString) : State × Array Cmd :=
  let name := path.fileName.getD path.toString
  let message := s!"{name}: checking…"
  let s := s.modifyDoc fun x => { x with undo := x.undo.breakGroup }
  let s := (s.toGroupWith (·.doc.path == path)).1
  match s.docs.findIdx? (·.doc.path == path) with
  | some i =>
    -- the tab that has it is focused and its file read again (probe `id`): its source row's
    -- verdict ("verified", "stale") is of the file and manifest as they are now, not at the
    -- first open
    let docs := s.docs.modify i fun d => match d.kind with
      | .image info =>
        -- the old source line and its verdict go: they are about the bytes read before
        { d with kind := .image { info with checking := some id, source := none } }
      | _ => d
    ({ s with docs, active := i, focus := .editor, message }, #[.docSwitched])
  | none =>
    let d := checkingImageDoc path id displayName
    if s.isSplit && s.docs.size == 1 && s.cur.isBlank then
      ({ s with docs := #[d], active := 0, focus := .editor, message }, #[.docSwitched]) else
    ({ s with docs := s.docs.push d, active := s.docs.size, focus := .editor, message },
      #[.docSwitched])

/-- The index in `docs` of the image tab that waits for the probe `id`. -/
def checkingIndex (docs : Array EditorDoc) (id : Nat) : Option Nat :=
  docs.findIdx? fun d => match d.kind with
    | .image i => i.checking == some id
    | _ => false

/-- The answer of the image probe `id` of `path` (`AppMsg.imageProbed`). Only the tab that waits for
that probe takes it (in either editor group). An answer for a tab that was closed, or for an older
probe of a tab that was opened again, is removed.

* With the information of the header, the tab shows the picture. When it is the active tab, the
  message line gives its size.
* Without it, the tab closes, and the message line tells why (`why`: "x.png is not a readable
  image", "x.png is not a regular file …"). -/
def imageProbedMsg (s : State) (id : Nat) (path : System.FilePath) (info? : Option ImageInfo)
    (why : String) : State × Array Cmd :=
  let inOther := (checkingIndex s.docs id).isNone &&
    (s.other?.any fun g => (checkingIndex g.docs id).isSome)
  let s := if inOther then s.swapped else s
  match checkingIndex s.docs id with
  | none => (if inOther then s.swapped else s, #[])
  | some i =>
    let wasActive := i == s.active
    let d := s.docs[i]!
    -- a tab that showed its file before (it is read again: reopened, or changed on disk)
    let shown := match d.kind with
      | .image old => !old.format.isEmpty || old.unreadable.isSome
      | _ => false
    let (s, cs) := match info? with
      | some info =>
        let d := { d with kind := .image { info with checking := none } }
        let s := { s with docs := s.docs.set! i d }
        if wasActive && !inOther then ({ s with message := imageMessage path info }, #[Cmd.redraw])
        else (s, #[Cmd.redraw])
      | none =>
        if shown then
          -- the tab stays, with no picture, source line or verdict, until the file reads again
          let gone : ImageInfo := { w := 0, h := 0, format := "", unreadable := some why }
          let s := { s with docs := s.docs.set! i { d with kind := .image gone } }
          if wasActive && !inOther then (s.withMessage why, #[Cmd.redraw]) else (s, #[Cmd.redraw])
        else
        let (s, cs) := s.closeTabNow i
        (s.withMessage s!"Not opened: {why}", cs ++ #[Cmd.redraw])
    (if inOther then s.swapped else s, cs)

/-- Image files changed on disk (`AppMsg.imagesChanged`). The first shown tab of each path (in
either group) waits for the new probe (`ImageInfo.checking`). Thus its picture, source line and
verdict go away until the file is read again. The shell starts the probe. -/
def imagesChangedMsg (s : State) (changes : Array (System.FilePath × Nat)) :
    State × Array Cmd := Id.run do
  if changes.isEmpty then return (s, #[])
  let mark (docs : Array EditorDoc) (p : System.FilePath) (id : Nat) : Option (Array EditorDoc) :=
    let i? := docs.findIdx? fun d => d.doc.path == p && match d.kind with
      | .image i => i.checking.isNone
      | _ => false
    i?.map fun i => docs.modify i fun d => match d.kind with
      | .image info => { d with kind := .image { info with checking := some id, source := none } }
      | _ => d
  let mut s := s
  for (p, id) in changes do
    match mark s.docs p id with
    | some docs => s := { s with docs }
    | none =>
      if let some g := s.other? then
        if let some docs := mark g.docs p id then s := { s with other? := some { g with docs } }
  return (s, #[Cmd.redraw])

/-- Sets the zoom of the active image tab. -/
def imageAct (s : State) (a : RunImage.Action) : State × Array Cmd :=
  (s.modifyDoc fun d =>
    { d with img := { d.img with scalePct := RunImage.scaleAfter a d.img.scalePct } }, #[])

/-- Keys on an image tab: `+`/`=` zoom in, `-` zooms out, `1` gives the actual size, `f` fits, and
Esc closes the tab. `none` means that this is not an image tab, or that the key goes to the usual
handler. -/
def imageKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if s.focus != .editor || !s.cur.kind.isImage || s.overlay.isSome || s.mode != .normal then
    none else
  if m.ctrl || m.alt then none else
  match k with
  | .esc => some (s.closeTabNow s.active)
  | .char '+' | .char '=' => some (s.imageAct .zoomIn)
  | .char '-' => some (s.imageAct .zoomOut)
  | .char '1' => some (s.imageAct .actual)
  | .char 'f' => some (s.imageAct .fit)
  | _ => none

/-- The mouse on an image tab: the toolbar buttons, and the wheel over the image (one zoom step).
Any other press, drag or release in the area only focuses the editor. -/
def imageMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if !s.cur.kind.isImage || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  if !(RunImage.area l).contains m.col m.row then none else
  let s := { s with focus := .editor }
  match m.kind with
  | .wheelUp | .wheelDown =>
    if !(RunImage.imageRect l).contains m.col m.row then some (s, #[]) else
    -- one zoom step per notch's worth of travel (`Wheel.notchU`), Option unscaled
    let (d, s) := s.wheelRows .image m Wheel.notchU (fast := false)
    let act := if d < 0 then RunImage.Action.zoomIn else .zoomOut
    some ((List.range d.natAbs).foldl (fun (s, c) _ => let (s, c') := s.imageAct act; (s, c ++ c'))
      (s, #[]))
  | .press =>
    match (if m.button == .left then RunImage.buttonAt l m.col m.row else none) with
    | some a => some (s.imageAct a)
    | none => some (s, #[])
  | _ => some (s, #[])

/-- The pointer over an image tab. `some true` is over a toolbar button (a hand). `some false` is in
other places in its area (the default arrow). `none` is outside, or on another tab. -/
def imagePointer? (s : State) (col row : Nat) : Option Bool :=
  if !s.cur.kind.isImage || s.overlay.isSome || s.mode != .normal then none else
  let l := layout s
  if !(RunImage.area l).contains col row then none else
  some (RunImage.buttonAt l col row).isSome

end State

namespace RunImage

/-- The zoom commands on an image tab. In other places, `imageFit` and `imageActual` tell why
nothing occurs. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c, s with
  | .zoomIn, s => if s.cur.kind.isImage then some (s.imageAct .zoomIn) else none
  | .zoomOut, s => if s.cur.kind.isImage then some (s.imageAct .zoomOut) else none
  | .zoomReset, s => if s.cur.kind.isImage then some (s.imageAct .fit) else none
  | .imageFit, s => some (if s.cur.kind.isImage then s.imageAct .fit else s.say "Not an image tab")
  | .imageActual, s =>
    some (if s.cur.kind.isImage then s.imageAct .actual else s.say "Not an image tab")
  | _, _ => none

end RunImage

end Ideil.UI
