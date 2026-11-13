# WP7-TH14: paint provenance

Spec: the theme designer's architecture record (round 7, design run; to be copied to
`docs/research/round7/THEME-DESIGNER.md`), sections 4.2 (interfaces), 5 (provenance in detail),
8.2 (the coverage test), 10 (performance) and 11 ("TH14 Paint provenance"). Status:
`docs/status/WP7-TH14.md`. Modules: `Ideil/UI/Paint/{Types,Probe,Decode,Pairs}.lean`,
`Ideil/UI/ThemePalette.lean` (`IdeilGui/Palette.lean` re-exports it), the information recolour in
`Ideil/UI/View/Editor.lean`; tests: `LeanTests/ThProv.lean`, `tests/th/frame-digests.txt`;
architecture: the themes chapter, "Paint Provenance".

## 1. Where the code differs from the record

The record's interfaces were written before any of this code existed; where building it showed a
better or a necessary shape, the code wins:

1. **A map is paints by element, not marks.** `SlotMap` holds one `Paint` per element of the
   frame in a fixed element order (per cell its shown background and foreground, then the colour
   ops, then the GUI-in-cells decorations, then the GUI's text cursor), with the cells' ink and
   visibility and the ops' boxes, roles, passes and background elements (`OpMark`). The record's
   `Mark` is built on demand (`SlotMap.cellMark`, `opMark`, `at?`, `atCell?`). The owner column
   then merges by position with no re-decode and no lookup (`withOwners` zips), and a pair can
   name the elements it was measured on (`Pair.elems`).
2. **Owners carry known sites.** The record's owner column is `Option (ThemeSlot × Channel)`; the
   code's is `Owner` (`pending`, `slot`, `site`, `none`) and `Source.derived` takes a `KnownSite`
   (an enumeration with a `label`), not a string. The tab hover pill on Dark+ is drawn as a slot's
   value (`tabBarBorder.bg` passes substitution) but has no owner: only the owner side knows it is
   the hover tint, and the designer must label it, so the label rides in the owner column. Strings
   are never built in the decode.
3. **The reach takes palettes.** `diffBoxes real nudged realPal nudgedPal frame`: a nudge of
   `editor.text` or a `terminal.ansi*` slot changes the GUI palette, not the frame's colours, so
   comparing frames without their palettes misses what changed. A terminal frame passes empty
   palettes. `diffElems` gives the element positions (the tests use them).
4. **`Frame` instead of `UiMetrics`.** The decode and the reach place text ops with the UI metrics
   and cells through the tiles with the cell size (`PxGeom.cellW`, `cellH`), which `UiMetrics` does
   not hold.
5. **The code book carries the real value.** Substitution needs the real value of the decoded slot
   channel; `CodeBook.decode` maps a code to the slot channel and its real value, so `decode` needs
   no real spec.
6. **One code per slot channel, fixed.** Codes are allocated once (`Paint.codes`) in lattice
   order: one per slot channel and four variants per tested channel (`editor.bg`, `tabActiveBg.bg`,
   one per answer of the two side tests). The value probe, the owner probe and `nudge` all use the
   channel's code, so a frame's code means the same slot in every probe and no per-spec allocation
   runs in the step.
7. **The text cursor is an element.** The GUI backend draws the cursor in the palette's cursor
   word (`editor.cursor`), which no frame colour carries; the decode adds it as the last element of
   a GUI frame that shows a cursor, so `editor.cursor` is attributed and measured like any other
   slot.
8. **Program colours by region.** A palette-relative colour no code reaches is the terminal
   program's only inside the terminal panel's body (`decodeOwners … program`); elsewhere it is a
   painter constant. The infoview's goal marks (`⊢`, `+`, `-`) are such constants in the terminal.
9. **`Screen.blit` is not added.** FE9b's `PxFrame.blitCells (host sub : Screen) (r : Rect)`
   already writes a frame's cells into a host frame at a cell rectangle; the brief asks for one of
   the two, and the designer's `kick` (TH5) sits above `PxFrame`, where `blitCells` is in reach.
   `Screen.resolve` is in `ThemePalette` (as `Ideil.Term.Screen.resolve`).
10. **8.2.7 on a variant of the workbench.** TH13's workbench puts its selection
    (`add_zero'`, line 2) under an information diagnostic, so the selected identifiers are drawn in
    the information colour (2.84 on the selection) and no cell of the ten scenes draws `editor.text`
    on `editor.selection`. The check builds the workbench with the selection moved to the plain
    identifiers of the same line (`(n : Nat)`) and finds the pair at 3.94 with its place.
11. **The reach partition has an exception table.** `ThemeSlot.drawnIn` and the measured reach
    agree for every slot of every front end except 27 rows of `ThProv.reachExceptions`: slots drawn
    only under the pointer or with focus (the scenes freeze both), in states no scene is in (a
    semantic token, a stale infoview, a failed build, a pending abbreviation…), as the fallback of a
    slot every preset sets, hidden at the terminal reference size (96 columns: the explorer needs
    100, a split 108), and two slots TH2's table under-reports: the backgrounds of `chrome.border`
    and `chrome.helpBorder`, `.default` in every preset, paint the infoview's divider column and the
    key reference's frame in the GUI (TH2 counts their lines only). A row is exact: a scene that
    starts reaching an excepted slot fails the check until the table follows.
12. **The quick run's presets.** Each test takes its quick-gate presets (8.2.2: Dark 2026 and Light
    2026; 8.2.3 inclusion: Dark+ GUI in the GUI and dark16 in the terminal), the shape,
    substitution, owner and reach checks take seven presets (Dark 2026, Light 2026, Dark+ GUI,
    dark16, Dark Modern, darkPlus, dark2026Term), depth takes dark2026Term and Dark Modern (whose
    borders swap at 16 colours), and the reach partition adds the hit-path matrix's whole windows
    under Dark 2026 and Dark+ GUI. `IDEIL_TH_FULL=1` (the `th-provenance` row of `scripts/accept.sh`)
    runs every preset on the scenes and on the whole windows.

## 2. Choices between real alternatives

1. **Grouped nudges for channels that own or are given nothing.** The perturbation and reach checks
   nudge each channel the map gives (or that owns) an element alone, and nudge the rest together:
   a group that changes no element outside the known sites clears all of them in one render, and a
   group that does is bisected to the channels that change something alone. The alternative, one
   render per channel per probe, costs about a hundred times more for the same verdicts; a group
   could hide a channel only through a branch that ignores it when another channel is explicit,
   and every such branch (`bgOr`, `fgOr`) reads the other channel, which the group's diff then
   shows.
2. **The information recolour by a flag.** The rewrite keeps one `fgSet` flag per character, set by
   the layers that set a foreground (a token colour that is not `.default`, the pending
   abbreviation, a formula's error); the information diagnostic recolours when it is unset. The
   alternative, comparing the token's slot colour with the editor's, is the same colour equality the
   decode cannot see through.
3. **`IdeilGui.Palette` as an `export`.** The shell's names (`IdeilGui.Palette.word`, `ofTheme`,
   `legacy`, `ansiSlots`, `hexOf`) are aliases of the UI core's, so `Raylib.lean` and `Loop.lean`
   keep their code and no second definition exists.
4. **The record's tests run alone.** The stub suite (`ideil-gui-test`) runs only the guards and the
   codes: it has a 120-second limit in `scripts/qa.sh` that it already nearly fills under load. The
   rest runs as `IDEIL_TH_ONLY=1 ideil-gui-test` (a `TH14` block at the start of
   `LeanTests/Gui.lean`'s `main`): the `th-provenance` stage of `scripts/qa.sh` (the quick run, 300
   seconds, retried alone once like the other test binaries) and the `th-provenance` row of
   `scripts/accept.sh` (every preset, after the lock-free checks so the timing check meets a quiet
   machine). A separate executable would add a target to every build.

## 3. Measured

Compiled, `ideil-gui-test`'s build, the workbench at the GUI reference size (887 × 648 points),
Dark 2026 with one explicit slot changed per run, 40 runs, under `/tmp/ideil-timing.lock`, 1-minute
load 12.3: real render and composition, value probe, its render and composition, and the decode
3.59 ms median, 3.98 ms p95 (budget 10 ms); the owner job (owner probe, its render and composition,
the real render and the owner decode) 2.67 ms median, 3.06 ms p95 (budget 10 ms). The quick run of
`ThProv` takes about 16 s at load 7 to 15; the full matrix about 130 s.

## 4. Defaults taken, pending the owner's review

1. The code lattice (21 values per channel, 3 to 243), the 6-step distance from constants and the
   alias rule are the record's; the scramble (`k × 7919 mod 9261`) is the experiments'.
2. A pair's `count` (the record's `area`) counts elements, not points.
3. The quick-run presets of section 1, item 12.

## 5. Not verified

- `PxIcons.sliderUnblend`: no scene draws a scroll slider at the frozen clock; the site is in the
  table and its label exists, but the decode does not recognise its formula (an element it draws
  would show as `unexplained` and fail the checks).
- The side tests on a palette-relative light `editor.bg`: the `std 7` theme answers through the
  tests' non-`.rgb` arms (dark), as every painter does today; no preset has such a value.
- A composed designer frame (TH15): the GUI scenes are composed alone, off screen, with today's
  `PxFrame.screen`.
