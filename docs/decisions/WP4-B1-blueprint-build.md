# WP4-B1: blueprint build + serve + build cancel (round 4)

Contract: `docs/PLAN-4.md` "Blueprint and tools", B1 row and B-common; design
`docs/plan4/b-blueprint-web-tools.md` §1–2.

## What landed

- `Ideil/Project/BuildKind.lean` (new, no imports): `BuildKind | lake | blueprint | blueprintServe`
  and `isBlueprintProgress` (so the UI core's `BuildPanel` can name them without importing the
  runner, which pulls in `Lean.Util.Path` through `Workspace`).
- `Ideil/Project/Build.lean`: `Run` gains `url`, `kind`, `child?`; `startWith ws kind sub` (`start`
  is a wrapper), `vbpArgs`, `parsePreviewUrl?`, `urlPort?`, `Run.cancel`, `Snapshot.url?`; the pump
  sets `url` on the `Preview URL:` line.
- `Ideil/Project/Workspace.lean`: `BlueprintInfo {root mainFile outDir}`, `Workspace.blueprint?`
  (through `Ideil.Rt.IO`, so no new `IO.FS` call site).
- `Ideil/UI/BlueprintState.lean` (new, pure): `BlueprintOp`, `BlueprintUpdate`, `BlueprintState`
  (`apply`, `statusWord`, `statusItem`).
- `State.lean` (`-- B1` blocks): `Cmd.blueprint op`, `EngineUpdate.blueprint`, `State.blueprint`,
  one `applyEngineUpdate` line.
- `Ideil/UI/RunBlueprint.lean`: the eight commands, `blueprintKick` (a pending open fires when the
  URL arrives; one `update` line after `comparatorKick`).
- `EngineBridge`: `Shared.blueprintInfo/serve`, `onBlueprint`, `blueprintPoll` (detection once per
  base path, server / build mirror, `outExists` on detection and when a blueprint build ends),
  `displayRun` (poll 4c shows the newer of the build slot and the server), `onQuit` cancels the
  server and the build before `killAll`, `offHooks`.
- B-common: `Panel.PanelButton`, `Panel.buttons/buttonCols/buttonAt/buttonRows/drawButtons`; body row 0
  in accent; `RunPanel.panelButtonAt?`, `p4Mouse` hit, `panelBody` and the list-row click offset;
  `shapeAt` hand; macOS menu `Blueprint` (Build, Build and Serve, Stop Server | Open, Open in Web
  View, Open in Browser | Work Queue) between Go and Window, View gains `Cancel Build`;
  `mac-menu-check.sh` bar list; `U3Menus` expected bar.
- Status item: GUI / chrome bar `§ blueprint` (`… :8123` serving, `…` while a build or a server
  without URL runs) after the problem counts in `Chrome.statusLeft`; plain bar ` | blueprint` after
  the git part (dropped first when it does not fit). Clickable in both modes
  (`StatusHit.blueprint` → `blueprintOpenBrowser`).

## Deviations

1. **`§` instead of `📘`.** The GUI cannot draw colour emoji (`c/ideil_gui_glyphs.c`: Apple Color
   Emoji is an sbix `.ttc`, stb_truetype shows `?`), and `📘` is two cells wide while the status
   hit test counts codepoints. `§` is one cell in every font in use.
2. **`IDEIL_ENGINE=off` gets hooks.** `Main.lean` / `IdeilGui/Main.lean` used `{}` hooks with the
   engine off, so the plan's fake-toolchain recipe (`env IDEIL_ENGINE=off`) could never reach a
   bridge. Off mode now gets `EngineBridge.offHooks`: `onBlueprint`, a poll that only mirrors the
   blueprint and the Build tab's run, `onQuit` (cancel + kill descendants). `onBuild` stays a no-op
   there, so existing off-mode behaviour is unchanged.
3. **The blueprint mirror is a wrapper around `poll`** (`hooks.poll = poll ++ blueprintPoll`), not
   lines inside step 4c: `pollNoEngine` returns before 4c, and the blueprint state must update on a
   Markdown or Welcome tab too. With no engine the wrapper also mirrors the Build tab's run (a lake
   build on a no-engine tab showed nothing before). Step 4c itself changed one token
   (`displayRun` instead of `sh.build`).
4. **`Panel.buttons` takes `buildRunning : Bool := false`** (the `[Cancel]` depends on the run;
   B5/B6 buttons ignore it).
5. **`p4Mouse` takes an optional `run?`** (the button's command needs `Command.run`, defined after
   `RunPanel`); the `Update.lean` call passes `Command.run`.
6. **`IDEIL_OPEN_URL=off`** (new env, set by `gui-drive.sh` and the pty harness): `Cmd.openUrl`
   prints `open-url <url>` to stderr instead of starting a browser, so the mouse script can click
   the status item (serve + open) and the check can assert the URL.
7. **Build: Cancel cancels what the Build tab shows** (the build slot, or a server that is the newer
   run); while serving `[Cancel]` stays on the Build tab and stops the server.
8. **`Run.cancel` claims the exit code first** (130) so the waiter task never reports the SIGTERM
   status (143); the `cancelled` line follows the kills. Runs in a task from `onBlueprint` (it waits
   300 ms between SIGTERM and SIGKILL); `onQuit` waits for it.
9. `BlueprintState` has `outDir` (for the `Blueprint: Open` placeholder message) and no `page?`
   (B2 adds it).

## Hook points for later packages

- **B3** (web window, merged before acceptance): `State.blueprintOpenWeb` sends
  `.io (.webOpen url "Blueprint")` when serving, else `serveThenOpen (web := true)`
  (`pendingOpen := some (false, true)`), and `blueprintKick` sends the web job when that flag is set
  (the terminal's `webOpen` falls back to the browser).
- **B2** (reader tab): `State.blueprintOpen` is the placeholder; `pendingOpen.1` is the "open the tab"
  flag; switch `StatusHit.blueprint` in `RunChrome.mouse` to `.blueprintOpen`; add `page?` to
  `BlueprintState`. `BlueprintUpdate.outExists?` is sent on detection and when a blueprint build
  ends.
- **B5**: append `Sorry Tracker` / `Scratchpad` to the `Blueprint` menu; `Panel.buttons` arms for
  `workQueue` / `sorries` / `scratch`; replace `State.blueprintWorkQueue`.
