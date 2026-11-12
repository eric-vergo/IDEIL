# IDEiL night report, round 6 (2026-11-10 → 2026-11-12)

**For Eric, to be read cold.** Written by the final-regression agent R (Opus, branch `wt-r`, 2026-11-12) from what it
measured itself (step numbers point into [`docs/status/WP6-R.md`](status/WP6-R.md)) and from the round's records,
each named where it is used: the plan [`docs/PLAN-6.md`](PLAN-6.md), the timeline
[`docs/NIGHT-LOG-6.md`](NIGHT-LOG-6.md), one status file per package `docs/status/WP6-*.md` (43), the decision files
`docs/decisions/WP6-*.md` (39), the QA passes in [`docs/qa/round7/`](qa/round7/) (`PASS-1/2/3.md`, `FINDINGS-1/2/3.md`)
and the bug rows `QA9-*` in [`docs/qa/BUGS.md`](qa/BUGS.md). A number without a source is R's own measurement.
Round 5's report is [`NIGHT-REPORT-5.md`](NIGHT-REPORT-5.md).

Words used below: a **package** is one unit of work given to one agent (A2, B3, F-6, …); **main** is the branch
`claude/ideil-research-scope-az6yia`; **accept** is `bash scripts/accept.sh`, the one command that builds everything
and runs every test suite and gate; a **gate** is a check that fails the build when a rule is broken; the **forks**
are your `eric-vergo` copies of verso, subverso and verso-blueprint; the **bundle** is `dist/IDEiL.app`.

---

## (a) Verdict

**Round 6 is done and green.** Everything you asked for was delivered, with one part deliberately stopped by you
(the view-model unification after its pilot). Two full forced acceptance runs before R's fixes and the forced runs on
the final code end `ACCEPT PASS (14 checks)`, each with the home guard reporting **no change** to your
`~/.config/ideil` and `~/Library/*/*ideil*` (602 paths) and **0 new crash dumps**; every gate passes on its own;
the fork suites are at their known baselines; the real-project journey on the bundled app passes on Rokicki,
Noperthedron and the 4.34.1 fixture. R found two small key bugs by real input (Cmd-0 typed a `0`; a chord message
said `Ctrl-P` for `Cmd-P`) and fixed both with tests (QA9-701, QA9-702), and fixed one test that failed when another
worktree's GUI suite ran at the same time (QA9-703). The installation in `/Applications` is described in (i).

What only you can still check is listed in (f): six hand checks with your own keyboard, pointer and displays.

## (b) What the round set out to do, and what was delivered

### Your eight items

| # | Item | Delivered | Numbers | Where |
|---|---|---|---|---|
| 1 | **Close round 5's open items** | All closed. Live resize no longer stretches (QA8-308); a first click on an inactive window acts (QA8-303, in-process; your physical check is open); the 50k-line CPU is down; web back / forward; links to other sites open your browser; whole-word and regex find (a Pike VM regex engine written in Lean, no backtracking) in the find bar and Find in Files of both UIs; incremental blueprint builds (a resident `vbp build --resident` session in the verso-blueprint fork) | live resize: 0 of 204 captures stretched (38 of 40 before; A4), 0 of 56 at 1× (QA-2); first click 10 / 10 (A3), 20 / 20 (QA-2); 50k-line CPU **35–66 % (round 5) → 5.25 % / 5.40 %** of a core, external / supervised engine (R); one-chapter blueprint edit **18–50 s (round 5) → 3.1–3.9 s save-to-reload** (R; S5: chapter build 2.2–2.4 s) | `WP6-A3.md`, `WP6-A4.md`, `WP6-S5.md`, R 1i / 1j |
| 2 | **Inline LaTeX** | Math in docstrings, comments, Markdown and Verso roles (`$…$`, `$$…$$`, `\(…\)`, `\[…\]`, `` $`…` ``) is rendered in place by KaTeX 0.19.1 as bitmaps when the caret leaves it, and shown as source when the caret returns; display math gets its own rows; errors are squiggled with KaTeX's message; the terminal editor shows a Unicode approximation. On by default since QA-1 (after F-1 stopped abbreviations rewriting TeX as you type) | keystroke frame with 420 formulas: 16.86 ms median with math on, 16.82–16.87 ms off (one 60 Hz frame either way; R); KaTeX adds 600 KB (M2) | `WP6-M1.md`, `WP6-M2.md`, `docs/decisions/WP6-F1-math-default.md` |
| 3 | **Logo** | A1 drew the variants; you picked `c-flip-gold-tuned`; A1b made it the app icon (`mac/IDEiL.icns`) and the Welcome page's mark | — | `docs/decisions/WP6-A1-logo.md`, `WP6-A1b-logo-applied.md` |
| 4 | **IDEiL branding** | Everything a person reads says IDEiL: the app (`IDEiL.app`), menus, About, title bar, the dmg and its volume, docs. Unchanged on purpose: the `IDEIL_*` variables, the binary names `ideil` / `ideil-gui` / `ideil-engine`, the Lean namespaces, `~/.config/ideil/`, the bundle id. A gate (`scripts/brand-check.sh`) fails on the old all-caps name or a misspelling | brand gate: 2,488 tracked files clean (R 1b) | `WP6-A2.md`, `WP6-A1b.md` |
| 5 | **Duplicate-code review and refactor** | B1 reviewed the code (29 duplication clusters at about 1,300 sites, 99 dead-code candidates, 16 oversized files). B2 replaced the duplicates by shared helpers (one message API replaced 272 one-field updates), B3 made one engine client core for both engines, B4 a shared test support library and a table-driven lakefile, B5j split the four largest UI modules into 32 parts, B6 made the module layering real and gated, F-4 deleted the dead code. The view-model unification (B5) was **stopped after its pilot by your decision**: the pilot (find bar and key reference) added lines instead of removing them | lakefile 573 → 346 lines (B4); engine adapters External 530 → 478, Supervised 733 → 669 lines over a new 276-line core (B3); code lines (B2's counter) 40,228 → 39,575 at B2's merge; layering 279 modules in 12 layers, 0 exceptions (R 1b); research slices removed: 2,347 lines (B4) | `docs/review/ROUND6-REVIEW.md`, `WP6-B1…B6.md`, `WP6-F4.md`, `docs/decisions/WP6-B5-view-models.md` |
| 6 | **Mathlib / Lean style** | Mathlib-style module docs, docstrings and 100-column lines everywhere, enforced by gates: `scripts/style-check.sh` (ten text rules) and `lake exe ideil-doc-check` (every public declaration documented), plus Lean's own `linter.missingDocs` in both libraries. The per-file header is the licence line and an authors line, no copyright line (your decision, H1) | at the start: 11,845 rule violations in 312 files, 3,298 of 7,851 public declarations undocumented (C1); now **0 violations in 714 files, 0 undocumented in 361 modules** (R 1b / after the fix) | `WP6-C1.md`, `WP6-C2*.md`, `WP6-H1.md`, `docs/STYLE.md` |
| 7 | **Verso documentation of everything, served in the app** | The IDEiL manual (`manual/`, Verso's manual genre on your verso fork): a User Guide (21 chapters (D2), incl. generated Key and Command References and 12 dark / light screenshot pairs), an Architecture part (26 chapters, about 42,000 words, with build-checked Lean examples), a generated API reference of every production module with links into IDEiL's own source shipped in the app (read-only), a Non-Lean Surface chapter and the licences. Help ▸ Documentation opens it in a web tab, offline, dark or light | 362 pages; API: 279 modules, 7,216 public declarations (R 1b); offline: 362 / 362 pages, **0 remote requests**; links: 84,238, **0 broken anchors** (R 1e); docs coverage: 717 / 717 feature rows, 91 / 91 `IDEIL_*` variables, 279 / 279 modules described | `WP6-D1…D4.md`, `WP6-S6.md`, R 1e |
| 8 | **Purity review of non-Lean code** | Every non-Lean file is in the ledger `docs/PURITY.md` with its reason; every C / Objective-C / shell / Python / JS function has a comment and every file a header; the gate checks the ledger, and the manual's Non-Lean Surface chapter is generated from it; `LICENSE` (Apache 2.0) added | 1,423 non-Lean files in the ledger, 134 code rows; the product is **94.2 % Lean** by lines (E) | `WP6-E.md`, `docs/decisions/WP6-E-purity.md` |

### Added along the way

| Addition | Why | Delivered | Where |
|---|---|---|---|
| **Crash-dump prevention** | the disk filled (incident (e) 2) | test children no longer inherit VS Code's crash handler (`scripts/crashpad-off.sh`, sourced by every test entry script); a `crashdump` stage fails a run that adds a dump | `WP6-X1.md`; 0 new dumps in all three of R's acceptance runs |
| **Display independence** | the machine moved to a 1× display; golden images had silently skipped | `IDEIL_GUI_SCALE=2` renders a 2× offscreen frame, so the nine golden images compare at 0 px on any display | `WP6-T0.md` |
| **Parallel test infrastructure** | the full acceptance took 45–60 min | `scripts/accept.sh`: one build, every lock-free suite at once, background GUI instances that never take focus, a GUI lock only for real input, one table | 5.4–9.6 min wall (R: 321 s, 576 s); `WP6-X3.md` |
| **Removal of the research slices** | `IdeilNative`, `IdeilSys`, `Rt/Bignum` were unused | removed (2,347 lines) | `docs/decisions/WP6-B4-remove-research-slices.md` |
| **Licence-and-authors headers, no copyright line** | your decision | 182 files converted, gated | `WP6-H1.md` |
| **Stopping the view-model unification after the pilot** | your decision after B5b | B5c–B5i cancelled; the decision file records the pattern | `WP6-B5b.md` |
| **The docs ↔ code tie** | the manual must describe exactly the build you run | one build identity (`0.0.1 (commit …, source …, Lean 4.35.0, date)`) in `--version`, About, `Info.plist`, the manual's footer and *This Build* page; the source the API reference links to ships in the app (`Contents/Resources/src`, 327 files) | `WP6-D4.md` |
| **VS Code Mac key map** | your direction (QA9-505) | the macOS app uses VS Code for Mac's default keys: 84 commands, 39 changed, three editing commands added (Copy Line Up, Indent / Outdent Line); the terminal editor keeps its keys | `docs/decisions/WP6-F5-keys.md`; R 1h checked every changed binding by real input |
| **Home-directory isolation** | a QA run wrote your real theme file (incident (e) 3) | one settings directory (`IDEIL_HOME`), the theme editor's Save honours `IDEIL_THEME=off`, every launching script runs with a scratch `HOME`, accept's `home-guard` row fails on any change to your files | `WP6-F6.md`, `docs/decisions/WP6-F6-home-isolation.md` |

### The round in numbers

524 commits on main since round 5's head `b902b6b` (60 merges). Production Lean (`Ideil/`, `IdeilGui/`, the roots):
211 files / 53,233 lines → 279 files / 68,177 lines; the growth is mostly module docs and docstrings of the style pass
(B2 counted code lines only: 40,228 → 39,575). Tests: 16,988 → 27,476 lines. Check counts (start of round → R):
unit 1,076 → 1,073 (five tests of removed code went), GUI stub 2,310 → **3,057**, engine unit 303 → **354**, pty
(terminal) 222 → **241**, engine suite 301 → **309**. QA: three passes (QA-1, QA-2, QA-3) and six fix packages filed
and fixed 83 rows (QA9-101 … 616); R added and fixed 3 (QA9-701, 702, 703). No row is open.

## (c) Acceptance and measurements

### The acceptance runs (R 1a, 1f, 1l)

| check | pass 1 (`7c1e432a`, 08:28, before the restart) | pass 2 (`34012656`, 09:31) | pass 5 (`052a9d00`, final code) |
|---|---|---|---|
| build | PASS 82 s (574 + 816 jobs) | PASS 1 s | PASS 1 s |
| qa (unit 1,073 / GUI stub 3,052 / engine unit 354 + all gates) | PASS 284 s | PASS 158 s | PASS 189 s (GUI stub 3,057) |
| pty | PASS 188 s, 241 tests | PASS 142 s, 241 tests | PASS 140 s, 241 tests |
| engine | PASS 366 s, 309 / 0 (`feat:refs` retried alone) | PASS 189 s, 309 / 0 | PASS 163 s, 309 / 0 |
| docs-bundle | PASS 334 s, 362 pages | PASS 45 s | PASS 47 s |
| gui-smoke | PASS 326 s | PASS 193 s | PASS 200 s |
| gui-regress (9 golden images at 0 px) | PASS 202 s | PASS 54 s | PASS 79 s |
| mac-free / bundle-test / menu-check / mac-locked | PASS | PASS | PASS |
| idle-cpu | 10 ms / 10 s editor, 10 ms web tab | 70 / 60 ms | 30 / 40 ms |
| crashdump | 0 new | 0 new | 0 new |
| **home-guard** | **PASS: no change to 602 paths** | **PASS: no change to 602 paths** | **PASS: no change to 602 paths** |
| result | **ACCEPT PASS (14)**, wall 576 s | **ACCEPT PASS (14)**, wall 321 s | **ACCEPT PASS (14)**, wall 338 s |

Passes 3 and 4 (after R's fix) failed and were fixed: pass 3 on two regressions of R's own (the terminal's chord
message, R's tool scripts missing from the purity ledger), pass 4 on a test that counted the files of another
worktree's running GUI suite as its own (QA9-703, fixed in the test). Pass 6, on the commit that was bundled and
installed: R 1m.

Gates one by one (R 1b): `lake build --wfail` 0 warnings; style 0 violations / 713 files (714 after R's test file);
doc-check 0 undocumented / 361 modules; API coverage 279 modules, 7,215 declarations (7,216 after R's fix), allow-list
empty; layering 279 modules / 12 layers / 787 imports / 0 exceptions; purity PASS; brand PASS (2,488 files);
feature coverage 717 rows, 0 uncovered; docs build PASS 362 pages, 0 warnings; generators current (Key / Command
References, Non-Lean Surface chapter, VS Code theme table).

### Measurements (bundle of `d00c878`, M2 Ultra, 2560 × 1440 at 1×)

| measure | round 5 | QA-2 (this round) | R (final) |
|---|---|---|---|
| launch → first frame | 0.93 s warm (FINDINGS-3) | 0.65 s | **0.45–0.47 s** |
| menu bar after `open` | — (F-2: 8.8–10.6 s before its fix) | — | 4.0 s (mac-menu-check, both passes) |
| keystroke frame, 840-line file with 420 formulas, math on / off | 6–9 ms, measured without the vsync wait (not comparable) | 17.02 / 16.96 ms | **16.86 / 16.82–16.87 ms** (frame interval 17 ms: one 60 Hz frame) |
| idle CPU, editor | 20–40 ms / 10 s (0 %) | 0.25 % | 0.85 % (see (f)) |
| idle CPU, infoview with goals | — | 0.30 % | 1.10 % |
| idle CPU, web tab in front | — (QA-3 of round 6: 2.2 %) | 1.45 % | **0.50 %** |
| CPU while a 40k / 50k-line file elaborates (external / supervised) | 35–66 % | 5.50 / 5.55 % (40k) | **5.20 / 5.35 % (40k), 5.25 / 5.40 % (50k)** |
| memory over a long session (200 opens, 50 blueprint reloads, 500 formulas) | — | 122 → 207 → 217 → 232 MB | 124 → 253 → 257 → 277 MB (flat over the opens; about 45 MB above QA-2, see (f)) |
| blueprint second open (Rokicki / Noperthedron) | 162 / 166 ms | 0.40 s (Noperthedron) | **0.26 / 0.26 s** |
| blueprint edit → page reloaded, prepared session (Rokicki / Noperthedron) | rebuild 27–50 s / 18–25 s | 3.2 s (Noperthedron) | **3.10–3.25 s / 3.73–3.88 s** (first edit of a session: 41.8 s / 28.7 s, incl. starting the resident session) |
| docs build | — | — | 52 s after a Lean change (`docs-build.sh --force`); D4: 171–199 s full |
| bundle / dmg | 366 MB / 113 MB | 450 MB | **452 MB / 137 MB** (`MacOS/` 366 MB, `Resources/` 86 MB: the manual 80 MB, the source, 25 licence texts) |

## (d) The forks

Clones `/Users/eric/Github/{verso,subverso,verso-blueprint}`, `origin` = your `eric-vergo` forks, `upstream` =
`leanprover`. Integration branch `sbs` in each; everything was pushed to `origin` only. **Nothing was sent upstream:
no pull request, no issue.** R tested APFS copies under `/tmp/r6-forks` (the clones were only read; R 1c).

| fork | `sbs` head | what this round added (feature branches, merged into `sbs`) | R's test result vs baseline |
|---|---|---|---|
| verso | `ea2e2ab3` | `feat/manual-dark-theme` (light / dark / auto for the manual genre; S6), `fix/find-page-title` (the search page's title; S6), `feat/vendor-web-assets` (the manual needs no CDN; F-3), `fix/docstring-raw-html` (an unclosed raw HTML tag in a docstring no longer crashes the docs build; F-4), `fix/page-tag-anchors` (a page's heading carries its part's id: 356 broken anchors → 0; F-5) | build 842 jobs; `lake test` **770 passed, 0 failed**, interactive 17 / 17 = baseline (770 / 0, F-5) |
| verso-blueprint | `01221494` | `feat/incremental-build` (the resident build session, shared sorry-analysis cache, byte-identical output; S5), `feat/vendor-web-assets` (marked, D3 and d3-graphviz vendored: blueprint pages load offline; F-3) | build 1,109 jobs, `lake test` exit 0; browser suite **6 failed / 93 passed / 95 skipped — the same six as the baseline** (slides static shell, 2 graph layout, docstring markdown, proof-uses panel, grouped uses alignment) |
| subverso | `7202fb62` | nothing new this round (round 5's `feat/declaration-source`) | build 55 jobs; the full test runner fails at its first demo exactly as in round 5 (macOS refuses the Lean 4.8.0 demo binary); without the demo sections: **Declaration sources OK** |

Both test-project sites build from these heads (Rokicki 196 s, Noperthedron 75 s) and load offline with **0 remote
requests** and **0 broken anchors** (R 1d, 1e). The test projects carry local-only edits that are never pushed
(the three fork `require`s, side-by-side layout, sidebar links, the Ready-to-Prove page).

## (e) Incidents

1. **The machine shut down, 2026-11-10 16:28** (end of round 5, before this round started at 20:45). An agent was
   sending synthetic input through the global event tap; a synthetic Cmd-Q was followed by the test app asking
   macOS for the shutdown dialog. `/tmp` (test projects, logs) was lost. Fix, in force all round: real input only
   through the guarded `scripts/mac-drive.sh` (events go to the pinned test process only, only while it is in front,
   pointer events only inside its window, an allow-list of keys, no power / media keys, no Cmd-Q chords), pointer
   presses in-process, no global event tap; every brief carries the rule that agents never restart, shut down, log
   out or sleep the machine (`docs/decisions/WP5-F3-shutdown-incident.md`, `docs/QA-GUI.md` "Safety").
2. **The disk filled with 589 GiB of crash dumps, 2026-11-11 ≈ 06:50.** The agents' shells run inside VS Code's
   terminal, so every test child inherited VS Code's crash reporter; tests that make `lean` abort on purpose left a
   1–2 GiB dump each (465 dumps, about 18 GiB an hour during the suites). Agents stopped mid-run (D2 paused
   07:10–13:45). You approved deleting the dumps. Fix (X1): test children are detached from the crash reporter
   (`scripts/crashpad-off.sh`), `qa.sh` and `accept.sh` fail on any new dump, agents never delete anything in
   VS Code's folders themselves. Since then 0 new dumps from the acceptance runs. (R's own fork suites, run by hand
   without the wrapper, left 7 small dumps, 1.8 MB in all, in `~/Library/Application Support/Code/Crashpad/completed`
   at 08:39–08:41 today; listed for you, not deleted.) The same morning the machine was restarted
   (`/tmp` lost; T0 rebuilt the three test projects from local sources over the phone hotspot: 25 MiB).
3. **A QA run wrote your real `~/.config/ideil/theme.conf`, 2026-11-12 05:49:57** (6,153 bytes, QA9-602). QA-2's
   theme-editor check pressed Save; the Save ignored `IDEIL_THEME=off`, and the test had isolated the config file but
   not the home folder. You are keeping the file and will edit it yourself; nothing read, changed or removed it
   since. Fix (F-6): one settings directory (`IDEIL_HOME`, else `IDEIL_CONFIG`'s folder), the editor's Save writes
   nothing with `IDEIL_THEME=off`, every launching script runs with a scratch `HOME` and `CFFIXED_USER_HOME`, and
   accept's `home-guard` row compares names, sizes, times and hashes of your `~/.config/ideil` and
   `~/Library/*/*ideil*` before and after the run (proved by a planted write that made it fail). Every acceptance run
   since reports no change (R: three runs, and around the install — (c), R 3).
4. **Network drops.** The machine is on a phone hotspot. Test projects are rebuilt from local clones and the local
   Mathlib cache (PLAN-6 "Test projects"); R's rebuild after today's restart received about 42 MiB in all (18 MiB of
   it Noperthedron's submodules). This morning a drop cut R off (≈ 09:00).
5. **Lost captures.** D4's captures were lost when the overseer cleaned up its worktree (the overseer's account; the
   status file does not say). The agent harness refused some QA report files: `PASS-3.md` / `FINDINGS-3.md` were
   reconstructed by F-5, `FINDINGS-2.md` by F-6. R lost its first journey captures in today's restart and took them
   again (`docs/qa/round7/r/`, committed as taken).
6. **Today's restart, ≈ 09:14.** You restarted the machine because something was not stable. What R could see
   afterwards: no IDEiL or test process left over (`ps`); memory 96–97 % free during the heavy runs, nothing in the
   compressor; the shutdown-stall report of 09:13 names only system processes (spell checker, drivers, VPN helper,
   mail, Siri), none of IDEiL's; earlier, at 08:36, macOS logged that Launch Services and the symbol service exceeded
   their disk-write budgets (2.2 GB and 8.6 GB over a day: many app bundles built and crash reports symbolicated by
   the test runs) — a load, not a fault. R found nothing that explains the instability. One finding of R's own setup:
   a test launch with `HOME` redirected and no `ELAN_HOME` shows the "no toolchain" alert in a background instance,
   where nobody sees it, and waits for ever; R killed those two instances (the isolation script keeps `ELAN_HOME`, so
   the suites are not affected).
7. **Another agent ran during R.** From about 10:45 a `gui-smoke --flow markdown` loop of the worktree
   `IDEIL-wt-w1` (started from this session's scratchpad, not by R; under the GUI lock with `--why "watch: gui-smoke markdown"`) ran
   beside R's acceptance; it exposed QA9-703 (a test counting another instance's files) and slowed one timing check
   (passed on its retry). R did not touch it.
8. Smaller: a first `mac-menu-check` launched the round-5 app in `/Applications` (A4; nothing changed there; fixed as
   QA9-114); VS Code updated itself to 1.146.0 and broke the theme gate until X2 vendored a snapshot.

## (f) Open, or deliberately not done

**Hand checks only you can do** (agents may not post global input, use a second display or a quarantined download):

1. A first click on an inactive IDEiL window while another app is in front: the tab or tree row acts on that one
   click (A3's recipe in `docs/status/WP6-A3.md`).
2. A physical window drag (bottom-right corner) at 1×, and across two displays of different scale: no stretched
   frame.
3. The key table on the physical keyboard (`docs/decisions/WP6-F5-keys.md`; also `f (g x))` + Return, QA9-103).
4. A real pointer click on a `lean:` and an `ideil:source` link inside a page (agents' clicks are page-script clicks).
5. First launch of the downloaded, quarantined dmg (the manual says: *Open Anyway* in Privacy & Security).
6. F1 right after the native Open panel was closed with Esc. R could not decide it: a key posted to IDEiL's process
   does not reach that panel, so the test instance stays in the panel (R 1h).

**Not done, or open, with why:**

- **The external engine on other-toolchain projects** has no hover, go to definition, references, rename, completion
  or code actions (`Not available with the external engine`): a feature gap for round 7.
- **Narrowing the umbrella imports** for faster incremental builds: B5j split the modules, but the 66 importers still
  import the umbrella modules, so the build-time gain is not realised.
- **Test-file and library names that carry round numbers** (`R6F6Fixes`, …): kept for now;
  `docs/decisions/WP6-F3-names.md` proposes the renaming.
- **The unreachable `vbp build --serve` path in the engine bridge** (F-4): recorded, not removed.
- **Hover / go to definition on IDEiL's own shipped source**: the source opens read-only, but the interface files it
  would need (274 MB of `.olean`, 76 MB compressed) are not shipped.
- **GMP's LGPL obligations** before any public binary: GMP is linked statically into the Lean runtime.
- **The manual's source / issue link URL**: `IDEIL_MANUAL_SOURCE_URL` has no value yet.
- **A private upstream matter is under embargo and is deliberately not described in this repository.**
- Measured by R and not investigated: the editor's idle CPU is 0.85 % of a core (QA-2: 0.25 %; accept's own check
  passes under its 3 % bound), and the long-session memory is about 45 MB above QA-2's at each phase, flat over the
  opens. Cmd-PgDn now moves the cursor as Page Down does (its Next Tab binding moved to Cmd-Option-Right).

## (g) Decisions waiting for you

1. Public release questions: GMP / LGPL, and whether the shipped licence texts suffice (`vendor/licenses/`, E, F-5).
2. The manual's source / issue link URL.
3. Narrow the umbrella imports (a package of its own) or leave it.
4. Rename the round-numbered test files and libraries (`WP6-F3-names.md`) or leave them.
5. Pin elan's default toolchain on this Mac (`elan default leanprover/lean4:v4.35.0`) — since F-6 a loose file uses
   IDEiL's own Lean anyway, so this only matters for your own shells (QA-2, F-2).
6. The Welcome page's logo sits left of the title; the brief said above (A1b).
7. Verso's light / dark / auto control replaced the blueprint's own sun / moon switch on blueprint sites, with no
   opt-out (S6).
8. Whether IDEiL's own workers should detach from a hosting terminal's crash reporter, as the tests now do (X1).
9. Housekeeping: delete the scratch branch `f6-planted` and the old worktrees (`IDEIL-wt-x3-base`, `-x3-c1…c3`, the
   package worktrees); clear the 7 small crash dumps listed in (e) 2; the round-5 `~/.config/ideil/scratch` note in
   HANDOFF still stands.

## (h) Round 7

Round 7 starts with a research phase, planned in your plan file (not in this repository), on: the roadmap, tools and
offline learning; a Lean TeX renderer; auto-blueprint; porting the non-Lean code; Windows and Linux; scale testing;
hardening; security; provable properties; docs ↔ code provenance; a release-rights audit; and folding in your theme
tweaks.

## How to run and verify

```sh
cd /Users/eric/Github/IDEIL && source scripts/env.sh
bash scripts/accept.sh            # everything (build, suites, gates, GUI checks, crash dumps, home guard), ~6–10 min
bash scripts/bundle-app.sh --test --dmg          # dist/IDEiL.app and dist/IDEiL-0.0.1-arm64.dmg
/Applications/IDEiL.app/Contents/MacOS/IDEiL --version   # the build identity
```

## (i) Installation

**`/Applications/IDEiL.app` is the final build** (R step 3, 11:06–11:08): built and installed by
`bash scripts/bundle-app.sh --dmg --install` from the clean, committed worktree at `4fbab85c`, after acceptance pass 6
on that same commit ended `ACCEPT PASS (14 checks)`. No IDEiL app from `/Applications` was running. The round-5
The round-5 app bundle (named in capitals) was replaced; `/Applications` holds exactly one IDEiL app. Its `--version`:
`IDEiL 0.0.1 (commit 4fbab85c6f14, source 30532769904a, Lean 4.35.0, 2026-11-12)`; `codesign --verify --deep
--strict`: OK. Launched once with the isolation settings and a scratch `HOME`: menu bar present, Help ▸ Documentation
opened the manual, quit normally. The home guard around the install and the launch: **no change to your
`~/.config/ideil` or `~/Library/*/*ideil*` (602 paths)**. The dmg is `dist/IDEiL-0.0.1-arm64.dmg` in R's worktree
(`/Users/eric/Github/IDEIL-wt-r/dist/`, 137 MB). The commits after `4fbab85c` change only documentation.

