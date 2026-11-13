# M2 on the panes and lists: before and after pixel scrolling

The feel runner (`docs/qa/round8/feel-baseline/run.sh`, scenarios `pane-*`) on hidden background instances at 1
pixel a point, the window at 1500 × 900 points, under the machine-wide timing lock. Each `pane-*` stream is the
runner's wheel-stream (240 notches at 120 Hz) over one surface; `pane-tree-trackpad(-60)` the recorded trackpad
swipe with its momentum tail over the Explorer, one event every 8.333 and every 16.667 ms. The fixtures: a folder
of 1500 one-line files (the Explorer, Go to File over it, Find in Files `def`), a file of 700 failing `rfl`s
(Problems), a 6000-element `#eval` (the infoview), a Markdown list of 900 items (its preview).

- **before**: main `c9475d43` built in a scratch worktree with only a trace patch that writes the pane's
  position as main has it (whole rows: `lp` = the first row's top), not committed.
- **after**: this branch. `lp` is `IdeilGui.FrameTrace.paneField` (the pane's position in hundredths of a
  point); the Markdown preview is the editor tile (`sp`).
- `after-load25`: an earlier run of three scenarios of this branch at a lower load.

Figures: `python3 -I scripts/trace-stats.py --json <trace>` (`travel` from `lp` or `sp` plus the carried
remainder; `posted` GLFW scroll callbacks, `delivered` wheel events the reducer got), and "frames that moved": the
main frames whose position changed from the frame before. Load averages: before 9 → 34, after 34 → 44 (about
twenty agents), `after-load25` 25 → 41; frame rates are therefore indicative only, and the end batch measures
on a quiet machine.

| Scenario | | posted / delivered | travel pt | pt a step | frames that moved | largest step pt | frames/s moving |
|---|---|---|---|---|---|---|---|
| `pane-tree` (Explorer) | before | 240 / 240 | 12,006 | 50.02 | 229 of 407 | 154 (7 rows) | 114.3 |
| | after | 240 / 240 | 12,000 | 50.0 | 81 of 249 | 3,650 | 54.9 |
| | after-load25 | 240 / 240 | **12,000** | **50.0** | **238 of 415** | **100** | **118.8** |
| `pane-pick` (Go to File) | before | 240 / 240 | 12,000 | 50.0 | 127 of 480 | 198 (9 rows) | 62.9 |
| | after | 240 / 240 | 12,000 | 50.0 | 116 of 437 | 350 | 57.8 |
| | after-load25 | 240 / 240 | **12,000** | **50.0** | **235 of 592** | **100** | **117.5** |
| `pane-search` (Search list) | before | 240 / 240 | 12,000 | 50.0 | 189 of 603 | 198 | 94.2 |
| | after | 240 / 240 | 12,000 | 50.0 | 125 of 433 | 200 | 61.9 |
| | after-load25 | 240 / 240 | **12,000** | **50.0** | **237 of 650** | 200 | **118.3** |
| `pane-problems` | before | 240 / 240 | 12,000 | 50.0 | 187 of 847 | 352 (16 rows) | 93.1 |
| | after | 240 / 240 | 12,000 | 50.0 | 138 of 743 | 350 | 68.1 |
| `pane-infoview` | before | 240 / 240 | 12,000 | 50.0 | 11 of 338 | 1,458 | — |
| | after | 240 / 240 | 12,000 | 50.0 | 10 of 265 | 1,750 | — |
| `pane-markdown` (preview) | before | 240 / 240 | 12,000 | 50.0 | 70 of 266 | 360 (20 rows) | 34.4 |
| | after | 240 / 240 | 12,000 | 50.0 | 79 of 284 | 300 | 39.1 |
| `pane-tree-trackpad` (120 Hz) | before | 72 / 72 | 231.88 | 12.83 | 3 of 206 | 198 | — |
| | after | 72 / 72 | **225.88** | **12.5** | 15 of 178 | 201 | 42.1 |
| `pane-tree-trackpad-60` | before | 72 / 72 | 231.88 | 12.83 | 11 of 194 | 28 | — |
| | after | 72 / 72 | **225.88 (0 % off 120 Hz)** | **12.5** | 46 of 195 | 28 | 46.3 |

Offsets were monotone in every run. What changes: before, the panes moved by whole rows (22 points on the lists,
the cell height on the infoview and the preview) and the distance came out right only through FE5's carried
remainder (the trackpad swipe landed 6 points long, a whole-row rounding); after, every frame shows the exact
position in points, and the swipe travels 225.88 points (180.7 × 1.25) at 60 and at 120 Hz alike. At the lower
load the three list streams moved the view in 235 to 238 frames at 117.5 to 118.8 frames a second, above M2's 110;
the runs at load 34 to 44 drew fewer frames (the largest steps are frames the loaded machine dropped, not
whole-row jumps).

The infoview and the Markdown preview draw few frames in both builds: they lay their whole contents out every
frame (a 6000-element message, a 900-item list), so a frame takes tens of milliseconds there whatever the scroll
unit. That cost predates this package; while they are scrolled by part of a row the row after the area is drawn
in the same pass (`View.withRowAfter`), so pixel scrolling adds no second layout.

Not measured here: the hover (the stub checks its distance and range), a diff tab and the Welcome page (stub
checks), VS Code's column (FE3), a quiet machine.
