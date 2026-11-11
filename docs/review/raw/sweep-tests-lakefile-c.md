# Sweep 1 (read-only) - /Users/eric/Github/IDEIL-wt-b1, HEAD 2536560

Conventions: LeanTests/*.lean = 63 files (`ls LeanTests/*.lean | wc -l` = 63, equals `git ls-files LeanTests | wc -l`). Locations are `File:line` under LeanTests/ unless stated. The defs were extracted with a script (scratchpad/ex.py: regex `def NAME` plus continuation lines, bodies whitespace-normalised and grouped); the underlying greps are given where one exists.

## A1. Key / event helpers (feed Input/Key events into `update`)

### `evs` - event-list fold (the base of everything)
`grep -nE '^\s*(private )?def evs ' LeanTests/*.lean` -> 31 defs. 30 are byte-identical:
`private def evs (s : State) (es : List Event) : State × Array Cmd :=` / `es.foldl (fun (s, cs) e => let (s', c) := update s e; (s', cs ++ c)) (s, #[])`
Locations: B1Blueprint:22, B3Web:21, B4Docs:22, B5Sorries:22, B6Scratch:24, B7Ready:33, B8Web:35, B9Fresh:38, C1Lang:56, F12Round5:19, F1Fixes:16, F1Round4:23, F2Fixes:16, F2Round4:20, F3Fixes:17, F3Round4:21, FRound4:17, FVRound4:19, M1Dialogs:21, M2Mouse:22, M3Menus:21, P1PickMouse:17, R6A3Find:28, R6D1Help:31, U9Bounds:15, W1Welcome:20, W2Session:19, W3Mru:16, Unit:2372 and Unit:2625 (30 identical defs in 29 files; W5ThemeMouse:18 is the 31st, a variant).
Variants: W5ThemeMouse:18 returns `State` only (`private def evs (s) (es) : State`); Unit:244 `def ev (s) (es : List Event) : State × Array Cmd` (same fold, named `ev`); Unit:2254 and Unit:2371 `ev (s) (e : Event) := update s e`; C4Split:29 `ev (s) (e) : State := (update s e).1`.
(Exact list: `grep -n '^private def evs ' LeanTests/*.lean` -> 31 lines. F3Round5 has no `evs`.)

### `key` (one Event or one State step)
`grep -nE 'def key\b'`: 8 defs, 3 shapes.
- `private def key (k : Key) (m : Mods := {}) : Event := .key k m` x5: B3Web:20, B8Web:32, F1Round4:25, F2Round4:22, F3Round4:23.
- `def key (s : State) (k : Key) (m : Mods := {}) : State := ((update s (.key k m)).1).prepareFrame` x2 (identical): R6M1Math:202, R6M2Math:55.
- `private def key (k : Key) : Event := .key k {}` W1Welcome:28.
- Unit:2627 `def k (c : Char) : Event := .key (.char c) {}`; Unit:2628 `def enter : Event := .key .enter {}`.

### `keys` (a list of Keys)
9 defs, 5 shapes:
- `: State × Array Cmd := evs s (ks.map fun k => .key k {})` x4 identical: M1Dialogs:23, M2Mouse:24, M3Menus:23, R6A3Find:30.
- `: State := ks.foldl (fun s k => (updateKey s k).1) s` x2: F4Fixes:27, W5ThemeMouse:26.
- `: State := ks.foldl (fun s k => (s.updateKey k).1) s` F3Fixes:136 (same thing, method syntax).
- Unit:2255 `: State × Array Cmd := ks.foldl (fun (s, cs) k => let (s', c) := updateKey s k; (s', cs ++ c)) (s, #[])`.
- Unit:184 `def keys (t : String) : List Key := t.toList.map Key.char` (a different thing: string to Key list).

### `typeStr` / `typed` / `typeIn` (type a string)
- `typed (s) (t) : State := t.toList.foldl (fun s c => (update s (.key (.char c))).1) s` x4 identical: B6Scratch:29, M1Dialogs:28, M2Mouse:29, R6A3Find:34.
- `typeStr (s) (t) : State := t.toList.foldl (fun s c => (updateKey s (.char c)).1) s` x2: Gui:86, Unit:602.
- `typeStr (s) (t) : State := keys s (t.toList.map Key.char)`: F4Fixes:28. `: State × Array Cmd` same body: Unit:2257.
- `typeStr (s) (t) : State := (feed s (t.toList.map Key.char)).1`: Unit:27.
- `typeStr (t : String) : List Event := t.toList.map fun c => .key (.char c) {}`: FRound4:22 (returns events, not a State).
- `typeIn (s) (t) : State := t.toList.foldl (fun s c => (s.update (.key (.char c) {})).1) s`: V7Polish:18.
- `typeIn (s) (txt) (frames : Bool)` (also maps '\n' to Enter, optionally `prepareFrame` per key): R6F1Fixes:110.
Total typing-a-string helpers: 4 + 2 + 2 + 1 + 1 + 2 = 12 defs, 6 different bodies.

### `cmd` (run a Command)
`grep -nE 'def cmd '`: 11 defs.
- `: State × Array Cmd := evs s [.app (.command c)]` x7: B1Blueprint:24, B5Sorries:24, B6Scratch:26, M1Dialogs:24, M2Mouse:25, R6A3Find:31, R6D1Help:33.
- `: State := (Command.run c s).1` x2: C4Split:34, F12Round5:21.
- `update s (.app (.command c))` T1Coverage:68; `s.update (.app (.command c))` V7Polish:17.

### `hasJob` (job-matching helper; not input but same copy-paste class)
10 byte-identical defs: `def hasJob (cs : Array Cmd) (f : AppJob → Bool) : Bool := cs.any fun | .io j => f j | _ => false` at B1Blueprint:26, B4Docs:20, B5Sorries:27, B6Scratch:31, B7Ready:30, B8Web:33, B9Fresh:32, F1Round4:26, W1Welcome:36, W2Session:28.
`opens` 3 shapes: F1Round4:28, T1Coverage:65, W2Session:31 (return types differ). `menuTitles` 5 shapes: F3Round4:46 and M3Menus:31 identical (`List String`), M2Mouse:33 (`Option (List String)`), P1PickMouse:46 and W3Mru:32 (`Array String`).

### `frame` (render a State to a Screen)
8 defs; 7 byte-identical `def frame (s : State) : Screen := render s.prepareFrame s.cols s.rows`: F4Fixes:24, F5Fixes:19, R6M1Math:198, Unit:593, Unit:2119, Unit:2258, Unit:3204. Variant: R6M2Math:45 `PxFrame.screen s (render s s.cols s.rows)`.

## A2. Mouse helpers

### `mouse` (build an Event)
13 defs:
- `private def mouse (k : MouseKind) (c r : Nat) (b : MouseButton := .left) : Event := .mouse { kind := k, button := b, col := c, row := r }` x8 identical: F3Round4:24, FRound4:19, FVRound4:21, M3Menus:24, P1PickMouse:20, W1Welcome:23, W2Session:22, W3Mru:19.
- plus `(mods : Mods := {})` field: M1Dialogs:25, M2Mouse:26.
- no button arg (always .left): R6A3Find:32.
- W5ThemeMouse:20: `(mods) (clicks := 1)`, button `.none` unless press/release.
- State-level: C4Split:30 `mouse (s) (kind) (col row) (button) : State := ev s (.mouse {...})`.

### `press` / `release` / `click`
`press`: 15 defs.
- `private def press (c r : Nat) : Event := .mouse { kind := .press, button := .left, col := c, row := r }` x4: B1Blueprint:25, B8Web:37, C1Lang:54, F1Round4:32.
- `press (c r) (b := .left) : Event := mouse .press c r b` x3: P1PickMouse:22, W1Welcome:25, W3Mru:21. W2Session:24 `mouse .press c r`. W5ThemeMouse:22 adds `(clicks := 1)`. U9Bounds:18 (`clicks`, record literal).
- `press ... : List Event` (press+release pair, record literals): B4Docs:24, B5Sorries:25, B6Scratch:27 (three near-identical).
- State-level: Unit:3201 `press (s) (col row) : State × Array Cmd := update s (.mouse {...})`; V7Polish:19 press+release folded.
`release`: 6 defs - C1Lang:55, F1Round4:33, U9Bounds:20 (record literal, identical); P1PickMouse:23, W1Welcome:26, W2Session:25 (via `mouse`).
`click`: 13 defs:
- `click (c r) (b := .left) : List Event := [mouse .press c r b, mouse .release c r b]` x5: F3Round4:26, FRound4:21, FVRound4:23, M2Mouse:28, M3Menus:26.
- `click (c r) : List Event := [mouse .press c r, mouse .release c r]` x2: M1Dialogs:27, R6A3Find:33.
- `click (c r) : List Event := [press c r, release c r]` x2: P1PickMouse:24, W2Session:26.
- `[press c r b, release c r b]` W1Welcome:27; `[press c r b, mouse .release c r b]` W3Mru:22; `[press c r, mouse .release c r]` W5ThemeMouse:23; State-level C4Split:32.
`drag`/`tap`: `grep -nE 'def (drag|tap)\b' LeanTests/*.lean` -> 0 matches. `wheel`: W5ThemeMouse:24 only (1 def). `scroll` V3Chrome:261 is a test, not a helper.
Mouse-family totals: mouse 13, press 15, release 6, click 13 = 47 defs.

## A3. Temp dirs

Grep counts (all via `grep -c ... LeanTests/*.lean`):
- `createTempDir` 26 uses (IO.FS.createTempDir and Ideil.Rt.IO.createTempDir): B1Blueprint:76, B5Sorries:95, B6Scratch:118, B9Fresh:123 and :209 (Rt.IO), F12Round5:108 and :193, F1Round4:104, F3Round5:48/148/273/318, FAFixes:17, F5Fixes:113, FVRound4:44, Gui:263 and :320, GuiFeatures:32, Rt:137 (Rt.IO), T1Coverage:161, U3Menus:69, Unit:2206 (Rt.IO), :2865, :2881, W2Session:161, W1Welcome:68. (26 lines is the grep total; the list names 26 sites across 18 files.)
- Fixed or timestamped `/tmp` dirs: F2Round4:42 `s!"/tmp/ideil-f2r4-{← IO.monoNanosNow}"`; R6A3Find:149 `s!"/tmp/ideil-a3-search-{← IO.monoMsNow}"`; C4Split:123 fixed `"/tmp/ideil-c4-saveall"`.
- `$TMPDIR` reads: R6S5Resident:93, Unit:2712, W3Mru:174 (`(← IO.getEnv "TMPDIR").getD "/tmp"`).
- `IO.FS.createDirAll`: 22 uses in LeanTests (`grep -c createDirAll` summed).
- Cleanup: `removeDirAll` 21 (B1Blueprint, B5Sorries, B6Scratch, C4Split, F12Round5 x2, FAFixes, F3Round5 x5, GuiFeatures, Gui x2, R6A3Find, T1Coverage, U3Menus, W1Welcome, W3Mru (wrapped in `try ... catch _ => pure ()` at :182), W2Session); `Ideil.Rt.IO.removeAll` 8 (B9Fresh:204/224/241, F5Fixes:119, Rt:185, Unit:2212, Unit:2738 (try/catch)); `removeFile` 2.
- Sites with NO cleanup found (grep for remove* in file): F1Round4:104, FVRound4:44, F2Round4:42 (`tmpRoot`), Unit:2865, Unit:2881, R6S5Resident:93 (only reads TMPDIR; not verified whether it creates a dir), F3Round5 has 4 createTempDir and 5 removeDirAll (one removes a subdir at :55).
- Cleanup is inline at the end of each `run`; it is skipped if an earlier `check` throws (no `try/finally`, `withTempDir` etc.).
- Shared helper: none in LeanTests. `grep -rnE 'def (withTemp|tmpDir|mkTemp|withTmp|scratchDir|freshDir)' LeanTests Ideil IdeilSys IdeilNative` -> 0. The only existing helper is production code, `Ideil/Rt/IO.lean:239 partial def createTempDir` (`$TMPDIR` or `/tmp`, `ideil-<nanos>-<counter>`), plus `Ideil.Rt.IO.removeAll`. IO.FS.createTempDir is Lean core.

## A4. Check / assert helpers and runner structure

- `abbrev Check := String → Bool → String → IO Unit` is redefined in 53 files (`grep -c 'abbrev Check := String → Bool → String → IO Unit' LeanTests/*.lean` summed = 53, one per file). Files without their own: Engine, FeatureDump, Gui, Interp, Kernel, Rt, Unit (own `check` instead) and V5Polish, V6Pages, V7Polish (these `open V3Chrome`, which has `abbrev Check` at V3Chrome:14).
- 56 modules expose `def run (check : Check) : IO Unit` (`grep -c '^def run (check : Check)' LeanTests/*.lean` summed = 56; 53 define their own `Check` abbrev, V5/V6/V7 reuse V3Chrome's).
- Counter-style checkers (`IO.Ref`):
  - `structure Result where passed failed : Nat` + `def check (r : IO.Ref Result) (name) (ok) (detail := "")`: Gui:67/71, Engine:19/23 (the failure line differs: `{name} ({detail})` vs `{name}\n  {detail}`), Unit:29/33 (no `detail` argument).
  - Unit:583 `checkH (r : IO.Ref (Nat × Nat))` (tuple counter, same output as Gui's).
  - Rt.lean:46 `structure Tally`, used at Rt:57 and Rt:131.
- Entry points (`grep -nE '^(unsafe )?def main'`): Gui:89, Unit:3377, Engine:751, Rt:56, Kernel:27, FeatureDump:25 (IO Unit), Interp:33 (`unsafe def main (args)`). 6 `main` defs of IO UInt32 + FeatureDump.
- Aggregation: no Main/runner list file. `LeanTests/Gui.lean` `main` calls every module by hand: 56 lines of the form `X.run (fun n ok d => check r n ok d)` (`grep -cE '^\s+[A-Za-z0-9]+\.run \(fun n ok d' LeanTests/Gui.lean` = 56, lines 375-494). Each test module therefore needs: (1) its file, (2) a `lean_lib` stanza in lakefile.lean, (3) an import in Gui.lean (61 `import` lines in Gui.lean), (4) the call line. 12 modules are instead rooted in the single `lean_lib GuiFeatures` (lakefile.lean:549-551).
- Both Gui.lean:90-96 and Unit.lean:3378-3384 start `main` with the same 6 `Ideil.Project.X.disabled.set true` lines (Config, Tree.recent, ThemeFile, Session, ScratchFile, BlueprintCache) - exact duplicate block.

## A5. Fixture builders

Counts (`grep -nE "^\s*(private )?def NAME\b" LeanTests/*.lean | wc -l`): gui 20, tui 14, guiState 4, stateOf 2, stOf 2, st0 3, state 2, tdoc 6, doc 5, docAt 3, guiDocs 1. mkState/initState/withFile/stateWith: 0.
- `gui (cols := 140) (rows := 40) : State` build: `{ docs := #[...], cols, rows, isGui := true }` -> `tree := FileTree.ofRoot "/w" "/"`, `prefs sidebar := true` -> `.initTheme {}` -> `((s.withBar none (some "on")).withChrome (some "on")).ensureVisible`. Near-identical bodies in B1Blueprint:31, B3Web:25, B8Web:40 (B8 adds `blueprint := {...}`), B4Docs:28, B6Scratch:39, C1Lang:73, M1Dialogs:34, M3Menus:54, P1PickMouse:33, ... The literal `withBar none (some "on")).withChrome (some "on")` occurs 24 times (`grep -c` summed); `tree := FileTree.ofRoot "/w" "/"` appears in 13 files (B5Sorries, B4Docs x2, B1Blueprint, B9Fresh, B3Web, B6Scratch x2, B8Web, B7Ready, F12Round5, M3Menus, M2Mouse, M1Dialogs, V1Pixel).
- `guiState (st) (cols rows)`: C2Markdown:33 and C3Image:25 identical (chrome "off"); C4Split:38 same with "on"; F4Fixes:18 is a different (default-arg) builder.
- `tdoc`: F1Round4:30 and F2Round4:23 identical (`{ doc := { path := p }, buf := Buffer.ofString text }`, default "a\nb\nc"); F3Round4:27 and FRound4:23 identical (existed:=true, displayName, default "def a : Nat := 1\n"); T1Coverage:62 and W2Session:36 identical (default "a\nb\nc\nd").
- `docAt`: F4Fixes:15 and F5Fixes:18 identical; F3Fixes:20 adds `existed`.
- `doc`: M1Dialogs:30, M2Mouse:31, M3Menus:27, U9Bounds:22, Unit:2631 - 5 different bodies of the same idea (EditorDoc from path+text).
- `tui`: B4Docs:34, B5Sorries:43, B6Scratch:46, F2Round4:34, F3Round4:39, FRound4:33, M2Mouse:68, M3Menus:48, P1PickMouse:29, R6A3Find:36, R6D1Help:34, R6F1Fixes:98, R6M1Math:194, W3Mru:24 (14).
- `stateOf` Gui:83 and GuiFeatures:18 (identical signature `(text) (cols rows) : State`); `stOf` Unit:589 and Unit:2116.
- `write` helper (`private def write (p : System.FilePath) (t : String) : IO Unit`) only B9Fresh:41.

## B. lakefile.lean (573 lines)

### B1. `buildO`
`grep -c buildO lakefile.lean` = 35 lines = 34 calls (1 line is the comment at :212 "buildO puts flags after the input") = 33 `target ... := do` blocks + the `guiObj` helper (lakefile:301-306, body at :304). All use `buildO oFile srcJob #[] #[flags] "cc"`; every block is the same 3 lines (`oFile := pkg.buildDir / "c" / "X.o"`, `srcJob ← inputTextFile <| pkg.dir / "c" / "X.c|m"`, `buildO`). Grouped by flags (line = `target` line):
1. `-O2 -fPIC -Werror -fobjc-arc -I <leanInclude>` x9: ideil_gui_live_o:189, idle_o:223, webview_o:235, webview4_o:249, webeval_o:261, webtest_o:266, webview2_o:270, math_o:283, titlebar_o:320.
2. `-O2 -fPIC -Werror -I <leanInclude> -I <raylib>/include` x8: font_o:148, win_o:155, keys_o:162, mbtn_o:169, glyphs_o:201, image_o:275, imgmem_o:287, guiObj:304 (which also backs 7 more targets: ui, px, icons, tiles, shape, uitext, monotext = `grep -c 'guiObj pkg'` 7 at :309-318).
3. `-O2 -fPIC -Werror -fobjc-arc` (no -I) x7: inject_o:176, inject2_o:182, inject3_o:194, webview3_o:239, webfind_o:244, webview5_o:255, ct_o:324.
4. `-O2 -fPIC -Werror -I <leanInclude>` x3: term_o:13, pty_o:28, net_o:34.
5. `-O2 -fPIC -Werror -I <leanInclude> -I rl/include` (with `let rl ←` local) x2: ideil_gui_o:125, input_o:140 (differs from group 2 only by using the `rl` local).
6. `-O2 -fPIC -Werror -fobjc-arc -Wno-deprecated-declarations -I <leanInclude>` x2: menu_o:208, open_o:229.
7. singletons: ideil_sys_o:20 (`-Wno-deprecated-declarations -I`, no objc-arc); ideil_gui_main_o:134 (`-I raylib/include` only); ideil_gui_cocoa_o:217 (`-fobjc-arc -Wno-deprecated-declarations`, no -I).
Sum 9+8+7+3+2+2+3 = 34.
Targets without buildO: the 7 guiObj aliases (:309-318) and `ideil_gui_r6_a` (:296, a `buildStaticLib` of 6 objects, with the comment explaining the 32-entry `moreLinkObjs` literal limit).
`ideil_gui_math_o` and `ideil_gui_imgmem_o` are already special-cased in the r6 archive (:296-300).

### B2. Stanzas
`grep -c '^lean_lib' lakefile.lean` = 49; `grep -c '^lean_exe' lakefile.lean` = 12; `grep -c '^target'` = 41 (33 buildO + 7 guiObj + ideil_gui_r6_a); 1 `extern_lib` (:39), 1 `package`, 1 `require` (lean4lean).
lean_lib (49): production/support 5 - Ideil:48 (default), IdeilSys:84 (moreLeancArgs `-include c/ideil_mem.h`), IdeilNative:97, Corpus:101 (srcDir native-test), IdeilGui:121 (`globs := #[.andSubmodules IdeilGui]`). Test 44 (`grep -c 'roots := .*LeanTests' lakefile.lean` = 44): GuiFeatures:549 (roots = 12 modules: GuiFeatures, FAFixes, U3Menus, F1Fixes, U9Bounds, F2Fixes, F3Fixes, F4Fixes, F5Fixes, FVFixes, P1PickMouse, W1Welcome) plus 43 single-root libs of identical shape:
`/-- Round N X checks (`LeanTests/F.lean`, run by `ideil-gui-test`). -/` `lean_lib <Name>Tests where` `roots := #[`LeanTests.<File>]`
at :330-573: C3Tests, C1Tests, W3Tests, C2Tests, C4Tests, W2Tests, W5Tests, F1R4Tests, F2R4Tests, F3R4Tests, FR4Tests, FVR4Tests, V1Tests, V3Tests, V4Tests, V5Tests, V6Tests, V7Tests, R6A1bTests, V2Tests, B8Tests, B3Tests, B1Tests, B6Tests, B4Tests, B7Tests, B9Tests, F12Tests, F3R5Tests, R6M1Tests, R6M2Tests, R6F1Tests, R6S5Tests, M1Tests, M2Tests, M3Tests, B5Tests, O1Tests, R6A3Tests (2 roots: R6A3Regex, R6A3Find), R6A4Tests, R6D1Tests, T1Tests (:565), T1bTests (:571). Only what varies is the name and the root(s). Editing comments `-- A3 begin/end`, `-- V2 begin/end`, `-- D1 begin/end`, `-- WP5-T1 begin/end` are merge-conflict fences from parallel worktrees.
lean_exe (12): production - ideil:52 (`root Main`, supportInterpreter), ideil-engine:58 (`EngineMain`, supportInterpreter), ideil-gui:513 (IdeilGui.Main, supportInterpreter, moreLinkObjs/moreLinkArgs); tooling/bench - ideil-native:105, rt-test:90 (srcDir rt-test), ideil-features:559; tests - ideil-test:62 (LeanTests.Unit), ideil-engine-test:66 (Engine, supportInterpreter), ideil-kernel-test:71 (Kernel, supportInterpreter), ideil-rt-test:76 (Rt), ideil-interp-test:109 (Interp, supportInterpreter), ideil-gui-test:553 (LeanTests.Gui). Only `supportInterpreter := true` and `root` vary among the test exes.

### B3. Other repetition
- `moreLinkArgs` only once (:533, ideil-gui) - no repetition. `moreLeancArgs` once (:86).
- `extern_lib libideil_c` (:39-46) lists the four C objects by hand (term, sys, pty, net).
- `moreLinkObjs` in ideil-gui (:515-531) lists 31 targets by hand; every new C file needs: its `target`, an entry here, a mention in docs/PURITY.md (see scripts/purity-check.sh:46-47 which fails if a c/ file is not in the ledger and enforces < 100 lines).
- `-O2 -fPIC -Werror` appears in 34 flag arrays. The `raylibPrefix` call is spelled `(← raylibPrefix) ++ "/include"` or via `let rl ← raylibPrefix` (the latter in :125 and :140 only).

### B-x1. /Users/eric/Github/IDEIL-wt-x1 (branch wt-x1 at 44143e3, based on 689695e)
`diff lakefile.lean` ours vs x1: only difference is that x1 lacks the `lean_lib R6F1Tests` stanza (ours :453-456) - because wt-x1 predates F-1 (merge-base 689695e). Relative to the shared base 689695e, x1 changes NO lakefile lines. Its script changes (`git diff 689695e HEAD --stat -- scripts lakefile.lean tests`): new `scripts/crashdump-check.sh` (111 lines), `scripts/crashpad-off.sh` (18), `scripts/crashpad_off.py` (73); one added line `source "$(dirname "${BASH_SOURCE[0]}")/crashpad-off.sh"  # round 6 X1 ...` in bundle-app.sh, gui-drive.sh, gui-regress.sh, gui-smoke.sh, mac-menu-check.sh, mac-smoke.sh, mathlib-check.sh, preflight.sh, v3-shots.sh, tests/engine/run.sh, tests/engine/watchdog.sh; qa.sh gets 5 lines (source + crashdump before/after snapshot, `crashdump-selftest` and `crashdump` stages); tests/pty/harness_py.py +7. It would merge cleanly with scripts here except where our F-1 commits touch the same files (qa.sh, mac-menu-check.sh, bundle-app.sh, gui-*.sh were also changed by F-1: not diffed line by line).

## C. c/ directory (44 files: 23 .c, 19 .m, 2 .h; `cat c/* | wc -l` = 3351 lines)

### C1. Files, line counts, purpose
(`wc -l c/*`; every file < 100 lines per docs/PURITY.md; header comment gives purpose)
.c: ideil_aeguard 31 (test-launch Apple Event guard, not linked into products); ideil_gui 94 (raylib shim: draw cells, main entry points); ideil_gui_font 90 (fonts, fallbacks, metrics, zoom); ideil_gui_glyphs 79 (on-demand fallback glyph pages: CJK, Hangul, subscripts); ideil_gui_icons 48 (Codicon draw); ideil_gui_image 79 (image tabs: texture LRU, replay of images); ideil_gui_imgmem 89 (keyed RGBA bitmaps in memory + keyed draws, 64 MB LRU); ideil_gui_input 76 (mouse, pointer, clipboard, title, DPI); ideil_gui_keys 59 (GLFW char/key hooks, 16-char queue); ideil_gui_main 97 (main-thread trampoline, `ideil_gui_on_main`, stderr log); ideil_gui_mbtn 70 (GLFW mouse button/scroll hooks); ideil_gui_monotext 47 (editor glyphs from CoreText atlas); ideil_gui_px 82 (pixel chrome op store/replay); ideil_gui_shape 61 (anti-aliased rounded rectangles); ideil_gui_tiles 57 (composed canvas tile by tile); ideil_gui_ui 99 (UI font loading, Codicon/ttf parse); ideil_gui_uitext 98 (UI text glyph atlas); ideil_gui_win 92 (window state, cell size, canvas PNG, globals); ideil_net 60 (loopback TCP listen/accept); ideil_pty 78 (pseudo-terminal spawn/resize/poll); ideil_rt_glue 58 (rt-test link glue for allocator exports, not in IDE); ideil_sys 99 (POSIX file/process/clock wrappers); ideil_term 99 (termios/raw mode, signals).
.m: ideil_gui_cocoa 83 (app start-up, PATH, toolchain check); ideil_gui_ct 91 (CoreText UI glyph raster); ideil_gui_idle 35 (idle wait/wake); ideil_gui_inject 98 / inject2 30 / inject3 96 (in-process test input, 3 parts); ideil_gui_live 76 (live resize); ideil_gui_math 99 (KaTeX offscreen WKWebView renderer); ideil_gui_menu 99 (menu bar); ideil_gui_open 82 (Open panel, documents sent to app); ideil_gui_titlebar 96 (unified title bar); ideil_gui_webeval 22 (run script in tab); ideil_gui_webfind 77 (find in page); ideil_gui_webtest 72 (scripted-GUI page queries); ideil_gui_webview 87 / webview2 90 / webview3 91 / webview4 67 / webview5 68 (web tabs in 5 parts: views/store/push, detach windows, host view+key, data store/failure page, navigation delegate).
.h: ideil_gui.h 78 (shared decls, `MAIN` macro, `ideil_gui_dpi`); ideil_mem.h 72 (memory intrinsics, force-included).
Observation: files are split into numbered parts (inject/2/3, webview/2..5) to stay under the 100-line limit, so each part re-declares what it needs from its siblings (C2 below).

### C2. Duplicated code across files
(All greps run in c/.)
1. `void ideil_gui_on_main(void (^b)(void));` prototype re-declared in 14 .m files because raylib.h and AppKit clash and ideil_gui.h cannot be included: idle:10, live:20, inject:19, titlebar:15, math:12, webview:14, webeval:11, webview2:12, inject3:23, inject2:12, menu:20, open:22, webtest:16, webview4:21 (the other two hits are the definition ideil_gui_main.c:49 and ideil_gui.h:11, where `#define MAIN(...) ideil_gui_on_main(^{ __VA_ARGS__ })` is :12). `grep -cE '^\s*void ideil_gui_on_main\(void' *` totals 16.
2. Other re-declared prototypes: `ideil_webview_push(NSString*, long, NSString*)` x5 (def webview.m:17; copies webview2:13, webview3:12, webview4:22, webview5:14, webtest:17 - 6 files total); `ideil_gui_wake` x3 copies (main.c:35, math.m:12, live.m:22, webview.m:15; def idle.m:24); `ideil_webview_get(long)` 3 copies (webtest:18, webeval:12, webview2:15; def webview.m:28); `ideil_webview_main` 3 copies (webview2:14, webtest:19, webview4:23, math.m:12; def webview.m:25); `ideil_webview_host(long)` 3 copies (webview2:17, webview.m:22, webview4:20; def webview3.m:64); `GetWindowHandle` raylib proto x5 (inject2:13, inject:20, inject3:24, live:23, titlebar:16); `ideil_ct_set_font`/`ideil_ct_metrics` 2 copies each.
3. `(__bridge NSWindow *)GetWindowHandle()` cast: inject2:17, inject:35, :40, :58, inject3:30 (as `static NSWindow *win(void)`), live:48, titlebar:42, :81. Only inject3.m has a helper.
4. IDEIL_GUI_SCALE parsing: ideil_gui.h:75 `ideil_gui_dpi()` (`e[0]=='1' && !e[1]`) vs ideil_gui.c:13 (same test inline, `sc[0] == '1' && !sc[1]`) vs ideil_gui_math.m:22 `scaleNow()` (`!strcmp(e, "1")`). Same condition, 3 spellings.
5. LRU caches: ideil_gui_image.c:27-38 `texture()` (8 slots, `used` tick, `g_tick`, strcmp key, UnloadTexture on evict, `snprintf(path)`) and ideil_gui_imgmem.c:24-32 `find/drop/lru` (2048 slots, same `used = ++g_tick` scheme, `snprintf(key)`, 64 MB byte cap). Both also run `SetTextureFilter(BILINEAR); SetTextureWrap(CLAMP)` after upload (image.c:36, imgmem.c:67). Bodies not identical but the same pattern; both declare their own `static unsigned g_tick`.
6. Image rect math: image.c:47 `pt ? (Rectangle){x,y,w,h} : (Rectangle){x*cw,y*ch,w*cw,h*ch}` vs imgmem.c:69-71 (same expression twice, for the draw rect and the clip rect); both test `flags & 0x8000` for the points bit.
7. Event-queue drain to Lean array: webview.m:80-86 `ideil_gui_webview_poll` (`lean_array_push(a, lean_mk_string(e.UTF8String))` over `g_evs` inside `@synchronized`) vs math.m:95-98 `ideil_gui_math_poll` (same loop over `g_res`, via `ideil_gui_on_main`). Producer side: webview.m:17-19 `ideil_webview_push` (`stringWithFormat:@"%@\t%ld\t%@"`, cap 64, `ideil_gui_wake()`) vs math.m:17-20 `push` (`\t`-joined line, newline sanitising, `ideil_gui_wake()`). Same tab-separated-line protocol, two copies.
8. Tab/newline sanitising of a string for the line protocol: webtest.m:22-27 `answer()` (replace \t, \n with space, cap 2000) and math.m:18 (newline -> space); webview4.m:29 `esc()` is HTML escaping (different purpose, only one copy).
9. NSPoint conversion `[v convertPoint:NSMakePoint(x, v.isFlipped ? y : v.bounds.size.height - y) toView:nil]`: inject.m:61 and inject3.m:73 identical.
10. `lean_io_result_mk_ok(lean_box(0))` literal: 45 occurrences across 18 files (grep above): gui.c 5, gui_win.c 5, gui_px.c 4, gui_webview.m 4, gui_webview2.m 4, gui_input.c 3, gui_tiles.c 3, term.c 3, plus 10 files with 1-2. No helper macro (`MAIN` exists only for the dispatch). `lean_io_result_mk_ok` total 26 files, 3 files use io error: ideil_sys.c, ideil_pty.c, ideil_net.c (net.c:15 `static lean_obj_res fail(int fd)`; sys.c:44 `stat4`).
11. `lean_mk_string` 5 files (input.c, sys.c x2, math.m, open.m x2, webview.m); `UTF8String` conversions are scattered, no shared NSString<->char* helper: cocoa.m:20/31/36, webview.m:83, math.m:42/90/97, open.m:48, webtest.m:67.
12. Colour packing: no shared helper; C code uses raylib `GetColor(p->color)` (px.c:61, gui.c:41-42, win.c:13, :73); math.m:91 hand-unpacks `rgba >> 24, (rgba >> 16) & 255, ...` once. No other rgba packing/unpacking duplicates found (`grep -nE '>> *24|>> *16\) *& *(0x)?[fF]{2}'` -> 2 hits).
13. Logging: ad-hoc `fprintf(stderr, ...)` in cocoa.m:36, inject.m:62, inject2.m:27, inject3.m:40/75, live.m:49, rt_glue.c:54-57; `NSLog` in webfind.m:66 and webeval.m:18 (both guarded by `getenv("IDEIL_WEB_TRACE")`, identical `if (e && getenv("IDEIL_WEB_TRACE")) NSLog(...)`). Only ideil_gui_main.c:23 has real log redirection.
14. `#ifdef __APPLE__` wrappers: 37 of 44 files; files without it: rt_glue.c, net.c, pty.c, gui_ct.m, term.c.
15. `snprintf(x->path/key, sizeof, "%s", s)` x4 (image.c:21, :34; imgmem.c:43, :55).
16. Window/webview lookup: `g_views[@(i)]` inline 6 times in webview.m (:35, :41, :59, :63, :68, :74) next to `ideil_webview_get` (:28), which other files use. No window lookup duplicate beyond item 3.
17. No title bar/menu duplication found: titlebar.m and menu.m share only the on_main prototype (item 1) and `@autoreleasepool` dispatch idiom `ideil_gui_on_main(^{ @autoreleasepool {` (menu:69, open:28, math:75/88, webtest:47, webview:48, webview2:33/81, webeval:15 - 8 sites).

### C3. Externs
- `grep -rn '@\[extern' Ideil IdeilGui IdeilNative IdeilSys *.lean | wc -l` = 115 lines, of which 4 are doc-comment mentions (Ideil/Rt/Interp/Prim.lean:6, IdeilSys/Mem.lean:4 and :9, lakefile.lean:81); 111 real `@[extern "name"]` declarations.
- Declared in more than one Lean file: 0 (111 distinct names, no repeats; script: extern strings grouped by name).
- Extern with no C function definition in c/: 0 (script matched each name against `LEAN_EXPORT` defs and any C function definition in c/*.c *.m *.h).
- `LEAN_EXPORT` ideil_* functions in c/*.c/*.m: 94; ones without a Lean `extern` of the same name: 0 printed.

## D. scripts/*.sh and *.py (22 .sh, 6 .py, mac-drive.js)

- No lock handling is implemented in scripts: `grep -rn 'mkdir /tmp\|until mkdir\|rmdir /tmp\|flock' scripts tests` -> only a comment at scripts/v3-shots.sh:10 ("Take the GUI lock first ... until mkdir /tmp/ideil-gui.lock ...; rmdir after") and "needs the GUI lock held by the caller" comments in tests/gui/a4_live_check.sh:10, a3_firstclick_check.sh:11, mac_tap_check.sh:9. 4 mentions, 0 implementations.
- `set -u` is the only header in 17 scripts, `set -eu` in 2 (bundle-app.sh:32, docs-build.sh:25), `set -euo pipefail` in 2 (bootstrap.sh:4, sys-purity.sh:22). 20 scripts have a `set -` line (`grep -cE '^set -[eu]'`).
- repo-root idiom `root="$(cd "$(dirname "$0")/.." && pwd)"`: 13 scripts but under 4 variable names: `root` (bundle-app:33, docs-build:26, gui-drive:18, feature-coverage:11, gui-regress:17, gui-session-check:13, purity-check:11, gui-smoke:13, v3-shots:12), `HERE` (bootstrap:6, mathlib-check:24, preflight:7, qa:8), `ROOT` (mac-smoke:19), `here` (brand-check:18, mac-menu-check:15, mac-drive:48; mac-menu-check:16 derives root from it); sys-purity.sh:23 uses a bare `cd`. Python: `ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))` x3 (feature-coverage.py:32, gen-vt-fixtures.py:28, gen-theme-vscode.py:32).
- env.sh sourcing: 7 scripts source scripts/env.sh in 4 spellings (`source scripts/env.sh`: docs-build:29, bundle-app:36, mac-smoke:22; `[ -f ] && . scripts/env.sh`: preflight:16; `source "$HERE/scripts/env.sh"`: mathlib-check:26, qa:11; `if [ -f ]; then source`: sys-purity:24). Re-implemented PATH for elan without env.sh: `export PATH="$HOME/.elan/bin:$PATH"` in bootstrap.sh:12, gui-drive.sh:24, v3-shots.sh:17, tests/gui/golden.sh:23; `~/.elan/bin/lake` hardcoded in docs-build.sh:61/70 and feature-coverage.sh:13. scripts/env.sh is 19 lines.
- Isolation env block (IDEIL_RECOVERY/RECENT/CONFIG/SESSION/THEME/GIT/CHROME/SCRATCH_HISTORY=off ...): 4 scripts + 7 tests/gui scripts have a hand-written copy: scripts/gui-drive.sh:49 (TRASH, RECOVERY, RECENT, CONFIG, THEME, GIT, CHROME=off, GUI_NO_DIALOGS=1, SESSION, SCRATCH_HISTORY), scripts/v3-shots.sh:26-27 (RECOVERY, RECENT, CONFIG="$cfg", THEME, GIT, CHROME=on, ENGINE=off, GUI_NO_DIALOGS, SESSION, SCRATCH_HISTORY, GUI_STDERR), scripts/bundle-app.sh:140 and scripts/mac-menu-check.sh:35 (`--env` form for `open -n`: RECOVERY, CONFIG, SESSION, RECENT [+ QUIT_MS]), scripts/gui-session-check.sh:22 (`IDEIL_CHROME=on IDEIL_ENGINE=off IDEIL_SESSION=$sessions`); tests/gui/{a4_live_check:18, a3_firstclick_check:20, mac_lights_check:13, mac_qa6_a04_a08:14, idle_cpu:15, mac_tap_check:17, golden:29}.sh contain `IDEIL_RECENT=`. Total `IDEIL_RECENT=` hits = 11 (`grep -rnE 'IDEIL_RECENT=' scripts tests`), `IDEIL_CONFIG=` 17 incl. scenario .txt/README.
- gui-smoke.sh duplication: 40 lines of `res="$(GUI_DRIVE_OUT="$out" GUI_DRIVE_TIMEOUT="${GUI_SMOKE_TIMEOUT:-60}" ... bash scripts/gui-drive.sh ...)"` (`grep -c 'GUI_DRIVE_OUT="\$out"' scripts/gui-smoke.sh` = 40); 16 `mktemp -d /tmp/ideil-<name>.XXXXXX` workdirs (gui-smoke.sh:45, 47, 55, 63, 74, 84, 93, 107, 116, 124, 139, 151, 160, 212, 213, 219) with 17 `rm -rf` cleanups; no `trap`. `tests/fixtures/blueprint/mkproj.sh` is invoked at :63, :124, :139, :160, :219. IDEIL_WEB_TRACE appears on 10 lines of gui-smoke.sh.
- mktemp use elsewhere: brand-check:85, gui-session-check:17, bundle-app:135/165/171, mac-menu-check:32, mac-smoke:82, home-leak-check:6, v3-shots:20, sys-purity:59 (no /tmp prefix), gui-drive:31 (uses GUI_DRIVE_WORK else mktemp). `trap` for cleanup: only feature-coverage.sh:17 (`trap 'rm -f "$dump"' EXIT`) and bootstrap.sh (comment text); every other script cleans with plain `rm -rf` (10 scripts, 28 `rm -rf`) so an abort leaves /tmp dirs.
- Pass/fail counters, 8 hand-written copies: `fail=0 ... fail=1` in bundle-app:137, docs-build:76 (6 hits), gui-regress:24 (8), mac-menu-check:40 (`step()` at :41), purity-check:14 (7), sys-purity:72; `FAILS=0` mac-smoke:29/33; `PASS=0; WARN=0; FAIL=0` + `ok()/warn()/bad()` preflight:9-12; mac-drive:275-279 `fails=0`, `want_ok`/`want_no`. Output convention `FAIL <name>: <why>` in gui-regress (6 sites), purity-check (5), docs-build (6).
- Python: all 6 py scripts `import os, sys` (+ subprocess in gen-vt-fixtures); the ROOT line repeated 3x (above); no common module.
- caffeinate: only checked (not run) in preflight.sh:21-22.
