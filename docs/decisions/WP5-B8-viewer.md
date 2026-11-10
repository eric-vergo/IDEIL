# WP5-B8: the in-app web viewer as built (deviations from PLAN-5 §B8)

2026-11-09, B8. Spike and embedding design: `WP5-B8-webview-embed.md`. User doc: `docs/MAC-APP.md`
"Web tabs and the blueprint viewer".

## Shape

- **Data, not commands.** The reducer keeps web tabs as data: `DocKind.web (w : WebTab)` on the tab,
  `State.webTabs` (every live tab, docked or detached; the doc's copy is refreshed by `setWebTab`),
  `Screen.webs` (the cell rects of the pages shown this frame: the active web tab of each visible
  group, none while an overlay or a non-normal mode is up). After each presented frame the GUI shell
  (`IdeilGui/WebSync.lean`) compares with what it last told the backend (`Shell.webSync`) and calls
  `webViewClose` / `webViewDetach` / `webViewDock` / `webViewLoad` / `webViewShow` / `webViewHide`.
  So no close path (Cmd-W, `×`, Close Others, a group closing, a reopened tab) needs its own case;
  `pruneWebTabs` (an update hook) keeps `webTabs` in line with the docs both ways.
- **Ids** are never reused within a run (`State.webNext`). The pseudo path is `web:<id>`; web tabs
  are not saved in sessions (only text tabs are).
- **Loads**: `WebTab.url` follows the page shown (`done` events); a load the reducer wants bumps
  `loadSeq` (the shell then calls `webViewLoad`); `webViewShow` creates the view with the tab's URL
  the first time and only moves it afterwards.

## Deviations from the pinned interface

| PLAN-5 | Built | Why |
|---|---|---|
| Backend ops show/hide/close/detach/dock/snapshot | + `webViewLoad id url`, `webViewGo id verb` (back, forward, reload, focus, blur; `front` raises a detached window), `webViewPoll` | navigation and the toolbar need them; one queue for all tabs |
| `AppMsg.webEvent` gains the id | `webEvent (kind) (id) (arg)`; id 0 = not a tab (the terminal's `unsupported`, B2's reader jump); `viewer…` kinds for the terminal's viewer | |
| stub lines `webview show <id> <url> …` | as pinned, + `webview load/go/detach <id> <title>/dock/close/snapshot` | |
| `ideil-gui --viewer <url> --jump-fifo <path>` | `ideil-gui --viewer <url>`; events on the viewer's **stdout** (`kind\tid\targ`), read through the pipe `Rt.IO.spawn` gives the terminal (`Project.Viewer`, one `AppJob.viewerNext` per line) | no fifo file to create, name or clean up; the pipe closes with either side |
| Rt.IO sockets, else `c/ideil_serve.c` | `c/ideil_net.c` (listen/accept only, 60 lines) + `Ideil/Rt/Net.lean`; reads/writes reuse `ideil_sys_read/_write`, readiness `Rt.poll`; HTTP in Lean (`Ideil/Project/Serve.lean`) | the toolchain's libuv TCP is `Std.Internal.*`, which `purity-check.sh` bars from `Ideil/` |
| `blueprintServe` uses the server when the site exists | Build and Serve = `vbp build` + the in-process server (at once when the site exists, else when the build made it); Stop Server stops it; the status item shows its port (`Chrome.bpOf`) | the round-4 `vbp build --serve` is no longer started by IDEIL (no python grandchild) |
| `blueprintOpen` opens the web tab (B7 removes the reader) | B2's reader stays reachable as **Blueprint ▸ Open Reader** (`blueprintOpenReader`) until B7 | its tests and GUI script (`blueprint_reader_mouse.txt`, scenario 88) need an entry point; B7 deletes the row with the reader |
| Close Web View (round 4: the window) | closes the active web tab | the window is gone |
| `webDock` | docks the most recently detached page (a window's own `Dock` button docks that one) | a palette command has no window argument |
| the toolbar `Lean` action | `lean:` URLs jump directly; another page URL goes to B2's manifest lookup (`jumpFromUrl`, needs the reader's read of the site) | without the fork's anchors the page URL is all there is; with them the per-node `Lean` links are the jump |
| — | `IDEIL_VIEWER=off` (harness default: never a real viewer window from the pty tests) and `force` (tests: a fake `IDEIL_GUI_BIN` without the window-server checks) | |
| — | `UIConfig.webFrame` is kept as read and written back unchanged (`WebState.frame?`); `WebState.isOpen/url` and `Platform.web` are gone | the round-4 window's frame has no use now; dropping the key would make old configs lose a line for nothing |

## Anchors (WP5-S3)

`data-lean-decls` on node roots (names split on spaces outside `«…»`), the node's `id`, `lean:decl/<pct
Name>` and `lean:source/<path>:<line>:<col>` (path module-relative: tried under the root, a top-level
directory of it such as Noperthedron's `Noperthedron/`, then `.lake/packages/*`). The jump links are
hidden by the fork's CSS unless `<html data-lean-links>`: a `WKUserScript` at document start sets it
on every page. Upstream-built sites (no attribute anywhere): Reveal uses the manifest
(`codeData.externalDecls` through `Project.Blueprint.readSite`), verified on the Noperthedron site
(Cayley.Bad → Definition 6.1.2).

## Known limits

- A detached page's window and the viewer are not in scripted shots (they are not the GL window);
  real-input shots (`mac-drive.sh webshot`) show them.
- The script steps of `gui-drive.sh` cannot click inside a page (they are IDEIL events, not WebKit's).
- The page's own find bar (Cmd-F → `performTextFinderAction:`) depends on WebKit's text finder;
  not covered by an automated test.
