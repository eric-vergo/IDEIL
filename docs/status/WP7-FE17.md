# WP7-FE17 status: the last scrolling surfaces, the panel height as VS Code, smooth scrolling

Branch `wt-fe17` (worktree `/Users/eric/Github/IDEIL-wt-fe17`), cut from main `d2393311` (FE13b, FE13, FE12,
FE6, LB3, FU1 merged). Model: Opus. Spec: the task brief (no block in `docs/PLAN-7.md`); the owner's decisions
83 (smooth scrolling: "Build it, off by default") and 85 ("Match VS Code in both").

## Plan

1. The panel's automatic height: a third of the window taken once, at the first layout with pixel
   geometry, and kept (VS Code), a height set by hand and the stored sizes as they are.
2. The build output by points (`Wheel.Surface.panelBuild`), the Library page's list by points (Welcome's
   pattern); the trace's `lp` for both and the completion list.
3. Observe VS Code's `editor.smoothScrolling` in the test copy (wheel notches, Page Up/Down, jumps, a
   scroll-bar click, trackpad; duration, curve, a second notch during an ease); record it.
4. The setting (`smoothScrolling` in the UI config, off), the palette command, the pure ease, the ease
   for the editor and the point surfaces, frame pacing while it runs, idle after it.
5. Tests: stub (ease curve, interruption, end position, drift; the surfaces; the settings round trip),
   feel runner scenarios (completion, build output, Library; the setting on and off), a hidden GUI run.
6. `scripts/parity.sh` M1 text x and M2 distance on the merged tree; docs, table of surfaces, gate, main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree, status file |

## State

In progress.
