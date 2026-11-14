# QA pass QA-TH of round 7: the theme designer in the terminal and the GUI

Build: `91db8396` (the QA worktree `IDEIL-wt-qa`, detached; `lake build --wfail`, then `ideil-gui`, `ideil-gui-test`,
`ideil-test`, `ideil-fuzz`, `ideil-engine-rt`, all `--wfail`, exit 0). Date: 2026-11-14. Display: hidden background
instances only (`IDEIL_GUI_BACKGROUND=1`, `IDEIL_GUI_SCALE=2`, in-app shots at 2x). No real input, no lock needed, no
window shown.

Method: the terminal UI through the pty harness (`tests/pty/harness_py.py` `App`, scratch home from
`scripts/home_isolate.py`, `IDEIL_COLORS=24` unless stated) with small driver scripts; the GUI through
`scripts/gui-drive.sh` step scripts with `probe` / `expect` and in-app shots, compared by pixel where it mattered. Every
launch had a scratch home; theme files were explicit `IDEIL_THEME` paths under `/tmp/qath-*`. Nothing was downloaded.
Evidence (downscaled shots, screen dumps, log tails, the driver scripts and flows): `/tmp/ideil-qa/QA-TH/` (tools in
`tools/`, logs in `logs/`).

Verdicts: pass, fail (QA10-QATH-nn), partial, not tested.

## Suites of the area (all pass)

| Suite | Result |
|---|---|
| `IDEIL_TH_ONLY=1 IDEIL_TH_NO_TIMING=1 ideil-gui-test` | 229 passed, 0 failed |
| pty scenarios 62, 72, 86, 129, TH18, TH5b, TH7, TH8, TH9 | 9 / 9 pass |
| `tests/pty/test_th16.py` | OK |
| `ideil-fuzz --seed 11 --count 3000` on settings-recipe, settings-theme-file, theme-import, color-reply, input-answers | FUZZ PASS, 8250 inputs |
| hidden GUI flows `theme` (theme_mouse, check_mouse, th18_header), `th12_slots`, `v5_pages`, `v6_pages`, `v7_theme`, `th9_pair`, `th8_import` | 7 / 7 exit 0 |

## Findings

| Id | Sev | Title | Evidence |
|---|---|---|---|
| QA10-QATH-01 | P2 | The filter hides the selected row but keys act on it: `/token.string` Enter shows only token.string, yet `p`, `f`, `i`, Enter act on the hidden token.keyword (terminal and GUI) | `ab3_pinned.txt`, `logs` of `sz_*` (`probe themeslot token.keyword`), `sz_640x800_sheet.png` |
| QA10-QATH-02 | P2 | The reach outline leaves out places painted by a value that follows the selection by link: token.keyword's change recolours token.interp's `{` `}` (ff7b72 to f37269) with no outline | `r_kw_l7_before.png`, `r_kw_l7_after.png`, `r_kw_before_crop.png` |
| QA10-QATH-03 | P2 | Importing a light VS Code theme that leaves the button colours unset makes the preview's Accept button white on near-white (invisible); only Cancel is seen | `imp_light_header.png`, `imp_light_preview.png` |
| QA10-QATH-04 | P3 | Export writes through a symbolic link: a link named `*-color-theme.json` has its target replaced | tools/`ino.py` run |
| QA10-QATH-05 | P3 | The export prompt is prefilled with a file name, so an absolute path typed after it (the manual: "you can type another path") is appended and fails ("could not write …/qa-dark-color-theme.json/tmp/…") | tools/`exp.py` first run |
| QA10-QATH-06 | P3 | The import line's "contrast problems" count disagrees with the Check page (QA Dark: none shown, pills ✗6; the export of a High theme: 2 against 5) | `imp_qa-dark.txt` |
| QA10-QATH-07 | P3 | A `theme.conf` that is a link to `/dev/zero` takes 4 GB of memory within half a second at launch; a FIFO blocks launch (no first screen in 20 s) | tools/`ab6.py` |
| QA10-QATH-08 | P3 | IDEiL Dark and Light at Contrast High have 2 failures each (chrome.accent on chrome.popup 4.72, on chrome.tabBar 4.99, target 7) | tools/`high.py` |
| QA10-QATH-09 | P3 | Editing a `#@ seed.*` line of a saved theme by hand has no visible effect: every slot the seed feeds becomes an "edited outside" override at its old colour (30 overrides for the accent) | `edit_recipe.txt` |

## Review findings decided by a run

- AB1 confirmed (terminal): an OSC 52 reply with a 100-byte body typed 40 `A`s into the document; in the designer the
  tail `ip7` of a long reply made an override, a pin and a page change.
- AB3 confirmed: italic on token.number, pin on token.comment, one `z` undid both; `Z` redid both.
- AB4 confirmed: Export replaced an existing VS Code theme without a question, in place (same inode); also through a link
  (QA10-QATH-04).
- AB5 not reproduced: 8 bursts of 15 Ctrl-S, 8 rounds of two processes saving the same file, 6 SIGKILLs 1-80 ms after a
  save: the file was always whole, no `.tmp` left.
- AB6 confirmed: a 60 MB file delays the first screen from 0.37 s to 2.3 s (315 MB peak); a FIFO blocks launch; a link to
  `/dev/zero` runs away in memory; a binary or one-bad-byte file is dropped silently (no launch message).
- AB7 confirmed: see Measurements.
- AB8 confirmed: after a designer save (pin in the file) and further edits, Preferences: Save Theme from the editor tab
  wrote 0 `#@` lines: the pin and the pair were lost.

## Measurements (frame trace `IDEIL_GUI_TRACE=1`, `tl - t0` of the frame that handled the key; hidden instance, 2x)

Under the timing lock; load average 4.8 to 8.3 during the runs (the runs that ended above 8 are to re-measure on a quiet
machine). Budget for a designer key: 4 ms.

| Key | 2560 x 1440 pt | 1440 x 900 pt |
|---|---|---|
| `m` first time (unpaired IDEiL Dark), 6 runs each, twice | 53.9-57.2; 60.8-64.4 | 41.9-70.8 |
| `z` after that `m` | 51.7-53.1; 52.7-62.4 | 39.9-68.8 |
| `o` (paired) | 12.0-13.8 | not measured |
| `C` | 8.5-9.5 | 5.7-19.0 |
| `M` | 3.6-12.2 | 2.1-24.6 |
| `s` to a scene not shown yet | 18.7-29.0 | not measured |

Idle with the designer and Pair view open (hidden GUI, 1440 x 900): CPU 0.1-0.5 %, RSS 260 MB flat over 18 s. Terminal
designer, 400 mixed keys: RSS 80 to 91 MB, flat after 150 keys.

## What was covered

Manual walk (terminal and GUI): presets, Follow (simulated `appearance` only), import (dark, light, comments and trailing
commas, 800 token rules, broken, 3.2 MB, 1.9 MB) and export (new file, existing theme, non-theme JSON, `.lean`,
theme.conf, missing folder, link), designer pages, filter, pointing and click (GUI), card, strips, picker, Fix, Fix all on
Syntax and Check, Contrast, depth `q`, `g`, `t`/`T`, `s`/`S`, `c`, `r`, `l`, `F`, undo and redo, Mode, Pair, Save, quit,
restart, restore (GUI: seeds, pin, overrides, High, Follow came back; Pair view is a view state); theme.conf hand edits (a
slot line, recipe lines, broken lines, a 600-char `#@` line, odd and bidi names, a duplicate line); sizes 80x24 and 140
and 200 columns, 640 x 420, 640 x 800, 1440 x 900, 2560 x 1440 points; IDEiL Dark and Light 0 failures in the terminal
(24-bit, 256, 16), the GUI in pixels and in cells; the six VS Code presets of the View menu and the two IDEiL presets in
editor, side bar, panel and terminal, context menu, palette, Go to Line, Welcome and a web tab; TH12 slots in the real
editor (current line outline on Dark Modern only, bracket outline, inactive selection).

Not covered: the real macOS appearance switch, real input, network off, real projects (the designer does not depend on
the project), TH12's git-tree, status kinds, scroll shadow and terminal selection in the real views, `o` and the scene
step at 1440 x 900.

## Independent re-check

By a second agent that neither found these defects nor built the code. Build `91db8396` in the QA worktree
`IDEIL-wt-qa` (no tracked change; `lake build --no-build ideil ideil-gui`: all targets up to date, nothing rebuilt).
Terminal runs through the pty harness (`tests/pty/harness_py.py`, its own scratch home per process, toolchain pinned);
GUI runs hidden through `scripts/gui-drive.sh` (2 pixels per point), each under the GUI lock, released between runs; no
real input. Nothing downloaded (elan's toolchains folder: 10 entries, the newest from Nov 12); no crash report from
these runs; the owner's settings folder unchanged (newest entry Nov 13). Load average 10 to 24. The original theme files
under `/tmp/qath-imp` were gone, so the import themes were made again to the defects' descriptions (in `tools/`).
Evidence and scripts: `QA-TH/recheck/` (`tools/` holds the drivers, the flows and the two theme files).

| Id | Verdict | Sev | Tries | What I saw |
|---|---|---|---|---|
| QA10-QATH-01 | CONFIRMED | P2 | 6 of 6 (2 terminal, 4 GUI sizes) + `i` | `p`, `f`, `i`, Enter act on the hidden token.keyword; a second Enter opens its picker |
| QA10-QATH-02 | CONFIRMED | P2 | 1 GUI (pixels) + 1 terminal (cells) | `{` `}` change #FF7B72 → #F37269 with 0 outline pixels; `theorem` 520 |
| QA10-QATH-03 | CONFIRMED | P2 | 1 of 1 (+ after Accept) | Accept #FFFFFF on #FAFAF8, 1.05:1; after Accept, Save the same |
| QA10-QATH-04 | CONFIRMED | P3 | 1 of 1 + 2 variants | target replaced in place through the link; a link under the prefilled name is hit by E, Enter, also restricted |
| QA10-QATH-05 | CONFIRMED | P3 | 3 of 3 | "Not exported: could not write …/ideil-dark-color-theme.json/tmp/…/exportedN.json" |
| QA10-QATH-06 | CONFIRMED | P3 | 2 of 2 imports | 30 against Check 19 (terminal, 200 columns); 2 against Check ✗18 (GUI); at 140 columns the item is squeezed off |
| QA10-QATH-07 | CONFIRMED | P3 | zero 2 of 2, FIFO 1 of 1 | 1 GB in 0.25 s, no first screen; FIFO: no first screen in 20 s, launch opens the file 3 times |
| QA10-QATH-08 | CONFIRMED | P3 | terminal 2 of 2 + GUI | Dark and Light 0 → 2 at High (chrome.accent on popup and tab bar, target 7); GUI Dark 0 → 1 |

**QA10-QATH-01.** Steps as written, terminal 140 × 40 at 24-bit (`q01_t1_*.txt`) and at 16 colours (`q01_t2_*.txt`):
after `3` the probe line names token.keyword; after `/token.string` Enter the list is LITERALS / token.string and the
probe line still names token.keyword; `p` "token.keyword: pinned (Fix never moves it)"; `f` "token.keyword ·
foreground: no failing pair"; Enter draws no card (it belongs under the hidden row); beyond the steps, a second Enter
opens the colour picker titled "token.keyword · foreground"; Esc clears the filter and token.keyword's row says
`pinned`. With `i` instead (`q01b_i.txt`): token.keyword turns italic (header "1 overrides", the preview's `theorem`
cells italic). GUI, hidden, at 640 × 420, 640 × 800, 1440 × 900 and 2560 × 1440 points (`tools/q01_*.txt`): six
`probe themeslot` per run, all `token.keyword`, the same three hints in the chrome text. At 640 × 420 the list fills the
tab and no preview or probe line is drawn, so nothing on screen names token.keyword until the picker opens
(`q01_640x420_filtered.png`, `q01_640x420_enter2.png`). The code already handles the case elsewhere: `showPage` and
`moveRow` move from a hidden selection to the first kept row, and `selRow?` documents "`none` when the filter hides it".

**QA10-QATH-02.** Steps as written (`tools/q02_reach.txt`, chrome on; `q02_l6-7_before.png`, `q02_l6-7_after.png`,
`q02_before_crop.png`). The outline is #EEFFFF, 2 pixels wide. Around `theorem` on line 2: 520 outline pixels; on all of
line 7 (`s!"Hello, {name}!"`): 0. The edit changed `theorem` #FF7B72 → #F37269 and `{` (33 ink pixels) and `}` (41) the
same way (105 and 111 changed pixels in their boxes). Terminal (`q02_tui_kw.txt`): with token.keyword selected the
`def` cells are underlined and `{` `}` are not; after the picker set token.keyword to #C04040 all of them were #C04040.
By the underline alone (no edit made), the same gap for token.string (the char literal `'x'`, token.char follows it) and
token.comment (the doc comment, token.docComment follows it). token.interp's rule is `fgOf .tokKeyword`
(`ThemeRules.lean:428`); the rule table has 13 such links (`#eval`, the doc comment, the char literal, the cursor, the
current line number, the goals, the lens colours, the terminal cursor among them).

**QA10-QATH-03.** Steps as written with the remade theme (`tools/qa-light-color-theme.json`; import line "10 keys read
· 0 ignored · 14 slots set · 174 at default · 2 contrast prob…"). Measured in the shot at `theme.button:Accept` (256, 65,
56 × 18 points): fill #FAFAF8, text #FFFFFF, 1.05:1; Cancel #2B2B2B on #FAFAF8, 13.55:1 (`q03_header_crop.png`). After
Enter (accepted, 6 s for the fit): Save #FFFFFF on #FAFAF8, 1.05:1, and the Mode switch's lit segment (Light) is as
faint (`q03b_accepted_header.png`).

**QA10-QATH-04.** Steps as written in the terminal on IDEiL Dark (`q04_*.txt`): "Exported for VS Code to
/tmp/qath-recheck/x/link-color-theme.json"; the link stays; its target keeps inode 260449390 and goes from 407 to 10271
bytes, now "IDEiL Dark". Beyond the steps: the prompt is prefilled with the workspace root's
`ideil-dark-color-theme.json` (`themePickDir`); a link of that name in the project, pointing at a theme file outside it,
was overwritten by E then Enter (inode kept, 407 → 10271 bytes), and again with the project untrusted (empty trust
file, Stay restricted, the banner shown; 211 → 10271 bytes, `q04b_restricted.txt`). For a path the user types, writing
through the link is a defensible convention (`ConfigDir.writeText` documents it for the settings files, and VS Code's
save writes through a link); what a fix should stop is a folder choosing the target under the prefilled name, in place
and without a question. P3 as reported for the steps; the restricted-mode case loses a file outside an untrusted
folder and may deserve a higher rating.

**QA10-QATH-05.** Steps as written, three exports in one session (`q05_typed.txt`, `q05_after.txt`): the query reads
`ideil-dark-color-theme.json/tmp/qath-recheck/exp/exportedN.json` and Enter answers "Not exported: could not write
/tmp/qath-recheck/w1/ideil-dark-color-theme.json/tmp/qath-recheck/exp/exportedN.json"; nothing written.

**QA10-QATH-06.** Steps as written with the remade QA Dark (17 colours, 5 token rules; `q06_dark_140_*.txt`): the import
line reads "22 keys read · 0 ignored · 26 slots set · 162 at default" and the pills Editor ✗1, Syntax ✗18, Check ✗19.
At 140 columns the "contrast problems" item is not shown at all: the header drops the summary's items from the end when
narrow (TH18's order), so the steps need a wider window. At 200 columns (`q06_dark_200_*.txt`): "… · 30 contrast
problems" against "CONTRAST CHECK · 19 BELOW TARGET" and ✗19. In the GUI, QATH-03's light import: "2 contrast
problems" against Check ✗18 (`q03_pills.png`). The count is `ThemeRules.failures` (declared pairs), as TH8's decision §2
and the report's module doc state; the guide says the Check page lists them. Two numbers called contrast problems on
one screen disagree.

**QA10-QATH-07.** Steps as written (`tools/q07_tui.py`, my cap 1500 MB). `zero.conf`, twice: no first screen; RSS 250 MB
at 0.19 s, 500 MB at 0.22 s, 1000 MB at 0.24 and 0.25 s, the cap at 0.31 s (peak seen 1711 and 1743 MB); killed by pid
with its descendants (none). `fifo.conf`: no first screen in 20.1 s (RSS 59 MB); the script then opened the FIFO for
writing and three opens were served before the first screen appeared, so launch opens the file three times
(`q07_fifo_1_*.txt`). The FIFO block and the whole read are in review AB6 (RV-TH, read only); the memory runaway is
the part worse than recorded. Load 12 to 14.

**QA10-QATH-08.** Steps as written (`q08_IDEiL_*_high.txt`): IDEiL Dark at Normal "CONTRAST CHECK · 0 BELOW TARGET"; after
C and 9 "2 BELOW TARGET": chrome.accent on chrome.popup bg 4.72 → 7.02 (place "hover: h…") and on chrome.tabBar bg 4.99
→ 7.00 ("search:…"), header 2 ✗, Workbench ✗2. IDEiL Light: the same pairs at 5.34 and 5.64. `a` fixes them by one
value. GUI 1440 × 900 (`q08_gui_high_small.png`): Normal 0; High "1 BELOW TARGET", chrome.accent on chrome.accent bg
5.29 → 7.01 ("workbench: inf…").

### Fix notes and the tests that should come with them

- **01**: `Ideil/UI/ThemeEditor/Keys.lean:384-387` (`setFilter`) keeps `te.sel`, and the Enter/Tab arm of `filterKey`
  (`:399`) only ends the typing. After setting the filter, when `selRow? te' te'.page` is `none` (not the Check page),
  select the first kept row as `showPage` does (`:132-140`); pointing at the preview may still select a hidden value
  (TH18 decision 3.1). Test: `LeanTests/ThHeader.lean` `runFilter` from token.keyword with `/token.string` Enter:
  the selection is token.string, `p` pins token.string, Enter opens its card; a step in
  `tests/scenarios/TH18_theme_header.txt` and `expect themeslot = token.string` in `tests/gui/th18_header.txt`.
- **02**: `Ideil/UI/ThemePreview/Kick.lean:150-161` (`nudged`, `reachOf`) nudges the derived spec's slot channel alone
  (`Paint.nudge`, `Paint/Probe.lean:296-300`), so values that follow it through a rule or recipe link keep their colour
  in the nudged render. Nudge the selection's followers too (the closure of `ThemeRecipe.readsOf`, as
  `ThemeEditor.closure` in `ThemeEditor/Edit.lean:54` computes it, the channels that link to it). Test: for IDEiL Dark
  and a set of slots (token.keyword, token.string, token.comment, editor.text), every box `Paint.diffBoxes` finds
  between the scene before and after a recipe edit of the slot lies inside `reachOf`.
- **03**: `Ideil/UI/PxThemeEd.lean:80-83` (`button`): the primary fill is `bgOr .button th.accent.fg` and its text
  `fgOr .button (.rgb 255 255 255)`; with both slots left `.default` by the import (TH8's default), the fill is drawn as
  the editor background under fixed white text (and the border is the fill). Resolve the fill to an explicit colour
  (VS Code's registry default, #007ACC light, #0E639C dark) or pick the text against the resolved fill. Test: a
  `ThPixel`/`ThImport` check importing a light and a dark theme without `button.*`: Accept, Save and the Mode switch's
  lit segment at 4.5:1 or more.
- **04**: `Ideil/Project/ThemeImport.lean:785-797` (`save`): `readCapped` (`:611`, `Rt.IO.stat` follows links) accepts
  the link's target, and `Rt.IO.writeFile` (`:794`) truncates and writes it in place. Check the named path without
  following it, and write a temporary file in its folder renamed over the named path (which replaces a link, never its
  target, and also answers review AB4's truncate-in-place), or refuse a link. Test: a `ThImport` check exporting onto a
  link to a colour theme (the target unchanged) and onto a link under the prefilled name in a temporary project.
- **05**: `Ideil/UI/RunWorkspace.lean:233-239` prefills the export query with the folder and the file name, and
  `typedPath` (`:41-44`) restarts only at `//`. Select the prefilled name so typing replaces it, or restart at a `/`
  typed right after the prefilled name. Test: a step in `tests/scenarios/TH8_theme_import.txt`: E, an absolute path,
  Enter, the file written there.
- **06**: `Ideil/Project/ThemeImport.lean:605` (`contrast := (ThemeRules.failures r.spec).size`), the declared pairs.
  Count what the pills count once the pair job has scored the preview (`…` until then), or name it as declared pairs.
  Test: a `ThImport` check that the import line's count equals the Check page's for the fixture themes.
- **07**: `Ideil/Project/ThemeFile.lean:199-215`, `:305-311` read through `ConfigDir.readText?`
  (`Ideil/Project/ConfigDir.lean:144-148`: exists, then the whole file). Share `ThemeImport.readCapped` (a regular file,
  a size cap, a bounded read) for the theme file, say at launch when it is refused, and read it once at launch. Test: a
  pty test with `IDEIL_THEME` naming a link to `/dev/zero`, a FIFO and a 60 MB file: a first screen within a bound,
  resident memory within a bound, the launch message.
- **08**: `Ideil/UI/ThemeRules.lean:457` (`.accent => sd .accent .mark`) solves chrome.accent as a mark, but the scenes
  draw it as text on chrome.popup's and chrome.tabBar's backgrounds (and in the GUI on chrome.accent's own background).
  Solve it as text on those surfaces (as TH7 added surfaces for five slots). Test: TH7's "IDEiL Dark and IDEiL Light
  have no contrast failure in any front end" (`LeanTests/ThCheck.lean`) run at `contrast := .high` too.

### For the owner's hands and eyes

1. **03, after the fix**: import a light VS Code theme without `button.*` keys through the real Open panel, in the light
   and the dark system appearance: Accept readable; after Accept, Save and the Mode switch readable.
2. **02, after the fix**: the designer on IDEiL Dark, click `theorem` in the preview: the `{` `}` of line 7 and `#eval`
   outlined as well.
3. **04, a decision**: a link at the export path: write through it (as the settings files and VS Code do), replace the
   link, or refuse it. TH8's "an existing colour theme is replaced without asking" is still pending your review.
4. **06, a decision**: the import line's "contrast problems": the measured count (as the Check page) or the declared
   pairs under another name.

## Independent re-check: QA10-QATH-09

By an agent that neither found this defect nor built the code. Build `91db8396` in the QA worktree `IDEIL-wt-qa` (no
tracked change; `lake build --no-build ideil ideil-gui`: all targets up to date, 965 jobs, nothing rebuilt). Terminal
through the pty harness at 140 x 40, 24-bit colour, every cell's character and colours compared with a baseline; each
step run in its own Python process (its own scratch home, toolchain pinned). GUI hidden through `scripts/gui-drive.sh`
(`IDEIL_CHROME=on`, 1440 x 900 points, 2 pixels per point), each run under the GUI lock, released between runs, the
shots compared by pixel. A read-only Lean probe of `ThemeFile.ofText` (`lake env lean` on a scratch file). Theme files
were explicit `IDEIL_THEME` paths under `/tmp/qath-r09` (removed at the end, with my 17 scratch homes). Load average 6
to 27. Nothing downloaded (elan's toolchains: 10 before and after); no crash report from these runs (one
`ideil-engine-rt` abort at 05:22:47 whose parent was an `ideil-engine` I did not start, while none of my runs was
live); the owner's settings folder unchanged (newest entry Nov 13). Evidence and scripts: `QA-TH/recheck09/`
(`tools/` holds the drivers, the GUI flow and the Lean probe).

| Id | Verdict | Sev | Tries | What I saw |
|---|---|---|---|---|
| QA10-QATH-09 | CONFIRMED | P3 | 11 of 11 restarts on a hand-edited `#@` line (terminal 8, GUI 3) | the note names unedited slots as "edited outside the designer"; colours unchanged; the seed shows a value nothing uses |

**Steps as written.** Designer on IDEiL Dark, Ctrl-S: "Theme saved to …/theme.conf", 212 lines, 22 `#@` lines, 0
overrides (`base_saved.conf`). `#@ seed.accent = #3994BC` changed to `#E03030`; restart; F1 Color Theme Editor:
header "12 seeds · 34 overrides · 0 ✗", hint "30 slots were edited outside the designer (editor.selection, …): their
lines in the theme file are kept, as overrides", the Accent row `#E03030 4.00` (`accent_1_designer.txt`). The same
with `#@ seed.keyword = #00FF00`: "3 slots were edited outside the designer (token.keyword, …)", but the header says
"1 overrides" (`keyword_1_designer.txt`). The slot lines are byte for byte what the designer wrote; only the `#@` line
differs. The report's 35 and 2 overrides are one more than mine in both cases; its dumps show "● edited" at open, so
its file probably held one override already (a suspicion, not checked).

**The colours.** Against a restart on the unedited file (`cmp_base_vs_*.txt`): the editor before the designer is
identical cell for cell (only the status bar's pid and timing differ); in the designer only the header counts, the
edited seed's own swatch (its row and the SEEDS strip), the hint row and, on the Syntax page, the source column
(`overri…` for the fed slots) differ; every preview cell keeps its colour. GUI, same folder for both runs
(`gui_pxdiff_base_vs_*.txt`): the editor differs only in the status bar; the designer only at the header counts, the
seed's row, its SEEDS swatch and the hint row, 0 changed pixels in the preview. In the GUI the Accent swatch is red
while Save, the Dark segment and Restart File stay the old blue (`gui_accent_designer_small.png`,
`gui_accent_hint_crop.png`, `gui_keyword_hint_crop.png`).

**What the note lists** (`lean_probe_ofText.txt`): for the keyword seed `editedOutside` = token.keyword,
token.hashCommand, token.interp, and the one override is token.keyword (the other two follow it by link, so they are
not overrides, though the note says they are). For the accent seed, 30 listed and 34 overrides, different both ways:
editor.text, editor.bracketBorder, editor.whitespace, token.comment and chrome.dim became overrides without being
listed; chrome.borderLine is listed and is not an override.

**Beyond the steps.**
- Any recipe line, not only a seed: `#@ contrast = high` gives "122 slots were edited outside the designer
  (editor.text, …)", 111 overrides, the header "Contrast ◂ High ▸ … 39 ✗"; `#@ tint = 40` gives 104 slots, 94
  overrides; the preview unchanged in both. IDEiL Light (saved from the designer, `#@ mode = light`), the accent
  edit: 31 slots, 45 overrides.
- The seed is dead afterwards: picking Accent `#30C030` in the designer recolours 12 preview cells on the unedited file
  and 0 after the reload of the edited one (`base_s3_after_pick.txt`, `accent_s3_after_pick.txt`).
- After the next Save the file keeps `#@ seed.accent = #E03030` and gains 34 `#@ override` lines (slot lines
  unchanged); the following restart shows no note at all, with an Accent seed that drives nothing
  (`s4_after_save.conf`, `s4_restart_after_save.txt`).
- `F` (fit) gives a clean recipe (0 overrides) but puts the seed back to `#3994BC`: the hand edit is lost either way
  (`s4_after_F.txt`). `r` takes the seed's value one slot at a time: on editor.selection "reset to its rule (Accent
  60% at S4)", 34 → 33 overrides, 9 preview cells from #003045 to #610005 (`s6_after_r.txt`).

**Why it is a defect and not the intended behaviour.** That the colours stay is the owner's decision in
`docs/decisions/WP7-TH4-recipe-file.md` ("The slot lines win", re-fitting rejected), so the "no visible effect" half is
intended. The note is not: the same decision says that only the edited slot is listed ("editing `token.keyword` gives
overrides for `token.keyword`, `token.hashCommand` and `token.interp`, and only the edited one is listed"), and the
guide (`manual/Manual/Guide/Themes.lean:397-398`) describes the note for a colour line edited by hand and says nothing
of an edited `#@` line beyond damaged ones. Here it names 30 slots whose lines nobody touched, never names the `#@`
line that was edited, and calls slots overrides that are not. P3: hand-editing `#@` lines is rare and nothing is lost
from the slot lines.

**Fix note.** `Ideil/Project/ThemeFile.lean:149` (`reconcile`) takes as edited every slot whose derived style differs
from its line, before `exactify`, so a hand-edited `#@` line (a seed, contrast, tint; spread by the same code, not
run) looks like that many hand-edited slot lines; `Ideil/UI/ThemeEditor/Edit.lean:419-426` (`outsideNote`) then says
"edited outside the designer … kept, as overrides". Tell the two cases apart, e.g. the designer's Save also writes a
digest of the slot lines it wrote: when the slot lines still match it, the `#@` lines were edited, and the note says so
("the recipe lines were edited by hand; the colour lines win: N slots kept as overrides; F fits the recipe to them"),
or, if the owner decides so, the recipe wins in exactly that case. List the slots that became overrides, not the
first-pass differences. Tests: `LeanTests/ThFile.lean`, `ofText` of `toText` of IDEiL Dark with `#@ seed.accent` (and
`#@ contrast = high`) replaced: no slot listed as edited outside and the recipe edit reported (or, per the decision,
the recipe's colours); with the `token.keyword` slot line edited: still exactly `[token.keyword]`; the keyword-seed
case: the count the note gives equals `overrideCount`. A pty scenario beside `TH5b_theme_recipe_restart.txt`: Save,
edit `#@ seed.accent`, restart, open the designer, `expect_not` "edited outside the designer".

**For the owner.** No hand check is needed: every effect shows in hidden runs. One decision: when only the `#@` lines
of a file the designer wrote were edited by hand, should the recipe win (the edit takes effect), or should the colour
lines still win with a note that names the recipe edit?
