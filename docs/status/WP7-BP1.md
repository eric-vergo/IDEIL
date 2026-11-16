# WP7-BP1 status: the black box on the dependency-graph page

Worktree `../IDEIL-wt-bp1`, branch `wt-bp1` (from `ae46c73d`). Decision file:
`docs/decisions/WP7-BP1-black-box.md`. Evidence: `docs/qa/round8/bp1/`.

## Outcome

The box was a **stale hole in the docked web view's mask** (IDEiL compositing, not the site): a toast
over the page, the page hidden by a tab switch, the toast cleared, the page shown again with the toast's
hole still cut, so the editor background under the page showed as an empty dark box at the bottom right.
Fixed in `IdeilGui/WebSync.lean` (the record keeps a hidden view's holes; cleared before a detach). No
fork changed; no pins moved.

## Steps

1. Reproduced in IDEiL's own web view. Hidden instances (`IDEIL_GUI_BACKGROUND=1`) cannot be captured
   by `screencapture -l` (window alpha 0, off-screen), and their scripted shots pasted the page snapshot
   over the whole rect, so neither shows compositing. Three short `GUI_FOREGROUND=1` runs under the GUI
   lock, each `screencapture -l` of the window after each scripted state:
   - Rokicki `Dependency-Graph/`, 2560 × 1315 and 1440 × 900 points at 1×, Dark 2026 and Light 2026,
     side bar and panel open / closed (8 states): no box; only the site's resize grip lines.
   - Rokicki, the toast / tab switch / Esc / back sequence: the box (screen-before-box.png).
   - after the fix, the same sequence: no box (screen-after.png); Noperthedron, the 8 states: no box
     (noper-states-after.png).
2. Fix (`WebSync`), the stub test (`LeanTests/WebTabs.lean` `holesPart`: 3 checks fail without the fix),
   the hole-aware shot composite (`IdeilGui/Raylib.lean`, `c/ideil_gui_win.c`), the scripted flow
   `tests/gui/t1b_web_holes.txt` (`t1b.sh holes`: 0 ‰ page colour without the fix, 1000 ‰ with it),
   `png_probe.py samept`. Commit `27e567d0`.
3. Docs: decision file, QA-GUI's web-shots paragraph, API pages; evidence crops.

## Left

- Done: main (`ae46c73d`) had not moved, nothing to merge; `bash scripts/accept.sh` → ACCEPT PASS (14
  checks; the first run's home guard failed on `~/Library/Preferences/org.ideil.harness.vscode.plist`,
  written by FE3's VS Code harness at that moment, not by this branch; the rerun passed).
- Not verified on the owner's exact setup: the installed app, his own theme file, the playground copy
  of Rokicki. The toast that left the hole there is not known (any message would do).
