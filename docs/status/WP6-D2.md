# WP6-D2 status: the User Guide of the IDEiL manual

2026-11-11, Opus agent; one Sonnet subagent (read-only research of the `IDEIL_*` variables and the
command-line options, reviewed against the code before use). Branch `wt-d2` (worktree
`/Users/eric/Github/IDEIL-wt-d2`), cut from main `689695e`. Main has not moved since, so there was
nothing to merge; F-1 (`wt-f1`, not merged yet) was read for the behaviours it changes (below).

**Stopped short of the full acceptance**: the disk filled up during the work (under 1 GiB free) and
the overseer stopped all Lean-starting runs. `scripts/qa.sh`, `gui-smoke.sh` and the blueprint
screenshot were not run; see "Not run".

## What landed

| Part | Where |
|---|---|
| 19 new User Guide chapters (with the two of D1, 21): The Window, Files, Tabs and Editor Groups, Editing Text, Search and Replace (with the regular-expression syntax), Working with Lean, The Infoview, Math Preview, Blueprints and Web Tabs, Markdown, Source Control, The Terminal Panel, Themes, Settings and Files, The Terminal Editor, The macOS App, Troubleshooting, Key Reference, Command Reference, Environment Variables | `manual/Manual/Guide/*.lean`, `manual/Manual/Guide.lean` |
| Key Reference and Command Reference (+ the menu map) **generated** from the registry dump (`lake exe ideil-features`) and `manual/coverage.tsv`; app keys as `KeyMap.guiKeysFor` / `macLabel` give them, minus the keys `Update.macTextKey` takes first in the editor (below), terminal keys as `tuiKeysFor` | `scripts/docs-reference.sh` (`--check`) |
| Coverage gate: every FEATURES row (commands, menu items, keys, mouse targets, settings, pending) resolves to an existing section tag through `manual/coverage.tsv`; every `IDEIL_*` variable is described in Environment Variables; the references are current; Architecture module mapping report-only | `scripts/docs-coverage.sh`, run at the end of `scripts/docs-build.sh` (so in qa.sh's `docs` stage; `IDEIL_DOCS_COVERAGE=off` skips it) |
| `:::shot "name" "alt"` (dark / light pair shown by the page's theme, a missing file fails the build); table and screenshot CSS; `static/shots` in the site; shots in the docs fingerprint; docs-build checks every referenced shot | `manual/Manual/Meta.lean`, `Style.lean`, `manual/Main.lean`, `scripts/docs-build.sh` |
| Screenshot scripts and runner: `tests/gui/docs_{window,palette,hover,completion,math,search,markdown,theme,welcome,blueprint}.txt` on the fixture project `tests/gui/docs_project/`, `scripts/docs-shots.sh` (refuses to run without the GUI lock; the built `ideil-gui` through `gui-drive.sh`, never an installed app) | `tests/gui/`, `scripts/docs-shots.sh` |
| Fix of a documentation error: Getting Started said `ideil --help` lists the options; neither program has `--help` | `GettingStarted.lean` |

FEATURES.md is unchanged: the mapping lives in `manual/coverage.tsv` (keyed by command key, menu
path, setting, mouse area / target, pending-row prefix), so the hot spot needs no new column and F-1's
edits to it cannot conflict.

## Numbers

| Check | Result |
|---|---|
| `bash scripts/docs-build.sh` | PASS, no warnings: 31 pages, 11 MB site (screenshots 4.9 MB) |
| `bash scripts/docs-coverage.sh` | PASS: command 148/148, menu 132/132, key 98/98, mouse 162/162, setting 109/109, pending 33/33, **total 682/682**; `IDEIL_*` 86/86; modules named by Architecture 1/225 (report only, D3) |
| `bash scripts/docs-reference.sh --check` | current |
| `brand-check`, `style-check` on the new files | not run (part of qa.sh, see below); all manual lines ≤ 100 codepoints (checked with a script) |

Chapter sizes (lines / words): Window 363 / 2247, Files 265 / 1930, Editing 214 / 1349, Search 176 / 1232,
Lean 340 / 2338, Infoview 92 / 567, Math 139 / 895, Blueprint 161 / 1170, Markdown 58 / 367, Git 82 / 499,
Terminal Panel 38 / 274, Themes 141 / 975, Settings 112 / 622, Terminal Editor 146 / 876, macOS App
119 / 748, Troubleshooting 149 / 907, Key Reference 427 / 1464 (generated), Command Reference 1115 / 4237
(generated), Environment 323 / 2067.

## Screenshots

11 pairs (dark = Dark 2026, light = Light+), 1600 px wide, in `manual/static/shots/`, each looked at:
window, palette, hover, completion, math, math-source, find, search-files, markdown, theme-editor,
welcome. Site captures (headless Chromium, 1280 px, light and dark): `docs/qa/round7/d2/site-{guide,window,math,keys,search}-{light,dark}.png`, looked at.

Known flaw: the status bar of the first run's shots shows the temporary path
(`/tmp/ideil-docs-shots…/odd-sums/Basic.lean`) instead of `Basic.lean`; `docs-shots.sh` now resolves
`/private/tmp` (the cause), but the shots were not regenerated before the disk stop. Rerun
`bash scripts/docs-shots.sh` under the GUI lock, then `DOCS_SHOTS_BLUEPRINT=/tmp/noper5 bash
scripts/docs-shots.sh blueprint` (APFS clone with `-p`: the site stays `fresh (adopted)`, no `vbp`
runs) and add `:::shot "blueprint"` to the Blueprints chapter.

## Not run (disk full, overseer's stop)

- `scripts/qa.sh` (incl. `brand`, `docs`, `feature-coverage`), `gui-smoke.sh` (the docs scripts are not
  in it: they write the manual's files, not test results), the blueprint screenshot, the regeneration of
  the shots.
- The merge of main after F-1: F-1 is not on main yet. Read instead (`wt-f1`, `docs/status/WP6-F1.md`):
  math preview on by default (documented so), QA9-101 TeX guard (documented: no abbreviations inside a
  formula), QA9-104 (Find in Files tip rewritten to F-1's behaviour), `IDEIL_BLUEPRINT_RESIDENT_IDLE`
  (described; F-1's FEATURES row will need it, which it has), QA9-113 dmg link, QA9-116. After F-1
  merges: `bash scripts/docs-reference.sh --check` and `bash scripts/docs-coverage.sh` show anything new.

## Product bugs and registry observations (not fixed: product code)

1. **Shadowed keys shown by the app.** `Update.macTextKey` runs before the key map in the editor, so the
   palette, menus and Help ▸ Key Reference advertise keys that do something else there: Cursor Word
   Left / Right show `Cmd-Left` / `Cmd-Right` (line start / end), Delete Word Left / Right show
   `Cmd-Backspace` / `Cmd-Delete` (delete to line start / end), Move Line Up / Down show
   `Cmd-Shift-Up` / `Down` (select to the top / bottom), Go Back / Forward show `Option-Left` / `Right`
   (word moves in the editor), Sidebar Narrower / Wider `Cmd-Shift-Left` / `Right` (select to line
   start / end in the editor). The generated manual tables leave these out or mark them "outside the
   editor"; `Ctrl--` / `Ctrl-Shift--` (Go Back / Forward, `macTextKey`) are not in the registry.
2. The web toolbar's **Lean** button always answers "No Lean declaration for this page" on a blueprint
   page (it jumps only when the page's own URL is a `lean:` link).
3. Theme editor's live sample still draws the gutter letters glued to the text (`Wtheorem`, `Edef`;
   the editor itself was fixed in round 5 V5, VIS-053). See `manual/static/shots/theme-editor-*.png`.
4. With the external engine (used automatically for every project on another Lean version) hover,
   go to definition, references, rename, completion, code actions, docs, scratchpad and audit answer
   "Not available": documented, but a large limit for Mathlib projects on other toolchains.
5. `docs/THEMES.md` says Reset Theme / `[Reset]` go back to "the built-in Dark+"; the code restores
   `State.darkPreset` (Dark 2026 in the app). `docs/MAC-APP.md`'s menu list is older than the menus.

## Open questions

- Dark/light screenshots use Light+ for light; Light 2026 may be preferred.
- The Command Reference groups commands by the chapter that documents them; grouping by menu is the
  alternative (the menu map at its end lists them by menu).
