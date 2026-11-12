import Lake
open Lake DSL

package ideil where
  -- Lean-only IDE written in Lean. See docs/research for the layer map.
  leanOptions := #[⟨`autoImplicit, false⟩]

/-- Lean-written kernel (WP-07 kernel route). A path dependency on the clone that
`scripts/bootstrap.sh` makes and patches with `vendor/patches/lean4lean.patch`. -/
require lean4lean from "vendor/lean4lean"

/-! ## C and Objective-C objects

Small C shims. Each file stays under 100 lines; see docs/PURITY.md. Every object is built by
`cObj` with the system C compiler (the bundled `leanc` has no libc headers on Linux) and
`-O2 -fPIC -Werror` first (F-3, QA8-320: a warning fails the build; `scripts/purity-check.sh`
checks it), then the flags of its group. A new C file is one row in a `c_objects` table below
(and, for the GUI, one entry in `ideil-gui`'s `moreLinkObjs` or in `ideil_gui_r6_a`). -/

/-- WP-14: `RAYLIB_PREFIX` overrides Homebrew's location. -/
def raylibPrefix : IO String := do
  if let some p ← IO.getEnv "RAYLIB_PREFIX" then return p
  return "/opt/homebrew/opt/raylib"

/-- The headers under `c/` that `file` includes with `#include "…"`, transitively (round 6 B4: Lake
does not track them itself, so a header-only change used to leave stale objects). -/
partial def localHeaders (file : System.FilePath) : IO (Array System.FilePath) :=
  go #[file] #[]
where
  go (todo seen : Array System.FilePath) : IO (Array System.FilePath) := do
    let some f := todo.back? | return seen
    let mut todo := todo.pop
    let mut seen := seen
    for l in (← IO.FS.readFile f).splitOn "\n" do
      if l.startsWith "#include \"" then
        let name := ((l.drop 10).takeWhile (· != '"')).toString
        let h := (file.parent.getD ".") / name
        if !seen.contains h && (← h.pathExists) then
          seen := seen.push h
          todo := todo.push h
    go todo seen

/-- `c/<src>` compiled to `<buildDir>/c/<src stem>.o`; rebuilt when `src` or a local header it
includes changes. -/
def cObj (pkg : Package) (src : String) (flags : Array String) : FetchM (Job System.FilePath) := do
  let oFile := pkg.buildDir / "c" / (System.FilePath.mk src).withExtension "o"
  let srcFile := pkg.dir / "c" / src
  let srcJob ← inputTextFile srcFile
  let headers : JobM BuildTrace := do
    (← localHeaders srcFile).foldlM (fun t h => return t.mix (← computeTrace (TextFilePath.mk h))) BuildTrace.nil
  buildO oFile srcJob #[] (#["-O2", "-fPIC", "-Werror"] ++ flags) "cc" headers

/-! The flag groups (what follows `-O2 -fPIC -Werror`). No `-x objective-c` for `.m` files:
`buildO` puts flags after the input, where clang ignores it; the suffix suffices. -/
namespace CFlags
def leanInc : FetchM (Array String) := return #["-I", (← getLeanIncludeDir).toString]
def raylib : FetchM (Array String) := return #["-I", (← raylibPrefix) ++ "/include"]
def leanRaylib : FetchM (Array String) := return (← leanInc) ++ (← raylib)
/-- macOS 26 deprecates posix_spawn_file_actions_addchdir_np; it is the portable spelling. -/
def leanDepr : FetchM (Array String) := return #["-Wno-deprecated-declarations"] ++ (← leanInc)
def objc : FetchM (Array String) := return #["-fobjc-arc"]
def objcLean : FetchM (Array String) := return (← objc) ++ (← leanInc)
def objcDepr : FetchM (Array String) := return (← objc) ++ #["-Wno-deprecated-declarations"]
def objcDeprLean : FetchM (Array String) := return (← objcDepr) ++ (← leanInc)
end CFlags

/-- One row of a `c_objects` table: the target's name and its source file under `c/`. -/
syntax cObjRow := "| " ident str

open Lean in
/-- `c_objects <flag group>` and rows `| <target> "<file>"`: one Lake `target` per row, the object
`cObj pkg "<file>" (← CFlags.<flag group>)`. -/
macro "c_objects " group:ident rows:cObjRow* : command => do
  let flags := mkIdentFrom group (`CFlags ++ group.getId)
  let cmds ← rows.mapM fun
    | `(cObjRow| | $name:ident $src:str) =>
      `(target $name:ident pkg : System.FilePath := do cObj pkg $src (← $flags:ident))
    | _ => Macro.throwUnsupported
  return ⟨mkNullNode cmds⟩

c_objects leanInc
  | ideil_term_o "ideil_term.c"  -- termios / raw mode, signals
  | ideil_pty_o "ideil_pty.c"  -- pseudo-terminal spawn/resize and poll(2) under `Ideil.Rt.Pty` (WP3-T1)
  | ideil_net_o "ideil_net.c"  -- round 5 B8: loopback TCP listen/accept (`Ideil.Rt.Net`)

c_objects leanDepr
  | ideil_sys_o "ideil_sys.c"  -- POSIX file/process/clock wrappers under `Ideil.Rt.IO` (WP-09)

extern_lib libideil_c pkg := do
  let name := nameToStaticLib "ideil_c"
  let o ← ideil_term_o.fetch
  let o2 ← ideil_sys_o.fetch
  let o3 ← ideil_pty_o.fetch
  let o4 ← ideil_net_o.fetch  -- round 5 B8
  buildStaticLib (pkg.staticLibDir / name) #[o, o2, o3, o4]

@[default_target]
lean_lib Ideil where
  roots := #[`Ideil]

@[default_target]
lean_exe ideil where
  root := `Main
  supportInterpreter := true

/-- Also the supervised engine's worker (`--serve`, WP3-E4a): the CLI and the editor spawn it. -/
@[default_target]
lean_exe «ideil-engine» where
  root := `EngineMain
  supportInterpreter := true

lean_exe «ideil-test» where
  root := `LeanTests.Unit

/-- Embedded-engine helpers that need `Lean.*` (WP3-E1a: `classify`, `declsOfStx`, `tagOf`). -/
lean_exe «ideil-engine-test» where
  root := `LeanTests.Engine
  supportInterpreter := true

/-- lean4lean replay path on hand-built declarations (WP-07); see tests/kernel/run.sh. -/
lean_exe «ideil-kernel-test» where
  root := `LeanTests.Kernel
  supportInterpreter := true

/-- `Ideil.Rt.IO` checks (WP-09). -/
lean_exe «ideil-rt-test» where
  root := `LeanTests.Rt

/-- Lean IR interpreter differential test against `Environment.evalConst` (WP-11). -/
lean_exe «ideil-interp-test» where
  root := `LeanTests.Interp
  supportInterpreter := true

/-! WP-14 (Step 4 GUI slice): `Screen` cells through a backend interface. `IdeilGui` (Lean
only) and the stub test are portable; `ideil-gui` links raylib and is not a default target.
`c/ideil_gui.c` is wrapped in `#ifdef __APPLE__`, so the object is empty elsewhere. -/
lean_lib IdeilGui where
  roots := #[`IdeilGui]
  globs := #[.andSubmodules `IdeilGui]

-- The GUI's C objects with raylib's headers.
c_objects leanRaylib
  | ideil_gui_o "ideil_gui.c"  -- WP-14: draw cells, main entry points
  | ideil_gui_input_o "ideil_gui_input.c"  -- mouse, clipboard, window title and DPI scale (WP2-A)
  | ideil_gui_font_o "ideil_gui_font.c"  -- fonts with fallbacks, metrics, zoom (WP2-P8)
  | ideil_gui_win_o "ideil_gui_win.c"  -- cell size, grid size, canvas PNG; owns `c/ideil_gui.h`'s globals (WP2-P8)
  | ideil_gui_keys_o "ideil_gui_keys.c"  -- GLFW char/key hooks (F-A: QA6-A04 16-char queue, QA6-A08 F12 capture)
  | ideil_gui_mbtn_o "ideil_gui_mbtn.c"  -- GLFW mouse button / scroll hooks, in order, summed wheel (round 5 F-3, QA8-302)
  | ideil_gui_glyphs_o "ideil_gui_glyphs.c"  -- on-demand fallback glyphs: CJK, Hangul, subscripts (F-A, QA6-A01)
  | ideil_gui_image_o "ideil_gui_image.c"  -- image tabs: texture cache and replay (round 4 C3)
  | ideil_gui_imgmem_o "ideil_gui_imgmem.c"  -- round 6 M2: keyed in-memory bitmaps the math renderer fills
  -- round 5 V1 (docs/decisions/WP5-V1-pixel-chrome.md): the UI font, the pixel chrome store, the Codicons
  | ideil_gui_ui_o "ideil_gui_ui.c"
  | ideil_gui_px_o "ideil_gui_px.c"
  | ideil_gui_icons_o "ideil_gui_icons.c"
  | ideil_gui_tiles_o "ideil_gui_tiles.c"  -- round 5 V3: the canvas tile by tile, the cursor at a point
  | ideil_gui_scale_o "ideil_gui_scale.c"  -- round 6 T0 (WP6-T0-display.md): `IDEIL_GUI_SCALE=2`, a 2x offscreen frame on a 1x display
  | ideil_gui_shape_o "ideil_gui_shape.c"  -- round 5 V4: anti-aliased rounded rectangles
  | ideil_gui_uitext_o "ideil_gui_uitext.c"  -- round 5 V4: UI text from CoreText glyphs (atlas in C, raster in ObjC)
  | ideil_gui_monotext_o "ideil_gui_monotext.c"

-- Main-thread trampoline (Cocoa needs the main thread, `lean_run_main` does not keep it) and
-- the stderr log (WP2-P8).
c_objects raylib
  | ideil_gui_main_o "ideil_gui_main.c"

-- Objective-C with ARC.
c_objects objc
  | ideil_gui_inject_o "ideil_gui_inject.m"  -- in-process test input, the dispatched event's point (round 5 F-3)
  | ideil_gui_inject2_o "ideil_gui_inject2.m"  -- round 6 A3 (QA8-303): the in-process `blur` test hook
  | ideil_gui_inject3_o "ideil_gui_inject3.m"  -- round 6 A4: resize test hooks (`drag`, `anim`, `zoom`, `fullscreen`)
  | ideil_gui_webview3_o "ideil_gui_webview3.m"  -- round 5 B8: web tabs (host view, keys)
  | ideil_gui_webfind_o "ideil_gui_webfind.m"  -- round 5 B7: find in page (Cmd-F on a focused web page)
  | ideil_gui_webview5_o "ideil_gui_webview5.m"  -- round 6 A3: navigation delegate (external links, history flags)
  | ideil_gui_ct_o "ideil_gui_ct.m"  -- round 5 V4: CoreText UI glyph raster

c_objects objcLean
  | ideil_gui_live_o "ideil_gui_live.m"  -- round 6 A4 (QA8-308, WP6-A4-resize.md): live frames during a resize
  | ideil_gui_idle_o "ideil_gui_idle.m"  -- F-2 (QA6-207): wait for a Cocoa event without taking it
  | ideil_gui_webview_o "ideil_gui_webview.m"  -- round 5 B8: a WKWebView per tab; detached windows, snapshot
  | ideil_gui_webview2_o "ideil_gui_webview2.m"  -- round 5 B8
  | ideil_gui_webview4_o "ideil_gui_webview4.m"  -- round 5 F-12: data store, failed-load page, main window to front
  | ideil_gui_webeval_o "ideil_gui_webeval.m"  -- round 5 B9: a script in a tab's page (freshness banner, reload)
  | ideil_gui_webtest_o "ideil_gui_webtest.m"  -- WP5-T1b: the scripted GUI's page queries (a test hook)
  | ideil_gui_math_o "ideil_gui_math.m"  -- round 6 M2 (WP6-M2-renderer.md): offscreen WKWebView, KaTeX
  | ideil_gui_bg_o "ideil_gui_bg.m"  -- round 6 X3 (WP6-X3-parallel-tests.md): `IDEIL_GUI_BACKGROUND=1`, a never-active, off-screen test instance
  | ideil_gui_titlebar_o "ideil_gui_titlebar.m"  -- round 5 V4 (WP5-V4-titlebar.md): the unified title bar

c_objects objcDeprLean
  | ideil_gui_menu_o "ideil_gui_menu.m"  -- macOS menu bar, activation, menu command queue (WP3-U3)
  | ideil_gui_open_o "ideil_gui_open.m"  -- WP4-W1: the Open Folder / Open File panel (NSOpenPanel)

c_objects objcDepr
  -- IDEiL.app start-up before the Lean thread: document Apple Event, file dialog, PATH (WP3-U3b)
  | ideil_gui_cocoa_o "ideil_gui_cocoa.m"

/-- Round 6: the round's GUI objects in one static archive (M2's math renderer and in-memory
images, A3's web navigation delegate and first-click test hook, A4's live resize and its hooks):
`moreLinkObjs` takes a `#[…]` literal of targets, which stops elaborating past 32 entries. -/
target ideil_gui_r6_a pkg : System.FilePath := do
  let os := #[← ideil_gui_math_o.fetch, ← ideil_gui_imgmem_o.fetch, ← ideil_gui_webview5_o.fetch,
    ← ideil_gui_inject2_o.fetch, ← ideil_gui_live_o.fetch, ← ideil_gui_inject3_o.fetch, ← ideil_gui_bg_o.fetch]
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_r6.a") os

/-- The macOS SDK the GUI links against: `xcrun --show-sdk-path` (honours `SDKROOT`), unless that
SDK's TAPI stubs name a target Lean 4.35's bundled `ld64.lld` rejects (`arm64e.x1-macos` since
Command Line Tools 27: "could not load TAPI file ... unknown target"); then the newest sibling
`MacOSX*.sdk` whose stubs it can read (CLT 27 keeps the 26.5 SDK installed next to 27.0). See
`docs/decisions/mac-sdk-tapi.md`. -/
def macSdkPath : IO String := do
  let sdk := (← IO.Process.output { cmd := "xcrun", args := #["--show-sdk-path"] }).stdout.trimAscii.toString
  let unreadable (s : String) : IO Bool := do
    let tbd : System.FilePath := s ++ "/System/Library/Frameworks/Cocoa.framework/Cocoa.tbd"
    unless ← tbd.pathExists do return false
    return ((← IO.FS.readFile tbd).splitOn "arm64e.x1").length > 1
  unless ← unreadable sdk do return sdk
  let dir := (System.FilePath.mk sdk).parent.getD "/Library/Developer/CommandLineTools/SDKs"
  let mut best := sdk
  for e in (← dir.readDir).qsort (·.fileName < ·.fileName) do
    let n := e.fileName
    if n.startsWith "MacOSX" && n.endsWith ".sdk" && (n.drop 6).front.isDigit then
      unless ← unreadable e.path.toString do best := e.path.toString
  return best

lean_exe «ideil-gui» where
  root := `IdeilGui.Main
  supportInterpreter := true
  moreLinkObjs := #[ideil_gui_o, ideil_gui_main_o, ideil_gui_input_o, ideil_gui_font_o, ideil_gui_win_o,
    ideil_gui_keys_o, ideil_gui_glyphs_o, ideil_gui_menu_o,
    ideil_gui_mbtn_o, ideil_gui_inject_o,  -- round 5 F-3
    ideil_gui_cocoa_o, ideil_gui_idle_o,
    ideil_gui_image_o, ideil_gui_open_o,  -- round 4 C3
    ideil_gui_webview_o, ideil_gui_webview2_o, ideil_gui_webview3_o,  -- round 5 B8
    ideil_gui_webfind_o,  -- round 5 B7
    ideil_gui_webeval_o,  -- round 5 B9
    ideil_gui_webview4_o,  -- round 5 F-12
    ideil_gui_webtest_o,  -- WP5-T1b
    ideil_gui_ui_o, ideil_gui_px_o, ideil_gui_icons_o,  -- round 5 V1
    ideil_gui_tiles_o,  -- round 5 V3
    ideil_gui_scale_o,  -- round 6 T0
    ideil_gui_shape_o, ideil_gui_uitext_o, ideil_gui_monotext_o, ideil_gui_ct_o, ideil_gui_titlebar_o,  -- round 5 V4
    ideil_gui_r6_a]  -- round 6 M2 (math, imgmem) and A3 (webview5, inject2), one archive
  -- `-e`: start at the trampoline in c/ideil_gui_main.c (see docs/decisions/WP-14-main-thread.md).
  -- F-A: raylib is linked statically (`libraylib.a`, with the GLFW it bundles) so that
  -- c/ideil_gui_keys.c can call GLFW's public API, which Homebrew's dylib does not export.
  moreLinkArgs := run_io do
    let rl ← raylibPrefix
    -- Lean's bundled clang/lld has no macOS SDK search path for frameworks: ask xcrun (via macSdkPath).
    let sdk ← macSdkPath
    return #[rl ++ "/lib/libraylib.a", "-F" ++ sdk ++ "/System/Library/Frameworks", "-L" ++ sdk ++ "/usr/lib",
      "-framework", "Cocoa", "-framework", "IOKit",
      "-framework", "OpenGL", "-framework", "CoreVideo", "-framework", "QuartzCore",
      "-framework", "CoreGraphics", "-framework", "CoreText", "-framework", "CoreServices", "-framework", "Foundation",
      "-framework", "AppKit", "-framework", "UniformTypeIdentifiers", "-framework", "WebKit", "-lobjc", "-Wl,-e,_ideil_gui_entry",
      -- WP3-U3b: the GUI is the bundle's executable; Lean's linker otherwise stamps minos 99.0, which
      -- LaunchServices refuses (-10825). 26.0: what Homebrew's static libraylib.a is built
      -- for (the toolchain's libuv.a: 15.0); also LSMinimumSystemVersion in mac/Info.plist.
      "-mmacosx-version-min=26.0"]

/-- Stub-backend renderer, key-map and loop tests (no raylib). -/
lean_exe «ideil-gui-test» where
  root := `LeanTests.Gui

/-- WP5-T1: the feature registry dump (commands, menu entries, key bindings, config keys) that
`scripts/feature-coverage.sh` checks `docs/FEATURES.md` against. Not a default target. -/
lean_exe «ideil-features» where
  root := `LeanTests.FeatureDump

/-- The docstring coverage check (`docs/STYLE.md` "Docstrings"): every public declaration without
a docstring, per module, read from the built environment. Not a default target. -/
lean_exe «ideil-doc-check» where
  root := `LeanTests.DocCheck
  supportInterpreter := true

/-! ## Test libraries

`LeanTests` has no library of its own: each module `ideil-gui-test` imports belongs to one of the
libraries below, which makes Lake build it for the test. -/

/-- Round 6 B4: the shared test support (`LeanTests/Support/*.lean`: checks, events, mouse, the GUI
fixture, temp dirs). -/
lean_lib TestSupport where
  roots := #[`LeanTests.Support]
  globs := #[.andSubmodules `LeanTests.Support]

/-- WP2-P8 GUI layer checks and the modules added to it later. -/
lean_lib GuiFeatures where
  roots := #[`LeanTests.GuiFeatures, `LeanTests.FAFixes, `LeanTests.U3Menus, `LeanTests.F1Fixes, `LeanTests.U9Bounds, `LeanTests.F2Fixes, `LeanTests.F3Fixes, `LeanTests.F4Fixes, `LeanTests.F5Fixes, `LeanTests.FVFixes, `LeanTests.P1PickMouse, `LeanTests.W1Welcome]

/-- One row of a `test_libs` table: the library's name and its root modules under `LeanTests`. -/
syntax testLibRow := "| " ident ident+

open Lean in
/-- `test_libs` and rows `| <Lib> <Module>…`: one `lean_lib <Lib>` per row with
`roots := #[`LeanTests.<Module>, …]`. -/
macro "test_libs " rows:testLibRow* : command => do
  let cmds ← rows.mapM fun
    | `(testLibRow| | $lib:ident $mods:ident*) => do
      let roots : Array Term := mods.map fun m => quote (`LeanTests ++ m.getId)
      -- the field name without macro scopes (a hygienic `roots` is an unknown field)
      `(lean_lib $lib:ident where
          $(mkIdent `roots):ident := #[$roots,*])
    | _ => Macro.throwUnsupported
  return ⟨mkNullNode cmds⟩

-- The test modules run by `ideil-gui-test` (one library each, named after the package that wrote it).
test_libs
  -- round 4
  | C1Tests C1Lang
  | C2Tests C2Markdown
  | C3Tests C3Image
  | C4Tests C4Split
  | W2Tests W2Session
  | W3Tests W3Mru
  | W5Tests W5ThemeMouse
  | B1Tests B1Blueprint
  | B3Tests B3Web
  | B4Tests B4Docs
  | B5Tests B5Sorries
  | B6Tests B6Scratch
  | M1Tests M1Dialogs
  | M2Tests M2Mouse
  | M3Tests M3Menus
  | F1R4Tests F1Round4
  | F2R4Tests F2Round4
  | F3R4Tests F3Round4
  | FR4Tests FRound4  -- the final fix round
  | FVR4Tests FVRound4
  -- round 5
  | V1Tests V1Pixel
  | V2Tests V2Theme
  | V3Tests V3Chrome
  | V4Tests V4Polish
  | V5Tests V5Polish
  | V6Tests V6Pages
  | V7Tests V7Polish
  | B7Tests B7Ready
  | B8Tests B8Web
  | B9Tests B9Fresh
  | F12Tests F12Round5
  | F3R5Tests F3Round5
  | O1Tests O1Outline  -- WP5-O1
  | T1Tests T1Coverage  -- WP5-T1 gap-filling checks
  | T1bTests T1bHarness  -- WP5-T1b: the scripted-GUI assertion harness
  -- round 6
  | R6A1bTests R6A1bLogo
  | R6A3Tests R6A3Regex R6A3Find
  | R6A4Tests R6A4Resize
  | R6D1Tests R6D1Help  -- keyed site servers, the Help menu
  | R6F1Tests R6F1Fixes  -- the QA-1 fixes
  | R6F2Tests R6F2Keys R6F2Web R6F2Misc  -- the F-2 fixes: the macOS app's keys, the web tab's links, small rows
  | R6M1Tests R6M1Math  -- inline math preview model
  | R6M2Tests R6M2Math  -- rendered math (KaTeX bitmaps)
  | R6S5Tests R6S5Resident  -- resident blueprint build
  | R6B2Tests R6B2Helpers  -- the shared production helpers (B2)
  | R6B3Tests R6B3Client  -- the engine client (run by `ideil-engine-test`)
  | R6B5aTests R6B5aHit  -- the hit path and the frame over a matrix of states (B5a)
  | R6B5bTests R6B5bVM  -- the find bar's and the key reference's view models (B5b)
