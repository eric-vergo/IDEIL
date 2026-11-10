# WP5-V4: one title row (unified title bar)

Package V4 of `docs/PLAN-5.md`. Row `VIS-010` of `docs/qa/round6/VISUAL.md`.

## The difference

VS Code on macOS (`window.titleBarStyle: custom`, Electron's `hiddenInset`) has **one** 32 point
title row: the traffic lights inset at its left, the command center in the middle, the layout
toggles at the right. V3 kept the native 28 point title bar (with the window title) above IDEIL's
own 32 point row: 60 points of title, the most visible difference from VS Code in a side-by-side.
V3's note ("a transparent full-size title bar would swallow the command bar's clicks") was not
tried; the macOS menu bar (Eric's decision) is a separate thing and is not affected.

## The decision

`c/ideil_gui_titlebar.m`, after `InitWindow` (unless `IDEIL_TITLEBAR=native`):

- `NSWindowStyleMaskFullSizeContentView`, `titlebarAppearsTransparent`, `NSWindowTitleHidden`: the
  GLFW view covers the whole frame; the composed layout's title row (`VsM.titleH` 32) is at the
  top, always present while the title bar is unified (the traffic lights are on it).
- The traffic lights are moved to the vertical centre of the 32 point row (re-placed on resize,
  key changes and leaving full screen, when AppKit lays them out again).
- `PxGeom.titleInset` (80 points; 0 in full screen and with the native bar) shifts the title row's
  left items (≡, ←, →) past the lights.
- Presses: a local `NSEvent` monitor sees every left press in the top 32 points first. On one of
  IDEIL's title row controls (their rectangles come from Lean each frame: `PxTitle.noDrag`,
  `Backend.setTitleNoDrag`) it passes the event on (GLFW, the usual cell mapping); elsewhere on the
  row it starts a window drag (`performWindowDragWithEvent:`), and a double press zooms (or
  minimises, or nothing: the user's `AppleActionOnDoubleClick`), as a native title bar does.
- The window title is no longer shown by AppKit (VS Code shows its title in the command center;
  IDEIL's command center shows `file — workspace`). `setTitle` still sets it (Mission Control, the
  Window menu, Cmd-`).
- Scripts and tools: the window size in points is the content size (now the whole frame), so
  `resize 1440 900 pt` gives a 1440 × 900 point window, as VS Code's; `mac-drive.sh` maps points
  from the bottom of the window frame (unchanged).

`IDEIL_TITLEBAR=native` restores V3's layout (native bar + IDEIL's row) if anything misbehaves.
