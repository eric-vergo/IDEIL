/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import IdeilGui.Stub
import IdeilGui.Loop
import IdeilGui.Render
import IdeilGui.Script
import LeanTests.Support.Check
import LeanTests.Support.Events
import LeanTests.Support.Flow
import LeanTests.UserFileOpen
import Ideil.UI.Panel

/-!
# Image viewer tests

Checks for the image viewer, run from `LeanTests/Gui.lean`'s `main`: header probes on the fixtures
`tests/fixtures/img/*` (`scripts/gen-img-fixtures.py`), the image tab (open, keys, mouse, zoom
steps, Esc), the terminal box, `View.images`, the stub's `image …` lines (resent only on change),
the pointer over the toolbar, and the cells `tests/gui/image_mouse.txt` clicks.

## References

* `docs/design/images-and-figures.md`
-/

namespace ImageViewer

open Ideil.Core Ideil.Term Ideil.UI IdeilGui
open LeanTests.Support (Check)
open LeanTests.Support (Flow.mouseOnly Flow.presses Flow.hasStep Flow.expects)

private def rows (scr : Screen) : List String := (List.range scr.rows).map scr.rowText
private def has (scr : Screen) (needle : String) : Bool := (rows scr).any fun r =>
  (r.splitOn needle).length > 1

private def img : System.FilePath := "tests/fixtures/img"

/-- The state `IdeilGui.run` builds for `gui-drive.sh` (100 × 32 cells, command bar on, chrome
off, the file tree shown). -/
def guiState (st : State) (cols rows : Nat) : State :=
  let st :=
    { st with cols, rows, isGui := true, theme := Theme.gui,
              prefs := { st.prefs with sidebar := true } }
  ((st.withBar none).withChrome (some "off")).ensureVisible

/-- `tests/gui/image_mouse.txt`'s cells (window 100 × 32, tabs ok.lean and a.png, a.png active):
the tree row of a.png, the toolbar's `[Fit]`, `[1:1]`, `[+]`, a cell of the image. -/
def scriptTree : Nat × Nat := (5, 2)
private def scriptFit : Nat × Nat := (35, 2)
private def scriptActual : Nat × Nat := (41, 2)
private def scriptPlus : Nat × Nat := (47, 2)
private def scriptImage : Nat × Nat := (60, 15)

/-- The image viewer checks. -/
def run (check : Check) : IO Unit := do
  -- 1. probes: every fixture is 2 × 3
  for (f, fmt) in [("a.png", "PNG"), ("a.gif", "GIF"), ("a.bmp", "BMP"), ("a.jpg", "JPEG"),
    ("b.jpg", "JPEG")] do
    let b ← IO.FS.readBinFile (img / f)
    check s!"image viewer: probe reads size and format of {f}"
        (Image.probe? b == some (2, 3, fmt)) s!"{Image.probe? b}"
  let png ← IO.FS.readBinFile (img / "a.png")
  let bjpg ← IO.FS.readBinFile (img / "b.jpg")
  check "probe: b.jpg has a 4 KB APP1 before the SOF" (bjpg.size > 4096) s!"{bjpg.size}"
  check "probe: truncated PNG → none" (Image.probe? (png.extract 0 20) == none) ""
  check "probe: truncated JPEG → none" (Image.probe? (bjpg.extract 0 2000) == none) ""
  check "probe: garbage → none" (Image.probe? "hello, world, not an image".toUTF8 == none &&
    Image.probe? .empty == none && Image.probe? (ByteArray.mk #[0xFF, 0xD8, 0xFF]) == none) ""
  check "probe: GIF header too short → none" (Image.probe? "GIF89a".toUTF8 == none) ""
  -- 2. text and steps
  check "sizeText 640×480 PNG 12 KB"
    (({ w := 640, h := 480, format := "PNG", bytes := 12288 } : ImageInfo).sizeText ==
      "640×480 PNG 12 KB") ""
  check "sizeText bytes and MB" (Image.bytesText 75 == "75 B" && Image.bytesText 1572864 ==
    "1.5 MB") ""
  check "image viewer: zoom in steps through the zoom levels"
      (Image.zoomIn 0 == 100 && Image.zoomIn 100 == 150 && Image.zoomIn
    300 == 400 &&
    Image.zoomIn 400 == 400 && Image.zoomOut 0 == 75 && Image.zoomOut 150 == 100 && Image.zoomOut
      50 == 25 &&
    Image.zoomOut 25 == 25 && Image.steps == [25, 50, 75, 100, 150, 200, 300, 400]) ""
  check "image viewer: isImagePath accepts raster image extensions"
      (Image.isImagePath "x/A.PNG" && Image.isImagePath "b.jpeg" &&
    Image.isImagePath "c.bmp" && !Image.isImagePath "d.svg" && !Image.isImagePath "e.lean") ""
  check "tree shows images, hides .icns" (!FileTree.hiddenFile "a.png" && !FileTree.hiddenFile
    "b.JPG" &&
    !FileTree.hiddenFile "c.gif" && FileTree.hiddenFile "IDEiL.icns") ""
  -- 3. the tab
  -- the hash of the bytes the probe read: the GUI's picture is keyed by it
  let sha := String.ofList (List.replicate 64 'a')
  let info : ImageInfo := { w := 2, h := 3, format := "PNG", sha }
  let s0 : State := { cols := 80, rows := 24 }
  let (s, cs) := s0.openImageDoc (img / "a.png") (some info) 80
  check "open: a read-only image tab, active"
    (s.docs.size == 2 && s.active == 1 && s.cur.readOnly &&
    s.cur.kind == .image { info with bytes := 80 } && s.cur.gitHunks == some #[] && cs.contains
      .docSwitched) ""
  check "open: tab title and message" (s.cur.tabName == "a.png" && s.message ==
    "a.png 2×3 PNG 80 B") s!"{s.cur.tabName} {s.message}"
  let (s1, _) := s.openImageDoc (img / "a.png") (some info) 80
  check "open: the same image again focuses its tab" (s1.docs.size == 2 && s1.active == 1) ""
  let (sBad, _) := s0.openImageDoc (img / "x.png") none 10
  check "open: an unreadable header opens nothing"
    (sBad.docs.size == 1 && sBad.message == "Not opened: x.png is not a readable image")
      sBad.message
  -- the terminal: a centred box, the toolbar, the status line; no cursor
  let scr := render s 80 24
  check "TUI: [image 2×3 PNG] box" (has scr "[image 2×3 PNG]" && has scr "┌") s!"{rows scr}"
  check "TUI: toolbar and indicator" (has scr "[Fit] [1:1] [+] [−]  fit") s!"{rows scr}"
  check "TUI: status line a.png 2×3 PNG 80 B" (has scr "a.png 2×3 PNG 80 B") ""
  check "TUI: no images, no cursor" (scr.images.isEmpty && scr.cursor.isNone) ""
  -- keys
  let k (s : State) (c : Char) : State := (updateKey s (.char c)).1
  let sz (s : State) : Nat := s.cur.img.scalePct
  check "keys: + = - 1 f" (sz (k s '+') == 100 && sz (k (k s '+') '=') == 150 &&
    sz (k (k (k s '+') '=') '-') == 100 && sz (k s '1') == 100 && sz (k (k s '1') 'f') == 0 &&
      sz (k s '-') == 75) ""
  check "keys: typing does not edit" ((k s 'x').cur.buf.lines == #[""]) ""
  let sEsc := (updateKey s .esc).1
  check "keys: Esc closes the image tab" (sEsc.docs.size == 1 && !sEsc.cur.kind.isImage) ""
  check "commands: Image: Actual Size / Fit to Window"
    (sz (Command.run .imageActual s).1 == 100 && sz (Command.run .imageFit (k s '1')).1 == 0 &&
     sz (Command.run .zoomIn s).1 == 100 && sz (Command.run .zoomReset (k s '1')).1 == 0 &&
     (Command.run .imageFit s0).1.message == "Not an image tab") ""
  check "image viewer: the fit and actual size commands have their titles"
      (Command.imageFit.title == "Image: Fit to Window" &&
    Command.imageActual.title == "Image: Actual Size" && Command.all.contains .imageFit) ""
  -- mouse: toolbar and wheel
  let l := layout s
  let press (s : State) (c r : Nat) : State :=
    (update s (.mouse { kind := .press, button := .left, col := c, row := r })).1
  check "mouse: [1:1] then [+] then [Fit]"
    (sz (press s (l.text.x + 7) l.text.y) == 100 &&
      sz (press (press s (l.text.x + 7) l.text.y) (l.text.x + 13) l.text.y) == 150 &&
     sz (press (press s (l.text.x + 13) l.text.y) (l.text.x + 1) l.text.y) == 0 &&
       sz (press s (l.text.x + 17) l.text.y) == 75) ""
  let wheel (s : State) (kd : MouseKind) : State :=
    (update s (.mouse { kind := kd, col := l.text.x + 5, row := l.text.y + 5 })).1
  check "mouse: wheel over the image zooms one step"
    (sz (wheel s .wheelUp) == 100 && sz (wheel (wheel s .wheelUp) .wheelDown) == 75) ""
  -- 4. the GUI rect
  let g := { s with isGui := true, theme := Theme.gui }
  let gl := layout g
  let ims := (render g 80 24).images
  check "View.images: the text area minus the toolbar and status rows"
    (ims ==
      #[{ path := (img / "a.png").toString, key := sha ++ ".png", x := gl.text.x,
          y := gl.text.y + 1, w := gl.text.w, h := gl.text.h - 2 }])
    s!"{repr ims} {repr gl.text}"
  check "View.images: none under an overlay"
    ((render (g.openQuickPick .commands) 80 24).images.isEmpty) ""
  -- 5. stub: initialState with the PNG, GUI
  let st0 ← initialState #[img / "a.png"] "" 100 30
  check "initialState: an image tab waits for its probe, nothing read at the start"
    ((checkingImages st0).size == 1) s!"{(checkingImages st0).map (·.2)}"
  -- the loop's first ticks start the probe and take its answer
  let st0 := (← LeanTests.UserFileOpen.settle { st := st0 }).st
  let st := { st0 with isGui := true, theme := Theme.gui }.ensureVisible
  check "initialState: an image tab"
    (st.cur.kind.isImage && st.message == "a.png 2×3 PNG 80 B") st.message
  let r ← Stub.new 100 30
  let b := Stub.backend r
  let some sh ← step b {} { st } | check "image step" false ""; return
  let log ← Stub.take r
  let sl := layout sh.st
  let want := s!"image {img / "a.png"} {sl.text.x} {sl.text.y + 1} {sl.text.w} {sl.text.h - 2} s0"
  check "image viewer: the stub host receives the image line"
      (log.contains want && log.contains "image clear")
    s!"{want} {log.filter (·.startsWith "image")}"
  let some sh ← step b {} sh | check "image step 2" false ""; return
  let log2 ← Stub.take r
  check "stub: an unchanged frame sends no image" (!log2.any (·.startsWith "image"))
    s!"{log2.filter (·.startsWith "image")}"
  r.events.set #[.app (.command .zoomIn)]
  let some sh ← step b {} sh | check "image step 3" false ""; return
  let log3 ← Stub.take r
  check "stub: zoomIn → s100, no font zoom"
    (log3.any (fun x => x.startsWith "image " && x.endsWith " s100") &&
    !log3.any (·.startsWith "font "))
      s!"{log3.filter (fun x => x.startsWith "image" || x.startsWith "font")}"
  r.pointerRef.set (some (sl.text.x + 1, sl.text.y))
  let some sh ← step b {} sh | check "image step 4" false ""; return
  let log4 ← Stub.take r
  check "stub: pointing hand over [Fit]" (log4.contains "cursor-shape pointing-hand")
    s!"{log4.filter (·.startsWith "cursor-shape")}"
  r.pointerRef.set (some (sl.text.x + 5, sl.text.y + 5))
  let some sh ← step b {} sh | check "image step 5" false ""; return
  let log5 ← Stub.take r
  check "stub: default pointer over the image" (log5.contains "cursor-shape default")
    s!"{log5.filter (·.startsWith "cursor-shape")}"
  -- Esc: the image goes (a lone clear)
  r.keys.set #[.esc]
  let some _ ← step b {} sh | check "image step 6" false ""; return
  let log6 ← Stub.take r
  check "stub: closing the tab clears the image"
    (log6.contains "image clear" && !log6.any (·.startsWith "image tests"))
    s!"{log6.filter (·.startsWith "image")}"
  -- 6. tests/gui/image_mouse.txt's cells (100 × 32: tabs ok.lean, a.png; a.png active)
  let ok ← IO.FS.readFile "tests/fixtures/ok.lean"
  let gs := guiState { docs := #[{ buf := Buffer.ofString ok, doc := { path := "ok.lean" } },
    State.imageDoc "a.png" { info with bytes := 80 }], active := 1 } 100 32
  let ql := layout gs
  check "script cells: [Fit] [1:1] [+] and the image"
    (RunImage.buttonAt ql scriptFit.1 scriptFit.2 == some .fit && RunImage.buttonAt ql
      scriptActual.1 scriptActual.2 == some .actual &&
     RunImage.buttonAt ql scriptPlus.1 scriptPlus.2 == some .zoomIn &&
     (RunImage.imageRect ql).contains scriptImage.1 scriptImage.2)
       s!"{repr ql.text} {repr ql.sidebar}"
  check "script cells: the tree row is in the sidebar"
    (ql.sidebar.contains scriptTree.1 scriptTree.2) s!"{repr ql.sidebar}"
  let script ← IO.FS.readFile "tests/gui/image_mouse.txt"
  let steps := (Script.parse script).toOption.getD #[]
  check "script: the image viewer flow parses into mouse-only steps"
      (steps.size > 5 && Flow.mouseOnly script) ""
  check "script: presses the named targets, each checked by an expect"
    (Flow.presses script ["tree:a.png", "image.actual", "image.zoomIn", "image.fit"] &&
      Flow.hasStep script "mouse wheel @tile:editor -1" && Flow.expects script ≥ 6) ""

end ImageViewer
