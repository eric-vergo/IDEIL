# WP5-V4: anti-aliased rounded shapes and soft shadows

Package V4 of `docs/PLAN-5.md`. Rows `VIS-003`, `VIS-015` of `docs/qa/round6/VISUAL.md`.

## The difference

V1's rounded rectangles were raylib's `DrawRectangleRounded` / `DrawRectangleRoundedLinesEx`: each
corner a fan of 8 hard-edged triangles. On Retina at 4x magnification every rounded corner in
IDEIL (the cards' 8 point corners, the menus, the quick pick, the pills, the tab caps) was a
staircase, and a 1 point outline broke into segments where the arc met the straight edge; VS Code's
corners are the browser's exact arcs with one device pixel of coverage anti-aliasing. The shadows
were four translucent outlines 1 point apart (visible steps); VS Code 1.145.2's are CSS blurs:
`--vscode-shadow-xl` `0 0 20px rgba(0,0,0,.15)` (quick pick, dialogs), `--vscode-shadow-lg`
`0 0 12px rgba(0,0,0,.14)` (find widget, notifications), the context menu's `0 0 8px 2px
widget.shadow` (#0000005C).

## The decision

`c/ideil_gui_shape.c`: one fragment shader that evaluates the rounded box's signed distance `d` per
device pixel (the standard rounded-box SDF), with coverage `clamp(0.5 − d)` for a fill, the band
`−thick < d < 0` for an outline (inside the rect, as CSS borders are), and for a shadow (new
`ChromeOp.shadow x y w h color radius blur alpha`) `½ erfc(d / σ√2)` with σ = blur / 2 (CSS's blur
radius is 2σ), evaluated over the rect grown by 1.5 × blur. Each rounded op is one quad with its
own uniforms (the batch is flushed per shape; a frame has a few dozen). Square rects and lines stay
raylib's (crisp at whole points). If the shader cannot be compiled the old raylib shapes are used.

The shadow parameters now are VS Code's (`PxPick` xl, `PxFind` lg, `PxMenu` 8 + 2 spread at
#0000005C, `PxDialog` xl for the dialog, lg for the toast); the dialog's radius is 12
(`.monaco-dialog-box`: `cornerRadius.xLarge`).
