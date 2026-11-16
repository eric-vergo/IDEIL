# WP6-F2: `lean:` / `ideil:` links act only on a user's click; what `lean:source` may open (QA9-204)

2026-11-11, F-2. About IDEiL's own link handling in its web tabs (`c/ideil_gui_webview5.m`,
`Ideil/Project/BlueprintAnchors.lean`).

## 1. A user activation is required

Before: the web tabs' navigation delegate turned every navigation to a `lean:` or `ideil:` URL into
an IDEiL jump, whoever started it. A script running in a page could therefore drive the editor
without a click (open a declaration's file, or any file `lean:source/…` resolved to).

Now (`userNav`): a `lean:` / `ideil:` navigation becomes a jump only when WebKit reports it as a
**link activation** (`WKNavigationAction.navigationType == WKNavigationTypeLinkActivated`) **and** as
**user-initiated** (the action's `_isUserInitiated`, read through key-value coding when this WebKit
answers it; WebKit has no public property for it). Every other one is cancelled and pushed as the
event `blocked <url>`, which the Lean side traces (`IDEIL_WEB_TRACE=1`: `web <ms> blocked …`) and
otherwise ignores. With `IDEIL_WEB_TRACE` set each such navigation is also logged by the native side
as `ideil web scheme <url> type=<navigationType> gesture=<0|1|?>`. A `target=_blank` link or
`window.open` to a `lean:` URL goes through the same check
(`createWebViewWithConfiguration`). The toolbar's `Lean` and the detached window's strip button are
IDEiL's own controls (pressed in AppKit) and are not navigations.

What WebKit reports (measured 2026-11-11 18:18 on this Mac, macOS 26 and its system WebKit, by
`tests/gui/f2_web_gesture.txt` with `IDEIL_WEB_TRACE=1`; `navigationType`: 0 = `LinkActivated`,
-1 = `Other`; `_isUserInitiated` answered on this WebKit):

| who navigates | `navigationType` | `_isUserInitiated` | result |
|---|---|---|---|
| the page's script: `location.href = 'lean:…'` during load | -1 (other) | 0 | blocked |
| the page's script: a link it made, `a.click()` from a timer | **0 (link activated)** | 0 | blocked |
| the page's script: `window.open('lean:…')` from a timer | -1 (other) | 0 | blocked |
| a GUI script step `web 1 click <css>` (`e.click()` through `evaluateJavaScript`) | 0 | 1 | jump |
| a real click on the link (in-process pointer press on the bundled app) | see `docs/status/WP6-F2.md` | | jump |

So `navigationType` alone is not enough: a page's synthetic click on a link it made is reported as a
link activation. The user-initiated flag is what tells it from a click. Should a future WebKit stop
answering `_isUserInitiated`, `userNav` falls back to the link-activation test alone (and logs
`gesture=?`): weaker against a synthetic click, still refusing location changes and windows.

The scripted GUI steps keep working because `WKWebView.evaluateJavaScript:` evaluates with a user
gesture: a test's `web <id> click` is a click by the user as far as the page is concerned.

## 2. What `lean:source/<path>:<line>:<col>` may open

`BlueprintAnchors.resolveSource root rel` (`root`: the open folder, else the blueprint's project):

- `rel` must pass `sourceRelOk`: not empty, **relative** (no leading `/`), no `~` at the start, no
  backslash, no NUL, **no `..` part**, and a `.lean` file. The URL's percent-encoding is decoded
  first, so `%2Fetc%2Fhosts` is the absolute path it spells and is refused.
- The file is looked for at `root/rel`, then `root/<d>/rel` for each top-level folder `<d>` not
  starting with `.` (a package checked out beside the root, as Noperthedron's `Noperthedron/`), then
  `root/.lake/packages/<pkg>/rel`.
- A candidate counts only if it **exists and lies inside its base once symbolic links are resolved**
  (`within`, `ConfigDir.canonical`): the root for the first two forms, the package's own directory
  for the third. So a link inside the project to a folder elsewhere is not followed, while a package
  that is itself a link (a path dependency in `.lake/packages`) opens its own files and nothing else.
- Anything else is `none`: the jump answers "`<rel>` was not found in the project's .lean files" and
  opens nothing.

Before: `..` was refused, but an absolute path was not (`root / "/etc/hosts"` is `/etc/hosts` in
Lean's `FilePath`), any file type was accepted, and links were followed.

## Tests

- `LeanTests/WebTabLinks.lean` (QA9-204, `ideil-gui-test`): module paths under the root, a top-level
  folder and a package; `..` at any depth; absolute paths and `~`; a link inside the project to a
  folder outside; a package that is a link; non-`.lean` files, backslash, NUL; an encoded absolute path.
- `tests/gui/f2_web_gesture.txt` (`tests/gui/t1b.sh` flow `gesture`, run by `gui-smoke`): the page
  `tests/fixtures/web/f2-gesture.html` navigates to three `lean:` URLs from its own script on load
  (location change, synthetic click on a link it made, `window.open`): each is `blocked` in the log and
  no jump happens; then `web 1 click` on its links: a declaration jump, a source jump inside the
  folder, and `..` / absolute paths refused.
