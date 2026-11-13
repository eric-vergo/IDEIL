# M2 on the infoview and the Markdown preview: before and after the layout cache

The feel runner (`docs/qa/round8/feel-baseline/run.sh pane-infoview pane-markdown`) on hidden background
instances at 1 pixel a point, the window at 1500 × 900 points, 240 notches at 120 Hz, under the machine-wide
timing lock. Fixtures: a 6000-element `#eval` (the infoview), a Markdown list of 900 items (its preview).

- **before**: main `e9217b50` (without the cache), `FEEL_BIN` of that build; load 6.3 → 8.4.
- **after**: branch `wt-tx6`; load 6.0 → 6.3.

"Frames that moved": main frames whose pane position (`lp`, the preview's `sp`) changed from the frame before;
the rate is those frames over the time from the first to the last of them.

| Scenario | | frames | frames that moved | frames/s moving | travel pt |
|---|---|---|---|---|---|
| `pane-infoview` | before | 245 | 10 | 4.2 | 12,000 |
| | after | 904 | **238** | **118.7** | 12,000 |
| `pane-markdown` | before | 302 | 90 | 44.5 | 12,000 |
| | after | 475 | **239** | **119.2** | 12,000 |

VS Code's M2 rate (the editor, `docs/qa/round8/parity/VSCODE.md`): 120 frames a second. The hover is not in the
runner (its scrolling lays nothing out: `PaneMath: scroll: wheeling the hover lays nothing out`).
