# WP6-F5 status: the QA-3 findings (QA9-501 … QA9-516)

Branch `wt-f5` (worktree `/Users/eric/Github/IDEIL-wt-f5`), cut from main `5cb489e`; main merged at
`a6fd5fb` (`614f1fb`, QA-2). Opus; one Sonnet subagent wrote `docs/qa/round7/PASS-3.md` and
`FINDINGS-3.md` from the BUGS rows, the captures, the tools and the QA summary (reviewed; the "Fixes"
section is mine). Fork: verso `fix/page-tag-anchors` `35bc5b74`, merged into `sbs` `ea2e2ab3` (was
`3ed2a180`), both pushed to `origin` only.

## Outcome

| Row | Outcome | Commit | Test |
|---|---|---|---|
| QA9-501 docs build passes a broken `{ref}` | **fixed**: the generator's exit status and its error lines (`No destination found`, `An error was encountered!`, …) fail the build, no fingerprint is written, the file using the tag is named; a Lean example's warning fails too (Verso logs an example's messages as silent: decision `WP6-F5-docs-gate.md`) | `ac2ea88` | `docs-build.sh --selftest` (qa stage `docs-selftest`); full mutations: planted `{ref}` → FAIL naming `Markdown.lean:59`; `def f5Unused (x : Nat)` example → FAIL; both reverted → PASS |
| QA9-502 CDN request | **confirmed fixed** (F-4's pin): QA's offline crawl: 359 pages on F-4's pin and 360 on F-5's, 0 remote requests, 0 errors | `bf5a173` (the tool finds Playwright in its checkout) | `qa3_site.mjs --mode offline` |
| QA9-503 `dist/ideil` finds no manual | **fixed**: `Docs.locate` also tries `IDEiL.app` beside the executable, `/Applications/IDEiL.app`, `~/Applications/IDEiL.app`; the message says to install the app or set `IDEIL_DOCS` | `f856a5e` | `R6D1Help` (3 checks); `qa3_tui_docs.py dist/ideil`: "Documentation viewer open" / browser fallback |
| QA9-504 second web tab without toolbar | **fixed**: the other group's bar ran to the editor card's edge and painted over the focused group's; each bar now ends at the split border; the other group's toolbar is named `web:2:*` (tooltips too) | `5e0a436` | `R6F5Fixes` (6 checks, 5 fail on the old code); `d1_help_mouse` expects; shot `docs/qa/round7/f5/two_web_tabs_both_toolbars.png` |
| QA9-505 keys | **fixed**: VS Code for Mac's defaults (owner's direction); table and departures in `docs/decisions/WP6-F5-keys.md`; new commands Copy Line Up, Indent Line, Outdent Line; terminal keys unchanged | `6431a5f`, `30c346b` | `R6F5Fixes` keys checks (59 keys as the app receives them, the terminal's, labels, menu specs, editing, reducer, `Cmd-[` decoding); real input below |
| QA9-506 install text | **fixed**: ad hoc signed, not notarised; *Open Anyway* in Privacy & Security on recent macOS versions, right click ▸ Open on older ones | `d5aef3e` | prose; not verified on a quarantined copy |
| QA9-507 reference tables overflow | **fixed**: a wide table scrolls inside its own box | `371ab03` | QA's render check, User Guide: 0 overflows at 900 / 1200 / 1600 px, dark and light |
| QA9-508 credits and licence texts | **fixed**: `vendor/licenses/` (25 files, index `README.md`) shipped as `Contents/Resources/licenses/` and in the manual (*Licences* page); Credits names QOI, sdefl, sinfl, rprand and says where the texts are; THIRD-PARTY "What ships" complete | `9109e61` | `bundle-app.sh --test` "licences" (copies identical, every file linked, every component credited); mutations: a removed text and a removed credit FAIL |
| QA9-509 PURITY rows | **fixed**: the true reasons for `ideil_sys.c` / `ideil_net.c`, seven truncated purposes (three QA found, four more), the External.lean note; the generator of the rows was a one-off, so the gate now fails on a purpose that stops mid-sentence | `4655444`, `eb1c4a7` | `purity-doc.py selftest` (3 cases); the old ledger fails it with 6 rows |
| QA9-510 356 page-level anchors | **fixed in the fork**: a page's `<h1>` carries its part's id (root page too) | verso `35bc5b74` / `ea2e2ab3`; IDEiL `60e8998` | fork test `pageTitleCarriesItsTag` (verso `lake test` 770 passed, 0 failed); link crawl: 0 broken anchors (was 356 targets); `/tmp/rok5` 22 → 0, `/tmp/noper5` 13 → 0 |
| QA9-511 ugly URLs | **fixed** for the seven pages QA named (`file :=`; the Non-Lean generator writes them); the API module pages keep Verso's `Ideil___Core___…` slugs (their URLs are used by tests and links) | `ee1d289` | the site's directories |
| QA9-512 API pages | **fixed**: heading-only section comments left out (0 runs on 182 pages), TOC wraps long names, long inline names wrap (GoTo 948 → fits), the header title hides when squeezed (not reproduced at 130 / 150 / 165 / 180 columns in the app; Chromium fine at 480 – 900 px); `WP5-V2` / `WP-11` are decision-file paths in References, left | `3de7ff3` | QA's render check on the Engine pages: 0 problems |
| QA9-513 prose | **fixed**: the regex budget described and made visible (`findAll` keeps the flag; find bar `n+ (stopped early)`; Find in Files truncated, next files still searched); `$1`–`$99`; the Key Reference says what it leaves out; terminal vs window title; the status hint is `F1 commands` and opens the palette, as F1 | `3e407fc`, `30c346b` | `R6F5Fixes` (5 budget checks), `M2Mouse` status hint |
| QA9-514 BSD grep | **fixed** | `c79affa` | the counter's self-check in `--test` (the old order counts 2 and prints the error) |
| QA9-515 idle CPU with a web tab | **fixed**: the wait serves the run loop and a page's events wake it, so the 16 ms tick for web tabs went | `c501bc6` | `idle_cpu.sh` web-tab run (≤ editor + 40 ms); fails on the old loop |
| QA9-516 interrupted reload | **fixed**: `NSURLErrorCancelled` and WebKit's 102 ("Frame load interrupted") are a superseded load, not a failure | `45b646b` | t1b flow `interrupt`: 3 / 3 FAIL before, 5 / 5 PASS after (both error paths seen in the trace) |

### Idle CPU (QA9-515), 10 s after a 15 s settle, `.lake/build/bin/ideil-gui`, GUI lock

| | editor | fixture site in front | the manual in front |
|---|---:|---:|---:|
| before | 20 ms | 90, 160, 130 ms | 140, 150 ms |
| after | 20 – 30 ms | 20, 20, 20 ms | 20, 20 ms |

### Keys before and after (QA9-505)

The full table (84 commands, 39 changed) and every departure are in
`docs/decisions/WP6-F5-keys.md`. Departures from VS Code for Mac: `Option-\`` also toggles the
terminal; `Cmd-R` restarts the Lean engine; `Cmd-Shift-Enter` toggles the infoview (the Lean
extension's key); `Option-Enter` is also Quick Fix; Explorer rename stays `F2` (VS Code: `Enter`);
`Cmd-K 1 / 2 / J / V` kept; Reset Zoom has no key (`Cmd-0` is VS Code's Focus Side Bar,
`Cmd-Numpad0` is not decoded); `Cmd-Shift-[ / ]` not added; `Cmd-,` does nothing (no settings
editor); Copy Line Up / Down and Indent / Outdent are not in a menu.

### Real input (bundled `dist/IDEiL.app`, guarded `mac-drive.sh`, pinned pid, GUI lock; 06:33–06:42)

| Key | Result | Shot (`docs/qa/round7/f5/`) |
|---|---|---|
| Control-G 3 Enter | Go to Line: Ln 3 | `keys_01_ctrl_g_line3.png` |
| Cmd-] / Cmd-[ | line 3 indented by two spaces / back | `keys_02_…`, `keys_03_…` |
| Option-Shift-Down / Up | the line copied down (cursor Ln 4) / up (cursor on the upper copy) | `keys_04_…`, `keys_05_…` |
| Cmd-G / Cmd-Shift-G | next match (1/3, Ln 2) / previous (3/3, Ln 4), the find widget shown | `keys_07_…`, `keys_08_…` |
| Control-minus | Go Back | `keys_09_ctrl_minus_back.png` |
| Cmd-L, Cmd-E, Cmd-D, Cmd-T | nothing (no change, no picker) | `keys_10_…` |
| Option-Cmd-F | Replace row | `keys_11_…` |
| Cmd-Option-Right / Left | next / previous tab | `keys_12_…`, `keys_13_…` |
| Control-R | Open Recent | `keys_14_…` |
| Cmd-K M / Cmd-K Cmd-S | language picker / key reference (with the new keys) | `keys_15_…`, `keys_16_…` |
| Cmd-N | new untitled file | `keys_17_…` |
| Cmd-O | the native "Open a file in IDEiL" panel | `keys_18_cmd_o_open_file_panel.png` (crop of a full-screen capture) |
| F1 | the command palette | `keys_19_f1_palette.png` |
| Control-Shift-` | a new shell in the terminal panel | `keys_20_…` |

Observed, not caused by F-5 and not investigated: with the terminal panel focused, Cmd-O and F1
go to the shell (`keys_18b`, `keys_21`: VS Code skips the shell for them); in the first run F1
right after the native Open panel was closed with Esc did nothing (the window had not become key
again; a fresh launch: F1 works).

## Goldens and digests

Goldens `tests/gui/golden/v3_3_problems.png`, `v3_4_palette.png`, `v3_5_tab_menu.png`,
`v3_6_find.png` regenerated (`golden.sh --update-goldens`, which writes half-size files as the
other five already were; the four were 2880 px wide before): the status bar's hint and the
palette's key chips (Duplicate Line's Option-Shift-Down, Redraw Screen without a key); then two
comparison runs, all nine at 0 px. The other five were rewritten by the update with the same pixels
and restored unchanged. `tests/b5/hit-digests.txt` regenerated twice, each after two identical
runs: for QA9-513 (33 scenes: the status bar's `F1 help` → `F1 commands` and the status targets
that moved; checked with `IDEIL_B5_HIT_DUMP` diffs) and for QA9-505 (2 scenes, `palette` and
`key-reference`: the key chips only).

## Check names

`ideil-test`: 1073 = 1073 (one renamed by the hint text). `ideil-gui-test` (against this branch's
start): +23 new `F-5 …` checks in `LeanTests/WebToolbarKeyRegressions.lean` (three run only on macOS), +1 `D1 docs` check; renamed: `D1
docs: the bundle's resources first…` (+ `then the installed app`), `D1 docs: the messages name…`,
`M2 status: F1 help opens the key reference` → `…F1 commands opens the command palette, as F1
does`, `GUI: Cmd-K Cmd-P pins…` → `…is a chord…`, `B4 the key makes the request` → `B4 the command
makes the request`, `QA9-201 shown keys: Go Back is Control-minus first…` → `…(the menu's key;
Cmd-O opens a file)…`; none removed.

## Test projects

`/tmp/rok5` and `/tmp/noper5` moved to verso `ea2e2ab3` on APFS clones first (Rokicki build 5 s,
site 40 s; Noperthedron build 105 s, site 17 s; link crawls 0 broken anchors), then on the
originals, sites built into `_out/site.f5` and swapped in (24 and 15 files differ: the page
titles' ids). QA-2 had finished on main before the swap.

## Acceptance

`bash scripts/accept.sh` on `e481fc1` (main `614f1fb` merged), logs `.lake/accept/20261112-065153/`.
No stage retried.

| check | result | seconds | dumps | summary |
|---|---|---:|---:|---|
| build | PASS | 2 | 0 | every target |
| qa | PASS | 203 | 0 | QA PASS (full): every stage ok, incl. the new `docs-selftest`, purity, brand, style, doc-check, api |
| pty | PASS | 135 | 0 | 225 tests OK |
| engine | PASS | 175 | 0 | 309 passed, 0 failed |
| docs-bundle | PASS | 41 | 0 | docs-build PASS (360 pages, 81 MB) |
| gui-smoke | PASS | 166 | 0 | PASS (incl. t1b `interrupt`, `d1_help` expects) |
| gui-regress | PASS | 53 | 0 | golden PASS |
| mac-free | PASS | 67 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 49 | 0 | document, argv, worker PASS (and the licences check) |
| menu-check | PASS | 15 | 0 | PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 0 | 20 ms editor, 20 ms web tab in front, per 10 s |
| crashdump | PASS | 5 | 0 | 0 new crash dumps |

```
accept: wall 387 s; GUI lock held 130 s, waited 0 s for it; IDEIL_TEST_JOBS=8
ACCEPT PASS (13 checks)
```

The run before it (`.lake/accept/20261112-063748/`) failed only gui-regress's golden (the hint
and the key chips), which led to the golden update above. Also: `style-check.sh` 0 violations,
707 of 707 enforced; `ideil-doc-check --enforce` PASS; `api-coverage.sh --strict` PASS;
`bundle-app.sh --test --dmg` PASS (dmg 137 MB); QA's offline crawl 360 / 360 pages, 0 remote; link
crawl 0 broken anchors (one pre-existing false positive: a JS template `${x[` in Verso's find page,
also on main); verso `lake test` 770 passed, 0 failed.

## Left for the owner

* GMP's LGPL terms for a statically linked public binary, and whether shipping the texts as done
  here is enough (no legal claim is made anywhere).
* First launch of a downloaded (quarantined) dmg on current macOS: the manual's text is not verified.
* The key choices and departures (`WP6-F5-keys.md`), especially Explorer Enter / F2, `Option-Enter`.
* The API reference's module page URLs (`Ideil___Core___Regex`) were left as Verso makes them.
* The focus after the native Open panel and the terminal's key pass-through (observed above).
