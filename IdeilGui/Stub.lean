/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Backend
import Ideil.Core.Hex

/-!
# Recording backend

Every call is appended to a log as a line of text, e.g. `run 6 0 "def" fg=std 4`.
`keys` feeds `pollEvents`; `events` adds events to `pollInput` (after the keys);
`mouseRef` feeds `pollMouse`; `clipRef` is the clipboard; `sizeRef` is what `size`
reports; setting `lostRef` makes the next `beginFrame` report a reset canvas;
`closeRef` is the close button (edge-triggered, like raylib: reading clears it).
Clipboard writes log `clip set "…"`, titles log `title …`. WP2-P8: `fontRef` is the font
size in points (`setFontSize px` logs `font px` and recomputes `size` from the window's pixel
size `pixRef` and the new cell, 0.6 × 1.25 em × `dpiRef`%), `pointerRef` the cell under the
mouse, pointer shapes log `cursor-shape ibeam`. WP3-U1: decorations log `deco clear` and `decoStr`. WP3-U3: `menuRef` feeds `pollMenu`, `buildMenu`
logs `menu build N`. Round 4 C3: images log `image clear` and `image <path> <x> <y> <w> <h> s<scale>`.
-/

namespace IdeilGui.Stub

open Ideil.Term

structure Rec where
  log : IO.Ref (Array String)
  keys : IO.Ref (Array Key)
  sizeRef : IO.Ref (Nat × Nat)
  lostRef : IO.Ref Bool
  closeRef : IO.Ref Bool
  events : IO.Ref (Array Event)
  mouseRef : IO.Ref (Array Mouse)
  clipRef : IO.Ref (Option String)
  fontRef : IO.Ref Nat
  dpiRef : IO.Ref Nat
  pixRef : IO.Ref (Nat × Nat)
  pointerRef : IO.Ref (Option (Nat × Nat))
  /-- WP3-U3: menu ids `pollMenu` returns (as if chosen in the menu bar); `buildMenu` logs
  `menu build N` (N entries). -/
  menuRef : IO.Ref (Array Nat)
  /-- WP4-W1: what the Open Folder / Open File panel answers (`none`: cancelled); `pickPath`
  logs `pick folder <dir>` / `pick file <dir>`. The stub has no dialogs unless a test sets
  `hasDialogs := pure true` on the backend. -/
  pickRef : IO.Ref (Option String)
  /-- F-1 (QA7-101): the paths `pollOpen` returns (as if sent with `open -a`). -/
  openRef : IO.Ref (Array String)
  /-- Round 5 B8: the web tabs' event lines `webViewPoll` returns (`kind\tid\targ`); the
  `webView*` calls log `webview show <id> <url> <x> <y> <w> <h>`, `webview hide <id>`, … -/
  wvRef : IO.Ref (Array String)
  /-- Round 5 V1: the pointer in window points (`pointerPt`) and the status band (`setStatusBand`
  logs `ui band <pt>`). The chrome calls log `ui clear`, `ui text <x> <y> <size> <weight> <color> "…"`,
  `ui rect <x> <y> <w> <h> <color>`, `ui round …  r<radius>`, `ui stroke … r<radius> t<thick>`,
  `ui line <x0> <y0> <x1> <y1> t<thick> <color>`, `ui icon <hex code point> <x> <y> <size> <color>`,
  `ui clip <x> <y> <w> <h>`, `ui unclip` (colours as 8 hex digits). -/
  ptRef : IO.Ref (Option (Nat × Nat))
  bandRef : IO.Ref Nat
  /-- Round 5 V2: every palette `setPalette` was given (not logged, so the draw logs stay as they
  were; `IdeilGui.Palette` layout). -/
  palRef : IO.Ref (Array (Array UInt32))
  /-- Round 6 M2: the math renderer is there (`mathAvailable`; off unless a test sets it) and the
  formulas queued since the last `mathPoll` (key, TeX, display). `mathRender` logs
  `math render <key> <display> <size>`; `mathPoll` answers each queued key deterministically
  (`stubMath`); `mem` images log `image mem <key> <x> <y> <w> <h> p<place>`. -/
  mathOn : IO.Ref Bool
  mathQ : IO.Ref (Array (String × String × Bool))

def colorStr : Color → String
  | .default => "default"
  | .std n => s!"std {n}"
  | .bright n => s!"bright {n}"
  | .idx n => s!"idx {n}"
  | .rgb r g b => s!"rgb {r} {g} {b}"

def styleStr (s : Style) : String :=
  let parts := (if s.fg != .default then [s!"fg={colorStr s.fg}"] else []) ++
    (if s.bg != .default then [s!"bg={colorStr s.bg}"] else []) ++
    (if s.bold then ["bold"] else []) ++ (if s.italic then ["italic"] else []) ++
    (if s.underline then ["underline"] else []) ++
    (if s.reverse then ["reverse"] else [])
  " ".intercalate parts

def edgeStr : Edge → String
  | .top => "top" | .bottom => "bottom" | .left => "left" | .right => "right"

/-- WP3-U1: `deco hline <row> <col> <len> <edge> <color>` (`thick` appended when set),
`deco vline <col> <row> <len> …`, `deco box <x> <y> <w> <h> <color> r<radius> <all|top>`,
`deco fill <x> <y> <w> <h> <color> r<radius>`. -/
def decoStr : Deco → String
  | .hline r c n e col t =>
      s!"deco hline {r} {c} {n} {edgeStr e} {colorStr col}" ++ (if t then " thick" else "")
  | .vline c r n e col t =>
      s!"deco vline {c} {r} {n} {edgeStr e} {colorStr col}" ++ (if t then " thick" else "")
  | .box x y w h col rad cs =>
    s!"deco box {x} {y} {w} {h} {colorStr col} \
      r{rad} " ++ (match cs with | .all => "all" | .top => "top")
  | .boxFill x y w h col rad => s!"deco fill {x} {y} {w} {h} {colorStr col} r{rad}"

def new (cols rows : Nat) : IO Rec := do
  return { log := ← IO.mkRef #[], keys := ← IO.mkRef #[], sizeRef := ← IO.mkRef (cols, rows),
           lostRef := ← IO.mkRef false, closeRef := ← IO.mkRef false, events := ← IO.mkRef #[],
           mouseRef := ← IO.mkRef #[], clipRef := ← IO.mkRef none, fontRef := ←
             IO.mkRef editorFontPt,
           dpiRef := ← IO.mkRef 100, pixRef := ← IO.mkRef (cols * 8, rows * 15),  -- V1: 12 pt cells
           pointerRef := ← IO.mkRef none, menuRef := ← IO.mkRef #[], pickRef := ← IO.mkRef none,
           openRef := ← IO.mkRef #[], wvRef := ← IO.mkRef #[], ptRef := ← IO.mkRef none, bandRef :=
             ← IO.mkRef 0,
           palRef := ← IO.mkRef #[], mathOn := ← IO.mkRef false, mathQ := ← IO.mkRef #[] }

/-- Round 5 V1: `0xRRGGBBAA` as 8 hex digits. -/
def hex8 (c : UInt32) : String :=
  Ideil.Core.Hex.hexLower c.toNat 8

/-- The stub's font metrics (× 100 pixels) at `px` points and `dpi`%: 0.6 em wide, 1.25 em high. -/
def metricsAt (px dpi : Nat) : Nat × Nat := (px * 60 * dpi / 100, px * 125 * dpi / 100)

/-- Round 6 M2: the stub renderer's answer for a formula: an error (`KaTeX parse error: …`) when its
braces do not balance, else 5 points per character + 4 wide, 14 high inline / 36 as a display block. -/
def stubMath (key tex : String) (display : Bool) : Ideil.UI.MathResult :=
  let bal :=
    tex.toList.foldl (fun (d : Int) c => if d < 0 then d else if c == '{' then d + 1 else if c ==
    '}' then d - 1 else d) 0
  if bal != 0 then
    { key, ok := false, err := "KaTeX parse error: Expected '}', got 'EOF' at end of input" }
  else { key, ok := true, w := 5 * tex.length + 4, h := if display then 36 else 14 }

def backend (r : Rec) : Backend where
  init cols rows cw ch title := r.log.modify (·.push s!"init {cols} {rows} {cw} {ch} {title}")
  beginFrame := do
    let lost ← r.lostRef.modifyGet fun l => (l, false)
    r.log.modify (·.push (if lost then "begin lost" else "begin"))
    return lost
  drawRun c row t st :=
    let s := styleStr st
    r.log.modify (·.push (s!"run {c} {row} {repr t}" ++ (if s.isEmpty then "" else " " ++ s)))
  drawCursor c row := r.log.modify (·.push s!"cursor {c} {row}")
  endFrame := r.log.modify (·.push "end")
  pollEvents := r.keys.modifyGet fun ks => (ks, #[])
  shouldClose := r.closeRef.modifyGet fun c => (c, false)
  size := r.sizeRef.get
  shutdown := r.log.modify (·.push "shutdown")
  pollInput := do
    let ks ← r.keys.modifyGet fun ks => (ks, #[])
    let es ← r.events.modifyGet fun es => (es, #[])
    return ks.map (Event.key · {}) ++ es
  pollMouse := r.mouseRef.modifyGet fun ms => (ms, #[])
  getClipboard := r.clipRef.get
  setClipboard t := do
    r.clipRef.set (some t)
    r.log.modify (·.push s!"clip set {repr t}")
  setTitle t := r.log.modify (·.push s!"title {t}")
  setCursorShape c := r.log.modify (·.push s!"cursor-shape {c.name}")
  pointer := r.pointerRef.get
  fontMetrics := return metricsAt (← r.fontRef.get) (← r.dpiRef.get)
  setFontSize px := do
    r.fontRef.set px
    r.log.modify (·.push s!"font {px}")
    let m := metricsAt px (← r.dpiRef.get)
    let (cw, ch) := cellOf m
    let (w, h) ← r.pixRef.get
    r.sizeRef.set (w / cw, h / ch)
    r.lostRef.set true
    return m
  dpiScale := r.dpiRef.get
  decoClear := r.log.modify (·.push "deco clear")
  drawDeco d := r.log.modify (·.push (decoStr d))
  buildMenu items := r.log.modify (·.push s!"menu build {items.size}")
  pollMenu := r.menuRef.modifyGet fun ms => (ms, #[])
  pickPath folder dir := do
    r.log.modify (·.push s!"pick {if folder then "folder" else "file"} {dir}")
    r.pickRef.get
  pollOpen := r.openRef.modifyGet fun ps => (ps, #[])
  imageClear := r.log.modify (·.push "image clear")
  drawImage d := r.log.modify (·.push <| match d.src with
    | .file p => s!"image {p} {d.x} {d.y} {d.w} {d.h} s{d.scalePct}"
    | .mem k => s!"image mem {k} {d.x} {d.y} {d.w} {d.h} p{d.place}")  -- round 6 M2
  -- round 6 M2: the math renderer
  mathAvailable := r.mathOn.get
  mathRender k t d size _ := do
    r.log.modify (·.push s!"math render {k} {d} {size}")
    r.mathQ.modify (·.push (k, t, d))
  mathPoll := do
    let q ← r.mathQ.modifyGet fun q => (q, #[])
    return q.map fun (k, t, d) => stubMath k t d
  -- round 5 B8: web tabs (`wvRef` feeds `webViewPoll`)
  webViewShow i url x y w h := r.log.modify (·.push s!"webview show {i} {url} {x} {y} {w} {h}")
  webViewHide i := r.log.modify (·.push s!"webview hide {i}")
  webViewHoles i hs m := r.log.modify (·.push s!"webview holes {i} {hs} {m}")  -- round 5 V4
  webViewClose i := r.log.modify (·.push s!"webview close {i}")
  webViewLoad i url := r.log.modify (·.push s!"webview load {i} {url}")
  webViewGo i v := r.log.modify (·.push s!"webview go {i} {v}")
  webViewDetach i t _ := r.log.modify (·.push s!"webview detach {i} {t}")
  webViewDock i := r.log.modify (·.push s!"webview dock {i}")
  webViewSnapshot i p := do r.log.modify (·.push s!"webview snapshot {i} {p}"); return false
  webViewPoll := r.wvRef.modifyGet fun l => (l, #[])
  webViewEval i tag _ := r.log.modify (·.push s!"webview eval {i} {tag}")  -- round 5 B9
  -- round 5 V1: pixel chrome (`pixelChrome` stays false: a test turns it on)
  chromeClear := r.log.modify (·.push "ui clear")
  drawUiText x y t size col wt :=
    r.log.modify (·.push s!"ui text {x} {y} {size} {wt} {hex8 col} {repr t}")
  drawRectPx x y w h col := r.log.modify (·.push s!"ui rect {x} {y} {w} {h} {hex8 col}")
  drawRoundRectPx x y w h rad col :=
    r.log.modify (·.push s!"ui round {x} {y} {w} {h} {hex8 col} r{rad}")
  strokeRectPx x y w h rad t col :=
    r.log.modify (·.push s!"ui stroke {x} {y} {w} {h} {hex8 col} r{rad} t{t}")
  shadowPx x y w h rad bl col :=
    r.log.modify (·.push s!"ui shadow {x} {y} {w} {h} {hex8 col} r{rad} b{bl}")  -- round 5 V4
  drawLinePx x0 y0 x1 y1 t col :=
    r.log.modify (·.push s!"ui line {x0} {y0} {x1} {y1} t{t} {hex8 col}")
  drawIcon cp x y size col :=
    r.log.modify (·.push s!"ui icon {String.ofList (Nat.toDigits 16 cp)} {x} {y} {size} {hex8 col}")
  clipPx x y w h := r.log.modify (·.push s!"ui clip {x} {y} {w} {h}")
  unclipPx := r.log.modify (·.push "ui unclip")
  drawImagePx p x y w h := r.log.modify (·.push s!"ui image {x} {y} {w} {h} {p}")  -- round 6 A1b
  windowPt := do
    let (w, h) ← r.pixRef.get
    let d := max (← r.dpiRef.get) 1
    return (w * 100 / d, h * 100 / d)
  setStatusBand pt := do r.bandRef.set pt; r.log.modify (·.push s!"ui band {pt}")
  pointerPt := r.ptRef.get
  setPalette p := r.palRef.modify (·.push p)  -- round 5 V2
  -- round 5 V3: the composed window
  chromeTilesMark := r.log.modify (·.push "ui tiles-here")
  setTiles ts := r.log.modify (·.push s!"tiles {ts.size / 6}")
  drawCursorPt x y := r.log.modify (·.push s!"cursor-pt {x} {y}")
  -- round 6 A4: a live frame ends with `live frame <w> <h>` (the window in points), not `end`
  drawOnly := do
    let (w, h) ← r.pixRef.get
    let d := max (← r.dpiRef.get) 1
    r.log.modify (·.push s!"live frame {w * 100 / d} {h * 100 / d}")

/-- Return the log and clear it. -/
def take (r : Rec) : IO (Array String) := r.log.modifyGet fun l => (l, #[])

end IdeilGui.Stub
