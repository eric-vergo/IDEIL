# QA-3 findings (round 6, QA9-501 ... QA9-516)

Tested commit `cce5935`. Source rows: `docs/qa/BUGS.md` "Round 6: QA-3 (QA9-5)". Pass report: `PASS-3.md`.
Captures under `qa3/` (this directory); tools under `tools/`. Severity: P1 wrong result, P2 usability (a common
flow broken), P3 polish with a workaround, P4 cosmetic / tooling. Reconstructed by the F-5 package from the BUGS
rows, the captures and tools and the QA's summary (see `PASS-3.md`).

| ID | Sev | Area | Title |
|---|---|---|---|
| QA9-501 | P2 | gates | `docs-build.sh` passes with a broken cross-reference |
| QA9-502 | P2 | manual site | Every manual page requests `marked` from cdn.jsdelivr.net |
| QA9-503 | P3 | app | The stamped `dist/ideil` cannot find the manual |
| QA9-504 | P3 | app | Two web tabs side by side: the second has no web toolbar |
| QA9-505 | P3 | keys | App keys that contradict macOS / VS Code for Mac |
| QA9-506 | P3 | manual | "signed, open with a right click and Open" |
| QA9-507 | P3 | manual site | Command Reference and Key Reference scroll the whole page sideways |
| QA9-508 | P3 | licences | Credits and licence texts against the bundle |
| QA9-509 | P4 | ledger | `docs/PURITY.md` rows |
| QA9-510 | P4 | manual site | 356 page-level anchors do not exist |
| QA9-511 | P4 | manual site | URLs with `___`, `_LPAR_`, `_RPAR_` |
| QA9-512 | P4 | manual site | API page rendering |
| QA9-513 | P4 | manual | Manual prose errors |
| QA9-514 | P4 | tooling | `bundle-app.sh --test`: `grep: --include=*.html: No such file or directory` |
| QA9-515 | P4 | app | A web tab in front costs 2.2 % of a core idle |
| QA9-516 | P4 | app | An interrupted reload shows "Cannot load page" |

## P2

### QA9-501
**Severity:** P2. **Area:** gates. **Title:** `docs-build.sh` passes with a broken cross-reference.

- Repro: append `See {ref "no-such-section"}[nowhere].` to `manual/Manual/Guide/Markdown.lean`; run
  `python3 -I scripts/crashpad_off.py bash scripts/docs-build.sh`.
- Expected: FAIL, naming the file and the tag.
- Actual: `ideil-manual` prints `No destination found for tag 'no-such-section' …` and `An error was
  encountered!`, then `docs-build: PASS (359 pages …)`, and the site is written with the dead link.
- Evidence: the run's log (quoted above). Fix hint: fail on that output, or make the generator exit non-zero.

### QA9-502
**Severity:** P2. **Area:** manual site. **Title:** Every manual page requests `marked` from cdn.jsdelivr.net.

- Repro: `node docs/qa/round7/tools/qa3_site.mjs dist/IDEiL.app/Contents/Resources/docs/html-multi
  /tmp/qa3/site/manual --mode offline` (remote requests are refused and logged).
- Expected: no request leaves the local server. QA9-313 fixed this for blueprint sites, and the manual says no
  network is needed.
- Actual: 359 of 359 pages have `<script src="https://cdn.jsdelivr.net/npm/marked@11.1.1/marked.min.js"
  integrity=…>` before the local copy: 359 remote requests, one console error per page offline, a third-party
  request per page view online, and a blocking head script on a slow link. `manual/lake-manifest.json` pins
  verso `bcdd9406` (before F-3's `af43fa3d`); `docs-build.sh` line 97 exempts this tag. Both blueprint sites: 0
  remote requests.
- Evidence: `/tmp/qa3/site/manual/offline.json`. Fix hint: move `manual/` to verso `af43fa3d` and drop the
  exemption.

## P3

### QA9-503
**Severity:** P3. **Area:** app. **Title:** The stamped `dist/ideil` cannot find the manual.

- Repro: `python3 docs/qa/round7/tools/qa3_tui_docs.py $PWD/dist/ideil /tmp/qa3/tui` (F1, Help:
  Documentation).
- Expected: the terminal editor of this build opens the app's manual, or shows a message a user can act on.
- Actual: `The documentation is not built: run scripts/docs-build.sh (the app bundle ships it)`.
  `Docs.locate` tries only `<exe>/../Resources/docs` and the source tree. `.lake/build/bin/ideil`: the browser
  fallback and the viewer both work.
- Evidence: the tool's output. Fix hint: also try `<exe dir>/IDEiL.app/…` and `/Applications/IDEiL.app/…`, and
  give a user-facing message.

### QA9-504
**Severity:** P3. **Area:** app. **Title:** Two web tabs side by side: the second has no web toolbar.

- Repro: `docs/qa/round7/tools/qa3_docs_bp.txt` (bundled executable, APFS copy of `/tmp/rok5`): Blueprint ▸ Open,
  Help ▸ Documentation, View ▸ Move Tab to Other Group.
- Expected: each page has back / forward / reload / address / Lean / Open in Browser / Detach.
- Actual: the manual in group 2 has no toolbar. A lone web tab in group 2 has one (it works), but no `web:*`
  names in the targets file.
- Evidence: `qa3/two_web_tabs_second_no_toolbar.png`, `qa3/one_web_tab_second_group_toolbar.png`.

### QA9-505
**Severity:** P3. **Area:** keys. **Title:** App keys that contradict macOS / VS Code for Mac.

- Repro: Help ▸ Key Reference, the menus, and the manual's Key Reference (all three agree).
- Expected: the platform's meanings.
- Actual: `Cmd-O` is Go Back (Open…; File ▸ Open File… has no key), `Cmd-G` is Go to Line (Find Next; VS Code:
  `Ctrl-G`), `Cmd-E` is Next Problem, `Cmd-]` is Go to Definition (indent), `Cmd-D` is Duplicate Line, `Cmd-L`
  is Redraw Screen, `Ctrl-H` is Replace. F-2 kept `Cmd-O` on purpose; the rest is undecided.
- Evidence: `qa3/real_key_reference.png`. Owner decision.

### QA9-506
**Severity:** P3. **Area:** manual. **Title:** "signed, open with a right click and Open".

- Repro: Getting Started "Install the App"; The macOS App "What the App Needs".
- Expected: the steps a user of macOS 26 takes.
- Actual: `codesign -dv` shows `Signature=adhoc`, no team; `LSMinimumSystemVersion` is 26.0. Since macOS 15 the
  Control-click Open override is gone (System Settings ▸ Privacy & Security ▸ Open Anyway). Not reproducible
  here: the local copy has no quarantine flag.
- Evidence: none by capture. The owner is to confirm on a downloaded copy.

### QA9-507
**Severity:** P3. **Area:** manual site. **Title:** Command Reference and Key Reference scroll the whole page
sideways.

- Repro: `QA3_PREFIX="User-Guide/" node docs/qa/round7/tools/qa3_site.mjs <site> <out> --mode render`.
- Expected: tables fit, or scroll inside their box.
- Actual: Command Reference is 1309 px wide at 900 and 1200 px windows, Key Reference 1033 px at 900; the first
  column slides under the fixed TOC. At 1600 px, and on every other guide, architecture and Non-Lean page, the
  pages are fine.
- Evidence: `qa3/site_command_reference_overflow_1200_dark.jpg`.

### QA9-508
**Severity:** P3. **Area:** licences. **Title:** Credits and licence texts against the bundle.

- Repro: `nm IDEiL`, `find Contents`, `docs/THIRD-PARTY.md`, `Credits.html`.
- Expected: everything shipped is credited in both, with its notice.
- Actual: QOI (`_qoi_encode/decode/read/write`, MIT) is credited nowhere. sdefl / sinfl / rprand appear only in
  THIRD-PARTY.md. "What ships" omits `Resources/src/`. Credits points to `docs/THIRD-PARTY.md` "of the source",
  which `src/` lacks. No licence text is in the app except KaTeX's and the search box's.
- Evidence: the commands above. Owner decision before a public binary.

## P4

### QA9-509
**Severity:** P4. **Area:** ledger. **Title:** `docs/PURITY.md` rows.

- Repro: read 20 rows against their files.
- Expected: true reasons, whole sentences.
- Actual: `c/ideil_sys.c` "no Lean binding exists" and `c/ideil_net.c` "no Lean binding" are untrue (IO.FS,
  IO.Process and `Std.Internal.UV.TCP` exist; the real reasons are the Rt layer's design and the ban on
  `Std.Internal`, WP5-B8). Purposes are cut off: `ideil_gui_glyphs.c` "…asks Lean for a.",
  `ideil_gui_webview4.m` "…is never.", the engine runner "…(supervised is the." (also in the Non-Lean
  chapter). The External.lean allow row still says "WP-08 is changing … in parallel".
- Evidence: the ledger (`docs/PURITY.md`).

### QA9-510
**Severity:** P4. **Area:** manual site. **Title:** 356 page-level anchors do not exist.

- Repro: `qa3_site.mjs … --mode links`.
- Expected: every `#fragment` has a target.
- Actual: every TOC / nav link `<page>#<tag>` (`User-Guide/#user-guide`, `…/#api-Ideil___Core___Buffer`) has no
  such id: 35,459 links, 356 distinct targets. The link lands at the page top, so there is no user effect. All
  other 76,484 internal links are fine. Blueprint sites: 22 and 13 such targets (Verso).
- Evidence: `/tmp/qa3/site/*/links.json`.

### QA9-511
**Severity:** P4. **Area:** manual site. **Title:** URLs with `___`, `_LPAR_`, `_RPAR_`.

- Repro: the site's directories (`ls …/User-Guide …/Non-Lean-Surface`).
- Expected: readable slugs (D3a retitled Architecture for this).
- Actual: `Files___-Tabs-and-Editor-Groups`, `Reading-IDEiL___s-Own-Source`, and five Non-Lean Surface pages
  (`GUI-shims-_LPAR_C___-raylib_RPAR_`, …).
- Evidence: the directory listing. A page under this slug is `qa3/site_User-Guide_Files___-Tabs-and-Editor-Groups-900-dark.jpg`.

### QA9-512
**Severity:** P4. **Area:** manual site. **Title:** API page rendering.

- Repro: the `Ideil.Engine.Client` page at 1200 px; GoTo at 900.
- Expected: clean pages.
- Actual: `/-! ## … -/` section comments become a run of empty headings after the summary (53 in 17 modules).
  The Engine TOC is clipped (307 px in 266, overflow hidden, 19 pages). GoTo is 948 px wide at 900. A `‖` glyph
  sits by the search box in tabs under about 1000 pt. `WP5-V2` and `WP-11` appear in two docstrings.
- Evidence: `qa3/site_engine_toc_clipped_empty_headings_1200_light.jpg`, `qa3/real_help_documentation.png`.

### QA9-513
**Severity:** P4. **Area:** manual. **Title:** Manual prose errors.

- Repro: read Search and Replace, Key Reference, The macOS App, status bar.
- Expected: true statements.
- Actual: "no pattern can make it slow …" is untrue: a per-line step budget silently cuts the matches (`a*x|a`
  on 20,000 `a`: 50 of 20,000; `findAll` drops the flag). "`$1` to `$9`": up to `$99` work. Key Reference
  "always complete" lacks `Ctrl-1…9` / `Alt-1…9`. The window title is given as "`Basic.lean • — IDEiL`" but the
  code's is `IDEiL - Basic.lean*`. The status hint `F1 help` opens the Key Reference, while F1 opens the palette.
- Evidence: `/tmp/qa3/lean/Rx.lean`; `State.title`.

### QA9-514
**Severity:** P4. **Area:** tooling. **Title:** `bundle-app.sh --test`: `grep: --include=*.html: No such file or
directory`.

- Repro: any `--test` run.
- Expected: no error line.
- Actual: line 182 puts `--include` after `--` (BSD grep takes it as a file). The check still scans every file.
- Evidence: the bundle log.

### QA9-515
**Severity:** P4. **Area:** app. **Title:** A web tab in front costs 2.2 % of a core idle.

- Repro: dmg-copied app, Rokicki copy, Help ▸ Documentation, then nothing for 2 x 20 s.
- Expected: near the idle-cpu figure.
- Actual: 430 ms CPU per 20 s (RSS 264 MB). Minimized: 50 ms per 20 s. Without a web tab: 20 ms per 10 s
  (idle-cpu). The 16 ms wait while a web tab is open is documented (GUI chapter).
- Evidence: the run's output.

### QA9-516
**Severity:** P4. **Area:** app. **Title:** An interrupted reload shows "Cannot load page".

- Repro: scripted: `mouse click @web:reload`, and at once `web 1 eval location.href='/User-Guide/Getting-Started/'`.
- Expected: the new page.
- Actual: `fail … Frame load interrupted`, then `about:blank` "Cannot load page".
  `didFailProvisionalNavigation` treats WebKit's interruption as a failure. Rare by hand (a local reload takes
  about 70 ms).
- Evidence: the flow's `gui.log`.
