# WP6-F7 status: window resizing (QA9-801, QA9-802)

Branch `wt-f7` (worktree `/Users/eric/Github/IDEIL-wt-f7`), cut from main `7238ebda`. Model: Opus.
Decision file: `docs/decisions/WP6-F7-resize.md` (to come).

## Progress

1. Evidence from the owner's recording (done; below).
2. Zones reproduced by in-process drags (`docs/qa/round7/f7/zones_pre_7238ebda.txt`): the top edge and the
   top corners inside AppKit's margin were taken by the title row's monitor (window drag); fixed in
   `899d0352` (`zones_fix1.txt`).
3. Pacing: three causes found and fixed (`3819aeed` batch buffers, `5ab5eaa6` run queue + `Screen.set`).
4. Next: the extended `a4_live_check.sh`, stub tests, docs, acceptance.

## The recording (owner, 2026-11-12 11:15, 1× display at 120 Hz)

QuickTime region capture, 1212 × 1032 px at 1 px per point, variable frame rate: 464 frames in 13.4 s, at
most 60 per second (frame intervals are multiples of 16.7 ms), so it shows what changes at 60 Hz but cannot
resolve 120 Hz. The window is resized from the bottom-right corner from 2.47 s to 7.5 s (shrink and grow in
circles). Measured per frame (`docs/qa/round7/f7/rec_edges.txt`: frame, time, the window's right and bottom
outline in px, found as the light outline pixel followed by black):

| What | Value |
|---|---|
| recorded frames during the drag | 247 in 5.0 s (49 / s) |
| window size changes during the drag | 168 in 4.97 s: **33.8 per second** |
| interval between size changes (in 120 Hz ticks) | 2 ticks (16.7 ms) 80 ×, 4 ticks (33 ms) 70 ×, 3 / 5 ticks 15 ×; median 25 ms |
| size step per change | median 10 pt, p90 29 pt |
| content vs frame | content laid out at the window size in every frame looked at (toast close button, scrollbar and status bar at a constant offset from the outline: `rec_corner_166_185.png`, crops anchored to the measured corner) |
| pointer vs corner | the pointer runs 20–40 pt ahead of the corner while moving fast (frames 179–184) |

So the stutter is the window being resized only ~34 times a second, at an irregular 16.7 / 33 ms cadence,
in steps of 10–30 pt, on a 120 Hz display: not a stretched or stale frame.
