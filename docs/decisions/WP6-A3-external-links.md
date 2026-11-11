# WP6-A3: links to other sites open in the system browser

Before: every navigation in a web tab was allowed (`c/ideil_gui_webview.m`), so a GitHub link in a
blueprint page replaced the blueprint in the tab, and `target=_blank` loaded in the same view.

Chosen: a web tab has an **own origin**, the `scheme://host:port` of the last page IDEiL itself
loaded in it (`ideil_webview_load`: Blueprint ▸ Open's `127.0.0.1:<port>`, the documentation, a URL
typed in Open URL in Web View…; `file:` pages have none). A link or form submission in the main
frame, or a `target=_blank` window, to an `http(s)` URL on another origin is cancelled and pushed as
`open <url>`; Lean opens it with the system opener (`Cmd.openUrl`, `/usr/bin/open`; the message
says `Opening <url> in the browser`). Everything else stays in the tab: same-origin pages, `file:`
pages, iframes, redirects and script navigation (`WKNavigationTypeOther`, so a redirect after a
typed URL is not thrown out), back / forward.

- The scheme check comes first: `lean:` / `ideil:` links are still cancelled and pushed as `jump`
  (the blueprint's source links).
- `IDEIL_WEB_EXTERNAL=tab` (a test hook, `WebState.externalInTab`) loads such a link in the tab
  instead (the load makes its origin the tab's own).
- The navigation delegate moved to `c/ideil_gui_webview5.m` (`ideil_gui_webview.m` was at 99 of
  its 100 lines); the same file pushes `hist <b><f>` after every finished load (back / forward
  history exist), which dims the toolbar's ◀ / ▶ (`WebTab.canBack` / `canForward`).
- The toolbar's buttons are named targets now (`web:back`, `web:forward`, `web:reload`, `web:url`,
  `web:lean`, `web:browser`, `web:detach`), with the history buttons' hit area widened to the two
  cells their pixel button covers (`RunWebTab.buttonW`): round 5 R's in-process taps on ◀ found no
  target and a press on the right half of the drawn button missed the one-cell `◀`.
