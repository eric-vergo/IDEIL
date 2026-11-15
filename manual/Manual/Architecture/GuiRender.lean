/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Arch
import Manual.Figures.Legend
import VersoManual
import Manual.Meta
import IdeilGui.Keys
import IdeilGui.Mouse
import IdeilGui.Render
import IdeilGui.Palette
import IdeilGui.Loop

open Verso.Genre Manual
open Verso.Genre.Manual.InlineLean
open IdeilManual

#doc (Manual) "GUI Rendering and Input" =>
%%%
tag := "arch-gui-render"
htmlSplit := .never
%%%

How a {name}`Ideil.Term.Screen` becomes pixels in the window, and how the window's keys and mouse
events become the reducer's events. Both directions are split the same way: the decisions are
pure Lean, tested on the stub backend, and the C and Objective-C side only draws what it is told
and packs what it receives into plain words.

# From a Screen to Backend Calls
%%%
tag := "arch-gui-render-plan"
%%%

{name}`IdeilGui.plan` computes a frame's calls from the previous screen and the new one. The cell
grid goes through the same diff as the terminal's output ({ref "arch-term-ansi"}[Terminal
Output]); each changed run is split at style changes, so one `drawRun` covers a maximal stretch of
equal style, and a wide glyph gets a run of its own after its blank continuation cell, so the
continuation's background is painted before the glyph that overhangs it. The stored layers —
decorations, images, pixel chrome, tiles — are sent whole (a clear, then every item), and only
when they differ from the previous frame's. {name}`IdeilGui.frame` makes the calls; the plan is
pure, so the stub suite pins exactly what each frame sends.

:::drawn IdeilManual.Figures.Arch.framePicture
A frame from the reducer's state to the window; the calls are the constructors of
{name}`IdeilGui.Op`.
:::

```lean (name := guiPlanEx)
open Ideil.Term IdeilGui in
#eval do
  let a := (Screen.blank 10 1).putStr 0 0 "x := 1"
  let b := a.putStr 0 5 "2"
  for (op : Op) in plan (some a) b do
    if let .run c r t _ := op then
      IO.println s!"run at {c},{r}: {t.quote}"
```

```leanOutput guiPlanEx
run at 4,0: " "
run at 5,0: "2"
run at 6,0: " "
```

One cell changed, and three are drawn: a glyph's ink can overhang its cell (a `●`, a wide symbol in
a narrow cell), so in a diff the unchanged neighbours on both sides of a run are repainted too, and
the old glyph leaves no sliver behind.

# Drawing
%%%
tag := "arch-gui-render-draw"
%%%

The native side keeps the cells in a persistent offscreen canvas, the texture the plan's diff
assumes, and composes the window in `endFrame`: the canvas (whole, or tile by tile at the points
the pixel layout gives, {ref "arch-ui-chrome-layout"}[Units and the Composed Layout]), then the
stored layers in order — the decorations, the images, the pixel chrome, the cursor. The pieces, each
a small C or Objective-C file:

* *Cell glyphs* come from a CoreText atlas of the editor font with CoreText's own font cascade, so
  a character Menlo lacks (`∀`, `⟨`, CJK) is drawn from a fallback font, centred in its cell; a
  code point no loaded font has is remembered and loaded on demand at the next frame. A glyph is
  rasterised the first time it is drawn; right after the first frame the loop has the backend
  rasterise printable ASCII and the symbols Lean source uses most ({name}`IdeilGui.warmGlyphSet`,
  regular and bold, about 0.1 s once), so the first frame of a file draws from the atlas.
* *The pixel chrome* is a store of operations in window points ({file}`c/ideil_gui_px.c`), replayed
  every
  frame ({file}`c/ideil_gui_pxplay.c`). The store starts at {name}`Ideil.UI.Draw.opStore` operations
  and
  {name}`Ideil.UI.Draw.textPool` bytes of text and doubles as a frame needs, up to
  {name}`Ideil.UI.PxFrame.opMax` operations and {name}`Ideil.UI.PxFrame.poolMax` bytes; a
  composed frame always fits. Should an operation find no room it is counted, never drawn half
  ({name IdeilGui.Backend.chromeStats}`Backend.chromeStats`, the scripted GUI's probe key `store`:
  `ops N pool B dropped D cut C`),
  and {name}`Ideil.UI.PxFrame.screen` leaves out whole formulas past the store's room (counted in
  {name Ideil.Term.Screen.formulasCut}`Screen.formulasCut`), never the chrome. Rounded
  rectangles, strokes and soft shadows are drawn by a fragment shader that evaluates the rounded
  box's signed distance per device pixel, so corners are anti-aliased at any radius. A shape's box
  travels in its own four vertices (its offset from the centre as the texture coordinate; the half
  size, the radius and the thickness as the normal), so the shader needs no per-shape setting, and
  it draws every other operation of the replay exactly as raylib's default shader does: it stays
  bound through the replay, and the batch is no longer flushed between a shape and the text beside
  it (a texture change only starts a new draw in the same upload). Each flush with
  `glBufferSubData` made the driver wait for the GPU; the theme designer's live-resize frames
  composed in 9.4 ms at 1500 by 894 points and 11 ms at 2540 by 1374 with a flush per shape, and
  compose in 2.9 and 4.5 ms now. raylib's own batch has one vertex buffer; it is replaced by one
  of 16 buffers used in turn ({env}`IDEIL_GUI_BATCH`), with the normals attached (rlgl attaches
  them to its own batch only). UI text comes
  from a second CoreText atlas, drawn glyph by glyph on whole device pixels with exactly the
  advances that were measured for the layout ({ref "arch-ui-chrome-ops"}[The Chrome as
  Operations]). Icons are glyphs of the Codicons font.
* *Images* are of two kinds: files (an image tab), kept as textures in a small cache; and the masks
  of the formulas' paths, filled in Lean and held in memory under a key
  ({file}`c/ideil_gui_imgmem.c`),
  uploaded as textures on their first draw and evicted, least recently used, past 64 MB or 2048
  entries; a mask over 16 MB is refused; keys are found through a hash index, and the store's
  counts are read with {name IdeilGui.Backend.memStats}`Backend.memStats` (the probe `masks`).
  The drawn file icons ({api}`IdeilGui.FileIconStore`) are masks of this kind: the GUI loads the
  file `file-icons.bin`, which the program `ideil-art` ({file}`IdeilArt/Main.lean`, drawing with
  PILean) writes at build time, into the store and puts back an icon the store evicted; the
  mapping from a name to an icon is data in {api}`Ideil.UI.FileIcons`.
  {api}`IdeilGui.MaskStore` is that
  store as a Lean model,
  read off the C source, which the stub backend keeps its masks in. A mask is drawn tinted in
  operation order (chrome op 14, {name Ideil.Term.ChromeOp.bitmap}`ChromeOp.bitmap`) at its own
  pixel size, its top-left corner on
  the nearest device pixel.

# The Palette and the Title Bar
%%%
tag := "arch-gui-render-palette"
%%%

Colours are resolved in Lean. {name}`Ideil.UI.ThemePalette.ofTheme` takes twenty words from the
theme (the default text and background, which is also the window's clear colour, the cursor, the
decoration line, and the sixteen ANSI colours), and `present` sends them when they change; a role
the theme leaves at the terminal's default falls back to a built-in constant. The palette is
defined in the UI core so that the theme designer resolves a frame as the backend draws it
({name}`Ideil.Term.Screen.resolve`); {api}`IdeilGui.Palette` re-exports it for the shell.

The window keeps the native macOS title bar, made transparent and full-size, so that IDEiL's own
32-point title row is drawn under the traffic lights. A press on that row is decided in
{file}`c/ideil_gui_titlebar.m`, in this order: in AppKit's resize margin (where the window's frame
view
answers its own hit test: about 2 points inside the top edge and more at the corners) it is left
to AppKit, which resizes; on one of IDEiL's controls (the rectangles {name}`Ideil.UI.PxTitle.noDrag`
sends each frame) or a traffic light it is a press; elsewhere it moves the window, and a double
press zooms or minimises it as the system setting says. The window's appearance follows the
theme, so a light theme gets a light title bar. `IDEIL_TITLEBAR=native` restores the standard
title bar.

# The 2× Offscreen Frame
%%%
tag := "arch-gui-render-2x"
%%%

The golden images the GUI tests compare against were recorded on a Retina display, and text
rasterised at one pixel per point does not match text rendered at two. For scripted runs on a 1×
display, `IDEIL_GUI_SCALE=2` makes the backend behave as on a Retina display: the fonts, the glyph
atlases and the cell size are made at twice the scale, the frame is composed into a render target
of twice the window's points, a pending screenshot is read from that target, and the target is
drawn onto the window at half size; formulas, whose masks are filled at the backing scale, follow
it. The scripted launchers set it; a real launch never does.

# Keys and Characters
%%%
tag := "arch-gui-render-keys"
%%%

raylib's own input queues lose input that an editor cannot lose: its character queue holds sixteen
code points a frame and drops the rest (a paste typed by a tool, a fast typist during a slow frame),
and it keeps one state per mouse button per frame, so a press and its release within one frame —
a trackpad tap — leave no edge. The native side therefore hooks GLFW's callbacks directly and keeps
every key press and character in one ring buffer, in the order they came, so that a key and the
characters around it are never reordered. The Lean side reads the ring once a frame as words
({name}`IdeilGui.Keys.decodeEvents`): a character event carries its code point, a key event
raylib's key code, and bits for Ctrl, Shift, Alt and Cmd. Cmd sets the Ctrl bit too, so the
bindings written for Ctrl match Cmd; the Cmd bit lets the key map tell them apart where the macOS
app differs ({ref "arch-ui-keymap"}[The Key Map]).

```lean (name := guiKeysEx)
open Ideil.Term IdeilGui in
#eval do
  let words := #[Keys.charBit ||| 0x61,
    83 ||| Keys.ctrlBit ||| Keys.cmdBit,
    83 ||| Keys.ctrlBit]
  for (e : Event) in Keys.decodeEvents words do
    if let .key k m := e then
      IO.println s!"{reprStr k} ctrl={m.ctrl} cmd={m.cmd}"
```

```leanOutput guiKeysEx
Ideil.Term.Key.char 'a' ctrl=false cmd=false
Ideil.Term.Key.ctrl 's' ctrl=true cmd=true
Ideil.Term.Key.ctrl 's' ctrl=true cmd=false
```

macOS composes characters with Option, and a dead key leaves an accent pending: Option and the
grave-accent key (the terminal panel's toggle) would otherwise turn the next letter into `à`.
{name}`IdeilGui.Keys.undoDeadGrave` undoes what the dead key left behind.

# The Mouse and the Pointer
%%%
tag := "arch-gui-render-mouse"
%%%

The mouse hooks keep every edge and every scroll event in their own ring, three words an event: a
header (the kind — press, release, drag, motion, the four wheel directions —, the button, the
modifiers, a wheel step's size in hundredths) and the position in canvas pixels.
{name}`IdeilGui.Mouse.decode` turns pixels into cells, and with pixel chrome the shell keeps the
point and lets the frame's hit map say which cell it stands for
({ref "arch-ui-chrome-hit"}[The Hit Map]). Motion is delivered as a drag without a button, the
reducer's hover event, and only when the pointer moved to another cell, except when a real drag is
in the same batch.

```lean (name := guiMouseEx)
open Ideil.Term IdeilGui in
#eval do
  -- a wheel step up, 1.5 steps, Shift held
  let wheel : UInt32 :=
    (3 : UInt32) ||| ((150 : UInt32) <<< 8) ||| 32
  let words := #[0, 105, 47, wheel, 0, 0]
  for (m : Mouse) in Mouse.decode 10 20 words do
    IO.println s!"{reprStr m.kind} at {m.col},{m.row} \
      shift={m.mods.shift} amount={m.amount}"
```

```leanOutput guiMouseEx
Ideil.Term.MouseKind.press at 10,2 shift=false amount=0
Ideil.Term.MouseKind.wheelUp at 0,0 shift=true amount=150
```

The pointer's shape — an arrow, a text beam over text, a hand over a button or a link, a resize
cursor over a border — is computed from the state and the cell under the pointer
({name}`IdeilGui.shapeAt`) and sent when it changes. Double clicks are counted by the shared
loop ({ref "arch-ui-shell-loop"}[The Loop]), so they behave as in the terminal.

# Testing
%%%
tag := "arch-gui-render-tests"
%%%

The plan, the key and mouse decoders and the palette are pure and pinned by the stub suite, the
decoders word for word; the stub backend's log shows every call a frame makes. The drawing itself
is checked by the golden images and pixel probes of the GUI scripts
({ref "arch-gui-testing"}[Testing the GUI]), and the in-process input injection exercises the
native hooks with real AppKit events.

# Modules
%%%
tag := "arch-gui-render-modules"
%%%

: {api}`IdeilGui.Render`

  A screen, or its change from the last one, as backend calls.

: {api}`IdeilGui.Palette`

  The backend's colours from the theme (re-exported from {api}`Ideil.UI.ThemePalette`).

: {api}`IdeilGui.Keys`, {api}`IdeilGui.Mouse`

  The native key, character and mouse words decoded into the reducer's events.
