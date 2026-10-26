import Ideil.UI.Reduce
import Ideil.UI.KeyMap

/-!
# Integrated terminal: reducer (WP3-T3)

The reducer side of `Ideil/UI/Terminal.lean`. While the terminal tab is shown and the panel has
the focus (`termCaptures`), keys go to the shell (`termKey`, called by `Update.dispatchKey`
before the overlays' Esc stack and the key map), except the pass-through set: any Cmd chord in
the GUI, F6 / Shift-F6, Ctrl-Q, the toggle itself and zoom. Shell output (`termMsg`) feeds the
emulator; the emulator's replies (DSR, DA) go straight back as `ptyInput`. `termSync` runs
after every `update` and resizes the pty when the body size changed (window resize, header
drag, zoom, sidebar). `toggleTerminal` (Alt-` / Ctrl-`) shows, focuses and spawns; pressed
again while the terminal has the keys, it hides the panel. See
`docs/decisions/WP3-T3-terminal-panel.md`.
-/

namespace Ideil.UI

open Ideil.Core Ideil.Term

namespace State

def setTerm (s : State) (t : TerminalState) : State := { s with term := t }

/-- The terminal tab is on screen. -/
def termVisible (s : State) : Bool :=
  s.build.visible && s.panel.tab == .terminal && (layout s).panel.h > 1

/-- Keys go to the shell. -/
def termCaptures (s : State) : Bool :=
  s.mode == .normal && s.overlay.isNone && s.focus == .panel && s.termVisible

/-- Keys the IDE keeps while the terminal has the focus. -/
def termPassThrough (_s : State) (k : Key) (m : Mods) : Bool :=
  m.cmd || (match KeyMap.lookup .panel (.key k m) with
    | some c => [Command.focusNext, .focusPrev, .quit, .toggleTerminal, .zoomIn, .zoomOut,
        .zoomReset].contains c
    | none => false)

/-- The working directory for a new shell: the tree's root, else the active file's directory. -/
def termCwd (s : State) : System.FilePath :=
  if !s.tree.root.toString.isEmpty then s.tree.root else
  let p := s.doc.path
  if p.toString.isEmpty || s.doc.path.toString == "untitled.lean" then "" else
  ((FileTree.absOf s.tree.cwd p).parent).getD ""

/-- Start a shell sized to the panel body. With the panel too small to show (fewer than 12
rows) only a message; `termSync` starts it once the panel appears. -/
def spawnTerminal (s : State) : State × Array Cmd :=
  let b := Terminal.bodyRect (layout s)
  if b.h == 0 || b.w == 0 then
    ({ s with message := s!"The panel needs at least 12 rows (now {s.rows})" }, #[])
  else
    let t := s.term
    let cwd := s.termCwd
    let t := { t with vt := Vt.VtScreen.new b.w b.h, scroll := 0, alive := false,
                      spawnRequested := true, exit? := none, cwd }
    (s.setTerm t, #[.io (.spawnShell t.id cwd b.w b.h)])

/-- Show the terminal tab and give it the focus (spawn when no shell is running); hide the
panel when the terminal already has the keys. -/
def toggleTerminal (s : State) : State × Array Cmd :=
  if s.termCaptures then
    ({ s with build := { s.build with visible := false } }.normalizeFocus, #[])
  else
    let s := { s with build := { s.build with visible := true }, panel := { s.panel with tab := .terminal } }
    if (layout s).panel.h ≤ 1 then
      ({ s with message := s!"The panel needs at least 12 rows (now {s.rows})" }, #[])
    else
    let s := { s with focus := .panel }
    if s.term.alive || s.term.spawnRequested then (s, #[]) else s.spawnTerminal

/-- Terminal: Kill Shell. The shell answers with `ptyExited`. -/
def killTerminal (s : State) : State × Array Cmd :=
  if s.term.alive || s.term.spawnRequested then
    ({ s with message := "Shell killed" }, #[.io (.ptyKill s.term.id)])
  else ({ s with message := "No shell is running" }, #[])

/-- A key for the shell while `termCaptures` (`none` for the pass-through set). Live: back to
the bottom and the bytes to the pty; ended: Enter starts a new shell, other keys do nothing. -/
def termKey (s : State) (k : Key) (m : Mods) : Option (State × Array Cmd) :=
  if !s.termCaptures || s.termPassThrough k m then none else
  let t := s.term
  if t.alive || t.spawnRequested then
    let b := Terminal.keyBytes t k m
    let s := s.setTerm { t with scroll := 0 }
    some (s, if b.isEmpty then #[] else #[.io (.ptyInput t.id ⟨b⟩)])
  else if k == .enter then some s.spawnTerminal
  else some (s, #[])

/-- Shell answers. -/
def termMsg (s : State) (msg : AppMsg) : Option (State × Array Cmd) :=
  let t := s.term
  match msg with
  | .ptySpawned id ok err =>
    if id != t.id then some (s, #[]) else
    if ok then some (s.setTerm { t with alive := true, spawnRequested := false }, #[])
    else some ({ s.setTerm { t with alive := false, spawnRequested := false, exit? := some 127 } with
                 message := s!"Cannot start the shell: {err}" }, #[])
  | .ptyOutput id bytes =>
    if id != t.id then some (s, #[]) else
    let (vt, replies) := (t.vt.feed bytes.data).takeReplies
    some (s.setTerm { t with vt, scroll := 0 },
      if replies.isEmpty then #[] else #[.io (.ptyInput t.id ⟨replies⟩)])
  | .ptyExited id code =>
    if id != t.id then some (s, #[]) else
    some (s.setTerm { t with alive := false, spawnRequested := false, exit? := some code, scroll := 0 }, #[])
  | _ => none

/-- Mouse over the terminal body: the wheel scrolls the scrollback three rows (in the alternate
screen it sends three Up / Down keys, as xterm's alternateScroll), a left press focuses it. -/
def termMouse (s : State) (m : Mouse) : Option (State × Array Cmd) :=
  if s.mode != .normal || s.overlay.isSome || !s.termVisible then none else
  let b := Terminal.bodyRect (layout s)
  if !b.contains m.col m.row then none else
  let t := s.term
  let wheel (up : Bool) : State × Array Cmd :=
    if t.vt.modes.altScreen then
      if !(t.alive || t.spawnRequested) then (s, #[]) else
      let one := Terminal.keyBytes t (if up then .up else .down) {}
      (s, #[.io (.ptyInput t.id ⟨one ++ one ++ one⟩)])
    else
      let sc := if up then min (t.scroll + 3) t.vt.maxScroll else t.scroll - min t.scroll 3
      (s.setTerm { t with scroll := sc }, #[])
  match m.kind with
  | .wheelUp => some (wheel true)
  | .wheelDown => some (wheel false)
  | .press => if m.button == .left then some ({ s with focus := .panel }, #[]) else none
  -- motion and release go on (a header drag may pass over the body)
  | .drag | .release => none

/-- After every update: the pty follows the body size; a shown terminal tab without a shell
(clicked in the header, the panel grew past 12 rows) starts one, unless the last one ended
(then Enter does). -/
def termSync (s : State) : State × Array Cmd :=
  if !s.termVisible then (s, #[]) else
  let t := s.term
  if !(t.alive || t.spawnRequested) then
    if t.exit?.isNone then s.spawnTerminal else (s, #[])
  else
  let b := Terminal.bodyRect (layout s)
  if b.w == 0 || b.h == 0 || (b.w == t.vt.cols && b.h == t.vt.rows) then (s, #[]) else
  let vt := t.vt.resize b.w b.h
  (s.setTerm { t with vt, scroll := min t.scroll vt.maxScroll }, #[.io (.ptyResize t.id b.w b.h)])

end State

namespace RunTerminal

/-- WP3-T3's commands; `none` for the rest. -/
def handle (c : Command) (s : State) : Option (State × Array Cmd) :=
  match c with
  | .toggleTerminal => some s.toggleTerminal
  | .killTerminal => some s.killTerminal
  | _ => none

end RunTerminal

end Ideil.UI
