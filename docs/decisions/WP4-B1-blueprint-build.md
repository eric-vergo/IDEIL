# WP4-B1: blueprint build + serve + cancel

Round 4, package B1 (`docs/PLAN-4.md` "B1 build + serve + cancel" and "Shared (B-common)"; design in
`docs/plan4/b-blueprint-web-tools.md` sections 1 and 2). Status: `docs/status/WP4-B1.md`.

## What landed

* `Ideil/Project/Build.lean`: `BuildKind | lake | blueprint | blueprintServe`, `vbpArgs`,
  `parsePreviewUrl?`, `previewPort?`, `isBlueprintProgress`, `Snapshot.url?`, `Run.kind / child? / url /
  cancelled`, `Run.message` (a finished synthetic run), `Run.cancel`, `startWith ws kind sub` (`start` is
  `startWith ws .lake (vbpArgs .lake ++ args)`); the pump sets `Run.url` from a `Preview URL:` line.
* `Ideil/Project/Workspace.lean`: `BlueprintInfo {root mainFile outDir}`, `blueprintOutDir`,
  `Workspace.blueprint?` (BlueprintMain.lean / VbpMain.lean / `blueprint/` / `"VersoBlueprint"` in the
  manifest; `Ideil.Rt.IO` only, no new runtime-IO hits).
* `Ideil/UI/State.lean` (append-only blocks): `BlueprintOp`, `Cmd.blueprint op`, `BlueprintUpdate`,
  `BlueprintPending`, `BlueprintState` (+ `apply`, `port?`), `EngineUpdate.blueprint`, `State.blueprint`,
  one line in `applyEngineUpdate`.
* `Ideil/UI/RunBlueprint.lean`: the seven commands, `pendingReady` / `firePending` (hooked on `.tick` in
  `Update.updateCore`), messages. `Ideil/UI/EngineBridge.lean`: `Shared.blueprintInfo / blueprintRoot /
  serve`, `Local.bpSent / bpOutExists / bpWasBuilding`, `blueprintWs`, `onBlueprint`, `pollBuild`,
  `pollBlueprint`, `onQuit` cancels the server and the build, `hooks.onBlueprint`.
* B-common: `Panel.PanelButton / buttons / buttonRows / buttonCells / buttonAt`, the row drawn in
  `th.accent` (bold) as body row 0, the Build body shifted down, `panelBody` / `panelView` shorter by the
  row, the click in `RunChrome.mouse` (`.panel` arm), the hand (`RunChrome.panelRowButton`,
  `IdeilGui.shapeAt`). `Blueprint` menu (Build, Build and Serve, Stop Server | Open, Open in Web View, Open
  in Browser) between Go and Window; View gains `Cancel Build` after `Build Project`.
* Status item: GUI `Chrome.statusLeft` appends `▤ blueprint`, `▤ blueprint ⟳` (building), `▤ blueprint :…`
  (serve starting), `▤ blueprint :8123` (served); TUI `statusPlain` appends ` | blueprint [:port]` after the
  language part when it fits. Both click to `Blueprint: Open` (`StatusHit.blueprint`).
* `BuildData.kind`; summaries `vbp build: running 1.2 s` / `vbp build: exit 130 in 7.4 s, 1 error` /
  `vbp serve: serving :8123`; `Blueprint: …` progress lines dimmed; the Build header says
  `([Cancel] stops, Esc hides)` while running.

## Deviations from the contract (and why)

1. **Status glyph `▤`, not `📘`.** The GUI font (and the glyph fallback) renders U+1F4D8 as `?` (seen in the
   first gui-drive shot), and it is a wide (2-cell) glyph, which shifts every cell right of it against the
   codepoint-based status hit tests and the bar's fit. `▤` (U+25A4, narrow) renders. The width-aware code
   written for the emoji stays: `RunChrome.statusHit` converts the mouse cell to a codepoint index
   (`Ideil.Term.listColAtWidth`), `View.fitStatus` / `statusChrome` measure cells (`listWidth`), so a wide
   glyph in a file name no longer misplaces the `Ln, Col` / `⊗` hits either.
2. **`Panel.buttons (t) (running : Bool := false)`** and `buttonAt t running col`: the Build tab's `[Cancel]`
   exists only while a run is in progress, so the pure table needs that flag (the contract wrote
   `PanelTab → Array PanelButton`). B5/B6 pass `false` or ignore it for `[Refresh]` / `[Run] [Clear] [History]`.
3. **`pendingOpen : Option BlueprintPending {tab web browser}`** instead of `Option (Bool × Bool)`: `Open in
   Browser` with no server running also serves first and opens the browser when the URL lands (the pair
   had no slot for it). **`page?` is not in `BlueprintState`**: `BlueprintPage` is B2's type; B2 appends the
   field.
4. **`Ideil.UI.BuildKind` mirrors `Ideil.Project.BuildKind`.** `Ideil/UI/BuildPanel.lean` (UI core) cannot
   import `Ideil/Project/*` (`Workspace.lean` imports `Lean.Util.Path`; the UI core stays free of `Lean.*`).
   `EngineBridge.buildData` converts.
5. **The button click is in `RunChrome.mouse`, not `p4Mouse`.** Running a `Command` needs `Command.run`
   (`Ideil/UI/Run.lean`), which `RunPanel.lean` cannot import (cycle); `RunChrome.mouse` already takes `run`
   as a parameter and runs before `p4Mouse` in `updateCore`. `p4Mouse` is unchanged (list tabs have no
   buttons yet; `panelBody` subtracts the row).
6. **Build output for tabs without an engine.** `poll` returned `pollNoEngine` early, so a Markdown or
   read-only tab never saw the Build panel update (pre-existing) and would not see the blueprint mirror. The
   4c block is now `pollBuild` (shared) and `pollBlueprint`, both run on the no-engine path too.
7. **The serve run also sits in the build slot when nothing builds**, so the Build panel shows its progress
   and `Preview URL` (the design wanted the server's lines only while it starts; one `Run` in two refs is
   simpler and the running summary `vbp serve: serving :8123` says what it is). `Blueprint: Build` while
   serving takes the slot back (the server keeps running in `Shared.serve`); `[Cancel]` / `Build: Cancel` on
   a serve run in the slot stops the server (`cancelled`, exit 130).
8. **`Run.cancel` stops the child first (SIGSTOP), then lists its descendants, SIGTERMs them and the child,
   SIGCONTs the child; SIGKILL 300 ms later in a task if the run has not ended.** The pty test found the
   race: `pgrep -P` ran while the fake `lake` was forking its grandchild, which survived. Exit 130 and the
   `cancelled` line are written by the waiter task once the pipes drained (`Run.cancelled` flag), never
   from the UI thread.
9. **The workspace of a blueprint operation** is the open folder's Lake workspace (`State.tree.root`), else
   the active document's (`EngineBridge.blueprintWs`); `lake build` (F7) keeps using the document's.
   Detection (`Workspace.blueprint?`) runs once per root change (W1's workspace switch re-detects).
10. **Tests.** The pty check is `tests/pty/test_b1.py` (Python: it checks processes with `pgrep`), not a
    scenario `87_blueprint_build.txt`. It runs with `IDEIL_ENGINE=embedded`: the design assumed
    `IDEIL_ENGINE=off`, but `Main.lean` builds no engine bridge then (`hooks = {}`), so no build hook exists.
    The fake toolchain is `tests/fixtures/blueprint/{fake-lake.sh,mkproj.sh,A.lean}` (shared with
    `scripts/gui-smoke.sh` r12; documented in `tests/scenarios/README.md`). The fake server and the fake
    slow build are python3 grandchildren tagged with `IDEIL_B1_TAG`, so the tests kill and look for only
    their own processes.
11. **Test knobs**: `IDEIL_OPEN_URL=<program>` makes `App.openUrl` run that program instead of
    `/usr/bin/open` (the mouse script's `Open in Browser` must not open Safari); `IDEIL_BUILD_TRACE=1` logs
    what `Run.cancel` found (stderr). `Ideil.Rt.IO.killAll` gained a `sig` argument (default 9).
12. `Blueprint: Open in Web View` is `guiOnly` (B-common), so the terminal palette hides it; a pending web
    open in the terminal still goes through `webOpen` → `unsupported` → the browser (B3's fallback). The
    header hint `([Cancel] stops, Esc hides)` applies to the terminal too (SGR mouse).

## Open items

* `Blueprint: Open` shows `blueprint built: <outDir>` until B2 opens the reader tab (`RunBlueprint.openBlueprint`
  and `firePending`, marked `B2`).
* The Blueprint menu's `Work Queue / Sorry Tracker / Scratchpad` items are B5/B6's (the menu ends after
  `Open in Browser`; `U3Menus` pins the bar list `IDEIL, File, Edit, View, Go, Blueprint, Window`).
* The plain (TUI) status bar drops ` | blueprint` first when the bar is full (120 columns with a long check
  label): the palette still reaches every command.
