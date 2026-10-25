# WP2-P3: syntax highlighting and editor decorations

What was built against `docs/plan2/editor.md` §1 and `docs/plan2/engine.md` §3, and where it
differs.

## Pipeline

- `Ideil/UI/Highlight.lean`: `HighlightCache` per document (`EditorDoc.hl`) over
  `Lex.LexCache` (`starts[i]` = lexer state at the start of line `i`), `valid` (lines
  `[0, valid)` exact), `dirtyEnd`, `snap` (the lines the cache describes), `gen`.
- `HighlightCache.invalidateFrom c newLines` is called from `State.edit` (one line in
  `Update.lean`). It diffs `snap` against the new lines (first changed line `a`, common
  suffix `k`; pointer-equal strings make this one comparison per line), splices `starts`
  with `LexCache.insertLines`/`deleteLines` at `a` so the unchanged suffix keeps its states,
  and lowers `valid` to `a`. **Deviation:** it takes the new lines rather than just the first
  edited line, so a multi-line paste or selection replacement is spliced correctly.
- `ensure lines upTo` re-syncs with the same diff first (undo/redo, reloads and any other
  buffer change that does not go through `State.edit` are caught), then lexes `[valid, upTo]`
  and stops early at convergence: a re-lexed end state equal to the stored one at a line
  `≥ dirtyEnd`. `dirtyEnd` is the first line from which the stored chain of states is
  internally consistent (the end of the replaced region; or one past the last line lexed
  when an `ensure` stopped at `upTo` without converging, since the next line's stored state
  was computed from the old start state). Without that second rule a later edit could
  "converge" against states that were never recomputed (an opened block comment far below).
- `State.prepareFrame` (end of `State.lean`, P3 block) runs `ensure` up to the last visible row
  (and the cursor line), lexes the visible rows into `hl.vis` with the semantic overlay applied,
  and computes the bracket pair (cached on `(gen, cursor)`). It is the only place that lexes;
  `render` stays `State → Screen` and reads `hl.vis` only when `visGen == gen` (an edit after
  the last `prepareFrame` draws plain text for that frame rather than shifted colours).
- Call site: `App.tickOnce` presents `{ sh with st := sh.st.prepareFrame }`. Both shells go
  through `tickOnce` (the GUI's `IdeilGui.Loop.step` calls it), so one call site covers both;
  the unit and GUI stub tests call `prepareFrame` themselves.

## Layer order (`View.drawEditorRow`, later layers win)

1. base `theme.editor`; 2. `currentLineBg` (unchanged WP-C behaviour; `.default` in both
shipped themes, so nothing changes in the terminal); 3. lexer kind fg/bold/italic from
`theme.token`; 4. semantic kinds (merged into the spans by `prepareFrame`); 5. trailing
whitespace bg, not on the cursor line; 6. selection bg (WP-C); 7. find matches
(`State.findMatches?` / `findCurrent?`, hooks returning `none`, P4 fills them); 8. bracket pair
bold + `bracketMatchBg`; 9. pending abbreviation underline + `abbrevFg`
(`State.pendingAbbrev?`, hook returning `none`, P2b fills it from `EditorDoc.abbrev?`);
10. diagnostics last: underline always, error/warning set the fg to the `std` severity colour
(`theme.diag`, exactly today's colours, so `test_engine_ui.py`'s `fg == "red"` holds); info keeps
a token fg and falls back to its blue on plain text. Unlike before, a diagnostic no longer
clears bold/italic of the cell (keyword bold survives an error underline); the bg stays.

## Theme

`Theme.token : Lex.Kind → Style` replaces the unused placeholder `TokenKind` (one slot per lexer
kind plus the semantic `variable`/`property`/`function`; semantic `keyword`/`sorry` reuse the
lexer slots). New slots: `trailingWsBg`, `bracketMatchBg`, `findMatchBg`, `findCurrentBg`,
`abbrevFg`. Values: VS Code Dark+ truecolour. **Deviations:**

- Keywords are bold as well as blue (the brief's GUI check asks for "keyword fg and bold").
- **16 colours get a hand-picked theme** (`Theme.dark16`, chosen in `App.run` when the terminal
  has fewer than 256 colours) instead of the Ansi quantiser: quantising Dark+ to the 16 ANSI
  colours sends comments *and* strings to grey (`#6A9955` and `#CE9178` are both nearest to
  127,127,127). `dark16`: keyword blue bold, `#cmd` magenta bold, comment green (italic), string
  and char yellow (pyte: `brown`), number bright green, attribute magenta, sorry bright red
  bold, function bright yellow, variable bright cyan, property cyan; trailing ws red bg,
  bracket blue bg. No token uses plain red, which the pty tests read as "error". 256 colours
  and truecolour use `Theme.dark` (the quantiser is good enough at 256). The GUI uses
  `Theme.dark`.

## Semantic tokens: stale rule

- `SemLines {toks per line, text per line, version, complete}` (UI side; the UI does not import
  `Ideil.Engine.Types`, which pulls `Lean.Data.Lsp`). **Deviation:** `EngineUpdate.semTokens :
  Option SemLines` (not `Option Engine.Tokens`); the bridge converts (`semLinesOf`, kind map
  `semKindOf`), pairing the tokens with the lines of the text the engine holds.
- Bridge: `Local.sentLines` is set whenever text goes to the engine (open, switch, restart,
  debounced `update`). A single-flight `semanticTokens` task (`Shared.semBusy/semAnswer`, the
  `startGoals` pattern) fires on the busy→idle transition and every `progressiveAfterMs` (1 s)
  while busy, only when no op is in flight (so the engine holds `sentLines`). An answer whose
  op epoch moved, or that arrives during a tab switch, is dropped; the update carries `path`,
  and `applyEngineUpdate` applies it to the active document only.
- At draw time (`SemLines.forLine`) a line's tokens are used only if the stored text equals the
  current line text; otherwise, when the line count changed by `k`, line `L - k` is tried (the
  cheap shift heuristic, covers lines below an insertion/deletion); otherwise the line is
  lexer-only until the next answer. Tokens never recolour comments, strings, chars or numbers
  (`Lex.overlay`).

## Brackets

`Ideil/Edit/Brackets.lean`, `matchAt lines startOf pos`: the bracket just before the cursor
first, then the one under it, over `()[]{}⟨⟩⦃⦄«»`, counting only the same pair, skipping
brackets in comment/doc comment/string/char spans on both ends, scanning at most 2000 lines.
Lines above the cursor are lexed from the cache's exact prefix; lines below carry the state
forward from the cursor line, so stale cache entries below the screen are never trusted.
**Deviation:** takes `startOf : Nat → Lex.State` instead of per-line spans (it lexes what it
scans, on demand, instead of requiring spans for 4000 lines).

## Timing (Apple Silicon, `ideil-test`)

50 000-line generated buffer (8-line template of dense Lean: theorem/by/simp, doc comment,
`s!` string with holes, attribute, numbers, unicode), cursor on the last line:
`prepareFrame` + `render` = **83-85 ms** for the first frame (it must lex all 50k lines once,
there is no way to know line 49 999's start state otherwise), **0-1 ms** for the frame after
a keystroke there (one line re-lexed, `lastLexed ≤ 2`). The fixture is built in the test, not
committed (`tests/fixtures/big50k.lean` is not needed). The first-frame margin is thin on a
loaded machine; if it flakes, a state-only scanner for off-screen lines (no span arrays) is the
next step.

## Tests

- Unit (`LeanTests/Unit.lean`, `HighlightTests`; a separate `LeanTests/*.lean` module is not
  buildable because `LeanTests` is not a Lake library): cache convergence, visible-frontier
  re-lex, block comment open/close, line splice, undo resync, join inside a comment (each
  compared against `LexCache.build`), keyword/comment/string/number fg, plain without frame
  data, stale frame ignored, 16-colour theme, current-line bg, bracket pairs (after `)`, under
  `(`, across lines, unmatched, inside a comment), trailing ws, diag red over a keyword, info
  keeps token fg, semantic overlay match / changed line / line shift / not on comments,
  `semTokens` for another path dropped, 50k timing.
- GUI stub: `theorem` drawn as its own run `fg=rgb 86 156 214 bold`, comment italic green.
  `openFile: text moves to row 1` now matches the ` other := ` run (`def` and `1` are coloured
  runs of their own).
- Harness: `expect_cell <row> <col> <attr>=<value>...` (exactly editor.md §1's signature; if P1's
  copy lands too, keep one). Scenarios `29_highlight_colours`, `30_current_line_bracket`,
  `QA3_truecolor_env` (`env IDEIL_COLORS=24`, hex fg).
