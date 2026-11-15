# R8-I6: carry-over (the leftovers and ideas lists, slow live frames, the last long-line gap)

Seat O1. Worktree `/Users/eric/Github/IDEIL-wt-r8-i6`, branch `wt-r8-i6`, from main `62a2f830`. Scratch
`/tmp/r8-i6-*`. PV2 was done by the Sonnet subagent on `wt-r8-i6-pv2` (merged here).

## Progress

| Step | State | Commit |
|---|---|---|
| Long-line hint (typing and Backspace mid-line) | done | `c2661792` |
| PV2 (manual roles), rewrap at 100 columns | done | `64de727e`, merge `fa612abf`, rewrap |
| Live frames (shapes batched) | done | `5d4ace85` |
| Crash reports of IDEiL's children in test runs | done (IDEiL's children; the engine's not) | `e1f382c3` |
| M6 row, SymbolTiming, TH18, panel-header menu, TeX macros, large graph | open | |
| Inventory table, owner's questions, gates, landings | open | |

## Functions touched (for the independent review)

- `Ideil/Core/Text.lean`: new `ColHint`, `ColHint.none`, `ColHint.at`, `Hint`, `Hint.none`, `posOfColWith`,
  `posOfCol`; `window` and `splitAtCol` take a hint (non-ASCII path through `posOfCol`).
- `Ideil/Core/Buffer.lean`: new field `Buffer.hint`; `insertInline`, `insertText`, `backspace`, `delete`,
  `deleteRange` record a hint and cut through it; `wordLeft`, `wordRight`, `wordAt` read through it.
- `Ideil/Edit/Indent.lean`: `backspace` (its test reads a slice through `posOfCol`).
- `Ideil/Edit/Brackets.lean`: `matchAt` takes a hint; `Ideil/UI/State/Frame.lean` passes `d.buf.hint`.
- Readers passing `buf.hint`: `Completion.prefixStartAt`, `Completion.prefixOf`, `RunNav` (the two
  completion triggers), `Reduce` (the abbreviation's backslash), `View/Editor.lean` `EditorFrame.of`,
  `Ident.lean` `Buffer.identWordAt?`.
- Proofs: `IdeilProofs.Core.Text` (`posOfColWith_none_splits`, `posOfCol_hint`, `posOfCol_splits`,
  `posOfCol_eq`, `window_hint`, `window_eq_of_not_ascii`, `splitAtCol_eq` with a hint);
  `IdeilProofs.Core.Buffer` (the `_def` proofs close the hint field); `IdeilProofs.Core.Undo`
  (`undo_record`, `redo_undo`, `undo_redo` close it); `IdeilProofs.Support.buffer_ext`;
  `IdeilProofs.Edit.Indent.backspace_def`.
- C: `c/ideil_gui_shape.c` (`ideil_gui_shape`, `ideil_gui_shape_end`, `ideil_gui_batch_init`),
  `c/ideil_gui_pxplay.c` (`replay`), `c/ideil_spawn.c` (`child_attrs`); Lean `Ideil.Rt.IO.spawn`
  (bit 8 of the class), hook `keepCrashPorts`.

## Measured

Typing (`IDEIL_LONG_LINE_TYPE=1 ideil-gui-test`, the pixel state 1500 x 900 pt, timing lock), median of
10 keys, start / middle / end, ms:

| Line | Before (load 4.6) | After (load 8.8) |
|---|---|---|
| 2,000,000 ASCII | 2.9 / 2.8 / 2.7 | 2.7 / 2.5 / 2.5 |
| 2,000,000 non-ASCII | 6.3 / 22.2 / 6.1 | 5.9 / 5.7 / 5.7 |
| 20,000,000 ASCII | 9.6 / 9.5 / 9.7 | 9.2 / 9.0 / 9.1 |
| 20,000,000 non-ASCII | 41.1 / 197.3 / 42.1 | 40.1 / 39.8 / 40.0 |

Backspace in the middle of the 2,000,000-character non-ASCII line: 6.0 ms (`LongLine.timing`, load 3.4).
Enter there: 19.7 ms (open, see below). What bounds the rest: 20,000,000 ASCII characters, the copies of
the line's bytes (the two halves and the joined line, about 40 MB of memory traffic a key); 20,000,000
non-ASCII characters, the invisible-character scan's one byte pass over the changed line (about 31 ms of
the 40, sampled) and the runtime's codepoint count of each copy (about 7 ms).

Live frames (hidden instance, in-process corner drags, `IDEIL_GUI_LIVE_LOG`, composition median / p95):

| Window | Before | After |
|---|---|---|
| Theme designer, 1500 x 894 pt | 9.4 / 10.0 | 2.9 / 3.7 |
| Theme designer, 2540 x 1374 pt | 11.0 / 11.7 | 4.5 / 5.4 |
| Lean file, 1500 x 894 pt | 2.6 / 3.3 | 1.8 / 2.3 |
| Lean file, 2540 x 1374 pt | 4.8 / 5.6 | 5.0 / 6.3 |

## Open

- Enter in the middle of a very long non-ASCII line (19.7 ms at 2,000,000): `Indent.insertNewline` builds
  the character lists of the line's two parts and `opensBlock` trims a list of the left part. A byte-level
  version needs String facts about `dropWhile` and trimming that Lean's library does not state.
