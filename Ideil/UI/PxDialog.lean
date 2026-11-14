/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.UI.View
import Ideil.UI.Codicon

/-!
# Dialogs and the message toast in pixels

`docs/decisions/WP5-V3-chrome.md`, "Dialogs" and "Messages".

**Dialogs** (VS Code's custom dialog box): 480 points wide, centred, a third down the window;
`editorWidget.background`, the widget border and shadow, `cornerRadius.large` 8; a 32 point icon
(warning in `notificationsWarningIcon.foreground` when a button discards, else info), the title
bold 13, the body lines 13, the buttons at the bottom right (26 high, at least 80 wide, 8 apart):
the selected one `button.background` with the focus border, the others the secondary button. Each
button stands for its cell (`Dialog.buttonCells`).

**Messages**: the reducer's message line (`State.message`) becomes a notification toast at the
bottom right (VS Code's toasts: 450 wide, 7 in from the right above the status bar,
`notifications.background`, its border, radius 8, the shadow): the severity icon and the text,
wrapped to 3 lines. The message row has no band; a diagnostic at the cursor is not repeated there
(the error lens and the Problems panel show it, as in VS Code).
-/

namespace Ideil.UI.PxDialog

open Ideil.Term

/-- The dialog and toast text size (points). -/
def font : Nat := 13

/-- A soft shadow (`ChromeOp.shadow`): VS Code 1.145's `--vscode-shadow-xl` (`0 0 20px`
black at 15 %) by default, `--vscode-shadow-lg` (`0 0 12px`, 14 %) for `blur` 12. -/
def shadowOps (_s : State) (b : PxRect) (r : Nat) (blur : Nat := 20) : Array ChromeOp :=
  #[.shadow b.x b.y b.w b.h (.rgb 0 0 0) r blur (if blur ≥ 20 then 38 else 36)]

/-- The open dialog's box and its buttons' boxes (with their indices). -/
structure Geo where
  /-- The open dialog. -/
  d : Dialog
  /-- The dialog's box in cells. -/
  cells : Rect
  /-- The dialog's box in points. -/
  box : PxRect
  /-- Each button's index into the dialog's buttons with its box in points. -/
  buttons : Array (Nat × PxRect)
deriving Inhabited

/-- The open dialog's geometry in points; `none` without a dialog or pixel geometry. -/
def geo? (s : State) (l : Layout := layout s) : Option Geo := do
  let d ← s.dialog?
  let p ← l.px
  let m := s.uiMetrics
  let W := p.window.w
  let w := min 480 (W - min W 40)
  let h := 20 + 18 + d.body.size * 18 + 20 + 26 + 20
  let x := (W - min W w) / 2
  let y := (p.window.h - min p.window.h h) / 3
  let ws := d.buttons.map fun (l, _) => max 80 (m.widthPt font 400 l + 24)
  let total := ws.foldl (· + ·) 0 + 8 * (ws.size - min ws.size 1)
  let mut bx := x + w - min (x + w) (20 + total)
  let mut bs := #[]
  for i in [0:ws.size] do
    bs := bs.push (i, (⟨bx, y + h - 20 - 26, ws[i]!, 26⟩ : PxRect))
    bx := bx + ws[i]! + 8
  return { d, cells := d.rect s.cols s.rows, box := ⟨x, y, w, h⟩, buttons := bs }

/-- The painter of the open dialog: shadow, box, border, icon, title, body lines and buttons, in
points; empty without a dialog. -/
def dialogOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let some G := geo? s l | return #[]
  let m := s.uiMetrics
  let th := s.theme
  let b := G.box
  -- `.monaco-dialog-box`: `cornerRadius.xLarge` 12, `--vscode-shadow-xl`
  let mut out := shadowOps s b 12
  out := out.push (.rect b.x b.y b.w b.h (s.theme.bgOr .widget th.tabActiveBg) 12)
  out := out.push (.stroke b.x b.y b.w b.h (s.theme.fgOr .widgetBorder th.borderLine) 1 12)
  let warn := G.d.buttons.any fun (_, a) =>
    a == .discard || (match a with | .deletePath .. => true | _ => false)
  if m.icons then
    out :=
      out.push (.icon (if warn then Codicon.warning else Codicon.cp "info") (b.x + 20) (b.y + 20) 32
      (if warn then
        s.theme.fgOr .msgWarning (.rgb 0xCC 0xA7 0) else s.theme.fgOr .msgInfo th.accent.fg))
  let tx := b.x + 20 + 32 + 12
  let tw := b.w - min b.w (20 + 32 + 12 + 20)
  out := out.push (.text tx (b.y + 20) (m.ellipsize font 700 G.d.title tw) font th.editor.fg 700)
  for i in [0:G.d.body.size] do
    out := out.push
      (.text tx (b.y + 20 + 18 + i * 18) (m.ellipsize font 400 G.d.body[i]! tw) font
        (s.theme.fgOr .popup th.editor.fg))
  for (i, r) in G.buttons do
    let sel := i == G.d.sel
    let hov := s.hoverPt.any fun (x, y) => r.contains x y
    let bg := if sel then
      s.theme.bgOr .button th.accent.fg else s.theme.bgOr .buttonSecondary th.tabActiveBg
    let bg := if hov && !sel then s.theme.bgOr .buttonHoverBg bg else bg
    let (bg, tfg) := ThemePalette.controlColours th bg (if sel then
      s.theme.fgOr .button (.rgb 255 255 255) else s.theme.fgOr .buttonSecondary th.editor.fg)
    out := out.push (.rect r.x r.y r.w r.h bg 4)
    if sel then
      out := out.push
        (.stroke (r.x - min r.x 2) (r.y - min r.y 2) (r.w + 4) (r.h + 4)
          (s.theme.fgOr .focusBorder th.accent.fg) 1 6)
    -- a secondary button's border is `button.secondaryBorder` (#333536 in Dark 2026, =
    -- `input.border`)
    else
      out := out.push
        (.stroke r.x r.y r.w r.h
          (s.theme.fgOr .inputBorder (s.theme.fgOr .buttonBorder th.borderLine)) 1 4)
    let l := (G.d.buttons[i]!).1
    let lw := m.widthPt font 400 l
    out := out.push
      (.text (r.x + (r.w - min r.w lw) / 2) (r.y + (26 - min 26 (m.lineBox font)) / 2) l font tfg)
  return out

/-- The cell a point stands for while a dialog is open: a button's cell, else no cell. -/
def cellAt? (s : State) (x y : Nat) (l : Layout := layout s) (G? : Option Geo := geo? s l) :
    Option (Nat × Nat) := do
  let G ← G?
  let rc := G.cells
  match G.buttons.find? (·.2.contains x y) with
  | some (i, _) =>
    let (_, cx, _) ← (G.d.buttonCells rc).find? (·.1 == i)
    return (cx, Dialog.buttonRow rc)
  | none => return (s.cols, s.rows)

/-! ### The message toast -/

/-- The severity of a message by its words (`error`, `warning`), else info. -/
def severityOf (msg : String) : Severity :=
  let t := msg.toLower
  if t.startsWith "error" || (t.splitOn "failed").length > 1 then .error
  else if t.startsWith "warning" then .warning else .info

/-- The lines of a toast's message (greedy wrap by measured width, 3 lines at most). -/
def toastLines (s : State) (msg : String) (tw : Nat) : Array String := Id.run do
  let m := s.uiMetrics
  let words := (msg.map fun c => if c == '\n' then ' ' else c).splitOn " "
  let mut lines : Array String := #[]
  let mut cur := ""
  for wd in words do
    let t := if cur.isEmpty then wd else cur ++ " " ++ wd
    if m.widthPt font 400 t ≤ tw || cur.isEmpty then cur := t
    else
      lines := lines.push cur
      cur := wd
  lines := lines.push cur
  return if lines.size > 3 then
    (lines.extract 0 2).push
      (m.ellipsize font 400 (" ".intercalate (lines.extract 2 lines.size).toList) tw) else lines

/-- How long an older (stacked) toast stays (VS Code purges toasts after a while). -/
def stackMs : Nat := 10_000
/-- At most this many older toasts. -/
def stackMax : Nat := 2
/-- A message replaced sooner than this was a transient (a step of a flow): not stacked.
-/
def stackMinShown : Nat := 2000

/-- Every toast, bottom up: the current message's (`none`) and the stacked older ones (`some i`, the
newest first), each with its box, lines and message: 8 points apart, a close button
each. -/
def toasts (s : State) (l : Layout := layout s) :
    Array (PxRect × Array String × String × Option Nat) := Id.run do
  if s.dialog?.isSome then return #[]
  let some p := l.px | return #[]
  let w := min 450 (p.window.w - min p.window.w 20)
  let tw := w - 36 - 16 - 26
  let mut bottom := p.status.y - min p.status.y 7
  let mut out := #[]
  let mut items : Array (String × Option Nat) := if s.message.isEmpty then
    #[] else #[(s.message, none)]
  for k in [0:s.toastStack.size] do
    let i := s.toastStack.size - 1 - k
    let (msg, t0) := s.toastStack[i]!
    if s.nowMs < t0 + stackMs then items := items.push (msg, some i)
  for (msg, i) in items do
    let lines := toastLines s msg tw
    let h := max 42 (22 + lines.size * 20)
    if bottom < h + 40 then break
    out :=
      out.push ((⟨p.window.w - min p.window.w (w + 7), bottom - h, w, h⟩ : PxRect), lines, msg, i)
    bottom := bottom - h - 8
  return out

/-- The current message's toast: its box and lines (`none`: no message). -/
def toast? (s : State) : Option (PxRect × Array String) :=
  ((toasts s).find? (·.2.2.2.isNone)).map fun (b, ls, _, _) => (b, ls)

/-- A toast's close button (VS Code's toolbar at the top right: `codicon-close` 16 in a
22 point action). -/
def closeBox (b : PxRect) : PxRect := ⟨b.x + b.w - min (b.x + b.w) 30, b.y + 10, 22, 22⟩

/-- The painter of the toasts: each one's shadow, box, border, severity icon, text lines and
close button, in points. -/
def toastOps (s : State) (l : Layout := layout s) : Array ChromeOp := Id.run do
  let m := s.uiMetrics
  let th := s.theme
  let mut out := #[]
  for (b, lines, msg, _) in toasts s l do
    out := out ++ shadowOps s b VsM.radius 12
    out := out.push (.rect b.x b.y b.w b.h (s.theme.bgOr .notification th.tabActiveBg) VsM.radius)
    out := out.push
      (.stroke b.x b.y b.w b.h (s.theme.fgOr .notificationBorder th.borderLine) 1 VsM.radius)
    let sev := severityOf msg
    if m.icons then
      let (cp, c) := match sev with
        | .error => (Codicon.error, s.theme.fgOr .msgError (.rgb 0xF4 0x87 0x71))
        | .warning => (Codicon.warning, s.theme.fgOr .msgWarning (.rgb 0xCC 0xA7 0))
        | _ => (Codicon.cp "info", s.theme.fgOr .msgInfo th.accent.fg)
      out := out.push (.icon cp (b.x + 12) (b.y + 13) 16 c)
      let cb := closeBox b
      if s.hoverPt.any fun (x, y) => cb.contains x y then
        out := out.push
          (.rect cb.x cb.y cb.w cb.h (s.theme.bgOr .toolbarHoverBg th.tabActiveBg) VsM.radiusSmall)
      out := out.push
        (.icon (Codicon.cp "close") (cb.x + 3) (cb.y + 3) 16 (s.theme.fgOr .iconFg th.dim.fg))
    for i in [0:lines.size] do
      out := out.push
        (.text (b.x + 36) (b.y + 11 + i * 20 + (20 - min 20 (m.lineBox font)) / 2) lines[i]! font
          (s.theme.fgOr .notification th.editor.fg))
  return out

/-- A message replaced by another goes onto the stack; a
cleared message clears the stack; stacked toasts older than `stackMs` go; a message shown for less
than `stackMinShown` is not stacked (the steps of a flow replace each other quickly). -/
def noteMessage (s : State) : State :=
  let st := s.toastStack.filter fun (_, t0) => s.nowMs < t0 + stackMs
  if s.message == s.toastSeen then
    (if st.size == s.toastStack.size then s else { s with toastStack := st }) else
  if s.message.isEmpty then { s with toastStack := #[], toastSeen := "" } else
  let st := if s.toastSeen.isEmpty || s.nowMs < s.toastSeenAt + stackMinShown then
    st else st.push (s.toastSeen, s.nowMs)
  { s with toastStack := st.extract (st.size - min st.size stackMax) st.size,
           toastSeen := s.message, toastSeenAt := s.nowMs }

/-- A stacked toast will have expired by `now` (the shell then draws one frame). -/
def toastExpired (s : State) (now : Nat) : Bool := s.toastStack.any fun (_, t0) =>
    now ≥ t0 + stackMs

/-- A left press on a toast's close button closes it (the current one clears the
message, the stack stays); the press is taken. -/
def toastEvents (s : State) (ms : Array Ideil.Term.Mouse) : State × Array Ideil.Term.Mouse :=
  ms.foldl (init := (s, #[])) fun (s, out) m =>
    match m.pt with
    | some (x, y) =>
      if m.kind != .press || m.button != .left then (s, out.push m) else
      match (toasts s).find? fun (b, _, _, _) => (closeBox b).contains x y with
      | some (_, _, _, none) => ({ s with message := "", toastSeen := "" }, out)
      | some (_, _, _, some i) => ({ s with toastStack := s.toastStack.eraseIdx! i }, out)
      | none => (s, out.push m)
    | none => (s, out.push m)

/-- The named targets in points: `dialog`, `dialog.button:<label>` per button, `toast` and
`toast.close` per toast (`:<i>` after a stacked one). -/
def targets (s : State) (l : Layout := layout s) : Array (String × PxRect) := Id.run do
  let mut out := #[]
  if let some G := geo? s l then
    out := out.push ("dialog", G.box)
    for (i, r) in G.buttons do
      out := out.push
        (s!"dialog.button:{(G.d.buttons[i]!).1.map fun c => if c == ' ' then '_' else c}", r)
  for (b, _, _, i) in toasts s l do
    let k := match i with | none => "" | some i => s!":{i}"
    out := out.push (s!"toast{k}", b)
    out := out.push (s!"toast.close{k}", closeBox b)
  return out

end Ideil.UI.PxDialog
