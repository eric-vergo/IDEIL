# WP7-FX-PF status

Package FX-PF: fixes from the review RV-PF of the proofs package, and the round's small leftovers.
Worktree `/Users/eric/Github/IDEIL-wt-fx-pf`, branch `wt-fx-pf`, from main at 238fb74b.
Record of the review: `/tmp/ideil-review/RV-PF-result.json`, `RV-PF-verdicts.md`.

## Steps

Part 1, the gate:
- [x] 1. A2 kernel replay: `scripts/proofs-check.sh` replays every built module of `proofs/`
  through the pinned toolchain's `leanchecker` by full path (29 s for the 33 modules, load
  average about 3); plant `ProofsPlanted.SkipKernel` (build `--wfail` passes, axioms none; the
  replay refuses it with "declaration type mismatch", the clean plant passes); the source scan
  refuses `debug.*` options, `addDecl` and its relatives and `run_cmd`/`run_elab`/`run_meta`/`#eval`.
- [x] 2. A4/B7 the source scan (`ProofsCheck.scanSource`, comments, docstrings, strings, char and
  name literals skipped, interpolation holes scanned) refuses `sorry`, `native_decide`,
  `decide +native`, `bv_decide`, `warn.sorry`, examples included; plants `BvDecide`,
  `NativeExample`, `QuietSorry` (all three built `--wfail` and passed the old checker). A5: public
  theorems chosen by kind and origin (own declaration ranges; private, instances, Prop-field
  projections, Lean's exact internal forms excluded); plants `EqName` (named, listed, refused
  without a docstring) and `PropInstance` (instance exempt, `proof_`/`match_` aux not listed).
  The chapter's introduction rewritten (why a sorry fails: the axiom `sorryAx`; the replay; the
  scan; what "about the definitions" covers).
- [x] 3. A3/B9: `proofs-check.sh` sources `env.sh`, fails when it fails, calls
  `$IDEIL_SUITE_TOOLCHAIN_DIR/bin/lake` and `leanchecker`; `qa.sh` exits when `env.sh` fails. The
  toolchain gate: rule A's text corrected (`$ELAN_HOME/bin/lake` is elan's proxy); rule F probes
  `proofs-check.sh` under recording proxies with the toolchain missing (exit non-zero, proxies
  never called) and reads `qa.sh` for the `|| exit`; new rule H: `proofs/` and `manual/` (nested
  packages requiring `..`) pin the root's toolchain and the root manifest's shared git revisions
  (LeAnTeX); plants for each. B10: the six product theorems moved into `proofs/`
  (`IdeilProofs.UI.RowScroll`, `IdeilProofs.UI.SmoothScroll`, `Wheel.advance_total`; the product
  copy of `Library.actions_get_only` removed) and the scan refuses a `theorem` in `Ideil/` or
  `IdeilGui/` (a constructor named `theorem` and name literals pass). A8 check: no theorem's
  statement may reach, through IDEiL definitions, one with `implemented_by`, `extern` or a
  `csimp` replacement (definitions only; `opaque` IO primitives cannot be unfolded); plant
  `Replaced`.

Part 2, theorems about what the product runs (statements committed first, `dbddb2db`):
- [x] 4. A1: `IdeilProofs.Edit.Indent` (new): validity and line count of the editor's Enter and
  Backspace; `insertNewline_eq` (the editor's Enter is the plain split when there is nothing to
  indent or drop); the round trips under those hypotheses; `#guard` counterexamples ("  ab" at
  (0,3), "ab cd" at (0,2), "x := y" at (0,4), a space typed in "  x"). Buffer-level docstrings
  reworded as the buffer's operations; product `Buffer.insertNewline` annotated (not called by
  the editor; the reference split the tests and proofs use).
- [x] 5. B2: `Recovery.dir` now makes its choice with `dirFrom` (the duplicate gone; `dirFrom`'s
  temporary argument is `tempDir`'s answer); `dirFrom_eq_some_iff` and `dir_some` over the IO
  `dir` (override, settings `recover/`, or `ideil-recover/` under `userTempDir` only when
  `fileExists` found nothing or `privateDir` accepted it); `dirFrom_none` dropped (definitional).
  B6: `setViewVisible_inLimits`, `resizeView_inLimits` say only the tests call them.
- [x] 6. B3: `Starts` (consistent limits, and within limits, or no saved proportions, or
  `Proportioned`); `layout_inLimits`, `layout_contentSize` from any `Starts`;
  `laidOut_inLimits`, `laidOut_contentSize` (the function every app split view goes through);
  `proportionalOf_proportioned`; `groups_inLimits` (the GUI's editor groups, all inputs); `#guard`
  that `Cells.cellGroups 0 100` starts outside `InLimits` and lays out to 50/50.
- [x] 7. The table below; the A8 check in the gate.
- [x] 8. A6/B5: `under?_eq_some`, `of_book` (a page is a book's only on the docs base, below a
  book, no dot segment), `#guard` with `%2e%2e`, `%2E`, another host. A7/B8: worlds tied in
  `walkEntry_follow`, `walkEntry_list`, `resolve_within`; the Tree module text says the theorems
  are per entry, names the follow-later race and that `removeAll` is C. A10/B4:
  `decodePart_safe` proved (a decoded location holds no unsafe character); the Git module text's
  reason for `localFilters` corrected (pure; not yet proved). A9: Docs to write (SECURITY.md).
- [x] 9. Style: the `maxRecDepth` reason; non-terminal `simp` squeezed (Serve, Git,
  RunBlueprintFresh, SplitView, TrustPolicy, Undo); `IdeilProofs.Support` holds the shared
  `runIO`, path and bit lemmas (checked, not listed in the chapter); `mem_of_lookup` from core's
  `List.lookup_eq_some_iff`; renames `cleanName_length_le`, `keepWithin_length_le`,
  `keepWithin_go_length_le`, `dirFrom_eq_some_iff`.

Result: 152 theorems in 33 modules (was 127 in 30), 0 faults, kernel replay clean; the chapter
module `Manual.ProvedProperties` and `Manual.Architecture.Sites` build.

Part 3, leftovers (all done):
- [x] (a) W5ThemeMouse: the test's fault, not the product's: the preview's map arrives from a job
  and the product keeps a press made before it (`selectAtCell`'s `pickWant?`); the test now runs
  the designer's jobs (`ThDesigner.runJobs`): 32/32.
- [x] (b) `t1b.sh mailto` sorts the opener's log (`LC_ALL=C`) before comparing: PASS (7 expects).
- [x] (c) the Library's Remove dialog names the book's tabs with unsaved changes (`dirtyLine`
  with Remove's ending); two checks; Library unit 77/77.
- [x] (d) `tstage accept-selftest` in `qa.sh` beside `docs-selftest` (and in the summary order);
  `accept.sh --selftest` PASS (it runs no check).
- [x] (e) `80_welcome_tui`: `sleep 500`, `sleep 300`; `Scenario.do_sleep` fails a step whose
  argument is not whole milliseconds; `test_sleep_takes_whole_milliseconds` (and no scenario has
  a fraction); the scenario passes.
- [x] (f) the reference mock-ups (`keep/dm0/`) added as
  `docs/qa/round8/dm/reference-blueprint-{background,background@2x,window-light,window-dark}.png`,
  where the DM2 decision cites `reference-blueprint-*.png`; the folder's README line updated.
- [x] (g) fixed in place (headers, module docstrings, no round identifiers, line lengths): style
  0 violations in all files; token streams unchanged (`leantok.py --compare`).
- [x] (h) `docs/PLAN-6.md` "Test projects": VersoBlueprint `0d3ba8fd` (the table and the checkout
  line), the generator's durable sources (`keep/generator-sources`, `IDEIL_GENERATOR_SOURCES`),
  the built Reference (`/tmp/lb2-books`, its keep copy).

## Theorems and what the product calls

Every theorem of the package (152), grouped by module: the product definitions its statement is
about and where the product calls them. Two definitions under proof have no product caller, and
their theorems say so: `SplitView.setViewVisible` and `SplitView.resizeView` (Code-OSS's API,
ported; only `LeanTests/SplitView.lean`). `Buffer.insertNewline` has no product caller either; the
Buffer theorems about it are building blocks of `IdeilProofs.Edit.Indent` (`insertNewline_eq`
relates it to the editor's Enter). No proved definition carries `implemented_by`, `extern` or a
`csimp` replacement (the gate now checks it).

| Module (`IdeilProofs.`) | Theorems | Product definition | Where the product calls it |
|---|---|---|---|
| `Core.Buffer` | `clamp_line_lt`, `clamp_clamp`, `cur_bounds`, `clamp_of_le`, `valid_ofString`, `valid_setCursor`, `valid_move` | `Buffer.clamp`, `cur`, `setCursor`, `ofString`, the moves | everywhere: `Buffer.cur` (949 sites), `Reduce.lean:520-525` (moves), `Scene/Build.lean:50` (`ofString`) |
| | `insertInline_def`, `valid_insertInline`, `lineCount_insertInline`, `insertInline_deleteRange` | `Buffer.insertInline` | `Buffer.insertChar`, `insertText`, `Indent.tab` |
| | `cur_insertChar`, `getLine_insertChar`, `valid_insertChar`, `insertChar_backspace` | `Buffer.insertChar`, `Buffer.backspace` | `Reduce.lean:516` (a typed key); `Indent.backspace`'s fallback |
| | `valid_insertText`, `lineCount_insertText` | `Buffer.insertText` | `Reduce.lean` (`.paste`), `Completion.lean:153` |
| | `valid_backspace`, `valid_delete`, `valid_deleteRange` | `Buffer.backspace`, `delete`, `deleteRange` | `Indent.backspace`; `Reduce.lean` (`.delete`, selections) |
| | `insertNewline_def`, `cur_insertNewline`, `valid_insertNewline`, `lineCount_insertNewline`, `insertNewline_backspace` | `Buffer.insertNewline` | not called by the product (the tests' reference split); building blocks of `Edit.Indent` |
| `Edit.Indent` | all six | `Indent.insertNewline`, `Indent.backspace` | `Reduce.lean:517` (Enter), `:519` (Backspace) |
| `Core.Color` | `solveL_ok_meets`, `solveL_ok_colour`, `solveL_unreachable`, `hex_toList` | `Color.solveL`, `Rgb.hex` | as FX-THa's table (`ThemeRecipe.solveOn`, `fixOn`, `toLines`) |
| `Core.Invisible` | `isFlagged_iff`, `markerOf_not_flagged`, `controlShown_safe` | `isFlagged`, `markerOf`, `controlShown` | `Term/Screen.lean:533-535` (the editor's markers), `WebPolicy.lean:154` |
| `Core.Undo` | the 14 | `Undo.record`, `recordGrouped`, `undo`, `redo`, `keepWithin` | `Reduce.lean:147` (`recordGrouped`), the Undo and Redo commands |
| `Gui.Keys` | `decode_keyWord`, `decode_charWord` | `Keys.decodeEvents` (with `ofKeyCode`) | `IdeilGui/Raylib.lean:574` (`Keys.decode`), `Loop.lean:194` |
| `Gui.Mouse` | `decode_header`, `decode_pair`, `takeLeft_left` | `Mouse.decode`, `takeLeft` | `IdeilGui/Raylib.lean:590` (`takeLeft`), `Mouse.decodePt` (`decode`) |
| `Project.BlueprintAnchors` | `sourceRelOk_join` | `sourceRelOk` | `BlueprintAnchors.lean:215` |
| `Project.Git` | the four `guardedArgs_*` | `guardedArgs` | `Git.lean:161` (`Git.git`, every call of IDEiL's own) |
| `Project.Ignore` | `globName_eq_ref`, `globStart_length`, `globStep_length` | `globName`, `globStart`, `globStep` | `Ignore.lean:128` (the ignore matcher) |
| `Project.OwnSource` | `relOk_join`, `resolve_within` | `relOk`, `resolve` | `UI/App/Jobs.lean:422` (an `ideil:source` link) |
| `Project.Recovery` | `fileName_one_component`, `dirFrom_eq_some_iff`, `dir_some` | `fileName`, `dirFrom`, `dir` | `Recovery.dir` (calls `dirFrom`), copies written through `Recovery.pathIn` |
| `Project.Serve` | the seven | `resolvePath`, `respond`, `stripToken`, `encodeSegment` | `Serve.lean:540-606` (the server's request handling, `respond`) |
| `Project.ThemeFile` | `cleanName_no_hostile`, `cleanName_length_le` | `cleanName` | `ThemeFile.lean:125`, `ThemeImport.lean:197` |
| `Project.Tree` | `walkEntry_descend`, `walkEntry_follow`, `walkEntry_list`, `insideReal_iff` | `walkEntry`, `insideReal` | `Tree.lean:139` (`walkWith`), `Search.lean` |
| `Project.Workspace` | `toolchainDir_one_component`, `parseToolchain_no_dot` | `toolchainDir?`, `parseToolchain` | `Workspace.lean:177, 234` |
| `Term.ColorQuery` | `reply_color_bounds` | `ColorQuery.reply` | `Term/Input.lean:369` |
| `Term.Screen` | `safeChar_safe`, `safeChar_blank`, `translate_zero` | `Screen.safeChar`, `ChromeOp.translate` | `View/Editor.lean:374`, `PxFrame.lean:274` |
| `UI.BackupText` | `decode_valid` | `Backup.decode` | `UI/App/Jobs.lean:129` (a recovery copy read back) |
| `UI.Layout.Cells` | the three `place_split_*` | `Layout.place` | `Layout/Cells.lean:431` (the terminal's layout) |
| `UI.Layout.Rect` | the four | `Rect.contains`, `PxRect.contains` | `RunImage.lean:156`, `RunMarkdown.lean:332`, `RunChrome.lean:272` |
| `UI.Layout.SplitView` | `clampSize_mem`, `layout_*`, `laidOut_*`, `layout_layout_proportional`, `proportionalOf_proportioned`, `groups_inLimits` | `SplitView.layout`, `laidOut`, `proportionalOf` | `Layout/Points.lean:155, 177, 191`, `Layout/Cells.lean:380, 392, 402` |
| | `setViewVisible_inLimits`, `resizeView_inLimits` | `setViewVisible`, `resizeView` | not called by the product (said in their docstrings) |
| `UI.Library` | `actions_get_only` | `Library.actions` | `Library.lean:237` (the item's buttons) |
| `UI.RowScroll` | `ofPos_sub_lt`, `pos_ofPos` | `RowScroll.ofPos`, `pos` | `PxScroll.lean:328, 331` |
| `UI.RunBlueprintFresh` | `jsStr_reads_back`, `jsStr_no_break` | `jsStr` | `RunBlueprintFresh.lean:63, 67` (the injected banner) |
| `UI.SmoothScroll` | `pos_done`, `pos_start` | `Ease.pos` | `SmoothScroll.lean:172`, `RunSmooth.lean:238` |
| `UI.State.Layout` | `scrollByPt_normal` | `State.scrollByPt` | `State/Layout.lean:445`, the wheel's editor arm |
| `UI.ThemeRecipe`, `UI.ThemeRules`, `UI.ThemeSlot` | as FX-THa's table | `fixOn`, `fixJointOn`, `setInk`, `Rule.inMode`, `ThemeSlot.surface` | as FX-THa's table (`docs/status/WP7-FX-THa.md`) |
| `UI.TrustPolicy` | the eight | `allowed`, `Trust.permits`, `TrustStore.decide`, `coversOne`, `TrustMode.of`, `Cmd.effect` | `RunAutoBlueprint.lean:35`, `TrustPrompt.lean:135`, `Project/Trust.lean:92, 157`, `EngineBridge/Build.lean:39` |
| `UI.WebPolicy` | `admit_*`, `bounded_*`, `allows_*`, `under?_eq_some`, `of_book`, `decodePart_safe` | `WebGate.admit`, `WebSource.allows`, `WebSource.of`, `WebLocation.decodePart` | `RunWebJump.lean:535` (`admit`), `RunWebTab.lean:163, 173` (`of`, `allows`), `WebLocation.forDisplay` (`decodePart`) |
| `UI.Wheel` | `advance_total`, `advance_remainder_lt`, `take_total`, `wheelRun_total`, `distance_notch` | `Wheel.advance`, `WheelState.take`, `distance` | `Wheel.lean:274`, the reducer's wheel arm (`State.update`) |

## After merging main (`10985ef8`)

Main's FX-FE1c changed two definitions under proof: `Buffer.backspace` / `Buffer.delete` join
with `eraseIdxIfInBounds` then `set!`, and `Indent.insertNewline` builds its lines with
`insertIdxIfInBounds` then `set!`; `Text.leadingSpaces` is now a slice's byte size. The proofs
follow (`e636a489`): `size_join`, `join_split`, `insert_set_eq_split`, `leadingSpaces_eq_zero`
(from core's `String.isEmpty_takeWhile` and `startsWith_bool_eq_head?`). `valid_insertNewline`
and `insertNewline_eq` (Edit.Indent) now ask for a buffer with a line: the new insertion leaves an
empty line array empty, so the former "whatever the buffer" is false.

Gate on the merged head: `lake build --wfail` and `ideil-test ideil-gui-test ideil-product
ideil-gui-product` built; `proofs-check.sh` PASS (152 theorems, 33 modules, 1684 declarations,
replay clean); `Manual.ProvedProperties` and `Manual.Architecture.Sites` build; units
`Library.run` 77/77, `W5ThemeMouse.run` 32/32, `LocalHardening.run` 38/38; flows `t1b mailto`
(7) and `t1b library` (27) PASS; `test_scenarios.ScenarioInventory` (5),
`test_crash.NoSettingsRecoveryTest` and the SIGTERM recovery case pass.

Not mine, from main: `test_scenarios.ScenarioTest.test_80_welcome_tui` fails every time on the
merged head at step 17 (`expect Open folder \(a click or Tab descends`), before its sleeps: F1 then
typing `File: Open Folder` and Enter leaves `Open Folder` as line 1 of `untitled-1.lean` instead of
the path prompt. It passed on this branch before the merge (3.3 s).

## Log

- `67ea475d` status file; `8e1eed7d` Part 1 (gate); `fc4177f2` API pages.
- `dbddb2db` Part 2 statements (with `sorry`; the gate fails on this commit by design).
- `394fc0e7`, `fb258c3c`, `8289ae62` Part 2 proofs; `c248841a` style and chapter; `f4ec7f23` API.
- Part 3: `1b5631dd` sleeps, `t1b` mailto, `accept-selftest`, DM2 mock-ups, probes, PLAN-6,
  Remove dialog, W5ThemeMouse; BUGS rows; decision file `WP7-FX-PF-proofs-gate.md`.
- `10985ef8` main merged; `e636a489` proofs follow main's joins.

## Docs to write

- `docs/STYLE.md` "Proofs (`proofs/`)": the reason given for banning `native_decide` and
  `bv_decide` ("each trusts compiled code") is true of `native_decide` only; `bv_decide` is
  kernel-checked on 4.35 and banned by the package's rule. Say what the gate does now: the build,
  the kernel replay (`leanchecker`), the axiom check, the source scan (examples included: `sorry`,
  `native_decide`, `bv_decide`, `warn.sorry`, `debug.` options, `addDecl`, metaprogram commands),
  no theorem about a definition with `implemented_by`/`extern`/`csimp`, theorems chosen by kind and
  origin, IDEiL's own modules hold no `theorem`, the shared lemmas live in `IdeilProofs.Support`
  (checked, not listed). `docs/STYLE.md` "Pure code" (line 410): "no `while` and no `repeat`, whose
  loop Lean cannot unfold in a proof" is too strong: `Loop.forIn` unfolds with
  `Lean.Loop.forIn_eq_of_monadTail`; `for` loops are still easier to reason about.
- `docs/research/round7/SECURITY.md`: S-11 "Proved by" names `dirFrom_eq_some`, `dirFrom_none`:
  now `IdeilProofs.Project.Recovery.dir_some` (the IO `dir`: override, settings `recover/`, or
  `ideil-recover/` in `userTempDir` only when nothing is there or `privateDir` accepted it) and
  `dirFrom_eq_some_iff`. Cite as statements of the rule, not as proofs: S-1
  `allowed_restricted_iff`, `runsFolderCode_iff`, `permits_unchecked`; S-2 `stripToken_empty`; S-9
  `toolchainDir_one_component` (they restate the definitions). The page-trust row can cite
  `IdeilProofs.UI.WebPolicy.of_book` and the location display row `decodePart_safe`.
- The manual's Proved Properties chapter is regenerated (152 theorems, 33 groups); its module
  builds. Nothing to write there by hand.
- `manual/Manual/Architecture/Sites.lean:631`: the `{name}` role for
  `Ideil.UI.Library.actions_get_only` became a code span `IdeilProofs.UI.Library.actions_get_only`
  (the product copy is gone); reword or link the chapter entry
  (`{ref "proved-IdeilProofs.UI.Library"}`).
- `docs/FEATURES.md:1061` (the Library row) says "also proved: `Library.actions_get_only`": now
  `IdeilProofs.UI.Library.actions_get_only`. A FEATURES row for the Remove dialog's unsaved tabs
  (test `Library Remove: the open tabs of the book with unsaved changes are named, as Update
  does`).
- The user guide's Library section (Remove): the dialog names open tabs of the book with unsaved
  changes; the tabs stay open and keep the changes, and their files go with the folder.
- The architecture chapter on the test gate / `scripts/qa.sh`: new stage `accept-selftest`; the
  `proofs` stage now replays the kernel and fails when the pinned toolchain is missing; the
  toolchain gate has rule H (nested packages' pins) and probes `proofs-check.sh`.
- `tests/scenarios/README.md` (`sleep <ms>`): a fraction is refused.
- `docs/decisions/WP7-TR12-security-proofs.md` and `WP7-TR13-general-proofs.md` give reasons that
  no longer hold (a while loop for `percentDecode` and `decodePart`; the Enter/Backspace round
  trips proved; `layout_inLimits` from within limits): decision files are history; the
  documentation pass may add a line pointing at `WP7-FX-PF-proofs-gate.md`.
- API pages regenerated by `api-coverage.sh --update` (committed).
