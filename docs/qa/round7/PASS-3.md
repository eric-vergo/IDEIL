# QA pass QA-3 of round 6 (QA9-5): the manual, the Help menu, the bundle, the docs-code tie, the ledger, the gates

Pass id: QA-3 (QA9-5), round 6. Tested commit: `cce5935`. Identity: `0.0.1 (commit cce59358dadd, source
67102c7bdce8, Lean 4.35.0, 2026-11-12)`. Worktree: `wt-qa3`.

Note: these files (`PASS-3.md`, `FINDINGS-3.md`) were reconstructed on 2026-11-12 by the F-5 package from the
rows of `docs/qa/BUGS.md` ("Round 6: QA-3 (QA9-5)"), the captures in `docs/qa/round7/qa3/`, the tools in
`docs/qa/round7/tools/` and the QA agent's hand-back summary, because the harness refused the QA agent's report
files. Per-check tables as in `PASS-1.md` were not kept; the counts below are the QA's summary.

Scope: the manual (as a reader and as built), the Help menu and the docs tab in the app, the bundle and its
identity, the docs-to-code tie, the ledger and licences, the documentation gates.

Verdicts: pass, fail (QA9-5xx), partial, not tested. Findings are in `FINDINGS-3.md` and in `docs/qa/BUGS.md`
("Round 6: QA-3 (QA9-5)").

## Verdicts

1. Manual as a reader: partial. All 125 `{cmd}`, 193 `{menu}` and 361 `{kbd}` references resolve. 31
   architecture claims were checked against the code: all true. API: 31 modules sampled, 891 of 891
   declarations present, 4 weak docstrings. Links: 80,934 crawled, 76,484 internal, all resolving apart from the
   356 page-top fragments (QA9-510). Search, the theme toggle and the identity footer work on 359 of 359 pages.
2. In the app: pass with findings. The Help menu; the docs tab beside the editor, in a split, detached, docked,
   and next to a blueprint on two servers; back, forward, reload. A source link opens
   `src/Ideil/Core/Regex.lean:608` read-only with the status-bar label, and typing is refused. A script-made
   `ideil:` navigation is blocked. External links go to the system opener. The docs tab is not restored on
   reopen (by design). The terminal `ideil` opens the manual from the build tree but not from the stamped
   `dist/ideil` (QA9-503). Idle CPU with a web tab in front is 2.2 % (QA9-515).
3. Bundle and identity: pass. The identity is identical everywhere. `src/` holds 326 files plus MANIFEST, all
   matching the commit by sha256, read-only, with no tests, docs, `.git` or secrets. The dmg volume is `IDEiL`
   with an Applications link. The ad-hoc signature verifies; `spctl` rejects it. The menu bar appears 2.58 s
   after launch from a dmg copy. The `open -a` cases pass.
4. Ledger and licences: partial. Only system dylibs are linked dynamically; raylib, GLFW, stb, mimalloc, libuv,
   GMP and lean4lean are static. QOI is uncredited (QA9-508). The headers are all licence-and-authors lines with
   no copyright line. 20 ledger rows were read (QA9-509).
5. Gates: 8 of 9 fail correctly when broken on purpose. `docs-build` passes a broken `{ref}` (QA9-501).

Counts: 16 findings, 2 x P2, 6 x P3, 8 x P4 (QA9-501 ... QA9-516).

## Findings

Long form in [FINDINGS-3.md](FINDINGS-3.md).

| ID | Sev | Title |
|---|---|---|
| [QA9-501](FINDINGS-3.md#qa9-501) | P2 | `docs-build.sh` passes with a broken cross-reference |
| [QA9-502](FINDINGS-3.md#qa9-502) | P2 | Every manual page requests `marked` from cdn.jsdelivr.net |
| [QA9-503](FINDINGS-3.md#qa9-503) | P3 | The stamped `dist/ideil` cannot find the manual |
| [QA9-504](FINDINGS-3.md#qa9-504) | P3 | Two web tabs side by side: the second has no web toolbar |
| [QA9-505](FINDINGS-3.md#qa9-505) | P3 | App keys that contradict macOS / VS Code for Mac |
| [QA9-506](FINDINGS-3.md#qa9-506) | P3 | Manual: "signed, open with a right click and Open" |
| [QA9-507](FINDINGS-3.md#qa9-507) | P3 | Command Reference and Key Reference scroll the whole page sideways |
| [QA9-508](FINDINGS-3.md#qa9-508) | P3 | Credits and licence texts against the bundle |
| [QA9-509](FINDINGS-3.md#qa9-509) | P4 | `docs/PURITY.md` rows |
| [QA9-510](FINDINGS-3.md#qa9-510) | P4 | 356 page-level anchors do not exist |
| [QA9-511](FINDINGS-3.md#qa9-511) | P4 | URLs with `___`, `_LPAR_`, `_RPAR_` |
| [QA9-512](FINDINGS-3.md#qa9-512) | P4 | API page rendering |
| [QA9-513](FINDINGS-3.md#qa9-513) | P4 | Manual prose errors |
| [QA9-514](FINDINGS-3.md#qa9-514) | P4 | `bundle-app.sh --test`: `grep: --include=*.html: No such file or directory` |
| [QA9-515](FINDINGS-3.md#qa9-515) | P4 | A web tab in front costs 2.2 % of a core idle |
| [QA9-516](FINDINGS-3.md#qa9-516) | P4 | An interrupted reload shows "Cannot load page" |

## Captures

Under `docs/qa/round7/qa3/`.

| File | Shows |
|---|---|
| `docs_tab_home_dark.png` | the manual's home page in a docs tab, dark theme |
| `docs_beside_blueprint_light.png` | the manual beside a blueprint (two servers), light theme |
| `docked_back_split_closed.png` | the docs tab docked back next to the blueprint tab in the editor group, `Architecture` page, toolbar present, status bar `[2/2] [read-only]` |
| `one_web_tab_second_group_toolbar.png` | a lone web tab in the second group: the web toolbar is there (QA9-504) |
| `two_web_tabs_second_no_toolbar.png` | two web tabs side by side: the one in group 2 has no toolbar (QA9-504) |
| `source_link_regex_readonly.png` | a source link opened `Regex.lean` at line 608, read-only, status bar `[3/3] [read-only: IDEiL source]`, breadcrumb through `Contents/Resources/src/Ideil/Core` |
| `real_help_documentation.png` | Help ▸ Documentation by real input (QA9-512, `‖` glyph by the search box) |
| `real_key_reference.png` | Help ▸ Key Reference by real input (QA9-505) |
| `real_open_file_only.png` | `open -a` case: window titled `RokickiConstant.lean — qa3-bprok`, folder in the Explorer, file open at Ln 1, Col 1 |
| `real_open_folder_and_file.png` | `open -a` case with a folder and a file: same folder and file open, indent guides drawn |
| `site_Architecture_The-Runtime-Layer-900-dark.jpg` | render check, an Architecture page at 900 px, dark |
| `site_User-Guide_Files___-Tabs-and-Editor-Groups-900-dark.jpg` | render check, a User Guide page at 900 px, dark (QA9-511 slug) |
| `site_command_reference_overflow_1200_dark.jpg` | Command Reference wider than the window at 1200 px (QA9-507) |
| `site_engine_toc_clipped_empty_headings_1200_light.jpg` | `Ideil.Engine.Client` API page at 1200 px: clipped TOC and a run of empty headings (QA9-512) |

## Tools

Under `docs/qa/round7/tools/`.

- `qa3_site.mjs`: Node and headless Playwright over a built static site (the manual or a Verso blueprint
  site). Modes `links` (link and anchor check), `offline` (remote requests refused and logged, console and page
  errors), `render` (overflow at 900 / 1200 / 1600 px, light and dark, sample screenshots; `QA3_PREFIX` limits
  the pages), `search` (suggestions per query). Writes `links.json`, `offline.json`, `render.json`,
  `search.json` and `shots/`.
- `qa3_docs_tab.txt`: scripted GUI run on the bundled app: Help ▸ Documentation, the footer identity, back /
  forward / reload, an external link, a script-made `ideil:` navigation (must be blocked), a clicked `ideil:`
  source link (opens read-only at its line).
- `qa3_docs_bp.txt`: scripted GUI run: the manual beside a real blueprint (APFS copy of `/tmp/rok5`), two
  in-process servers, the docs tab moved to the other group, detached to its own window, browsed there, docked
  back, light theme, quit with a session file for the restore run.
- `qa3_tui_docs.py`: pty driver for the terminal `ideil` opening the documentation (Help: Documentation), with
  the viewer off (browser fallback) and with a fake viewer; prints the status and message rows and what each
  logger received.

## Not tested

- A real pointer click inside a web page.
- The About panel's own window capture.
- Gatekeeper on a quarantined download.
- Network disconnected (proved by the request log instead).
- Lean-dependent chapters with live Mathlib elaboration.

## For the owner

- A real click on a source link and on a `lean:` link.
- The first launch of a downloaded dmg (QA9-506).
- The key choices (QA9-505).
- Shipping licence texts and GMP's LGPL terms (QA9-508).
- Whether a docs tab should be part of a session (today it is not restored on reopen, by design).

## Fixes (F-5)

Package F-5 (`wt-f5`, `docs/status/WP6-F5.md`) fixed every row. Commit and test per row:

| Row | Status | Commit | Test |
|---|---|---|---|
| QA9-501 | fixed | `ac2ea88` | `docs-build.sh --selftest` (qa `docs-selftest`); planted `{ref}` and example warning FAIL |
| QA9-502 | confirmed fixed (F-4's pin) | `bf5a173` | offline crawl: 0 remote requests, 360 pages |
| QA9-503 | fixed | `f856a5e` | `R6D1Help`; `qa3_tui_docs.py` on `dist/ideil` |
| QA9-504 | fixed | `5e0a436` | `R6F5Fixes` split checks; `d1_help_mouse` expects |
| QA9-505 | fixed (VS Code for Mac's keys, owner's direction) | `6431a5f` | `R6F5Fixes` keys; real input `docs/qa/round7/f5/keys_*` |
| QA9-506 | fixed (prose; quarantined copy not tested) | `d5aef3e` | — |
| QA9-507 | fixed | `371ab03` | render check: 0 overflows |
| QA9-508 | fixed | `9109e61` | `bundle-app.sh --test` licences check |
| QA9-509 | fixed | `4655444` | ledger gate: purpose cut mid-sentence |
| QA9-510 | fixed (verso fork `35bc5b74` / `sbs` `ea2e2ab3`) | `60e8998` | fork `pageTitleCarriesItsTag`; link crawl 0 broken anchors |
| QA9-511 | fixed (the seven pages; API pages unchanged) | `ee1d289` | the site's directories |
| QA9-512 | fixed | `3de7ff3` | render check on the Engine pages |
| QA9-513 | fixed | `3e407fc` | `R6F5Fixes` budget checks; `M2Mouse` |
| QA9-514 | fixed | `c79affa` | the counter's self-check |
| QA9-515 | fixed | `c501bc6` | `idle_cpu.sh` web-tab run |
| QA9-516 | fixed | `45b646b` | t1b flow `interrupt` |
