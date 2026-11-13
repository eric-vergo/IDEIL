# WP7-FE12 status: pixel scrolling in the editor

Branch `wt-fe12` (worktree `/Users/eric/Github/IDEIL-wt-fe12`), cut from main `378e6eaa` (FE11, FE10 merged).
Model: Opus. Spec: `docs/PLAN-7.md` §3.1 FE12, `docs/research/round7/VSCODE-PARITY.md` 2c, the task brief.

## Plan

1. Scroll state: `EditorDoc.scrollSub` (hundredths of a point, below the cell height) beside `scrollLine`;
   the wheel moves the editor by whole points (VS Code's integer scroll position); reveal (keys, jumps)
   puts a row at the top (sub 0); the terminal keeps lines.
2. Layout: `PxTile.dy` (the editor tiles drawn `dy` hundredths of a point higher); `tilePt`, `cellAt?`
   follow it; the hit map follows the offset; the sliders keep the viewport.
3. Frame: an editor tile with an offset becomes `clip`, `tile` (its rows and the row after them, drawn
   into the canvas row below the text: `Screen.extra`), `unclip` before the `.tiles` marker; at offset 0
   the frame is as before (goldens, digests, embeds unchanged). Caret, decorations, gutter marks and
   formula images follow and are clipped to the text area.
4. Reducer: presses, drags, hovers and the context menu on the partly shown bottom row land on its line.
5. Trace (`sp=`), trace-stats travel, the M2 trackpad trace at 60 and 120 Hz.
6. Tests, docs, decision file, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree set up; status file |
