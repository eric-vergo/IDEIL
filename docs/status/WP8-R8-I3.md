# R8-I3 + R8-I6b: less chrome; scroll bars, Outline height, banner colours, panel overflow

Seat O2, round 8. Worktree `/Users/eric/Github/IDEIL-wt-r8-i3`, branch `wt-r8-i3`. Scratch `/tmp/r8-i3-*`.
Choices: `docs/decisions/WP8-R8-I3-chrome.md`. First landing: one landing with everything: Part A, B1 (1.7), B2 (1.6), B3 (1.15b) and the
hidden-capture fix.

## Steps

| Step | State | Tests |
|---|---|---|
| Worktree, links, build folders (LeAnTeX `856cb93b` in all three) | done | |
| A1 status bar hidden by default (setting, View > Status Bar, palette, both front ends) | done | `StatusBarHidden`, `ProductBuild` (product hides it), scenario 148, flow `status_bar`, goldens `v3_7_status_hidden`, `v3_8_status_shown` |
| A1 tabs' check state, tab hover, read-only lock, branch on the Source Control hover | done | `StatusBarHidden` |
| A2 slim row on IDEiL's own sites; Open Web Page in Browser; tab menu row | done | `WebSlimRow`, `WebGate`, `WebJumpTrust`, `F12Round5`; flows `t1b_web_gate`, `t1b_books` changed |
| Golden capture on the 2x display | done (Sonnet subagent, reviewed): `c/ideil_gui_scale.c` uses the 2x offscreen frame on any backing under `IDEIL_GUI_SCALE=2`; `golden.sh` fails a black corner | `tests/gui/golden.sh` PASS hidden; `gui-regress --flow v2_dark2026` PASS |
| B1 (1.7) shared list slider: quick pick, Library, designer list | done (Sonnet subagent, reviewed) | `ListSliders` (planted faults caught) |
| B3(ii) (1.15b) panel overflow menu | done | `PanelOverflow` |
| B2 (1.6) Outline any height: a sash in points, kept folded and in the session | done | `OutlineSash` |
| B3(i) (1.15b) `banner.*` theme keys: slots `chrome.banner`, `chrome.bannerIcon` | done (Sonnet subagent, reviewed) | `BannerSlots` (every preset's banner 6.1 to 12.03 : 1) |

## Every status item with the bar hidden

| Item (the bar's text) | Where a user finds it with the bar hidden |
|---|---|
| `IDEiL` | the window title (informative only) |
| file name, `*` dirty | the tab (name, dirty dot), the breadcrumbs, the title row; the bar's file menu rows are on the tab's menu and the File menu |
| `[2/3]` counter, `G1`/`G2` | the tabs themselves (informative only) |
| `[read-only]`, `[read-only: IDEiL source]` | the tab's lock and its hover ("Read-only: IDEiL source"); an edit's toast |
| `N changes` (diff tab) | the diff itself; F8 / Shift-F8 (informative only) |
| `Ln 12, Col 5` | absent until the bar is shown (informative; Go to Line works from the Go menu) |
| engine item (`supervised ✓`, `⟳ L42`, `✗`, `stopped`, `○`, toolchain tag, pid, rss) | the Lean tab's check state (`⟳`, `✓`, slashed circle for stopped/failed), its hover (the engine item whole, the workers and their memory); Lean: Show Engine Workers; Lean > Restart Engine; an engine error is a toast |
| restricted mode (`engine: - (restricted)`) | the restricted banner under the title row; the tab's shield and hover |
| `kernel: …` | the tab's hover; the kernel menu's commands are in the palette and the Lean menu |
| `check: …` (verified re-check) | the tab's hover; a declined check's reason is a toast |
| `N fixes (Alt-Enter)` | the gutter's light bulb; Lean > Quick Fix… |
| `⑂ main` | the Source Control button's hover; the Git menu |
| `⊗ 2 ⚠ 0` | each Lean tab's count (errors, else warnings) in its colour; View > Problems |
| `? N sorries` | Blueprint > Sorry Tracker (the Sorries tab) |
| `▤ blueprint :port · stale` | the Blueprint menu; a stale site shown in a tab has its banner; a rebuild's end is a toast |
| `{} Lean 4` / `| Markdown` | View > Change Language Mode… (informative) |
| `Spaces: 2`, `UTF-8`, `LF`/`CRLF` | absent until the bar is shown (informative) |
| image zoom, size, bytes | the image tab's own controls (zoom); absent otherwise (informative) |
| `F1 commands` | the title row's command centre; the terminal's message line keeps the hint |
| messages (the message line) | toasts at the lower right (the terminal's message line, the last row) |
| progress of a build | the Build tab, its toast at the end (a failed build is an error toast) |
| progress of a search | the Search tab |
| selection size | not shown by IDEiL's bar |

## Run

- Whole stub suite (four shards) on the batch before the B1 and overflow merges: 12 failures, all tests that met the new behaviour, fixed (C1 status run, the web tab menu, scroll kept on toggle, the slim row's location checks); after the merges: see the gate.
- Whole terminal suite: 333 tests OK (5 skipped).
- `tests/gui/golden.sh` hidden: PASS (14 goldens, two new). `gui-smoke --flow status_bar`: PASS.

## Not run

`qa.sh`, `accept.sh`, the GUI smoke suite as a whole, a visible (watch-mode) golden run, the product bundle by hand.

## Defaults taken, pending the owner's review

See the decision file: the key `statusBarVisible` (a file without it hides the bar); the tab marks and colours; no check mark on View > Status Bar (needs Objective-C); a failed own page shows the full toolbar; list sliders shown while the pointer is over the list (no fade: the fade timers live in the frame loop); a track press centres the thumb (VS Code's default).
