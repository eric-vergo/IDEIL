# WP6-F2 status: the round 6 fix package (QA9-201 … QA9-208)

Branch `wt-f2` (worktree `/Users/eric/Github/IDEIL-wt-f2`), cut from main `fb10f61`, main `0ba0aff` (B3 + B5a)
merged before the acceptance. Rows filed and fixed in `docs/qa/BUGS.md` "Round 6: F-2". New tests:
`LeanTests/MacAppKeys.lean`, `R6F2Web.lean`, `R6F2Misc.lean` (library `R6F2Tests`, run by `ideil-gui-test`),
`tests/gui/f2_web_lean_mouse.txt` and `f2_web_gesture.txt` (`tests/gui/t1b.sh` flows `lean`, `gesture`).

## Rows

| ID | Outcome | Commit | Test |
|---|---|---|---|
| QA9-201 keys | fixed: VS Code's macOS keys in the key map (`Binding.mac`, `Binding.control`, `KeyMap.lookup … mac`); shadowed rows left out of the app's menus / palette / Key Reference; Control-minus / Control-Shift-minus Go Back / Forward (menu ⌃-); Control-1..9 tabs; find bar's macOS field keys; table in `docs/decisions/WP6-F2-keys.md` | `42d322b` | `R6F2Keys` (every shown key reaches its command; labels; menu specs; behaviours in editor / Explorer / find bar); real input below |
| QA9-202 web `Lean` | fixed: the page's `data-lean-decls` (fragment's node, else the page's nodes: jump or pick); dimmed + tooltip without | `2b8c034` | `R6F2Web` QA9-202 (13), `f2_web_lean_mouse` (t1b `lean`: PASS) |
| QA9-203 theme sample | fixed: the sample's marks as the editor's codicons | `a050b74` | `R6F2Misc` QA9-203 (5) |
| QA9-204 link gestures + `lean:source` bounds | fixed: user activation required (link activation + `_isUserInitiated`); `lean:source` limited to `.lean` files inside the root / packages, links resolved; `docs/decisions/WP6-F2-web-links.md` | `86809f3` | `R6F2Web` QA9-204 (7), `f2_web_gesture` (t1b `gesture`: PASS) |
| QA9-205 flakes | fixed (see "Flakes") | `f4e53c0` | the flows themselves; Unit CPU timing; engine-unit |
| QA9-206 menu bar after launch | fixed: elan's network lookup in the prelaunch (`docs/decisions/WP6-F2-launch.md`) | `83c676b` | measured (below) |
| QA9-207 small leftovers | fixed: ThemeFile docstring; `docs/style_guide.png` (ledger); Option-<digit> verified (types `¡`), Control-1..9 now switch tabs; `IDEIL_GUI_FONT` without a file: Menlo + message | `720cbd6` (+ `42d322b` for the tab keys) | `R6F2Misc` QA9-207; real input below |
| QA9-208 live-resize check at 1× | fixed: the probe's scale is measured; live resize verified at 1× (drag shrink / grow, zoom, full screen) | `5592579` | `tests/gui/a4_live_check.sh`: 19 + 1 one step apart / 20 / 8 / 8 matching, 0 stretched, 158 live frames all inside AppKit's live resize |

Also: `R6B5aHit` digests of `key-reference` and `theme-editor` regenerated (`4bffed2`): all 33 scenes dumped
against main `0ba0aff`, only these two differ, by the app's key list (QA9-201) and by the sample's two
marker cells and two icon ops (QA9-203). Golden images: none regenerated (see the acceptance).

## What WebKit reports (QA9-204)

Measured with `IDEIL_WEB_TRACE=1` (`tests/gui/f2_web_gesture.txt`): a page script's `location.href =
'lean:…'` → `navigationType` −1, `_isUserInitiated` 0; its synthetic `a.click()` on a link it made →
**0 (link activated)**, 0; its `window.open('lean:…')` → −1, 0; a GUI step `web 1 click` (`evaluateJavaScript`)
→ 0, 1. So the check is `navigationType == LinkActivated && _isUserInitiated` (`userNav` in
`c/ideil_gui_webview5.m`); the rest is cancelled and pushed as `blocked <url>` (traced). A real pointer click
on a page link was **not** made: pointer input into the page would have to be posted to the window server
(not allowed); the scripted click path is the one the user's click takes in WebKit (a gesture), recorded
as for the owner below.

## Flakes (QA9-205)

- `blueprint_build_mouse`: the fixed `wait 2000` after Build and Serve ended before the site was served under
  load; Open in Browser then waited in `site.pending?` and Open in Web View replaced it. Now each step waits for
  its state (`expect … freshness`, `site` (new probe), `message`, `webtabs`).
- `t1b_web_noper`: **the verso-blueprint site template loads from the network**: `marked` from
  cdn.jsdelivr.net in every page's `<head>`, and the dependency graph's d3 / d3-graphviz from cdn.jsdelivr.net
  (`-verso-data/Commands/graph.mjs`), which draw the `<svg>`. Offline or on the hotspot it did not come in 20 s.
  The test now checks the page's own graph block (`.bp_graph_fullwidth`), which needs no network. (IDEiL's
  manual: `docs-build.sh` already loads a local `marked` and fails on any other network resource; Verso's
  CDN `marked` tag is still emitted beside it, harmless offline.) For the fork track: vendor d3 / d3-graphviz.
- `t1b_fresh_flow` step 39: Enter 600 ms after typing into Quick Open, before the pick showed the row; now
  `expect picksel ~ Chapter.lean` (new probe) first.
- `50k first frame < 150 ms`: wall time measured the machine's load (155 ms wall / 140 ms CPU with 40 busy
  loops, 118–126 ms alone). Now this process's CPU time (`LeanTests.Support.cpuMs`, `ps -o cputime=`), once
  more when over the bound; the bound itself unchanged.
- QA7-311 worker memory: the next evaluation in the replaced worker started while it replayed the document;
  the replay's imports counted as growth (RSS 115 MB). Now `waitIdle` first (as QA7-202 already did).

## Launch time (QA9-206)

`open -a dist/IDEiL.app /tmp/…/ok.lean`: menu bar 8.8 / 9.1 / 10.6 s (also 9.0 s at `IDEIL_GUI_SCALE=1`,
10.3 s at `=2`); the bundle's executable started directly: 0.74 / 0.76 s. Cause: the prelaunch's
`~/.elan/bin/lean --print-prefix` in `/`, where elan resolves its default channel `stable` over the network
(8.1 / 11.4 s in a shell; 0.03 s inside a project). After the fix: 2.65 / 2.69 / 4.36 s, Lean's `main` at
2.25–3.9 s, `main` → first frame 0.17–0.20 s (`IDEIL_GUI_TRACE=1` launch phases).

## Real input (bundled app, guarded `mac-drive.sh`, pinned pid, GUI lock; 18:34)

| Key | Result | Shot |
|---|---|---|
| Cmd-Right / Option-Left / Option-Shift-Left | line end (Col 15); word left (Col 13); selects `:=` | `docs/qa/round7/f2/keys_02_opt_left_word.png` |
| Option-Backspace / Cmd-Z | deletes the word left / undone | (run log) |
| Option-Up | moves the line up | `keys_06_opt_up_move_line.png` |
| Cmd-Shift-Left | selects to the first non-blank; the side bar keeps its width | `keys_07_cmd_shift_left_select_home.png` |
| Cmd-G 4, Control-minus, Control-Shift-minus | Go Back to Ln 2, Forward to Ln 4 | `keys_09_ctrl_minus_back.png`, `keys_10_ctrl_shift_minus_forward.png` |
| Cmd-minus / Cmd-= | zoom out / in | (compared captures) |
| Control-2 / Control-1 | tab b.lean / a.lean | `keys_13_ctrl_2_tab2.png` |
| Option-1 | types a character (macOS composes `¡`) | `keys_15_opt_1_types.png` |

Live resize at 1× (in-process drag, zoom, full screen): `docs/qa/round7/f2/live1x_*.png`, the app's live log
`live1x_app_log.txt`; the frames match the window at every capture; no scaled content seen.

## Acceptance (merged tree: main `0ba0aff` in, head `5592579`)

| Run | Result |
|---|---|
| `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib bash scripts/qa.sh` | **QA PASS (full, 639 s)**, all 19 stages incl. purity, docs (45 pages, coverage PASS), crashdump (0 new; 1 foreign dump from elsewhere listed, not deleted) |
| `tests/engine/run.sh` | 300 passed, 0 failed |
| `scripts/home-leak-check.sh` (ideil-test, ideil-gui-test, ideil-engine-test) | nothing written under HOME |
| `scripts/gui-smoke.sh` | runs 1, 2 PASS (712, 708 s); run 3 FAIL in `tests/gui/v6_pages.txt` step 41 (`move @activity:scm`, `wait 1900`, `expect 3000 chrome ~ Source Control`: the tooltip did not show; not an F-2 surface, not reproduced); then **three in a row green**: mac-smoke's gui-smoke (725 s), runs 4, 5 (784, 712 s). All t1b flows incl. `lean`, `gesture`, `noper`, `fresh` inside each |
| `scripts/gui-regress.sh` | PASS, every golden 0 px (no golden regenerated) |
| `scripts/bundle-app.sh --test` | OK |
| `scripts/mac-menu-check.sh` | PASS; "menu bar after 4.0 s" (its first poll, after its fixed 4 s sleep) |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (its gui-smoke PASS 725 s, bundle --test, lights-check, mathlib-check embedded + external) |
| `tests/gui/a4_live_check.sh` (1× display) | PASS (see QA9-208) |

Crash dumps: 0 new from this checkout over the whole acceptance (1 foreign `lean` dump listed by the check,
left alone). Disk: 574 GiB free.

## Open

- `v6_pages` tooltip flake (above): seen once in five gui-smoke runs; not in F-2's rows, not investigated
  beyond reading `Loop.lean`'s tooltip rule (keys, presses and pointer moves restart it; nothing else).
- Fork track: vendor d3 / d3-graphviz (and `marked`) into the verso-blueprint site template, so a site's graph
  draws offline.
- QA9-2xx numbering: these rows use `QA9-201` … `QA9-208` as the brief asked; a later QA-2 pass that also
  numbers `QA9-2nn` must start after 208.

## For the owner to confirm by hand

- A real click on a `lean:` link in a blueprint page jumps (the scripted click passes; real pointer input into
  the page was not posted).
- Go ▸ Back shows ⌃- in the menu bar (pinned by the key spec test, not looked at in the real menu).
- The physical keyboard for the key table (pid-posted keys were used).
- Whether a 2 s bound for the toolchain lookup is right, or the default toolchain should be pinned
  (`elan default leanprover/lean4:v4.35.0` removes the wait).
