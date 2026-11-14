# WP7-FX-THb: theme files and terminal input

Package FX-THb (round 7, fix package of the theme track after the review RV-TH and the QA pass
QA-TH). Worktree `/Users/eric/Github/IDEIL-wt-fx-thb`, branch `wt-fx-thb`, from main `c57e26bf`.
Preconditions on main: TH4, TH8, TH16, FX-ENa (markers in `/tmp/ideil-merged/`). Decisions:
`docs/decisions/WP7-FX-THb-theme-files-input.md`. Bug rows: `docs/qa/BUGS.md`, block FX-THb.

## Items and state

| # | Item | State | Tests |
|---|---|---|---|
| 1 | String control sequences (OSC, DCS, APC, PM, SOS) never typed (RV-TH AB1) | done | `LeanTests/StringSequences.lean`, `ThTermColors`, fuzz `input-answers`, scenarios 131, 132, `test_th16.py` |
| 2 | One bounded reader for the settings folder (AB6, QA10-QATH-07) | done | `tests/pty/test_settings_files.py`, `LeanTests/SettingsFiles.lean` |
| 3 | A safe writer for the settings folder (AB5) | done | `LeanTests/SettingsFiles.lean` (tasks, processes, SIGKILL at each step) |
| 4 | Export over existing files and links; the path prompt (AB4, QATH-04, QATH-05) | done | `LeanTests/ThImport.lean`, scenario 135, GUI flow `th8_export` |
| 5 | Save Theme outside the designer writes the recipe (AB8) | done | scenario 133, `ThRecipeJobs` |
| 6 | Hand-edited recipe lines: the digest line (QATH-09) | done | `LeanTests/ThFile.lean`, fuzz `settings-recipe`, `settings-theme-file`, scenario 134 |

## What changed

1. `Ideil/Term/Input.lean`: `skipString`, `endsString`, `isStringIntro`, `StepEv.str`,
   `decodeAllSt`, `Decoder.str?`, `stringQuietMs` (= `pasteQuietMs`, 5000 ms); `Decoder.timeout`
   keeps a string (and an unfinished colour answer) open through silences under 5 s and drops it
   after. A string's bytes are never stored.
2. `Ideil/Project/ConfigDir.lean`: `read` / `Found` / `readText?` (cap, fallback note), the caps,
   `note` / `takeNotes` / `notReadMessage`; `writeText` over `Rt.IO.writeDurable` with `tempFor`
   (`<file>.<pid>-<n>.tmp`), `writeLock`, `sweepTemps`, `tempPid?`, `selfPid`.
   `Rt.IO.writeDurable` takes the temporary name. The notes are shown at launch
   (`App.initialState`) and on the next tick for a later read (`App.afterTick`).
3. Files read through the bounded reader, with their caps: `config` 1 MiB, `commands` 1 MiB,
   `scratch` 1 MiB, `recent` 1 MiB, `projects` 1 MiB, the trust records 1 MiB (a store that cannot
   be read is not replaced: grant and revoke fail), a session file 4 MiB (its own message; not moved
   aside when it is not a regular file or too large), `theme.conf` 4 MiB; through `readText?`'s
   default 64 MiB (no note): the auto-blueprint index and module data, a generated site's files,
   `lake-manifest.json`, lakefiles, `comparator.json`. Left with their own readers: the Library's
   record (`readControlText`, FX-PV), recovery copies, the blueprint cache record.
4. Callers of `ConfigDir.writeText` (all now unique temporary, flushed, serialised): `config`
   (`Config.save`), `commands` (`Config.saveCommandsTo`), `scratch` (`ScratchFile.saveTo`),
   `recent` / `projects` (`Tree.writeList`), sessions (`Session.saveTo`), `theme.conf`
   (`ThemeFile.saveWith`, `save`), the trust records (`Trust.grant`, `revoke`), the blueprint
   cache record (`BlueprintCache.saveIn`), the auto-blueprint module data and index
   (`AutoBlueprint`), a generated site's data, pages and `site.json` (`CodeSite`).
5. `Ideil/Project/ThemeFile.lean`: `atLaunch` / `atLaunchOf` / `AtLaunch` (one read at launch),
   `readText?`, `specOfText`, `launchNote`, `chooseOf`, `followOfText`; the digest line
   (`fnv1a64`, `hex16`, `slotDigest`, `recipeDigest`, `digestLine`, `digestLine?`, `digestOf?`,
   `scanAll`, `withSlotNames`), `Contents.recipeEdited` / `bothEdited`; `save` writes
   `saveRecipeFor` (the designer's recipe). `App.initialState` calls `atLaunch` once.
6. Save Theme: `State.designerRecipe?` (`Ideil/UI/RunTheme.lean`) sends a designer tab's recipe
   with `.saveThemeHome`; without one the `.saveTheme` job writes `saveRecipeFor`.
7. Export: `ThemeImport.save` (`replace`, `ExportResult`), `Cmd.exportTheme … replace`,
   `AppMsg.themeExportAsk`, `DialogAction.exportTheme`, `State.themeExportAskDialog` /
   `themeExportAskMsg`; the quick pick's `selFrom` and `prefill` (`Ideil/UI/QuickPick.lean`,
   `Update.quickPickKey`, `PxPick`), set by the export prompt.

## Measurements

- Launch with a refused theme file (`tests/pty/test_settings_files.py`, load 8.8): first screen
  0.31-0.33 s and peak 73-74 MB for the FIFO, the link to /dev/zero, 60 MB, 200 kB binary and one
  0xFF byte, against 0.33 s and 73 MB with no theme file. QA had measured 4 GB within 0.49 s
  (/dev/zero), no first screen in 20 s (FIFO), 2.29 s (60 MB).
- One settings write with its flush (`F_FULLFSYNC`): about 9.9 ms (100 writes of up to 50 kB by
  the test executable's writer mode, under the timing lock, load 7.2). A synchronous config save
  on the main thread pays this.

## Tests and what each would catch on the unfixed code

- `StringSequences` and scenarios 131 / 132: the tail of a long OSC string typed (40 `A`s and
  Ctrl-G; in the designer an edit, a pin and page 7); every DCS, APC, PM, SOS and letter-led OSC
  typed as Alt chords and text (scenario 131 failed on the old binary at its line 13 with the
  buffer `AAAA…theorem` and Go to Line open).
- fuzz `input-answers` (string-sequence property): any wrapped body of a DCS / APC / PM / SOS /
  letter-led OSC typed.
- `test_settings_files.py`: the FIFO hang, the /dev/zero runaway, the 60 MB delay, the silent
  default for binary and one bad byte.
- `SettingsFiles` writer checks: two writers sharing one `.tmp` (broken reads, a failed save), a
  `.tmp` left after a failure or a kill (the check counts any `<file>.….tmp`), no flush step (the
  kill points never reached: the child would exit 0).
- `ThImport` export checks and scenario 135: replacing without asking, writing through a link,
  truncating in place, the typed absolute path appended.
- Scenario 133: Save Theme from the editor's tab writing no `#@` lines.
- `ThFile` digest checks and scenario 134: a seed / contrast / tint edit turned into overrides at
  the old colour (the keyword stays `ff7b72`).

## Gate (light)

- Build: `lake build --wfail` of `ideil`, `ideil-gui`, `ideil-test`, `ideil-gui-test`,
  `ideil-fuzz`, `ideil-product`, `ideil-gui-product`.
- `IDEIL_FXTHB_ONLY=1 ideil-gui-test` (StringSequences, SettingsFiles, ThTermColors, ThFile,
  ThRecipeJobs, ThImport, ThPair, NoSettingsFolder): 288 passed, 0 failed.
- The whole stub suite once (`IDEIL_TH_NO_TIMING=1 ideil-gui-test`): 5607 passed, 7 failed; the
  seven fail the same way with main's own binary (see Notes) or are timing under load.
- `ideil-test`: 1082 passed, 0 failed.
- Fuzz (seed 7, 2000): `input-answers`, `input-chunks`, `color-reply`, `settings-recipe`,
  `settings-theme-file`, `settings-theme`, `settings-config`, `settings-session`: FUZZ PASS;
  `input-answers` and `input-chunks` also at seed 11 with 6000.
- pty: scenarios 129, 131-135, TH5b, TH7, TH8, TH9, TH18, 72, 86 and 01, 20, 39, 42, 78, 80, 82,
  84, 112, 113, T1_config_panes, T1_tree_ops_disk; `test_th16.py` (8), `test_settings_files.py`
  (2), `test_nohome.py`, `test_trust_restart.py`: all OK.
- Hidden GUI flow `th8_export` (under the GUI lock): pass.
- Static: style, brand, purity (with the regenerated Non-Lean chapter), layer, local headers:
  PASS. `gui-flow-check.py` fails on `tests/gui/math_masks_mouse.txt:30`, a flow from main.

After merging main (`94a73b00`, merge commit `97b6facc`): the build with `--wfail` of the
default targets and every executable above passes; the package selector 288/0, `ideil-test`
1082/0, the eight fuzz targets, the pty scenarios 129, 131-135, TH5b, TH7, TH8, TH9, TH18, 20, 84,
112, `test_settings_files.py`, `test_th16.py`, the hidden GUI flow `th8_export`, and style,
brand, purity, layer, local headers, trust-suites and toolchain-suites checks pass again.

## Notes

- Failing on main's own binary (`/Users/eric/Github/IDEIL/.lake/build/bin/ideil-gui-test`, run
  from this worktree): "theme: GUI frame identical to Theme.gui's (U10a)", "theme: GUI draw log
  identical to Theme.gui's (U10a)" (`GuiFeatures`), "Ctrl-B clears the sidebar's edge line
  (QA6-A12)" (`FAFixes`), "limits: a glyph millions of points away is not drawn" (`SubPoint`),
  "TH14: every preset's frame of every scene and front end is unchanged (300)" (`ThProv`); TH15's
  window-frame guard was in the sentinel's last run too; TH18's budget failed under load 12.4.

## Docs to write

- Guide, Terminal UI (input): string control sequences (OSC, DCS, APC, PM, SOS) the terminal sends
  are never typed, whatever their length; an unterminated one is dropped after 5 s of silence;
  `ESC ]`, `ESC P`, `ESC X`, `ESC ^`, `ESC _` alone are their Alt chords after 50 ms.
- Guide, Settings (`manual/Manual/Guide/Settings.lean`): every settings file is read only when it
  is a regular file (a link to one is followed) within its cap (1 MiB for config, commands,
  scratch, recent, projects, trust; 4 MiB for a session and theme.conf), as UTF-8; otherwise the
  message line says once `<file> not read: <why>; <what is used>` and the default is used. Writes
  go to `<file>.<pid>-<n>.tmp`, flushed and renamed; files are created with mode 0600.
- Architecture, Project (`manual/Manual/Architecture/Project.lean:437`): the text "`<file>.tmp`
  and renames it over the file" is wrong now: a unique `<file>.<pid>-<n>.tmp`, flushed
  (`Rt.IO.writeDurable`), writes serialised in the process (`ConfigDir.writeLock`), stale
  temporaries of gone processes swept (`sweepTemps`); the bounded reader `ConfigDir.read` with the
  caps and the notes (`note`, `takeNotes`).
- Architecture, UI themes (`manual/Manual/Architecture/UiThemes.lean:181-183`): Save Theme outside
  the designer now writes the designer's recipe (`State.designerRecipe?`, else
  `ThemeFile.saveRecipeFor`), not `keptRecipe`'s; `:191` names `loadFollow`, but launch reads the
  file once with `ThemeFile.atLaunch` (`followOfText`); the digest line and which side wins.
- Guide, Themes (`manual/Manual/Guide/Themes.lean:394`): "Save Theme outside the designer
  writes…" must say it writes the same recipe as the designer's Save; the theme file section
  (`:373`) gains the `#@ digest = <slots> <recipe>` line: editing a `#@` seed, contrast or tint
  line by hand takes effect on the next start with no override; editing a slot line makes it an
  override; both: the colour lines win and the launch message says both were edited.
- Guide, Themes (export): Export asks "`<name>` already exists. Replace it?" (Cancel selected);
  a symbolic link at the named path is replaced by the new file, its target untouched; the
  prompt's file name is selected, so typing replaces it, and an absolute path typed after it
  replaces the whole text.
- `docs/THEMES.md` (stand-alone): the digest line in the theme file format.
- FEATURES rows: "string control sequences are never typed" (`StringSequences`, scenarios 131,
  132); "settings files read bounded, with a message" (`test_settings_files.py`,
  `SettingsFiles`); "settings writes are atomic and flushed" (`SettingsFiles`); "export asks before
  replacing; replaces a link, not its target" (`ThImport`, scenario 135, `th8_export`); "Save Theme
  outside the designer keeps the recipe" (scenario 133); "a hand-edited recipe line takes effect"
  (`ThFile`, scenario 134).
- Decision table: TH4's default 4 ("Save Theme writes no recipe") is replaced (decision file
  above).
