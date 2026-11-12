# WP6-C2c status: style pass over the command handlers, pixel painters, themes and view models

Branch `wt-c2c` (worktree `/Users/eric/Github/IDEIL-wt-c2c`), cut from main `2502f77`; main `913101e`
(C2a) and `d18c977` (C2d-A, C2d-B) merged before the final checks (they touched none of these
files; `style-enforced.txt` and the night log merged keep-both). Opus, with one Sonnet subagent
at a time for the mechanical parts: the 188 `ThemeSlot` constructor docstrings, the rewrap of long
code lines (Px*, VM, Theme*, ColorPicker, then Run*), tag-only deletions, and the one-line docstrings
of the Px* / VM declarations. Every line it wrote was reviewed (token check, build, a listing of each
inserted docstring; a few corrected). Rulebook: `docs/STYLE.md`. Formatting, headers, comments and
docstrings only: no code token, name, visibility, order or string literal changed.

## Files

`Ideil/UI/Run*.lean` (35, incl. `Run.lean`), `Ideil/UI/Px*.lean` (27), `Ideil/UI/Theme*.lean` (5,
incl. the generated `ThemeVsCode.lean`), `Ideil/UI/ColorPicker.lean`, `Ideil/UI/VM/` (5): 73 files,
the `--package C2c` selector (`CellFind`, `CellHelp` belong to C2d). Plus `scripts/gen-theme-vscode.py`.

All 73 have the header, a module docstring with a title and no ticket ids, and a docstring on every
public declaration, field and constructor (`ideil-doc-check`: 0 undocumented). 62 are appended to
`scripts/style-enforced.txt` (61 files and `Ideil/UI/VM/`); `style-check --enforce` and
`ideil-doc-check --enforce` PASS on the merged tree.

## Gate counts, before → after (these 73 files)

| Rule | Before | After |
|---|---:|---:|
| header | 69 | 0 |
| module-doc | 0 | 0 |
| line-length | 1,826 (922 in the generated `ThemeVsCode.lean`) | 25 (string literals) |
| ticket | 987 | 0 |
| blank-lines | 9 | 0 |
| doc (undocumented public, `ideil-doc-check`) | 715 | 0 |
| trailing-ws, tab, final-newline, crlf, syntax | 0 | 0 |

## The generator (`scripts/gen-theme-vscode.py`)

`emit` writes the licence header, a module docstring (title, source, the regenerate rule, the values'
licence, main definitions, references), docstrings for `Row`, its fields and `vsCodeVersion`, and
wraps every table row to 100 columns at field boundaries (continuation lines 4 spaces in; a nested
`wrap_row`, so the PURITY ledger's function list is unchanged). `snapshot_from_lean` reads multi-line
rows (a row starts at each `slot :=`). Proof the values did not move: `--from-lean` of the old and of
the regenerated file give byte-identical snapshots, the token reduction of the file is identical,
`--check --self-test` PASS, the V2Theme unit tests and the goldens PASS.

## Lines left over 100 columns (each a string or `s!` literal too long by itself)

`PxImage.lean` 88; `RunBlueprintFresh.lean` 65, 77, 83, 122, 192, 202, 204, 234, 242; `RunBounds.lean`
186, 194; `RunCore.lean` 75, 157; `RunDiff.lean` 157; `RunNav.lean` 175; `RunSearch.lean` 157;
`RunTreeOps.lean` 130, 133, 219; `RunWebJump.lean` 116, 152; `RunWebTab.lean` 189; `RunWorkspace.lean`
103, 104. These eleven files are not in the enforced list; their docstrings and comments are done.
A string gap (or a hole moved to a `let`) fixes each without changing the value: a fix package's call.

## Proof that nothing changed

* **Tokens**: every file reduced to its tokens (comments and docstrings removed, whitespace collapsed
  outside string and char literals, string gaps resolved), taken before the first edit: identical for
  all 73 after every batch and at the end.
* **Test names** (`IDEIL_TEST_NAMES=1`, stdout only, sorted `PASS:` names, digits normalised):
  ideil-test 1,076 passed, ideil-gui-test 2,980, ideil-engine-test 349, names identical. The baseline
  run (load average 68) failed two timing checks (`50k first frame < 150 ms`, `vt feeds 2 MB … under
  1 s`); in the final run they pass, so the baseline lists 1,074 names and the final 1,076, the
  difference exactly those two.
* `R6B5aHit` digests untouched (no test file edited). `lake build --wfail` of every target PASS;
  `bash scripts/docs-build.sh` PASS (57 pages, no warning); purity, brand PASS.

## Docstrings and comments corrected because they were wrong

* `Run.lean`: the recipe named `Ideil/<Area>/Run.lean`; command families live in
  `Ideil/UI/Run<Area>.lean`.
* `RunGit` module doc and `gitCommitCmd`: "then `git commit -am`"; the command commits the active file
  only (`commit --only -- <file>`, or `add` then `commit -- <file>` for an untracked one).
* `RunDocs` (module doc, `title`, `docsAnswer`) and `RunBlueprint`'s module doc: the GUI opens a web
  tab, not "B3's web window" / `AppJob.webOpen`. `RunWeb.openPrompt`: a web tab, not "the window".
* `RunMarkdown`: "to the side" was described as a future split editor ("a second tab until then"); it
  opens in the other editor group (a tab here when the window is too narrow for a split).
* `RunBlueprint` / `RunWebJump.handle`: the docs did not say that `RunWebJump.handle` precedes and takes
  `blueprintServe`, `blueprintStop`, `blueprintOpenWeb`, `blueprintOpenBrowser` (now stated).
* `RunPanel`'s tab ring docstring (ticket list) rewritten as the ring's actual order.
* `ThemeSlot` module doc: said `commandBar`, `accent`, `breadcrumbFg`, `success`, `indentGuide`,
  `progress`, `info*`, `lens*`, `git*`, `diff*`, `borderActive` are not read by `Theme` yet (they are),
  and that the GUI reads only `cursor`, `borderLine`, `editor`, `ansi*` (the painters read ~100 more).
* `ThemeSpec.darkExtras`: "slots `Theme` does not read yet (later packages)" → the slots `ofTheme`
  cannot read off a `Theme`.
* `PxChrome.ops`: said the status bar / tab strips; it is every painter's ops under the overlays.
  `PxChrome.overlayOps` and `cursor?` listed one overlay each; a comment sat on the wrong line.
* `PxFrame`: `tiles` / `overlayTiles` said overlays are still drawn in cells; `overlayTiles` is always
  empty (every overlay has its pixel widget).
* `PxPick` module doc: radius `cornerRadius.xLarge` 12; the code draws `cornerRadius.large` 8
  (`.modern-ui`), as its own comment says. `PxFind`: 33 / 66 high → 34 / 64, as drawn.
* `ColorPicker.PickButton.dflt` / `buttonStep`: Default sets the edited colour to `Color.default`.
* `ThemeVsCode.Row.new`: "A slot added in round 5 V2" → outside the original 74 slots.

## Low-confidence docstrings (worth a second read)

* `ThemeSlot`: the "Not drawn yet." slots (≈ 40, from greps for readers: `currentLineBorder`,
  `indentGuideActive`, …, `terminal`, `terminalCursor`, `terminalSelectionBg`, `gitTree*`).
* `RunMouse.GutterMarker` constructors (`progress`, `git`), `RunChrome.StatusHit` constructors.
* Px: `PxHover.SuggestGeo.box`, `PxChrome.statusIcon`, `PxPanelList.DRow.file` / `.more` / `linkOps`,
  `PxMenu.levelOps`' `selected`, `PxThemeEd.button`, `PxSide.Row.right`, `VM.Surface.themeEditor`.

## Noticed for a fix package (not touched)

* `RunCore.handle`'s `.nextDiag` arm is unreachable through `Command.run`: `RunPanel.handle` answers it
  first.
* `RunBlueprint.handle`'s `blueprintServe` / `Stop` / `OpenWeb` / `OpenBrowser` arms are unreachable:
  `RunWebJump.handle` comes first. With them `openServed` is dead, so `pendingOpen` is never set and
  `RunBlueprint.pendingReady` / `firePending` (called every update) never fire.
* `RunWeb.jumpHook` always answers `none` (a hook with no implementation).
* `RunBounds.barPrefs` ignores its `_chrome` argument; `withBar` still threads `IDEIL_CHROME` through.
* `PxFrame.overlayTiles` returns `#[]` (its `over` helper is bound to `_`).
* `docs/THEMES.md` (≈ line 114) repeats the stale "for later packages" slot list.
* Code names that carry history (code tokens, untouched): `RunSorries.b5Kick`, `State.m2Mouse` /
  `m2Msg` / `m2Pointer?`, `m1Pointer?`, `ThemeSpec.v2Extras`, the `" (V2)"` marker in
  `ThemeSpec.markdown`'s table.

## Acceptance

`bash scripts/accept.sh` on `11cfff7` (main `d18c977` merged): **ACCEPT PASS (13 checks)**, wall 1,110 s
(machine under load from other worktrees), GUI lock held 115 s, 0 new crash dumps. An earlier run on
`ddaee95` (main `913101e` merged) also ended ACCEPT PASS (679 s).

| Check | Result | Seconds | Summary |
|---|---|---:|---|
| build | PASS | 5 | every target (801 jobs) |
| qa | PASS | 172 | QA PASS (full), every stage ok incl. `style`, `doc-check`, `theme-sync` |
| pty | PASS | 866 | 225 tests OK; `test_qa6_a10_big_paste_is_fast` (a timing test) failed in its shard, passed alone |
| engine | PASS | 536 | 301 passed, 0 failed |
| docs-bundle | PASS | 75 | docs-build PASS (57 pages) |
| gui-smoke | PASS | 69 | failed once under load, passed when retried |
| gui-regress | PASS | 352 | golden PASS (0 px) |
| mac-free | PASS | 169 | MAC SMOKE PASS |
| bundle-test | PASS | 38 | document, argv, worker PASS |
| menu-check | PASS | 16 | PASS |
| mac-locked | PASS | 35 | MAC SMOKE PASS |
| idle-cpu | PASS | 25 | 30 ms CPU in 10 s idle |
| crashdump | PASS | 5 | 0 new dumps |

In the first run, gui-regress's golden failed once in parallel (`v3_2_split_tabs` 2.0‰) and passed
alone (0 px), and idle-cpu passed on its retry.
