# WP6-R status: final regression, round report and installation (round 6)

Branch `wt-r` (worktree `/Users/eric/Github/IDEIL-wt-r`), cut from main `7c1e432a` (F-6's last commit). Model:
Opus; one Sonnet subagent (read-only) collected the numbers of the status files for the report. Machine: M2 Ultra,
display 2560 × 1440 at 1×, phone hotspot. Written as the work goes (the overseer's instruction after the
restart): each section is committed when it is done.

## Timeline

- 2026-11-12 08:28 start; acceptance pass 1, gates, fork suites, the first part of the journey.
- ≈ 09:00 a network drop cut the agent off; ≈ 09:14 the owner restarted the machine himself ("something
  wasn't stable"). `/tmp` was wiped (test projects, fork copies, journey captures). The worktree, its
  `.lake/accept/20261112-082859` logs and `dist/` survived. Results below that were measured before the
  restart are marked **(before the restart)**; their raw logs under `/tmp` are gone, the numbers are as they
  were read from them at the time.
- 09:17 resumed: test projects recreated (below), then the rest of step 1.

## Step 1a: acceptance pass 1 (`bash scripts/accept.sh --force`, worktree `7c1e432a`, 08:28:59, before the restart)

Logs: `.lake/accept/20261112-082859/`.

| check | result | seconds | dumps | summary |
|---|---|---|---|---|
| build | PASS | 82 | 0 | Build completed successfully (574 jobs). Build completed successfully (816 jobs). |
| qa | PASS | 284 | 0 | QA PASS (full, 284s): every stage ok (unit 1073/0, gui stub 3052/0, engine-unit 354/0; purity, brand, style, doc-check, layer, api, feature-coverage, theme-sync, home-guard-selftest …); pty and docs run as their own rows |
| pty | PASS | 188 | 0 | Ran 241 tests in 188.261s OK |
| engine | PASS | 366 | 0 | engine tests: 309 passed, 0 failed (`feat:refs` retried alone: its first run failed `features.refs@19:8 [embedded]` under load, passed alone) |
| docs-bundle | PASS | 334 | 0 | docs-build: PASS (362 pages, 107M) bundle-app: OK |
| gui-smoke | PASS | 326 | 0 | gui-smoke: PASS |
| gui-regress | PASS | 202 | 0 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 201 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 36 | 0 | document: PASS argv: PASS worker: PASS |
| menu-check | PASS | 11 | 0 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 0 | 10 ms of CPU in 10 s idle, editor (0 %); 10 ms, web tab in front (0 %) |
| crashdump | PASS | 5 | 0 | 0 new crash dumps from this checkout (0 from elsewhere; 13 before) |
| home-guard | PASS | 1 | 0 | home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under /Users/eric) |

`accept: wall 576 s; GUI lock held 113 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (14 checks)`.

## Step 1b: gates one by one (worktree `7c1e432a`, before the restart)

| gate | result |
|---|---|
| `lake build --wfail` (default targets; then `ideil-test ideil-gui-test ideil-engine-test ideil-gui ideil-engine ideil ideil-doc-check`) | Build completed successfully (574 jobs), (807 jobs); 0 warnings; `linter.missingDocs` on in both libraries (`lakefile.lean` lines 189, 236) |
| `scripts/style-check.sh --enforce` | 0 violations in 0 of 713 files; PASS (every Lean file enforced: `scripts/style-enforced.txt` covers them) |
| `lake exe ideil-doc-check --enforce` | 0 undocumented in 361 modules, 0 not built or stale; PASS (9 s) |
| `scripts/api-coverage.sh --strict` | 279 modules, 7,215 public declarations (3,989 declaration blocks), 12 layer pages; allow-list empty; PASS (5 s) |
| `scripts/layer-check.sh` | 279 modules in 12 layers, 787 imports between them, 0 exceptions, UI core of 190 modules; PASS |
| `scripts/purity-check.sh` | PASS (ledger, self-tests, `manual/Manual/NonLean.lean` matches the ledger) |
| `scripts/brand-check.sh` | PASS (2,488 tracked files) |
| `scripts/feature-coverage.sh` | PASS: 717 rows, 679 covered, 0 none, 38 n.a., 0 pending |
| `scripts/docs-build.sh` | PASS (362 pages, 80M; fresh fingerprint); docs-coverage: FEATURES 717/717, `IDEIL_*` 91/91, modules 279/279; 0 warnings |
| generators `--check` | `scripts/docs-reference.sh --check` (Key and Command References) current; `purity-doc.py chapter --check` (Non-Lean Surface) current; `gen-theme-vscode.py --check` OK (1.146.0 snapshot) |

## Step 1c: forks (`sbs` heads verso `ea2e2ab3`, subverso `7202fb62`, verso-blueprint `01221494`; before the restart)

APFS copies under `/tmp/r6-forks/` (the clones in `~/Github` were only read; `.DS_Store` files deleted in the copy's
`static-web`). Nothing pushed anywhere.

| repo | check | result | baseline |
|---|---|---|---|
| verso | `lake build` | Build completed successfully (842 jobs) | 840 jobs (F-3) |
| verso | `lake test` | **770 passed, 0 failed, 0 errors**; interactive 17 / 17 (5 min 42 s for build + test) | 770 / 0 (F-5) |
| subverso | `lake build` (v4.29.0-rc7) | Build completed successfully (55 jobs) | 55 |
| subverso | `lake exe subverso-tests` (full) | fails at the first demo build, as in round 5: dyld refuses the Lean 4.8.0 `subverso-extract-mod` ("__DATA_CONST segment missing SG_READ_ONLY flag", exit 134) | same (round 5 R) |
| subverso | the harness without the demo sections (copy only) | induction / cases alts OK, async auxiliary names OK, **Declaration sources OK** | same |
| verso-blueprint | `lake build`; `scripts/lean-low-priority lake test` | 1,109 jobs; exit 0 | exit 0 |
| verso-blueprint | `generate-test-blueprints.sh` + `validate-test-blueprints.sh` | browser **6 failed, 93 passed, 95 skipped** — the same six (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) | 6 / 93 / 95 (F-3) |

## Step 1d: test projects recreated after the restart (09:20–)

Offline-friendly recipe of `docs/PLAN-6.md` "Test projects" (package checkouts from the Rokicki checkout's
`.lake/packages`, read and APFS-cloned only; forks from the local clones; oleans from `~/.cache/mathlib`), each
network step under a byte guard on `en1`.

| step | received | time | result |
|---|---|---|---|
| `/tmp/rok5`: `git clone --reference … -b lean-4.35` | (in the next row's total) | | `f160ed7` |
| `/tmp/rok5`: `lake update VersoBlueprint verso subverso` (after `git checkout -f origin/sbs` in the three `--no-checkout` fork clones: Lake refused them as "local changes") | 2,661 KiB | 122 s | manifest: mathlib `56a00585`, VersoBlueprint `01221494`, verso `ea2e2ab3`, subverso `7202fb62`; `cache get`: No files to download |
| `/tmp/rok5`: `lake build` | 150 KiB | 18 s | 9,056 jobs |
| `/tmp/noper5`: `git clone` + `git submodule update --init --recursive` | 387 KiB + 18,098 KiB | | `3071cda` |
| `/tmp/ideil-preflight-mathlib`: `lake update` + `lake build` | 543 KiB + 13 KiB | 22 s | 128 jobs |
| `/tmp/noper5`: packages = APFS clone of `/tmp/rok5`'s; `lake update VersoBlueprint verso subverso` | 198 KiB | 28 s | same fork pins |
| `/tmp/noper5`: `lake build`; `lake exe vbp build --output _out/site --reproducible` | 280 KiB; 66 KiB | 101 s; 75 s | 6,149 jobs; site exit 0 |
| `/tmp/rok5`: `lake exe vbp build --output _out/site --reproducible` | 19,598 KiB (the counter is the whole interface's: other traffic of the machine included; the build log shows no download) | 196 s | site exit 0 |

Local-only edits as in PLAN-6: the three fork `require`s in place of upstream VersoBlueprint; `(sideBySide := true)` and
the sidebar links in `BlueprintMain.lean` / `Main.lean`; `{blueprint_work_queue}` before `{blueprint_graph}`.
In all about 42 MiB received (18 MiB of it Noperthedron's submodules).

## Step 1e: the sites built from the forks, and the manual: offline and links (`docs/qa/round7/tools/qa3_site.mjs`)

| site | pages | offline (every non-local request refused) | link crawl |
|---|---|---|---|
| Rokicki (`/tmp/rok5/_out/site`) | 25 | 25 / 25 loaded, 1,307 requests, **0 remote**, 0 errors | 2,202 links, **0 broken anchors**; browser sample 1,473 hrefs, 0 broken |
| Noperthedron (`/tmp/noper5/_out/site`) | 16 | 16 / 16, 832 requests, **0 remote**, 0 errors | 2,400 links, **0 broken anchors**; browser sample 1,705 hrefs, 0 broken |
| the manual (`manual/_out/html-multi`, the bundled copy) | 362 | 362 / 362, 10,873 requests, **0 remote**, 0 errors (242 s) | 84,238 links (79,891 internal), **0 broken anchors**; browser sample 8,499 hrefs, 0 broken |

Each crawl's static parse names one "broken file", `find/index.html -> ${x[`: a template literal inside Verso's
search page script, not a link (the false positive F-5 noted); the browser samples find nothing broken.

## Step 1f: acceptance pass 2 (`bash scripts/accept.sh --force`, worktree `34012656` = `7c1e432a` + this status file, 09:31, after the restart)

Logs: `.lake/accept/20261112-093129/`.

| check | result | seconds | dumps | summary |
|---|---|---|---|---|
| build | PASS | 1 | 0 | Build completed successfully (574 jobs). Build completed successfully (816 jobs). (nothing to rebuild) |
| qa | PASS | 158 | 0 | QA PASS (full, 158s): every stage ok (unit 1073/0, gui stub 3052/0, engine-unit 354/0, …) |
| pty | PASS | 142 | 0 | Ran 241 tests in 142.634s OK (skipped=3) |
| engine | PASS | 189 | 0 | engine tests: 309 passed, 0 failed (nothing retried) |
| docs-bundle | PASS | 45 | 0 | docs-build: fresh (fingerprint unchanged since pass 1's build) PASS (362 pages, 80M); bundle-app: OK |
| gui-smoke | PASS | 193 | 0 | gui-smoke: PASS |
| gui-regress | PASS | 54 | 0 | golden: PASS gui-regress: PASS |
| mac-free | PASS | 99 | 0 | MAC SMOKE PASS |
| bundle-test | PASS | 35 | 0 | document: PASS argv: PASS worker: PASS |
| menu-check | PASS | 11 | 0 | mac-menu-check: PASS |
| mac-locked | PASS | 14 | 0 | MAC SMOKE PASS |
| idle-cpu | PASS | 51 | 0 | 70 ms of CPU in 10 s idle, editor (0 %); 60 ms, web tab in front (0 %) |
| crashdump | PASS | 5 | 0 | 0 new crash dumps from this checkout (0 from elsewhere; 20 before) |
| home-guard | PASS | 1 | 0 | home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under /Users/eric) |

`accept: wall 321 s; GUI lock held 112 s, waited 0 s for it; IDEIL_TEST_JOBS=8` — `ACCEPT PASS (14 checks)`.

Crash dumps: the 7 between the passes ("13 before" → "20 before", `~/Library/Application Support/Code/Crashpad/completed`,
08:39–08:41, 16–98 KB each, 1.8 MB in all) are from R's fork suites, which ran in this VS Code terminal without
`scripts/crashpad_off.py` (subverso's refused 4.8.0 demo binary, verso's test runner). Listed for the overseer; not
deleted. Memory during the runs: `memory_pressure` 96–97 % free, 0 pages in the compressor.

## Step 1g: the real-project journey, part A (bundled `dist/IDEiL.app` of `7c1e432a`, 09:38–09:47)

Scripted background instances of the bundle's executable (`docs/qa/round7/tools/qa2_run.sh`, QA's isolation settings,
stamped logs, `QA2=/tmp/r6`), on APFS clones `/tmp/r6/rok` (scratch branch `r6-scratch`), `/tmp/r6/noper`,
`/tmp/r6/rokbad`, `/tmp/r6/oldtc`; QA-2's journey scripts plus R's `tools/r_*.txt`. Captures `docs/qa/round7/r/`
(downscaled). Every run quit by its own `quit` step (exit 0) unless noted.

| # | check | result | capture |
|---|---|---|---|
| A1 | Rokicki journey 1 (`qa2_rok_journey.txt`, Defs.lean): clean elaboration, Go to Symbol (90:9), goals at 93:5, hover, go to definition into Lean's `Tactics.lean` 913:1 and back, into Mathlib's `Core.lean` (read-only) and back with Control-minus, references (3 rows), completion, an error (2 diagnostics) → Problems → next / previous → 6 undos → clean, sorry tracker, quick open `Chi4`, split / join, Light 2026, theme editor, Dark 2026 | 9 expects ok, 0 failed | `rok_r2_goals`, `rok_r4_def_mathlib`, `rok_r5_refs`, `rok_r6_completion`, `rok_r7_error`, `rok_r9_split` |
| A2 | **reference highlight** (QA9-605, the rows QA-2 named: `rokickiDigit_le_one` at 79:12) | all three rows highlight the whole name, indented rows included | `rok_refs_highlight_crop` |
| A3 | Rokicki journey 2 (`qa2_rok_journey2.txt`): Find in Files `oddPrime` 1,352 / whole word 500 / regex 1,352; Replace in Files `oddPrime_(\w+)` → `oddPrime__$1`: 478 in 16 files, confirm dialog; Save All; Git commit of an unchanged file now says why (`Git commit failed: no changes added to commit (use "git add" …)`, QA9-612); terminal `echo` → output; Markdown preview to the side; image tab; typed TeX rendered (`math ready 4 … drawn 3`); Help ▸ Documentation | 9 expects ok, 0 failed | `rok_j1_replaced`, `rok_j3_commit_failed_reason`, `rok_j4_terminal`, `rok_j7_math`, `rok_j9_docs` |
| A4 | **search highlight** (QA9-606: rows with `χ₄` before the match) | no gap before the highlight | `rok_search_highlight_crop` |
| A5 | **infoview goal width** (QA9-607, `tools/r_goalwidth.txt`, 93:5) | at the default pane width the goal is laid out for the pane (one engine line break per ~30 columns, nothing wrapped again by the pane); after Infoview: Wider ×6 it is printed again, wider: `this : Nat.nth Nat.Prime (k + 1) % 4 = 1 ∨` / `Nat.nth Nat.Prime (k + 1) % 4 = 3` (probe `goals` before / after). A window resize alone leaves the pane's width (points) and so the goal unchanged, as designed | `r_goal_default`, `r_goal_wider` |
| A6 | **malformed `lean-toolchain`** (QA9-601, `tools/r_badtc.txt`, a Rokicki clone with `garbage` as its toolchain) | Blueprint ▸ Open: `Blueprint rebuild failed (exit 1): showing the last good build; see the Build panel` (the old site shown); Blueprint ▸ Build: `cannot resolve the toolchain …` on screen, `Build: vbp build: exit 1 in 0.0 s`; an edit after it works; the app quits normally (exit 0). No freeze | `badtc_open`, `badtc_build` |
| A7 | **loose file, network lookup blocked** (QA9-603, `tools/r_loose.txt`; sleeping fake `lean` / `elan` / `lake` first on `PATH`) | `Loose.lean`'s type error reported **471 ms** after the launch (before the restart: 544 ms) | `loose_offline` |
| A8 | **regex step budget** (QA9-513, `tools/r_regex.txt`, a 20,000-character line) | find bar `1/54+ (stopped early)`; Find in Files with regex on: tab `Search (56+)`, the short file still searched | `regex_findbar`, `regex_files` |
| A9 | **the second web tab's toolbar** (QA9-504, `tools/r_web2.txt`: Noperthedron site + the manual side by side) | both toolbars drawn; targets `web:reload`, `web:2:reload`, `web:2:back` present | `web_two_toolbars` |
| A10 | other toolchain (`tests/fixtures/oldtc`, 4.34.1, `qa2_oldtc_journey.txt` on `Oldtc/Outline.lean`) | external engine, outline, an error (2 diagnostics) and its undo; hover / go to definition: `Not available with the external engine` (the known gap) | `oldtc_outline`, `oldtc_error` |
| A11 | **Help ▸ Documentation → API page → source link** (`qa2_docs_source.txt`) | the manual (`The IDEiL Manual`), the API page of `Ideil.Core.Buffer`, its `ideil:source` link (a scripted click = a gesture) → `Buffer.lean` read-only from `Contents/Resources/src`; page-script navigations to `ideil:` / `lean:` open nothing; a link to `../../../../etc/hosts` is refused: `… is not a file of IDEiL's source (…/Contents/Resources/src)` | `docs_source_readonly` |

Notes: a first run of `r_web2.txt` waited on `webtabs ~ 2`, which the first tab's port number matched (script error,
fixed to wait for the manual's title). QA-2's Noperthedron journey (`qa2_noper_journey.txt`) fails its reload check on
this build twice: the script runs Blueprint ▸ Open right after the rebuild, which (as since round 5's B8,
`openSiteAt` → `activateWebTab` with the site's root) loads the home page into the reused tab, so the edited
Introduction text is not on the page it checks; the web trace shows the edited page reloaded first (`keep-reload`).
It passed for QA-2 only because its Open fell inside the rebuild. Not a regression; the timing measurement below
(part B) checks the reloaded page itself.

## Step 1h: the VS Code Mac key table by real input (`docs/decisions/WP6-F5-keys.md`; 09:42–09:57)

`tools/r_keys.sh` (and `r_keys2.sh` for re-checks from a fresh state): the bundle's executable started by
`tools/q.sh` with an in-app probe clock (an `IDEIL_GUI_SCRIPT` of `wait 500` + `probe` lines only: it injects
nothing; the probes say what each key did), keys only through the guarded `scripts/mac-drive.sh` on the pinned pid
(`selftest: PASS` first), presses on tabs in-process (`itap`), quit by an in-process press on the red light; under
the GUI lock. Result tables: `docs/qa/round7/r/keys_run1.tsv`, `keys_run2_before_fix.tsv`, `keys_run3_after_fix.tsv`.

| key (as pressed) | expected (F-5's table) | result |
|---|---|---|
| Control-G, `3`, Enter | Go to Line | Ln 3 — pass |
| Cmd-] / Cmd-[ | Indent / Outdent Line | `  def b := foo` / back — pass |
| Option-Shift-Down / Option-Shift-Up | Duplicate Line (copy down) / Copy Line Up | 5 → 6 → 7 lines, cursor on the lower / upper copy — pass |
| Cmd-G / Cmd-Shift-G | Find Next / Previous | 3:1 → 5:10 → 3:10 — pass |
| Control-minus | Go Back | 5:1 → 3:10 — pass |
| Cmd-L, Cmd-E, Cmd-D, Cmd-T, F4, F5, F7, F9, F10, Cmd-Shift-D, Control-H | nothing | nothing changed (tab, lines, overlay, panel, infoview, cursor, sidebar) — pass |
| Cmd-K Cmd-P, Cmd-K Cmd-C, Cmd-K Cmd-U, Cmd-K Cmd-F, Cmd-K O | nothing | nothing; the status line says the chord is not bound — pass (its wording: QA9-702 below) |
| **Cmd-0** | nothing | **typed `0` into the file** (`def b := foo0`) — **QA9-701, fixed in R**; after the fix: nothing — pass |
| Cmd-PgDn | (Next Tab moved to Cmd-Option-Right) | no tab change; it moves the cursor as Page Down does (Cmd ignored) — noted, not a binding |
| Cmd-Option-F | Replace | find widget with the replace row — pass (`keys_02_cmd_option_f_replace`) |
| Cmd-Option-Right / Left | Next / Previous Tab | A → B → A — pass |
| Control-R, Cmd-K M, Cmd-K Cmd-T | Open Recent / Change Language Mode / Color Theme pickers | each picker — pass |
| Cmd-K Cmd-S | Key Reference | the Keyboard Shortcuts overlay with the new keys — pass (`keys_03_key_reference`) |
| Cmd-N | New File | `untitled-1.lean` tab — pass (run 2; in run 1 the key-reference overlay was still open) |
| Cmd-Option-S / Cmd-Option-T | Save All / Close Other Tabs | `Saved 1 file`, dirty → clean / one tab left — pass |
| Cmd-Shift-Enter, Cmd-Shift-M, Cmd-Shift-B | Toggle Infoview, Problems, Build Project | infoview off, Problems panel, Build panel — pass |
| Cmd-K P | Copy Path | `Copied /tmp/r6/keys/work/A.lean` (this wrote the system pasteboard) — pass |
| Control-Shift-` | New Terminal | a shell in the terminal panel, focus there — pass (`keys_04_new_terminal`) |
| F1, Cmd-P with the terminal focused | the palette / Go to File, not the shell (QA9-616) | both reach the app — pass |
| Cmd-K F | Close Folder | pass (`keys_06_close_folder`) |
| **messages naming keys**: the chord message | `Cmd-K Cmd-P is not bound` | was `Cmd-K Ctrl-P is not bound` — **QA9-702, fixed in R**; after: `Cmd-K Cmd-P is not bound`, `Cmd-K O is not bound` — pass. Other messages seen: `Cmd-K was pressed; waiting for the second key`, status hint `F1 commands` |
| Cmd-O | Open File… (native panel) | the native "Open a file in IDEiL" panel — pass |
| F1 after the Open panel was closed with Esc (F-5's observation) | the palette | **not decidable by agents**: a pid-posted Esc does not reach the panel (its UI is not in IDEiL's process); the app stays in the panel's modal session (the probe clock stops at Cmd-O and never resumes), so F1 / an in-process press do nothing until the instance is killed. Stays on the owner's hand-check list |

### Fixed in R

| row | fix | commit | test |
|---|---|---|---|
| QA9-701 (P3) Cmd-0 / Cmd-3…9 / Control-0 typed the digit | the reducer's last step types a character only without Ctrl / Cmd (VS Code types nothing on an unbound chord) | `d00c878` | `LeanTests/KeyChordRegressions.lean` chordCharChecks (fails on the old code); real input after the fix (run 3) |
| QA9-702 (P4) `Cmd-K Ctrl-P is not bound` | `State.chordKeyName`: Cmd keys as `Cmd-`, a letter in upper case | `d00c878` | R6RFixes chordMessageChecks (2 of 2 fail on the old code); real input (run 3) |

Gates after the fix: gui stub 3,057 / 0 (3,052 + 5), `style-check --enforce` 0 violations in 714 files, doc-check 0
undocumented in 361 modules, `api-coverage --strict` PASS (7,216 declarations; `Ideil.UI.Update`'s page regenerated),
layer, feature-coverage PASS; `docs-build.sh --force` PASS in 52 s (362 pages); bundle rebuilt and `--test --dmg` OK,
identity `0.0.1 (commit d00c878cfcac, source 28446f0a5bee, Lean 4.35.0, 2026-11-12)`.

## Step 1i: the journey, part B — blueprint times (bundle of `d00c878`; `tools/r_bp_noper.txt`, `r_bp_rok.txt`)

Fresh blueprint cache per run (`IDEIL_BLUEPRINT_CACHE` in the run's directory), the site already built in the clone;
the chapter edited in the other editor group with the site's Introduction page open beside it; times from the stamped
log (save → the marker text on the open page) and `IDEIL_BLUEPRINT_TRACE` (`docs/qa/round7/r/bp_*.trace`).

| | Noperthedron | Rokicki |
|---|---|---|
| first Blueprint ▸ Open (launch → page) | 2.74 s after the launch; `check fresh (adopted) in 33 ms: 66 files` | 2.91 s, shown at once with the rebuild banner: `check stale [all] (no record of the last build)` (R's `git checkout` of the chapters after journey 2 had made them newer than the site), full resident build 45.6 s in the background |
| **second open** (Close Web View → Open → page) | **0.26 s** (`check fresh in 1 ms … 0 read`) | **0.26 s** |
| first edit of a session (save → reload) | 28.7 s (new resident session; its build 26.5 s) | 41.8 s (the full rebuild above, then the chapter) |
| **edit → reload, prepared session** | **3.73 s, 3.88 s** (builds 1.50 s, 1.55 s; the 2 s save debounce) | **3.25 s, 3.10 s** (builds 0.93 s, 0.88 s) |

Round 5 (R5 report): second open ≈ 0.16 s; one-chapter rebuild 18–27 s (Noperthedron) / 27–50 s (Rokicki). QA-2 (this
round): Noperthedron save-to-reload 3.2 s. Captures `bp_noper_reload2/3`, `bp_rok_reload2/3`.

## Step 1j: the journey, part B — CPU and frame time (bundle of `d00c878`)

`tools/qa2_cpu.sh` (the app's own CPU time by `ps` over 20 s after a settle; the worker not counted), background
instances, 1×. **Method note:** a first series read 40–59 % of a core everywhere: R's hold scripts ended in a long
`wait`, and a running `IDEIL_GUI_SCRIPT` keeps the frame loop awake (`Script.lean` `frameWanted` while steps remain);
QA-2's scripts ended. With the scripts ending after their setup (`tools/r_hold*.txt` now) the app idles; a second
series also read a dead pid (a stale `pid` file of the same run name) and was discarded. The numbers below are the
third series, run directory removed first.

| measure | QA-2 (`5cb489e`) | R (`d00c878`) |
|---|---|---|
| idle, editor (Rokicki `Defs.lean`, 20 s after 40 s; again after 70 s) | 50 ms / 20 s (0.25 %) | 170 ms / 20 s (**0.85 %**), 170 ms after 70 s; a loose file: 90 ms (0.45 %) |
| idle, infoview showing goals (93:5) | 60 ms (0.30 %) | 220 ms (1.10 %) |
| idle, web tab in front (Noperthedron site) | 290 ms (1.45 %); QA-3: 2.2 % | **100 ms (0.50 %)** (F-5's QA9-515) |
| 40k-line file while elaborating (5,000 sections), external / supervised | 5.50 / 5.55 % | **5.20 / 5.35 %** |
| 50k-line file, external / supervised | (A3: 6.1 / 6.6 %; round 5: 35–66 %) | **5.25 / 5.40 %** |
| keystroke frame (`IDEIL_GUI_TRACE` frame lines, 840-line file with 420 formulas, 40 keys + 10 Backspaces, engine off, 1×; two runs each) | on 17.02 / p95 17.46 ms, off 16.96 / 17.38 ms | **on 16.86 / p95 16.97–17.27 ms, off 16.82–16.87 / p95 16.95–17.02 ms**; frame interval 17 ms, p95 18 ms (one 60 Hz interval) |

The editor's idle CPU is higher than QA-2 measured (0.85 % against 0.25 %; accept's own idle-cpu check of
`ideil-gui` on `ok.lean`: 10 ms / 10 s in pass 1, 70 ms / 10 s in pass 2, both PASS under its 3 % bound). Not
investigated further; listed as open.

## Step 1k: the journey, part B — settings, signals, orphans, launch, memory, sizes (bundle of `d00c878`)

`tools/r_signals.sh` on the Rokicki clone (scripted background instances):

| check | result |
|---|---|
| settings written on change (QA9-608): Lean: Toggle Math Preview, the config read 5 s later | `mathPreview = off` already in the file |
| … and on SIGTERM: View: Toggle Sidebar, TERM at once | exit **143** (128 + 15) within 1 s; the file holds `sidebar = off` (the toggle just before) and `mathPreview = off` |
| no process left after a normal quit (file elaborated, the blueprint open) | children while running: `ideil-engine`; exit 0; none left 3 s after |
| … after SIGTERM / SIGKILL of the app while the worker elaborates | none left 5 s after either (the worker ends on end of input) |

Launch (`IDEIL_GUI_TRACE=1` launch phases, three launches of the bundle's executable on Rokicki `Defs.lean`, from
process start): `main` 72–78 ms, window 231–248 ms, menu 232–250 ms, **first frame 453–468 ms** (round 5's R:
0.93 s warm; QA-2: 0.65 s process total). `mac-menu-check` (an `open` launch): menu bar after 4.0 s in both
acceptance passes (F-2: 2.65–4.36 s). A launch with `HOME` redirected **and** no `ELAN_HOME` stops in the
"no toolchain" alert before the first frame (`ideil_gui_cocoa_prelaunch` → `noToolchain` → `NSAlert runModal`); in a
background instance that alert is not seen, so such a test run waits for ever — an R test-setup error (the
isolation script keeps `ELAN_HOME`), killed by R.

Memory (`tools/qa2_mem.sh` + `qa2_mem_session.txt`: 200 opens / closes, 50 blueprint reloads, a Markdown preview with
500 formulas; RSS every 5 s): 124 MB at the start, 247–280 MB while Mathlib's import elaborates (5–20 s), **253 MB
after the 200 opens (110–116 s), 257 MB after the reloads, 277 MB after the formulas** (`math ready 502 … failed
0`); no growth over the opens. QA-2: 122 → 207 → 217 → 232 MB (about 45 MB lower at each phase); not investigated.

Sizes: `dist/IDEiL.app` **452 MB** (`MacOS/` 366 MB, `Resources/` 86 MB: the manual 80 MB, the shipped source, 25
licence texts), `dist/IDEiL-0.0.1-arm64.dmg` **137 MB** (143,524,738 bytes). Round 5: 366 MB / 113 MB. Licences: 25
files in `Contents/Resources/licenses`, the manual's *Licences* page (`manual/_out/html-multi/Licences`), checked by
`bundle-app.sh --test` ("licences: PASS … every component named in Credits.html").

Docs build: `docs-build.sh --force` after one Lean source change: 52 s (D4: 171–199 s for a full build).

## Step 1l: acceptance after R's fixes (passes 3–5, `--force`)

| pass | tree | result | what failed and what R did |
|---|---|---|---|
| 3 | `5b6cf54e` (QA9-701 / 702 fix) | ACCEPT FAIL (qa) | R's own regressions: the terminal's unit check `chord unbound` (R had made the chord message's letter upper case in both UIs: now only in the macOS app, the terminal keeps `Ctrl-K x`) and the purity ledger (R's three tool scripts needed their own rows; Non-Lean Surface chapter regenerated). Commit `14109d8f` |
| 4 | `14109d8f` | ACCEPT FAIL (gui-smoke, mac-locked) | the `tmpfiles` flow, alone too: it counted the per-process files of **another worktree's running instance** (`IDEIL-wt-w1`: a `gui-smoke --flow markdown` loop under `gui-lock.sh … --why "watch: gui-smoke markdown"`, started from this session's scratchpad, i.e. not R's) as left behind by its own runs → **QA9-703**, fixed in `tests/gui/t1b.sh` (files of a live process are not counted; 4 of 5 alone runs failed before, 4 of 4 passed after). Commit `052a9d00`. (`gui-test` passed on its retry: `R6M2 timing` under that load) |
| 5 | `052a9d00` (final code) | **ACCEPT PASS (14 checks)** | wall 338 s, lock held 112 s (waited 10 s for the other holder); qa 189 s (unit 1,073, GUI stub 3,057, engine unit 354), pty 241 OK, engine 309 / 0, docs 362 pages, gui-smoke and gui-regress PASS, idle 30 / 40 ms per 10 s, 0 new crash dumps, **home-guard PASS (no change to 602 paths)** |

Logs `.lake/accept/20261112-103337/`, `…-104341/`, `…-105355/`.

## Step 2: report and hand-off

`docs/NIGHT-REPORT-6.md` (verdict, the eight items and the additions with numbers, acceptance and measurements,
forks, incidents, open items, decisions, round 7), `docs/HANDOFF.md` "Round 6 complete (2026-11-12) — start here",
a line in `docs/NIGHT-LOG-6.md`. The rule that no third-party vulnerability is described in the repository: two
passages written by S6 (`docs/status/WP6-S6.md`, `docs/decisions/WP6-S6-manual-dark-theme.md`) are replaced by the
embargo sentence (the git history still holds the old text).

## Step 1m: acceptance pass 6 on the commit that was installed (`4fbab85c`, `--force`, 11:01)

| check | result | seconds | summary |
|---|---|---|---|
| build | PASS | 2 | 574 + 818 jobs |
| qa | PASS | 155 | QA PASS (full, 156s), every stage ok |
| pty | PASS | 140 | Ran 241 tests OK |
| engine | PASS | 183 | 309 passed, 0 failed |
| docs-bundle | PASS | 42 | 362 pages; bundle-app OK |
| gui-smoke / gui-regress | PASS / PASS | 189 / 54 | goldens 0 px |
| mac-free / bundle-test / menu-check / mac-locked | PASS | 65 / 35 / 11 / 14 | |
| idle-cpu | PASS | 51 | 70 ms editor, 60 ms web tab per 10 s (0 %) |
| crashdump | PASS | 5 | 0 new crash dumps |
| home-guard | PASS | 1 | no change to 602 paths |

`accept: wall 318 s; GUI lock held 113 s, waited 0 s` — **`ACCEPT PASS (14 checks)`**.

## Step 3: installation (11:06–11:08)

- No IDEiL app from `/Applications` was running (`pgrep -fl '/Applications/IDE'`: empty, before and after).
  `/Applications` held the round-5 build as an app bundle named in capitals (the old product spelling).
- From the clean, committed worktree at `4fbab85c` (0 changed files): `bash scripts/bundle-app.sh --dmg --install`
  → exit 0, `== installed /Applications/IDEiL.app`; `/Applications` now holds exactly one IDEiL app, `IDEiL.app`
  (the round-5 copy replaced: the file system ignores case).
- Identity: `/Applications/IDEiL.app/Contents/MacOS/IDEiL --version` = `IDEiL 0.0.1 (commit 4fbab85c6f14, source
  30532769904a, Lean 4.35.0, 2026-11-12)`, the same as `dist/`; the installed main binary is byte-identical to
  `dist/`'s; `codesign --verify --deep --strict /Applications/IDEiL.app`: OK.
- Launched with the isolation settings and a scratch `HOME` (`tools/q.sh start /Applications/IDEiL.app`, `open -n`
  with `IDEIL_OPEN_ISOLATE`), under the GUI lock (it waited for the other worktree's holder): menu bar `Apple IDEiL
  File Edit View Go Lean Git Blueprint Terminal Window Help`; Help ▸ Documentation (an AX press on the pinned pid's own
  menu) opened *The IDEiL Manual* in a web tab (`docs/qa/round7/r/install_help_documentation.png`); quit by the
  in-process press on the red light: the process was gone 4 s later.
- **Home guard around the install and the launch** (`scripts/home_guard.py snapshot` before `bundle-app`, `compare`
  after the quit): **`home-guard: PASS (no change to 602 paths: ~/.config/ideil and ~/Library/*/*ideil* under
  /Users/eric)`**.
- The dmg stays at `/Users/eric/Github/IDEIL-wt-r/dist/IDEiL-0.0.1-arm64.dmg` (143,518,453 bytes; `IDEiL.app` and an
  `Applications` link).

Commits after the install: this status section and the report's (i) only (docs; no source file changed, so the
shipped source hash `30532769904a` stays valid; the identity names `4fbab85c`).
