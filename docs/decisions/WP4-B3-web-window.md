# WP4-B3: the native web window (GUI only)

Round 4, package B3 (`docs/PLAN-4.md` "B3 web window (GUI)", design in
`docs/plan4/b-blueprint-web-tools.md` section 4). Generic: it works without B1 (blueprint serve) and
has its own entry point, **View ▸ Open URL in Web View…** (`Command.openUrlInWebView`).

## What landed

* `c/ideil_gui_web.m` (99 lines, ARC, `#ifdef __APPLE__`; PURITY row): one `NSWindow` (identifier
  `ideil.web`, `releasedWhenClosed = NO`, kept and reused) with a 24-pt strip of `NSButton`s
  `◀ ▶ ⟳` (targets: the `WKWebView`'s `goBack:` / `goForward:` / `reload:`) and `Lean`, over a
  `WKWebView`. `IdeilWebDelegate` queues `kind\targ` lines (at most 16, `@synchronized`), drained each
  frame by `ideil_gui_web_poll`; each push calls `ideil_gui_wake` so the idle peek returns at once.
  Events: `nav <url>` (main-frame navigations only), `done <url>`, `fail <url>` (not for cancels),
  `jump <url>` (the Lean button: the page URL; a `lean:` / `ideil:` link, which is cancelled),
  `closed <x y w h>` (red button, Cmd-W, or `ideil_gui_web_close`). `target=_blank` / `window.open`
  load in the same view. `file://` URLs get `loadFileURL:allowingReadAccessToURL:` (the directory).
* Placement: a saved frame (Cocoa points, bottom-left origin) is used when it intersects a screen;
  else beside the main window (right edge + 8, 75 % of its width, at least 640), clamped into the
  screen's visible frame (on a laptop screen it overlaps the main window's right part).
* Lean: `Backend.webOpen/webLoad/webClose/webPoll/webFrame` (defaults no-op), Raylib externs, the stub
  logs `web open <url>` / `web load <url>` / `web close` (and queues `closed`), `webRef` feeds
  `webPoll`. `App.WebOps`, `Platform.web : Option WebOps := none` (the GUI's `platformOf` sets it).
  `AppJob.webOpen url title | webLoad url | webClose` (appended), `AppMsg.webEvent kind url`,
  `State.web : WebState {isOpen, url, frame?, testUrl}`, `UIConfig.webFrame` (`webFrame = x y w h`,
  written only when set, a zero size is skipped), `Loop.readInput` appends `webEventOf` of each polled
  line, `present` waits 16 ms instead of 100 ms while `st.web.isOpen`.
* `Ideil/UI/RunWeb.lean`: `openUrlInWebView` (prompt prefilled `https://`, or `IDEIL_WEB_TEST_URL`;
  `normalize`: a path → `file://`, a bare host → `https://`), `closeWebView`, `State.webMsg`,
  `RunWeb.jumpHook` (returns `none`; B2 fills it), `RunWeb.unsupportedMsg`.
* Cmd-W: `c/ideil_gui_menu.m`'s `-fire:` guard only looked at `keyWindow != mainWindow`; a key web
  window is also the **main** window (a titled `NSWindow`), so Cmd-W reached Lean and closed the editor
  tab. The guard now also matches the identifier `ideil.web` (closes it on Cmd-W) and lets Cmd-Q
  through from the web window (it quits as from the editor). Other menu keys typed in the web window
  stay there (Cmd-C in a page: use the page's context menu; noted as a limit).
* After the web window closes (any path) the editor window is made key again (found in real input:
  otherwise typing went nowhere until a click).

## Deviations

* `WebState.open` is `isOpen` (`open` is a keyword).
* The quit line in `App.runCmd` `.quit`: when `pf.web` is set, the window open and the config on,
  `Config.save { uiConfig with webFrame := frame }` directly (the reducer's `configKick` ran already
  with the older frame). The close path goes through `configKick` (debounced 2 s) with the frame the
  `closed` event carries, so no shell read is needed there.
* `AppJob.openUrl` was not added: C2's `Cmd.openUrl url` already exists and is what the browser
  fallback emits.
* The `lean:` / `ideil:` scheme is reported as `jump <url>` (not `nav`); `webMsg` also treats a
  `nav` / `done` with such a scheme as a jump.
* Extra events `opened <url>` (pushed by the shell after `webOpen`) and `unsupported <url>` (the
  terminal, or an exception from the shim) and `fail <url>`.
* `QuickPickState.inputRow? : Option String` (new, defaulted): an input prompt's single clickable row
  that accepts like Enter (the mouse-parity rule for this prompt; other prompts unchanged).
* `IDEIL_WEB_TRACE=1` (stderr `web <monotonic ms> <kind>\t<arg>`) for gui-smoke and the load-time
  measurement; `IDEIL_WEB_TEST_URL` (tests only) prefills the prompt, read once in `Loop.run`.

## Run loop, ATS, XPC

* Run loop: the main thread serves `ideil_gui_on_main` jobs and runs the Cocoa run loop only inside
  raylib's `PollInputEvents` (each frame) and the idle peek (`nextEventMatchingMask … dequeue:NO`).
  WKWebView needs the main run loop for its IPC replies and CA commits: with the window open the idle
  wait is 16 ms, so the run loop turns at ~60 Hz. Measured: pages load and scroll normally; idle CPU of
  the app with the window open (page loaded, no input) 2.3–3.4 % (`top`), 0 % with no web window
  (unchanged path).
* ATS: `NSAppTransportSecurity / NSAllowsLocalNetworking = true` in `mac/Info.plist` for B1's
  `http://127.0.0.1:<port>/`; https sites need nothing.
* XPC: `com.apple.WebKit.WebContent`, `.Networking`, `.GPU` spawn from the bundle (system framework,
  no PATH dependence) and from the raw `ideil-gui` binary under gui-drive; they exit with the app
  (verified after Cmd-Q and after a kill).

## For B1 / B2 / B4

* Open a URL: return `Cmd.io (.webOpen url "Blueprint")` (or `"Documentation"`); the window is
  reused, retitled and loaded. In the terminal the shell answers `unsupported` and `webMsg` shows
  "Web view is GUI only; opening in the browser" and emits `Cmd.openUrl url`, so callers need no
  shell check. `.webLoad url` loads without retitling (opens a window when none is open).
* B2: replace the body of `RunWeb.jumpHook s url` (anchor → node → declaration → `gotoLean`);
  returning `none` keeps the `Jump to Lean: <url>` message.
* `State.web.isOpen` / `url` tell whether the blueprint is already shown.
