# WP5-B8: embedding WKWebView in the raylib window (spike result)

2026-11-09, B8 spike (≈ 45 min, `IDEIL_WEBVIEW_SPIKE=<url>` hook in `IdeilGui/Raylib.lean`'s
`init`, removed after the spike; real input with `scripts/mac-drive.sh` on the M2 Ultra).

## Question

Can a `WKWebView` be a **child view** of the GLFW window's content view (above raylib's OpenGL
surface), or do we need the fallback (a borderless child `NSWindow` glued to the pane rect)?

## Result: child view works — chosen

| Check | Result |
|---|---|
| z-order | The web view added with `[contentView addSubview:… positioned:NSWindowAbove relativeTo:nil]` draws above the GL surface; raylib keeps drawing (editor typing redraws around it) without flicker. Shot `/tmp/ideil-b8/spike1.png` (and `spike3.png`: typed text in the editor while the page stays). |
| redraw | Page scrolls/loads normally; raylib's swap does not cover it (the GL view is layer-backed under the subview). |
| capture | `screencapture -l` (`mac-window-shot.sh`) includes the page. raylib's own `IDEIL_GUI_SHOT` (the GL framebuffer) does not: scripted shots composite `takeSnapshotWithConfiguration` output at the rect (`ideil_gui_shot_overlay`). |
| mouse | Clicks over the page go to WebKit; GLFW sees none. A click on raylib's area makes the GLFW view first responder again, so typing goes back to the editor. |
| keys (1) | **Problem**: keys the page does not handle travel up the responder chain to the web view's superview, the GLFW content view: typing `zz` in a non-editable page typed `zz` into the editor. **Fix**: each web view sits in a host view (`IdeilWebHost`, `c/ideil_gui_webview3.m`) that swallows `keyDown:` / `scrollWheel:` / mouse events the page leaves. |
| keys (2) | **Problem**: with the page first responder, `WKWebView`'s `performKeyEquivalent:` keeps every Cmd key (it forwards it to the web process, which does not hand an unhandled one back to the menu): Cmd-A/Cmd-C did nothing, Cmd-P/Cmd-B never reached IDEIL. Forwarding the event to GLFW's `keyDown:` does not help: raylib's modifier state comes from `flagsChanged:`, which the page received, so Cmd-B arrives as a plain `b` (dropped). **Fix**: the host's `performKeyEquivalent:` runs before WebKit's: Cmd-C/V/X/A/Z/Shift-Z/F → the page (`copy:` … `performTextFinderAction:`), Cmd-Q/H/M/, → left to the menu bar (App/Window menus), every other Cmd/Ctrl/F-key → queued as a `key` event with IDEIL's own packing (`IdeilGui.Keys`) and decoded by the GUI loop as if typed in the editor. Verified: Cmd-A selects the page, Cmd-C copies page text to the clipboard. |

The fallback (child `NSWindow`) was not needed. A detached tab reuses the same host + view,
reparented into a normal `NSWindow` (`ideil.webtab`), where the host's `performKeyEquivalent:`
keeps the edit keys for the page and closes the window on Cmd-W.

## Design that follows (built in the same package)

- Native: `c/ideil_gui_webview.m` (views by tab id, show/hide/load/go/poll, the navigation
  delegate, `<html data-lean-links>` user script per the S3 anchor contract),
  `c/ideil_gui_webview2.m` (detach/dock windows, close, snapshot, the viewer's event pump),
  `c/ideil_gui_webview3.m` (host view and key routing), each < 100 lines.
- Lean: `DocKind.web (w : WebTab)`, `State.webTabs` (live tabs, docked or detached), `Screen.webs`
  (the shown pages' cell rects); the GUI shell reconciles the native views after each frame
  (`IdeilGui.WebSync`: close / detach / dock / load / show / hide), so every way a tab goes away
  (Cmd-W, ×, Close Others, a closed group) needs no special case.
- The idle wait is 16 ms while any web tab lives (WebKit needs the main run loop; as round 4 B3).
