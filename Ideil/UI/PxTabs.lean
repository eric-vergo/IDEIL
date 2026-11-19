/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.PxIcons

/-!
# The editor tab strips in pixels

VS Code 1.145.2's connected editor tabs (`docs/design/chrome.md`, "Tab strip"): a 32
point strip on `editorGroupHeader.connectedTabsBackground` with a 1 point bottom border; the active
tab on the editor background, joined to the editor (no bottom border, 1 point sides); inactive tabs
with 1 × 16 dividers; each tab: padding 8, the file icon (16), 6, the label (13 points), the
actions slot (28: the close button 16, shown on the active and the hovered tab; a dirty tab shows a
dot there that turns into the close button on hover); the group actions (split, more) at the
right.

The tabs are the cell strip's (`State.tabBarItems`, which in pixel mode gives each tab the cells
its pixel width needs), so a point over a tab is over that tab's cells and every cell rule
(activate, drag, middle press, menu, `‹ ›`) applies; only the close button needs its own mapping
(`cellAt?`: the pixel button → the label's `×` cell). The group actions are commands (`actionAt?`).
-/

namespace Ideil.UI.PxTabs

open Ideil.Term

/-- The tab label text size (points). -/
def font : Nat := 13
/-- The code point of the `circle-filled` codicon (the dirty dot). -/
def cpDirty : Nat := Codicon.cp "circle-filled"
/-- The code point of the `split-horizontal` codicon (the Split action). -/
def cpSplit : Nat := Codicon.cp "split-horizontal"
/-- The code point of the `ellipsis` codicon (the More action). -/
def cpMore : Nat := Codicon.cp "ellipsis"

/-- A tab as placed: document index, rectangle (points), label shown, flags. -/
structure Tab where
  /-- The index of the tab's document. -/
  i : Nat
  /-- The left edge of the tab in the strip (points). -/
  x : Nat
  /-- The width of the tab (points). -/
  w : Nat
  /-- The label shown. -/
  label : String
  /-- Whether the tab is the active one. -/
  active : Bool
  /-- Whether the document has unsaved changes. -/
  dirty : Bool
  /-- Its cells in the strip (first column offset, width). -/
  cx : Nat := 0
  /-- The width of the tab's cells in the strip, in cells. -/
  cn : Nat := 0
  /-- The part in view (the strip scrolls by points; its cells stand for this part). -/
  vx : Nat := 0
  /-- The width of the part in view (points). -/
  vw : Nat := 0
deriving Repr, BEq, Inhabited

/-- One group's strip: its state (the other group: `State.inactiveLook`), its rect, its tabs, the
`‹ ›` flags, and whether it is the focused group. -/
structure Strip where
  /-- The state the strip draws. -/
  st : State
  /-- The strip's row in cells. -/
  cells : Rect
  /-- The strip's box in points. -/
  rect : PxRect
  /-- The placed tabs, left to right. -/
  tabs : Array Tab
  /-- Whether tabs are scrolled out at the left (the `‹` flag). -/
  left : Bool
  /-- Whether tabs are scrolled out at the right (the `›` flag). -/
  more : Bool
  /-- Whether this is the focused group's strip. -/
  focused : Bool
deriving Inhabited

/-- The strips of the frame: the focused group's, then the other group's (a split). -/
def strips (s : State) (l : Layout := layout s) : Array Strip := Id.run do
  let some p := l.px | return #[]
  let one (st : State) (r : Rect) (focused : Bool) : Option Strip :=
    if r.isEmpty then none else
    let (y, h) := p.rowBand r.y
    -- a left group's strip to the split
    let rect : PxRect := ⟨p.colX r.x, y, p.spanW r.x r.w, h⟩
    let (left, more, items) := st.tabBarItems r.w
    -- the tabs packed at their natural widths (`pxTabWidth`), not their cells' (whole
    -- cells added up to 7 points to each); a point over a tab maps to its cells (`cellAt?`)
    -- placed by points from the strip's scroll (`State.pxTabScroll`); a tab partly left
    -- of the strip keeps its right end
    let ws := st.pxTabWs
    let off := st.pxTabScroll (State.pxTabRoom p.geom r.w)
    let tabs := items.map fun (i, dx, lab) =>
      let d := st.docs.getD i default
      let wc := Ideil.Term.listWidth lab.toList
      let w := ws.getD i 0
      let x := rect.x + (ws.extract 0 i).foldl (· + ·) 0
      let (x, w) := if x ≥ off then (x - off, w) else (0, w - min w (off - x))
      let room := State.pxTabRoom p.geom r.w
      let vx := max x rect.x
      let vw := min (x + w) (rect.x + room) - min (min (x + w) (rect.x + room)) vx
      { i, x, w, label := d.pxTabName, active := i == st.active, dirty := d.doc.dirty, cx := dx,
        cn := wc, vx, vw : Tab }
    some { st, cells := r, rect, tabs, left, more, focused }
  let mut out := #[]
  if let some t := one s l.tabBar true then out := out.push t
  if !l.splitBorder.isEmpty then
    let s2 := s.inactiveLook
    if let some t := one s2 (layout s2).tabBar false then out := out.push t
  return out

/-- The strip's room for tabs (points; the group actions' 56 at the right). -/
def roomOf (st : Strip) : Nat := st.rect.w - min st.rect.w State.pxGroupActionsW

/-- The overlay scrollbar's thumb `(x, w)` of an overflowing strip. -/
def scrollThumb (st : Strip) : Option (Nat × Nat) := do
  let ws := st.st.pxTabWs
  let total := ws.foldl (· + ·) 0
  let room := roomOf st
  if total ≤ room || room == 0 then none
  let off := st.st.pxTabScroll room
  let w := max 20 (room * room / total)
  return (st.rect.x + (room - min room w) * off / max 1 (total - room), w)

/-- The thumb's hit band: the bottom 4 points of the strip under the thumb. -/
def thumbBand (st : Strip) (x w : Nat) : PxRect :=
  let r := st.rect
  ⟨x, r.y + r.h - min (r.y + r.h) 4, w, 4⟩

/-- A tab's close button box (20 points square: the 16 point icon and its padding 2). -/
def closeBox (t : Tab) (strip : PxRect) : PxRect :=
  ⟨t.x + t.w - min (t.x + t.w) (6 + 16 + 2), strip.y + (strip.h - min strip.h 20) / 2, 20, 20⟩

/-- The group action buttons (split, more) at the strip's right: 26 points apart, 22 square. -/
def actionBoxes (st : Strip) : Array (Nat × PxRect) :=
  let r := st.rect
  let x0 := r.x + r.w - min (r.x + r.w) (4 + 2 * 26)
  let y := r.y + (r.h - min r.h 22) / 2
  #[(cpSplit, ⟨x0 + 2, y, 22, 22⟩), (cpMore, ⟨x0 + 28, y, 22, 22⟩)]

/-- A rectangle filled with its top corners rounded where it meets the card's (`left`, `right`):
the card's radius less its border (the strips sit in the card's top corners). -/
def topRounded (r : PxRect) (c : Color) (left right : Bool) : Array ChromeOp :=
  if !left && !right then #[.rect r.x r.y r.w r.h c] else
  let rad := VsM.radius - 1
  let half := r.h / 2
  #[.rect r.x r.y r.w r.h c rad, .rect r.x (r.y + half) r.w (r.h - half) c] ++
    (if left then #[] else #[.rect r.x r.y rad half c]) ++
    (if right then #[] else #[.rect (r.x + r.w - min (r.x + r.w) rad) r.y rad half c])

/-- `color-mix(in srgb, foreground 6%, strip)`: the connected strip's hover pill
(`--modern-ui-editor-tab-hover-background`). -/
def hoverBg (s : State) (strip : Color) : Color :=
  match s.theme.editor.fg, strip with
  | .rgb a b c, .rgb x y z =>
    let mix (f g : UInt8) : UInt8 := ((f.toNat * 6 + g.toNat * 94 + 50) / 100).toUInt8
    .rgb (mix a x) (mix b y) (mix c z)
  | _, _ => s.theme.bgOr .tabHover strip

/-- The connected tab's caps and shoulders (`--modern-ui-connected-tab-radius`,
`cornerRadius.medium` 6, + the 1 point stroke). -/
def capR : Nat := 7

/-- The active tab joined to the editor (VS Code's connected tabs): on the editor
background, its top corners rounded by `capR` under the card's top border, 1 point sides in
`tab.border`, no bottom border, and at each foot a shoulder: the strip's bottom border bends up
into the side with the same radius. At the card's left (right) edge there is no side, cap or
shoulder there (`.tab.active:first-child`: the card's border is the edge). `r` is the strip. -/
def activeShape (r : PxRect) (t : Tab) (barBg edBg line : Color) (first last : Bool)
    (leftBg rightBg : Color := barBg) (cardL cardR : Bool := true) : Array ChromeOp := Id.run do
  let R := capR
  let bot := r.y + r.h
  let tall := r.h + 1 + R + 2
  let mut out : Array ChromeOp := #[]
  -- the body: clipped to the strip and the card's top border row above it
  out := out.push (.clip r.x (r.y - min r.y 1) r.w (r.h + 1))
  if first || last then
    out := out ++ topRounded ⟨t.x, r.y, t.w, r.h⟩ edBg (first && cardL) (last && cardR)
  out := out.push (.rect t.x (r.y - min r.y 1) t.w tall edBg (if first || last then 0 else R))
  -- the outline: only the half that has a side (a tab at the card's edge uses the card's border)
  let half := t.w / 2
  if first && !last then
    out := out.push (.clip (t.x + half) (r.y - min r.y 1) (t.w - half) (r.h + 1))
  if last && !first then out := out.push (.clip t.x (r.y - min r.y 1) half (r.h + 1))
  if !(first && last) then
    let (sx, sw) := if first then
      (t.x - min t.x 20, t.w + 20) else if last then (t.x, t.w + 20) else (t.x, t.w)
    out := out.push (.stroke sx (r.y - min r.y 1) sw tall line 1 R)
  if first != last then out := out.push .unclip
  out := out.push .unclip
  -- the shoulders: the strip's corner (fill and border) inside an R × R square at each foot
  let foot (sx : Nat) (ax : Nat) (bg : Color) : Array ChromeOp :=
    #[.clip sx (bot - R) R R, .rect sx (bot - R) R R edBg,
      .rect ax (bot - 3 * R) (2 * R) (3 * R) bg R,
        .stroke ax (bot - 3 * R) (2 * R) (3 * R) line 1 R, .unclip]
  out := out.push (.clip r.x r.y r.w r.h)
  if !first && t.x + 1 ≥ R then out := out ++ foot (t.x + 1 - R) (t.x + 1 - 2 * R) leftBg
  if !last then out := out ++ foot (t.x + t.w - 1) (t.x + t.w - 1) rightBg
  out := out.push .unclip
  return out

/-- The colour of a tab's check state: errors, a kernel's rejection and a stopped worker in the
error colour; warnings, restricted mode and no kernel verdict in the warning colour; checked in the
success colour; checking, a pending kernel and a text changed since its check dimmed. -/
def checkColor? (s : State) : TabCheck → Option Color
  | .readOnly _ => some (s.theme.fgOr .iconFg s.theme.dim.fg)
  | .errors .. | .stopped | .kernelRejected _ => some (s.theme.diag .error).fg
  | .warnings _ | .restricted | .kernelNone _ => some (s.theme.diag .warning).fg
  | .passed _ => some s.theme.success.fg
  | .checking _ | .kernelPending | .outdated | .elaborated _ | .unconfirmed _ | .noProject _
  | .replayed .. | .seen => some s.theme.dim.fg

/-- The codicon of the neutral mark of a tab that is not in front (`TabCheck.seen`): a small
filled dot, dim. It sits after the tab's name, apart from the actions slot where an unsaved tab's
larger dot (`cpDirty`) is drawn; other shapes for it are a matter of taste, and this one constant
decides it. -/
def seenIcon : Nat := Codicon.cp "circle-small-filled"

/-- The codicon of a check state without a count: `shield` (restricted, VS Code's Restricted Mode
item), `lock` (read-only), `circle-slash` (stopped), `sync` (checking), `error` (rejected by a
kernel), `clock` (the second check pending), `unverified` (not checked by any kernel),
`diff-modified` (changed since its last check), `question` (its check no longer confirmed, or
made without the project's settings), `dash`
(no errors or warnings reported, no second checker: not a tick), `circle-large` (a ring: its own
declarations replayed by lean4lean, imported constants taken as given: not a tick), `check-all`
(accepted by a second checker: the only tick). -/
def checkIcon? : TabCheck → Option Nat
  | .readOnly _ => some (Codicon.cp "lock")
  | .restricted => some (Codicon.cp "shield")
  | .stopped => some (Codicon.cp "circle-slash")
  | .checking _ => some (Codicon.cp "sync")
  | .kernelRejected _ => some (Codicon.cp "error")
  | .kernelPending => some (Codicon.cp "clock")
  | .kernelNone _ => some (Codicon.cp "unverified")
  | .outdated => some (Codicon.cp "diff-modified")
  | .unconfirmed _ | .noProject _ => some (Codicon.cp "question")
  | .elaborated _ => some (Codicon.cp "dash")
  | .replayed .. => some (Codicon.cp "circle-large")
  | .seen => some seenIcon
  | .passed _ => some (Codicon.cp "check-all")
  | _ => none

/-- A tab's check state drawn from `x`: the count (errors, else warnings; 12 points, VS Code's
decoration badge) or the state's codicon (14 points), in `checkColor?`; `ty`, `iy`: the label's
text top and the 16 point icon row's top. Without icons a codicon state is its terminal mark. -/
def checkOps (s : State) (c : TabCheck) (x ty iy : Nat) : Array ChromeOp :=
  let col := (checkColor? s c).getD s.theme.dim.fg
  match c, checkIcon? c with
  | .errors e _, _ => #[.text x (ty + 1) (TabCheck.countText e) 12 col 600]
  | .warnings w, _ => #[.text x (ty + 1) (TabCheck.countText w) 12 col 600]
  | _, some cp =>
    if s.uiMetrics.icons then #[.icon cp x (iy + 1) 14 col] else #[.text x ty c.mark 12 col]
  | _, none => #[]

/-- The ops of one strip. -/
def stripOps (s : State) (st : Strip) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let th := s.theme
  let r := st.rect
  let m := s.uiMetrics
  let line := s.theme.fgOr .tabBorder th.borderLine
  -- `editorGroupHeader.connectedTabsBackground` (the `tabBarBorder` slot's background; #202122 in
  -- Dark 2026, #EAEAEA in Light 2026)
  let barBg := s.theme.bgOr .tabBarBorder (s.theme.bgOr .widget th.tabInactiveBg)
  let edBg := th.editor.bg
  -- modern UI's active tab label is `modernTab.activeForeground` =
  -- `list.inactiveSelectionForeground` (#EDEDED), in the unfocused group too
  -- (`--modern-ui-editor-tab-unfocused-active-foreground`)
  let fgA := s.theme.fgOr .listInactiveSel (s.theme.fgOr .tabActive th.editor.fg)
  let fgI := s.theme.fgOr .tabInactiveFg th.dim.fg
  let card := (l.px.map (·.editor)).getD {}
  let atLeft := r.x ≤ card.x + 1
  let atRight := r.x + r.w + 2 ≥ card.x + card.w
  let mut out : Array ChromeOp :=
    topRounded r barBg atLeft atRight ++ #[.rect r.x (r.y + r.h - 1) r.w 1 line]
  let lb := m.lineBox font
  let ty := r.y + (r.h - min r.h lb) / 2
  let iy := r.y + (r.h - min r.h 16) / 2
  -- the inactive tabs' hover pills, the dividers, then the active tab's connected shape
  -- the tabs clipped to their room (the group actions stay pinned at the right)
  let room := roomOf st
  out := out.push (.clip r.x r.y room r.h)
  for k in [0:st.tabs.size] do
    let t := st.tabs[k]!
    if t.active then continue
    if PxIcons.hovered s ⟨t.x, r.y, t.w, r.h⟩ then
      out := out.push (.rect (t.x + 2) r.y (t.w - min t.w 4) r.h (hoverBg s barBg) VsM.radiusSmall)
    -- a divider between two inactive tabs (`.tab-divider`: `tab.border`, 1 × 16)
    let prevActive := k > 0 && st.tabs[k - 1]!.active
    if k > 0 && !prevActive then
      out := out.push (.rect t.x (r.y + (r.h - min r.h 16) / 2) 1 16 line)
  out := out.push .unclip
  if let some k := st.tabs.findIdx? (·.active) then
    let t := st.tabs[k]!
    -- a hovered neighbour's pill shows behind the shoulder's curve
    let nb (j : Option Nat) : Color := match j.bind (st.tabs[·]?) with
      | some u => if PxIcons.hovered s ⟨u.x, r.y, u.w, r.h⟩ then hoverBg s barBg else barBg
      | none => barBg
    -- the first tab of any group has no left side (`.tab.active:first-child`): the card's or the
    -- groups' border is its edge
    out := out.push (.clip r.x (r.y - min r.y 1) room (r.h + 1))
    out := out ++ activeShape r t barBg edBg line (t.x ≤ r.x) (atRight && t.x + t.w + 2 ≥ r.x + r.w)
      (nb (if k == 0 then none else some (k - 1))) (nb (some (k + 1))) atLeft atRight
    out := out.push .unclip
  out := out.push (.clip r.x r.y room r.h)
  for k in [0:st.tabs.size] do
    let t := st.tabs[k]!
    let hov := PxIcons.hovered s ⟨t.x, r.y, t.w, r.h⟩
    let (cp, ic) := match (st.st.docs.getD t.i default).kind with
      -- a page that failed to load: the warning codicon in the error colour
      | .web w =>
        if ((st.st.webTabs.find? (·.id == w.id)).getD w).failed then
          (Codicon.cp "warning", (th.diag .error).fg)
          else (PxIcons.cpGlobe, s.theme.fgOr .iconFg th.dim.fg)
      | .diff _ => (PxIcons.cpDiff, PxIcons.orange)
      | .themeEditor => (PxIcons.cpPaint, PxIcons.purple)
      | .welcome => (PxIcons.cpHome, PxIcons.blue)
      | .library => (Codicon.cp "library", PxIcons.blue)
      | .markdown _ => (PxIcons.cpPreview, PxIcons.blue)
      | _ => PxIcons.ofName t.label
    let fi := match (st.st.docs.getD t.i default).kind with
      | .web _ | .diff _ | .themeEditor | .welcome | .library | .markdown _ => none
      | _ => FileIcon.ofName t.label
    let x0 := t.x + State.pxTabPadL
    if m.icons then out := out.push (PxIcons.iconOp s fi cp ic x0 iy)
    let lx := x0 + State.pxTabIcon + State.pxTabIconGap
    -- the check state while the status bar is hidden (`TabCheck`), in the room `pxTabW` added
    let chk? : Option TabCheck := st.st.tabCheckShown? t.i
    let decoW := if st.st.pxTabW t.i > State.pxTabWidth m (st.st.docs.getD t.i default) then
      State.pxTabCheckW else 0
    let room := t.w - min t.w (lx - t.x + State.pxTabActions + decoW)
    let fg := if t.active then
      fgA else if hov then s.theme.fgOr .listHover (s.theme.fgOr .tabHover fgA) else fgI
    -- errors and warnings colour the label, as VS Code's problem decorations
    let fg := match chk?.bind (checkColor? s) with
      | some c => if (chk?.map TabCheck.isProblem).getD false then c else fg
      | none => fg
    let shown := m.ellipsize font 400 t.label room
    out := out.push (.text lx ty shown font fg)
    if let some c := chk? then
      out := out ++ checkOps s c (lx + m.widthPt font 400 shown + 6) ty iy
    -- the actions slot: × on the active / hovered tab, ● on a dirty one (× while hovered)
    let cb := closeBox t r
    let overClose := PxIcons.hovered s cb && s.prefs.chrome.tabClose
    if overClose then
      out :=
        out.push (.rect cb.x cb.y cb.w cb.h (s.theme.bgOr .toolbarHoverBg barBg) VsM.radiusSmall)
    -- `chrome.tabClose` off: no close button (the dirty dot stays)
    let closeOn := s.prefs.chrome.tabClose
    let icon? := if t.dirty && !(hov && closeOn) then
      some cpDirty else if closeOn && (t.active || hov) then some PxIcons.cpClose else none
    if let some c := icon? then
      if m.icons then
        out := out.push (.icon c (cb.x + 2) (cb.y + 2) 16 (if t.active then fgA else fgI))
  out := out.push .unclip
  -- no `‹ ›` (VS Code's strip scrolls): a 3 point overlay scrollbar along the strip's
  -- bottom while the pointer is over an overflowing strip (`workbench.editor.titleScrollbarSizing`)
  -- draggable (`thumbBand`, the shell's `State.tabThumbDrag?`) and fading out like the
  -- other sliders (800 ms after the pointer left the strip, `State.tabBarFade?`)
  if let some (x, w) := scrollThumb st then
    let k := if st.focused then 0 else 1
    let dragging := s.tabThumbDrag?.any (·.1 == k)
    let alpha := if PxIcons.hovered s r || dragging then 133 else
      match s.tabBarFade? with
      | some (k', t0) =>
        if k' == k && s.nowMs < t0 + PxIcons.sliderFadeMs then
          133 * (t0 + PxIcons.sliderFadeMs - s.nowMs) / PxIcons.sliderFadeMs else 0
      | none => 0
    if alpha > 0 then
      let c := if dragging then s.theme.bgOr .scrollbarSliderActiveBg th.dim.fg
        else if PxIcons.hovered s (thumbBand st x w) then
          s.theme.bgOr .scrollbarSliderHoverBg th.dim.fg else
            s.theme.bgOr .scrollbarSliderBg th.dim.fg
      out := out.push
        (.rect x (r.y + r.h - min (r.y + r.h) 3) w 3 (PxIcons.sliderUnblend c th.editor.bg) 0 alpha)
  -- the group actions
  for (cp, b) in actionBoxes st do
    if PxIcons.hovered s b then
      out := out.push (.rect b.x b.y b.w b.h (s.theme.bgOr .toolbarHoverBg barBg) VsM.radiusSmall)
    if m.icons then out := out.push (.icon cp (b.x + 3) (b.y + 3) 16 (s.theme.fgOr .iconFg fgI))
  return out

/-- Every strip's ops. -/
def ops (s : State) (l : Layout := layout s) : Array ChromeOp :=
    (strips s l).flatMap (stripOps s · l)

/-- The strip (0 focused, 1 the other) whose scrollbar thumb is under the point, with
the strip's scroll offset. -/
def thumbAt? (s : State) (x y : Nat) : Option (Nat × Nat) := do
  let st ← (strips s).find? fun st => (scrollThumb st).any fun (tx, w) =>
    (thumbBand st tx w).contains x y
  return (if st.focused then 0 else 1, st.st.pxTabScroll (roomOf st))

/-- The pointer dragged the thumb to `x`: the strip's offset follows (the thumb moves
with the pointer; the offset is stored for the active tab, so it is not revealed back). -/
def thumbDragTo (s : State) (x : Nat) : State := Id.run do
  let some (k, x0, off0) := s.tabThumbDrag? | return s
  let some st := (strips s).find? (fun st => (if st.focused then 0 else 1) == k) | return s
  let ws := st.st.pxTabWs
  let total := ws.foldl (· + ·) 0
  let room := roomOf st
  if total ≤ room then return s
  let w := max 20 (room * room / total)
  let track := room - min room w
  let d : Int := (x : Int) - x0
  let off : Int := off0 + d * (total - room) / max 1 track
  let off := (max 0 (min off (total - room))).toNat
  if k == 0 then return { s with tabScrollPx? := some (off, s.active) }
  return { s with other? := s.other?.map fun g => { g with tabScrollPx? := some (off, g.active) } }

/-- The GUI shell's thumb drag: a left press on a strip's thumb starts it, motion with
the button down moves the strip, the release ends it; those events are taken (no cell event: the
reducer never sees the 4 point band). Other events pass. -/
def thumbEvents (s : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  ms.foldl (init := (s, #[])) fun (s, out) m =>
    match m.pt, s.tabThumbDrag? with
    | some (x, _), some _ =>
      if m.kind == .drag then (thumbDragTo s x, out)
      else if m.kind == .release then ({ s with tabThumbDrag? := none }, out)
      else (s, out.push m)
    | some (x, y), none =>
      if m.kind == .press && m.button == .left then
        match thumbAt? s x y with
        | some (k, off) => ({ s with tabThumbDrag? := some (k, x, off) }, out)
        | none => (s, out.push m)
      else (s, out.push m)
    | none, _ => (s, out.push m)

/-- Whether the strip `k` overflows and is hovered (its scrollbar shown). -/
def barShown (s : State) : Option Nat :=
  ((strips s).find? fun st => (scrollThumb st).isSome && PxIcons.hovered s st.rect).map fun st =>
    if st.focused then 0 else 1

/-- The cell a point over a strip stands for: over a close button, that tab's `×` cell (its label's
last cells but one); elsewhere `none` (the tile / band mapping applies: the tabs are the cells'). -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (ss : Array Strip := strips s l) :
    Option (Nat × Nat) := do
  let st ← ss.find? (·.rect.contains x y)
  -- under the group actions the tabs are clipped away
  if x ≥ st.rect.x + roomOf st then none
  if let some t := st.tabs.find? fun t => (closeBox t st.rect).contains x y then
    return (st.cells.x + t.cx + t.cn - min t.cn 2, st.cells.y)
  -- elsewhere on a (packed) tab: a cell of its label, proportionally (never its `×`)
  if let some t := st.tabs.find? fun t => t.vx ≤ x && x < t.vx + t.vw then
    let k := (x - t.vx) * t.cn / max t.vw 1
    return (st.cells.x + t.cx + min k (t.cn - min t.cn 3), st.cells.y)
  -- between the last tab's end and its cells' end: the strip's empty part (no cell)
  let last ← st.tabs.back?
  if x ≥ last.x + last.w && x < st.rect.x + (last.cx + last.cn) *
    ((l.px.map (·.geom.cellW)).getD 700) / 100 then
    return (s.cols, s.rows)
  none

/-- The command a press on a group action stands for (`splitEditor`; `more`: the tab menu of the
group's active tab, as the shell's right press on its cell). -/
def actionAt? (s : State) (x y : Nat) (l : Layout := layout s) (ss : Array Strip := strips s l) :
    Option (Sum Command (Nat × Nat)) := do
  let st ← ss.find? (·.rect.contains x y)
  let (cp, _) ← (actionBoxes st).find? (·.2.contains x y)
  -- always Split Editor (VS Code's button never joins): with two groups, IDEiL's
  -- maximum, it says so (`splitEditor`'s message) instead of joining them
  if cp == cpSplit then return .inl .splitEditor
  let t ← st.tabs.find? (·.active)
  return .inr (st.cells.x + t.cx, st.cells.y)

/-- The named targets: `tab:<name>`, `tab.close:<name>`, `tabs.split`, `tabs.more` (the second
group's with a `2:` prefix: `tab:2:<name>`). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let mut out := #[]
  let ss := strips s l
  for k in [0:ss.size] do
    let st := ss[k]!
    let pre := if k == 0 then "" else "2:"
    -- a tab partly scrolled out has its rectangle cut to the strip's tab area
    let lo := st.rect.x
    let hi := st.rect.x + st.rect.w -
      min (st.rect.x + st.rect.w) (((actionBoxes st).map (·.2.w + 4)).foldl (· + ·) 0)
    let clip (r : PxRect) : PxRect :=
      let x0 := max r.x lo
      let x1 := min (r.x + r.w) hi
      if x1 ≤ x0 then r else { r with x := x0, w := x1 - x0 }
    for t in st.tabs do
      let n := t.label.map fun c => if c == ' ' then '_' else c
      out := out.push (s!"tab:{pre}{n}", clip (⟨t.x, st.rect.y, t.w, st.rect.h⟩ : PxRect))
      out := out.push (s!"tab.close:{pre}{n}", closeBox t st.rect)
      -- the label and its check state (status bar hidden): the hover's target, by document index
      if (st.st.tabCheckShown? t.i).isSome then
        let lx := t.x + State.pxTabPadL + State.pxTabIcon + State.pxTabIconGap
        let w := t.w - min t.w (lx - t.x + State.pxTabActions)
        out := out.push (s!"tab.check:{pre}{t.i}", clip (⟨lx, st.rect.y, w, st.rect.h⟩ : PxRect))
    let bs := actionBoxes st
    if let some (_, b) := bs[0]? then
      out := out.push (s!"tabs.split{if k == 0 then "" else "2"}", b)
    if let some (_, b) := bs[1]? then out := out.push (s!"tabs.more{if k == 0 then "" else "2"}", b)
    -- the scrollbar's thumb of an overflowing strip
    if let some (x, w) := scrollThumb st then
      out := out.push (s!"tabs.thumb{if k == 0 then "" else "2"}", thumbBand st x w)
  return out

end Ideil.UI.PxTabs
