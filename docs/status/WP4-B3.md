# WP4-B3 status: native web window (GUI)

Done (worktree branch `worktree-agent-af99022c065707a06`, on `7b9fd62` + the night-log commits).
Decision file: `docs/decisions/WP4-B3-web-window.md`. Generic: no B1 dependency; entry point
View ▸ Open URL in Web View….

## Acceptance (tails)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed |
| `lake exe ideil-gui-test` | gui stub: 894 passed, 0 failed (B3Web: 22 checks) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `bash scripts/purity-check.sh` | PASS (`c/ideil_gui_web.m` 99 lines, `c/ideil_gui_menu.m` 98) |
| `bash scripts/home-leak-check.sh` ×3 | exit 0 ×3 |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 185 tests, OK |
| `bash scripts/gui-smoke.sh` | PASS; r11 `tests/gui/web_view_mouse.txt`: shots `web_view_{prompt,open,closed}.png`, the trace shows `done file://…/hello.html` and `closed x y w h` (the fixture is copied to `/tmp`) |
| `bash scripts/gui-regress.sh` | PASS; idle CPU with no web window 40 ms in 10 s (0 %) |
| `bash scripts/bundle-app.sh --test` | OK (document, argv, worker PASS) |
| `bash scripts/mac-menu-check.sh` | PASS |

## Real input (dist/IDEIL.app, `open -n`, `IDEIL_CONFIG=/tmp/b3/config`, recent/theme/session off, file `/tmp/b3/w/ok.lean`)

| Step | Result | Shot |
|---|---|---|
| View ▸ Open URL in Web View…, typed the host + path, click the `Open in Web View` row | the prompt prefilled `https://`; the row accepts | `/tmp/b3/real/01-prompt.png` |
| `…/mathlib4_docs/Mathlib/Data/Nat/Defs.html` (the URL of the brief) | window "Web View" opens to the right of the editor (clamped to the screen: overlaps its right part) and renders; this page is a **404 on the live docs site today** (the module moved; `curl` 404 too) | `/tmp/b3/real/02-web-open.png` |
| `…/Mathlib/Order/Basic.html` | rendered with the site's CSS and fonts | `/tmp/b3/real/03-order-basic.png` |
| click `Order.Preimage` in the page, then ◀, ▶, ⟳ | link: `nav …#Order.Preimage`; ◀ back to the top; ▶ forward; ⟳ reload (`nav` + `done`) | `04-link.png`, `05-back.png`, `06-forward.png` |
| `Lean` button | message `Jump to Lean: https://…/Order/Basic.html#Order.Preimage` in the editor window | `/tmp/b3/real/07-lean-button.png` |
| resize (corner drag) + Cmd-W with the web window key | the web window closed, the editor tab stayed; `webFrame = 888 355 674 664` in `/tmp/b3/config` after the 2 s debounce | `08-resized.png`, `09-after-cmdw.png` |
| reopen in the same run | same frame | |
| resize again, Cmd-Q from the web window | app quit; `webFrame = 888 315 714 704` (the quit line) | |
| relaunch, open | the window at the saved frame (714 × 704) | `/tmp/b3/real/10-reopened.png` |
| red button; Cmd-W again then typing | `closed` event; after the focus fix the editor window is key and takes the typed text | `11-red-close.png`, `12-cmdw-refocus.png`, `15-after.png` |
| WebKit XPC | `com.apple.WebKit.GPU/.Networking/.WebContent` appeared with the window (parent launchd) and were gone after Cmd-Q (and after a kill) | |

**Load time** (`IDEIL_WEB_TRACE=1`, monotonic ms, `open` → `done`): first page from the network
4791 ms (Order/Basic, cold WebKit processes and cache; the 404 page 772 ms), the same page with a warm
cache in a new app 554 ms, in the same app 332 ms, reload 2013 ms; the local fixture under gui-drive
396 ms. **Idle CPU with the window open** (page loaded, no input, 16 ms idle waits): 2.3–3.4 % (`top`,
6 samples), 0 % without it (gui-regress).

Found and fixed during the real check: after the web window closed the editor window was not key
(typed keys went nowhere until a click): `windowWillClose:` now makes the other window key.

## Notes

* Under gui-drive the raw `ideil-gui` binary spawns WebKit fine; the r11 SKIP path (no `done` in the
  trace) never triggered.
* Another agent's GUI test took the focus once during the real check (a click landed in its window);
  the step was repeated.
* A click on the editor at the web window's overlap brings the editor in front; QA clicks the web
  window outside the overlap (`mac-drive.sh webwindow`).
