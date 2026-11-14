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

Part 3, leftovers: (a) W5ThemeMouse, (b) t1b mailto set compare, (c) Library Remove dialog,
(d) `accept.sh --selftest` in qa, (e) fractional sleeps, (f) DM2 mock-ups, (g) research probes'
style, (h) PLAN-6 reboot recipe.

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

## Log

- `67ea475d` status file; `8e1eed7d` Part 1 (gate); `fc4177f2` API pages.
- `dbddb2db` Part 2 statements (with `sorry`; the gate fails on this commit by design).
- `394fc0e7`, `fb258c3c`, `8289ae62` Part 2 proofs; `c248841a` style and chapter; `f4ec7f23` API.

## Docs to write
