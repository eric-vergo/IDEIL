import Lake
open Lake DSL

package ideil where
  -- Lean-only IDE written in Lean. See docs/research for the layer map.
  leanOptions := #[⟨`autoImplicit, false⟩]

/-- Lean-written kernel (WP-07 kernel route). A path dependency on the clone that
`scripts/bootstrap.sh` makes and patches with `vendor/patches/lean4lean.patch`. -/
require lean4lean from "vendor/lean4lean"

/-- Small C shims. Each file stays under 100 lines; see docs/PURITY.md. -/
target ideil_term_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_term.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_term.c"
  -- The system C compiler: the bundled `leanc` has no libc headers on Linux.
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString] "cc"

/-- POSIX file/process/clock wrappers under `Ideil.Rt.IO` (WP-09). -/
target ideil_sys_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_sys.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_sys.c"
  -- macOS 26 deprecates posix_spawn_file_actions_addchdir_np; it is the portable spelling
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-Wno-deprecated-declarations", "-I",
    (← getLeanIncludeDir).toString] "cc"

/-- Pseudo-terminal spawn/resize and poll(2) under `Ideil.Rt.Pty` (WP3-T1). -/
target ideil_pty_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_pty.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_pty.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString] "cc"

/-- Round 5 B8: loopback TCP listen/accept for the in-process site server (`Ideil.Rt.Net`). -/
target ideil_net_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_net.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_net.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString] "cc"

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

/-- Differential test of `Ideil.Rt.Bignum` against `Nat`, plus `Ideil.Rt.IO` checks (WP-09). -/
lean_exe «ideil-rt-test» where
  root := `LeanTests.Rt

/-! WP-10 (Step 3 slice): the runtime allocator and refcount deletion in Lean's scalar subset.
Not a default target: `scripts/sys-purity.sh` and `rt-test/run.sh` build it explicitly.
`c/ideil_mem.h` is force-included so each `@[extern]` intrinsic binds to its `static inline`
definition. The C glue that maps `lean.h`/mimalloc symbol names onto these exports is linked
only by `rt-test/run.sh`, never into the IDE. -/
lean_lib IdeilSys where
  roots := #[`IdeilSys.Mem, `IdeilSys.Object, `IdeilSys.Alloc, `IdeilSys.Rc]
  moreLeancArgs := #["-include", (__dir__ / "c" / "ideil_mem.h").toString]

/-- WP-10 differential workload and allocator microbenchmark (stock runtime when built by Lake;
`rt-test/run.sh` relinks the same object statically with the IdeilSys allocator). -/
lean_exe «rt-test» where
  srcDir := "rt-test"
  root := `RtTest

/-! WP-12 (Step 4 native slice): scalar-only `Lean.IR` decls lowered to arm64 machine code and
written as a relocatable Mach-O object from Lean. Not default targets: `native-test/run.sh`
builds them explicitly. -/
lean_lib IdeilNative where
  roots := #[`IdeilNative]

/-- The 20-function scalar corpus; its C-backend objects are the oracle for `ideil-native`. -/
lean_lib Corpus where
  srcDir := "native-test"
  roots := #[`Corpus]

lean_exe «ideil-native» where
  root := `IdeilNative.Main

/-- Lean IR interpreter differential test against `Environment.evalConst` (WP-11). -/
lean_exe «ideil-interp-test» where
  root := `LeanTests.Interp
  supportInterpreter := true

/-! WP-14 (Step 4 GUI slice): `Screen` cells through a backend interface. `IdeilGui` (Lean
only) and the stub test are portable; `ideil-gui` links raylib and is not a default target.
`RAYLIB_PREFIX` overrides Homebrew's location. `c/ideil_gui.c` is wrapped in `#ifdef __APPLE__`,
so the object is empty elsewhere. -/
def raylibPrefix : IO String := do
  if let some p ← IO.getEnv "RAYLIB_PREFIX" then return p
  return "/opt/homebrew/opt/raylib"

lean_lib IdeilGui where
  roots := #[`IdeilGui]
  globs := #[.andSubmodules `IdeilGui]

target ideil_gui_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui.c"
  let rl ← raylibPrefix
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", rl ++ "/include"] "cc"

/-- Main-thread trampoline (Cocoa needs the main thread, `lean_run_main` does not keep it) and
the stderr log (WP2-P8). -/
target ideil_gui_main_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_main.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_main.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- Mouse, clipboard, window title and DPI scale (WP2-A); same build flags as `ideil_gui_o`. -/
target ideil_gui_input_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_input.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_input.c"
  let rl ← raylibPrefix
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", rl ++ "/include"] "cc"

/-- Fonts with fallbacks, metrics, zoom (WP2-P8, moved out of `ideil_gui_main.c`). -/
target ideil_gui_font_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_font.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_font.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- Cell size, grid size, canvas PNG; owns the globals of `c/ideil_gui.h` (WP2-P8). -/
target ideil_gui_win_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_win.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_win.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- GLFW char/key hooks (F-A: QA6-A04 16-char queue, QA6-A08 raylib's F12 screen capture). -/
target ideil_gui_keys_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_keys.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_keys.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- GLFW mouse button / scroll hooks: every press and release in order, summed wheel (round 5 F-3, QA8-302). -/
target ideil_gui_mbtn_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_mbtn.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_mbtn.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- In-process test input and the dispatched event's point (round 5 F-3; Objective-C, ARC). -/
target ideil_gui_inject_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_inject.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_inject.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
-- A3 begin
/-- Round 6 A3 (QA8-303): the in-process `blur` test hook (another window takes the key window). -/
target ideil_gui_inject2_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_inject2.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_inject2.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
-- A3 end
-- A4 begin
/-- Round 6 A4 (QA8-308, docs/decisions/WP6-A4-resize.md): live frames during a window resize. -/
target ideil_gui_live_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_live.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_live.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
/-- Round 6 A4: the in-process resize test hooks (`drag`, `anim`, `zoom`, `fullscreen`) and size probe. -/
target ideil_gui_inject3_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_inject3.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_inject3.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
-- A4 end

/-- On-demand fallback glyphs: CJK, Hangul, subscript letters (F-A, QA6-A01). -/
target ideil_gui_glyphs_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_glyphs.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_glyphs.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- macOS menu bar, activation, menu command queue (WP3-U3); Objective-C with ARC. -/
target ideil_gui_menu_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_menu.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_menu.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc",
    -- no `-x objective-c`: buildO puts flags after the input, where clang ignores it; `.m` suffices
    "-Wno-deprecated-declarations", "-I", (← getLeanIncludeDir).toString] "cc"

/-- IDEiL.app start-up before the Lean thread: document Apple Event, file dialog, PATH (WP3-U3b,
was `mac/launcher.m`). -/
target ideil_gui_cocoa_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_cocoa.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_cocoa.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-Wno-deprecated-declarations"] "cc"

/-- F-2 (QA6-207): wait for a Cocoa event without taking it, when the GUI skips an idle frame. -/
target ideil_gui_idle_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_idle.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_idle.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"

/-- WP4-W1: the Open Folder / Open File panel (NSOpenPanel on the main thread). -/
target ideil_gui_open_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_open.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_open.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc",
    "-Wno-deprecated-declarations", "-I", (← getLeanIncludeDir).toString] "cc"
/-- Round 5 B8: web tabs (a WKWebView per tab in the main window; detached windows, snapshot). -/
target ideil_gui_webview_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webview.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webview.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
target ideil_gui_webview3_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webview3.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webview3.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
/-- Round 5 B7: find in page (Cmd-F on a focused web page). -/
target ideil_gui_webfind_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webfind.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webfind.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
/-- Round 5 F-12: the web views' data store, the failed-load page, the main window to the front. -/
target ideil_gui_webview4_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webview4.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webview4.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
-- A3 begin
/-- Round 6 A3: the web tabs' navigation delegate (external links to the browser, history flags). -/
target ideil_gui_webview5_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webview5.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webview5.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"
-- A3 end
/-- Round 5 B9: a script in a tab's page (the blueprint freshness banner, the reload keeping the scroll). -/
target ideil_gui_webeval_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webeval.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webeval.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
/-- WP5-T1b: the scripted GUI's page queries (`web` / `expect page` steps; a test hook). -/
target ideil_gui_webtest_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webtest.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webtest.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
target ideil_gui_webview2_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_webview2.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_webview2.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
/-- Image tabs: texture cache and replay (round 4 C3). -/
target ideil_gui_image_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_image.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_image.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"

/-- Round 6 M2 (docs/decisions/WP6-M2-renderer.md): the math renderer (offscreen WKWebView, KaTeX) and the
keyed in-memory bitmaps it fills. -/
target ideil_gui_math_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_math.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_math.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
target ideil_gui_imgmem_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_imgmem.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_imgmem.c"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"
-- A3 begin
/-- Round 6: the round's GUI objects in one static archive (M2's math renderer and in-memory
images, A3's web navigation delegate and first-click test hook): `moreLinkObjs` takes a `#[…]`
literal of targets, which stops elaborating past 32 entries. -/
target ideil_gui_r6_a pkg : System.FilePath := do
  let os := #[← ideil_gui_math_o.fetch, ← ideil_gui_imgmem_o.fetch, ← ideil_gui_webview5_o.fetch,
    ← ideil_gui_inject2_o.fetch, ← ideil_gui_live_o.fetch, ← ideil_gui_inject3_o.fetch]  -- A4
  buildStaticLib (pkg.buildDir / "c" / "libideil_gui_r6.a") os
-- A3 end

/-- Round 5 V1 (docs/decisions/WP5-V1-pixel-chrome.md): the UI font, the pixel chrome store, the
Codicons; same build flags as `ideil_gui_o`. -/
def guiObj (pkg : Package) (name : String) : FetchM (Job System.FilePath) := do
  let oFile := pkg.buildDir / "c" / (name ++ ".o")
  let srcJob ← inputTextFile <| pkg.dir / "c" / (name ++ ".c")
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-I", (← getLeanIncludeDir).toString,
    "-I", (← raylibPrefix) ++ "/include"] "cc"
target ideil_gui_ui_o pkg : System.FilePath := guiObj pkg "ideil_gui_ui"
target ideil_gui_px_o pkg : System.FilePath := guiObj pkg "ideil_gui_px"
target ideil_gui_icons_o pkg : System.FilePath := guiObj pkg "ideil_gui_icons"
/-- Round 5 V3 (docs/decisions/WP5-V3-chrome.md): the canvas tile by tile, the cursor at a point. -/
target ideil_gui_tiles_o pkg : System.FilePath := guiObj pkg "ideil_gui_tiles"
/-- Round 6 T0 (docs/decisions/WP6-T0-display.md): `IDEIL_GUI_SCALE=2`, a 2x offscreen frame on a 1x display. -/
target ideil_gui_scale_o pkg : System.FilePath := guiObj pkg "ideil_gui_scale"
/-- Round 5 V4 (docs/decisions/WP5-V4-rendering.md): anti-aliased rounded rectangles. -/
target ideil_gui_shape_o pkg : System.FilePath := guiObj pkg "ideil_gui_shape"
/-- Round 5 V4 (docs/decisions/WP5-V4-text.md): UI text from CoreText glyphs (atlas in C, raster in ObjC). -/
target ideil_gui_uitext_o pkg : System.FilePath := guiObj pkg "ideil_gui_uitext"
target ideil_gui_monotext_o pkg : System.FilePath := guiObj pkg "ideil_gui_monotext"
/-- Round 5 V4 (docs/decisions/WP5-V4-titlebar.md): the unified title bar. -/
target ideil_gui_titlebar_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_titlebar.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_titlebar.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc", "-I", (← getLeanIncludeDir).toString] "cc"
target ideil_gui_ct_o pkg : System.FilePath := do
  let oFile := pkg.buildDir / "c" / "ideil_gui_ct.o"
  let srcJob ← inputTextFile <| pkg.dir / "c" / "ideil_gui_ct.m"
  buildO oFile srcJob #[] #["-O2", "-fPIC", "-Werror", "-fobjc-arc"] "cc"

/-- Round 4 C3 checks (`LeanTests/C3Image.lean`, run by `ideil-gui-test`). -/
lean_lib C3Tests where
  roots := #[`LeanTests.C3Image]

/-- Round 4 C1 checks (`LeanTests/C1Lang.lean`, run by `ideil-gui-test`). -/
lean_lib C1Tests where
  roots := #[`LeanTests.C1Lang]

/-- Round 4 W3 checks (`LeanTests/W3Mru.lean`, run by `ideil-gui-test`). -/
lean_lib W3Tests where
  roots := #[`LeanTests.W3Mru]

/-- Round 4 C2 checks (`LeanTests/C2Markdown.lean`, run by `ideil-gui-test`). -/
lean_lib C2Tests where
  roots := #[`LeanTests.C2Markdown]

/-- Round 4 C4 checks (`LeanTests/C4Split.lean`, run by `ideil-gui-test`). -/
lean_lib C4Tests where
  roots := #[`LeanTests.C4Split]

/-- Round 4 W2 checks (`LeanTests/W2Session.lean`, run by `ideil-gui-test`). -/
lean_lib W2Tests where
  roots := #[`LeanTests.W2Session]

/-- Round 4 W5 checks (`LeanTests/W5ThemeMouse.lean`, run by `ideil-gui-test`). -/
lean_lib W5Tests where
  roots := #[`LeanTests.W5ThemeMouse]

/-- Round 4 F-1 checks (`LeanTests/F1Round4.lean`, run by `ideil-gui-test`). -/
lean_lib F1R4Tests where
  roots := #[`LeanTests.F1Round4]

/-- Round 4 F-2 checks (`LeanTests/F2Round4.lean`, run by `ideil-gui-test`). -/
lean_lib F2R4Tests where
  roots := #[`LeanTests.F2Round4]

/-- Round 4 F-3 checks (`LeanTests/F3Round4.lean`, run by `ideil-gui-test`). -/
lean_lib F3R4Tests where
  roots := #[`LeanTests.F3Round4]

/-- Round 4 final fix round checks (`LeanTests/FRound4.lean`, run by `ideil-gui-test`). -/
lean_lib FR4Tests where
  roots := #[`LeanTests.FRound4]

/-- Round 4 F-V checks (`LeanTests/FVRound4.lean`, run by `ideil-gui-test`). -/
lean_lib FVR4Tests where
  roots := #[`LeanTests.FVRound4]

/-- Round 5 V1 checks (`LeanTests/V1Pixel.lean`, run by `ideil-gui-test`). -/
lean_lib V1Tests where
  roots := #[`LeanTests.V1Pixel]

/-- Round 5 V3 checks (`LeanTests/V3Chrome.lean`, run by `ideil-gui-test`). -/
lean_lib V3Tests where
  roots := #[`LeanTests.V3Chrome]

/-- Round 5 V4 checks (`LeanTests/V4Polish.lean`, run by `ideil-gui-test`). -/
lean_lib V4Tests where
  roots := #[`LeanTests.V4Polish]

/-- Round 5 V5 checks (`LeanTests/V5Polish.lean`, run by `ideil-gui-test`). -/
lean_lib V5Tests where
  roots := #[`LeanTests.V5Polish]

/-- Round 5 V6 checks (`LeanTests/V6Pages.lean`, run by `ideil-gui-test`). -/
lean_lib V6Tests where
  roots := #[`LeanTests.V6Pages]

/-- Round 5 V7 checks (`LeanTests/V7Polish.lean`, run by `ideil-gui-test`). -/
lean_lib V7Tests where
  roots := #[`LeanTests.V7Polish]

/-- Round 6 A1b checks (`LeanTests/R6A1bLogo.lean`, run by `ideil-gui-test`). -/
lean_lib R6A1bTests where
  roots := #[`LeanTests.R6A1bLogo]

-- V2 begin
/-- Round 5 V2 checks (`LeanTests/V2Theme.lean`, run by `ideil-gui-test`). -/
lean_lib V2Tests where
  roots := #[`LeanTests.V2Theme]
-- V2 end

/-- Round 5 B8 checks (`LeanTests/B8Web.lean`, run by `ideil-gui-test`). -/
lean_lib B8Tests where
  roots := #[`LeanTests.B8Web]

/-- Round 4 B3 checks (`LeanTests/B3Web.lean`, run by `ideil-gui-test`). -/
lean_lib B3Tests where
  roots := #[`LeanTests.B3Web]

/-- Round 4 B1 checks (`LeanTests/B1Blueprint.lean`, run by `ideil-gui-test`). -/
lean_lib B1Tests where
  roots := #[`LeanTests.B1Blueprint]
/-- Round 4 B6 checks (`LeanTests/B6Scratch.lean`, run by `ideil-gui-test`). -/
lean_lib B6Tests where
  roots := #[`LeanTests.B6Scratch]

/-- Round 4 B4 checks (`LeanTests/B4Docs.lean`, run by `ideil-gui-test`). -/
lean_lib B4Tests where
  roots := #[`LeanTests.B4Docs]

/-- Round 5 B7 checks (`LeanTests/B7Ready.lean`, run by `ideil-gui-test`). -/
lean_lib B7Tests where
  roots := #[`LeanTests.B7Ready]

/-- Round 5 B9 checks (`LeanTests/B9Fresh.lean`, run by `ideil-gui-test`). -/
lean_lib B9Tests where
  roots := #[`LeanTests.B9Fresh]

/-- Round 5 F-12 checks (`LeanTests/F12Round5.lean`, run by `ideil-gui-test`). -/
lean_lib F12Tests where
  roots := #[`LeanTests.F12Round5]

/-- Round 5 F-3 checks (`LeanTests/F3Round5.lean`, run by `ideil-gui-test`). -/
lean_lib F3R5Tests where
  roots := #[`LeanTests.F3Round5]

/-- Inline math preview model checks (`LeanTests/R6M1Math.lean`, run by `ideil-gui-test`). -/
lean_lib R6M1Tests where
  roots := #[`LeanTests.R6M1Math]

/-- Rendered math (KaTeX bitmaps) checks (`LeanTests/R6M2Math.lean`, run by `ideil-gui-test`). -/
lean_lib R6M2Tests where
  roots := #[`LeanTests.R6M2Math]

/-- Round 6 F-1 checks: the QA-1 fixes (`LeanTests/R6F1Fixes.lean`, run by `ideil-gui-test`). -/
lean_lib R6F1Tests where
  roots := #[`LeanTests.R6F1Fixes]

/-- Resident blueprint build checks (`LeanTests/R6S5Resident.lean`, run by `ideil-gui-test`). -/
lean_lib R6S5Tests where
  roots := #[`LeanTests.R6S5Resident]

/-- Round 4 M1 checks (`LeanTests/M1Dialogs.lean`, run by `ideil-gui-test`). -/
lean_lib M1Tests where
  roots := #[`LeanTests.M1Dialogs]

/-- Round 4 M2 checks (`LeanTests/M2Mouse.lean`, run by `ideil-gui-test`). -/
lean_lib M2Tests where
  roots := #[`LeanTests.M2Mouse]
/-- Round 4 M3 checks (`LeanTests/M3Menus.lean`, run by `ideil-gui-test`). -/
lean_lib M3Tests where
  roots := #[`LeanTests.M3Menus]
/-- Round 4 B5 checks (`LeanTests/B5Sorries.lean`, run by `ideil-gui-test`). -/
lean_lib B5Tests where
  roots := #[`LeanTests.B5Sorries]
/-- WP5-O1 checks (`LeanTests/O1Outline.lean`, run by `ideil-gui-test`). -/
lean_lib O1Tests where
  roots := #[`LeanTests.O1Outline]
-- A3 begin
/-- Round 6 A3 checks (`LeanTests/R6A3Regex.lean`, `R6A3Find.lean`, run by `ideil-gui-test`). -/
lean_lib R6A3Tests where
  roots := #[`LeanTests.R6A3Regex, `LeanTests.R6A3Find]
/-- Round 6 A4 checks (`LeanTests/R6A4Resize.lean`, run by `ideil-gui-test`). -/
lean_lib R6A4Tests where
  roots := #[`LeanTests.R6A4Resize]
-- A3 end
-- D1 begin
/-- Round 6 D1 checks (`LeanTests/R6D1Help.lean`: keyed site servers, the Help menu, run by
`ideil-gui-test`). -/
lean_lib R6D1Tests where
  roots := #[`LeanTests.R6D1Help]
-- D1 end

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

/-- WP2-P8 GUI layer checks imported by `LeanTests.Gui` (`LeanTests` has no library of its
own; this one makes Lake build the module for the test). -/
lean_lib GuiFeatures where
  roots := #[`LeanTests.GuiFeatures, `LeanTests.FAFixes, `LeanTests.U3Menus, `LeanTests.F1Fixes, `LeanTests.U9Bounds, `LeanTests.F2Fixes, `LeanTests.F3Fixes, `LeanTests.F4Fixes, `LeanTests.F5Fixes, `LeanTests.FVFixes, `LeanTests.P1PickMouse, `LeanTests.W1Welcome]

/-- Stub-backend renderer, key-map and loop tests (no raylib). -/
lean_exe «ideil-gui-test» where
  root := `LeanTests.Gui

-- WP5-T1 begin
/-- WP5-T1: the feature registry dump (commands, menu entries, key bindings, config keys) that
`scripts/feature-coverage.sh` checks `docs/FEATURES.md` against. Not a default target. -/
lean_exe «ideil-features» where
  root := `LeanTests.FeatureDump
-- WP5-T1 end

-- WP5-T1 begin (2)
/-- WP5-T1 gap-filling checks (`LeanTests/T1Coverage.lean`, run by `ideil-gui-test`). -/
lean_lib T1Tests where
  roots := #[`LeanTests.T1Coverage]
-- WP5-T1 end (2)

-- WP5-T1b begin
/-- WP5-T1b: the scripted-GUI assertion harness (`LeanTests/T1bHarness.lean`, run by `ideil-gui-test`). -/
lean_lib T1bTests where
  roots := #[`LeanTests.T1bHarness]
-- WP5-T1b end

/-- Round 6 B2: the shared-helper checks (`LeanTests/R6B2Helpers.lean`); B4 folds it into a runner. -/
lean_exe «ideil-b2-test» where root := `LeanTests.R6B2Helpers
