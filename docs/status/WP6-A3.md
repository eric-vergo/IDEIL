# WP6-A3 status: open items I (non-View)

Branch `wt-a3` (worktree `/Users/eric/Github/IDEIL-wt-a3`), cut from main `7ce13d1`, main merged in three times
(M1 at `f80be3f`, A1b at `d1cef57`, M2 at `5b5f4ae`; the last merge put the round-6 GUI objects in one archive,
`lakefile.lean` `ideil_gui_r6_a`, because `moreLinkObjs`' `#[…]` literal stops elaborating past 32 targets). Brief: `docs/PLAN-6.md` "A3". Stub checks: `LeanTests/RegexEngine.lean`,
`LeanTests/FindAndSearch.lean` (library `R6A3Tests`, run by `ideil-gui-test`). Decisions:
`docs/decisions/WP6-A3-regex.md`, `WP6-A3-external-links.md`, `WP6-A3-first-click.md`.

## Items

| Item | Outcome | What changed | Verified by |
|---|---|---|---|
| QA8-303 first click on a window that is not key | fixed by reading + in-process test; physical click: Eric | no code change needed (GLFW's content view answers YES to `acceptsFirstMouse:`, `otool -tV` of `libraylib.a`'s `cocoa_window.m.o`: `mov w0, #0x1; ret`; nothing in `c/ideil_gui_mbtn.c`, `c/ideil_gui_input.c`, `Loop.readInput` or the reducer drops a press while the window is not key); new test hook `c/ideil_gui_inject2.m` (`blur` / `unblur`), taps log the main window's key state | `tests/gui/a3_firstclick_check.sh 5`: **10 of 10** first presses on the main window while another window of the process was key acted (tree folder, Explorer item), 10 taps logged `key=0` |
| QA8-318 CPU < 10 % while elaborating a 50k-line file | **fixed** (measured below) | background-only frames at 2 Hz (`Loop.bgFrameMs` 200 → 500; the idle wait stays 200 ms, `bgIdleMs`); the external engine's reader reads each body as bytes, drops a busy `$/lean/fileProgress` within 100 ms of the last one it handled (the newest dropped one is read by `status`, so the last progress / a `fatalError` is not lost) and reads progress fields without `Json.parse` (`External.fastProgressBytes?`); `State.enclosingScan` binary-searches the preorder symbols; the progressive semantic-token / declaration-status refreshes come every `progressiveAfterMs` per 5000 lines while busy | `top -l 22 -s 1` (last 20 samples) after 15 s, same machine and file as F-3's setup (table below); `sample` before / after; `R6A3Find` "A3 QA8-318 …" (fast path = JSON parse on `lean --server`'s bodies, busy prefix, enclosing scan = full scan, 2000 lookups on 50k lines < 200 ms); `tests/engine/run.sh` 301/301 |
| Web back arrow + named targets | fixed | `PxWeb.targets`: `web:back`, `web:forward`, `web:reload`, `web:url`, `web:lean`, `web:browser`, `web:detach` (the drawn rects), in `PxTargets.targets`; ◀ ▶ hit two cells (their pixel button; one cell before, so a press on the right half missed); ◀ ▶ dim without history (`hist <b><f>` event after each load, `WebTab.canBack` / `canForward`); tooltips | `R6A3Find` "A3 web: …" (a press on `@web:back` through the stub shell → `webview go 1 back`); `tests/gui/a3_web_mouse.txt` in gui-smoke (back / forward on a two-page local site, `expect page 1 title`) |
| Links to other sites → system browser | fixed | navigation delegate moved to `c/ideil_gui_webview5.m`: a main-frame link / form or `target=_blank` to an http(s) origin other than the tab's own (the last page IDEiL loaded) is cancelled → `open <url>` → `Cmd.openUrl`; `IDEIL_WEB_EXTERNAL=tab` keeps it in the tab (test hook); `lean:` / `ideil:` still first | `R6A3Find` "A3 web: an open event …", "IDEIL_WEB_EXTERNAL=tab …"; `a3_web_mouse` (`filecount $A3_OPEN_LOG` = 1, the tab stays on its page) |
| Find whole word + regex, both UIs | fixed | `Ideil/Core/Regex.lean` (Pike VM, syntax in its docstring and the regex decision); `SearchQuery {text, matchCase, wholeWord, regex}` used by `Find.search` and `Project.Search.searchFiles`; `FindState.wholeWord` / `regex` / `error`; buttons `[ab]` `[.*]` (TUI) and Codicon `whole-word` / `regex` toggles in the GUI input; Alt-W / Alt-R in the TUI bar, Cmd-Option-C / W / R (GUI, `Ctrl-Alt-*` bindings); Edit menu entries; Search tab header `Aa` `ab` `.*`; replace with `$1` / `$&` / `$0` / `$$` in the bar and Replace in Files (buffers and disk); an invalid pattern shows `Error: <msg>` in the count area and matches nothing; no abbreviations in the Find in Files prompt while `.*` is on; `Ideil.Core.isIdentChar` the one identifier test | `R6A3Regex` (72 table cases, 19 error cases, captures / expansion, whole word, smart case, 7 pathological patterns on 10k chars each < 50 ms, the quadratic case cut by the budget, 50k lines); `R6A3Find` (find bar, buttons, keys, menus, pixel widget, project search in memory and on disk); pty `111_a3_find_toggles`; GUI `a3_find_mouse` |

## QA8-318 measurement

`/tmp/ideil-a3/big/Big50k.lean` (50 000 lines: 5 000 sections × 8 `theorem tN : N + 0 = N := rfl`), opened
alone in `ideil-gui` (isolation env, a loose file: the external engine, as in PASS-3 F / F-3), `top -l 22 -s 1
-pid <gui>` 15 s after the launch, the last 20 samples (% of one core, GUI process, all threads). "before" =
the A3 branch's binary before any QA8-318 change (built at `f2f1071` plus the inject hook); the load average was 4–6 (other packages building).

| run | min | max | mean |
|---|---|---|---|
| before (4 runs, interleaved with the after runs) | 8.6 | 13.8 | 11.3–11.6 |
| after (final, `ad41a14`) | **5.0** | **7.6** | **6.1** |
| supervised engine (`IDEIL_ENGINE=supervised`), before | 9.4 | 14.2 | 12.0 |
| supervised engine, after | 4.9 | 8.2 | 6.6 |

Intermediate steps (for the record): the size-scaled progressive refreshes alone changed nothing on the
external engine (it has no semantic tokens); 2 Hz background frames: mean 8.9; a first text-based progress
reader was slower than `Json.parse` (string splitting; mean 15+) and was replaced by the byte reader plus the
100 ms drop, which gave the final numbers. What remains (`sample`): the 2 Hz frames' GL work on the main
thread (`ideil_gui_shape`'s shader batches, `BeginScissorMode` flushes) and the reader's `getLine`.

## Physical first click (QA8-303): for Eric

1. Start IDEiL with a folder, then click once into another app (Finder, Terminal) so it is in front.
2. Click once on an IDEiL tab that is not the active one (or a tree row): the tab should switch with that
   single click (VS Code's behaviour). If it only brings the window forward, note it in QA8-303.

## Acceptance (main `5b5f4ae` merged, `580217d`)

| Check | Result |
|---|---|
| `scripts/qa.sh` (build `--wfail`, unit, gui-test, home leak, purity, brand self-test + gate, engine unit, abbrev / theme sync, feature coverage, pty) | **QA PASS** (628 s): unit 1076/0, gui stub 2563/0, engine-unit 303/0, pty 224 tests OK, brand PASS, feature-coverage PASS |
| `home-leak-check.sh` × 3 test executables | nothing written under HOME (all three) |
| `lake build --wfail ideil-gui ideil-engine` | Build completed successfully (513 jobs) |
| `tests/engine/run.sh` (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | 301 passed, 0 failed |
| `scripts/gui-smoke.sh` (GUI lock) | PASS, incl. `a3_find_mouse` and `a3_web_mouse` |
| `scripts/gui-regress.sh` | PASS (idle CPU 0 %; 7 goldens 0 px). `v3_6_find` regenerated before (the find input's `ab` / `.*` toggles: 1 028 px in the input box, the same image in two runs) |
| `scripts/bundle-app.sh --test` | OK `dist/IDEiL.app` (worker PASS) |
| `scripts/mac-menu-check.sh` | PASS |
| `scripts/mac-smoke.sh` | MAC SMOKE PASS (incl. gui-smoke, bundle, lights, mathlib-check) |
| `tests/gui/a3_firstclick_check.sh 5` | 10 / 10 (pre-M2 tree; no input code changed since) |

## Real input (guarded)

`scripts/mac-drive.sh selftest` first (exit 0); the instance started by hand with the isolation env,
`IDEIL_GUI_INJECT`, `IDEIL_ENGINE=off`, `IDEIL_WEB_TEST_URL=file:///tmp/ideil-a3/real/one.html` (a page whose top
half is a link to `two.html`, the bottom half a link to `https://github.com/leanprover/lean4`) and
`IDEIL_OPEN_URL=<logger>` (the URL the system browser would get, so no browser window was opened). Keys pid-posted
by `mac-drive.sh key/type`; every press in-process (`itap` / inject `tap` lines); menu by AX on IDEiL's own menu;
quit by `kill` of the pid started. Shots `docs/qa/round7/a3/`.

| Step | Result | Shot |
|---|---|---|
| Cmd-F, type `bar`, press `@find.word`, `@find.regex` | count `1/4` (whole word: `bar_two` skipped, `x.bar` kept), both toggles shown on, message `Regular expression: on` | `real_find_toggles.png` |
| View ▸ Open URL in Web View…, the `[Open]` row | `nav/done one.html`, `hist 00` (◀ ▶ dim) | |
| a press on the page's same-site link | `nav/done two.html` in the tab, `hist 10` | |
| `@web:back` | `nav/done one.html`, `hist 01` | `real_web_back.png` |
| a press on the GitHub link | `open 1 https://github.com/leanprover/lean4`; the logger received exactly that URL; the tab stays on `one.html` | `real_web_external.png` |
| first press while another window of the process is key (`tests/gui/a3_firstclick_check.sh 5`) | 10 / 10 acted, all logged `key=0` | |

Not done: a physical click with another app frontmost (QA8-303; Eric, recipe above); a GitHub link in a built
Rokicki blueprint page (the rule is the same delegate path as the fixture; not repeated on a project).

## Notes

- `Find.search` now folds case with `foldCase` (Latin-1 and Greek too) on the literal path as well.
- The GUI find widget's count area is 64 points: a long regex error is ellipsized there and given in full on
  the message line.
- The project search panel's toggles re-run the last search; while a Find in Files prompt is open the
  toggles apply to the next search.
- A race noted: `status` reading a dropped progress while the reader handles a newer one can show the older
  line once; the next progress corrects it.
