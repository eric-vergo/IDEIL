# WP7-TH6: the theme designer's pixel chrome

Spec: the theme designer's architecture record (round 7, design run), package "TH6", sections 3,
5.4, 5.5 and 10; the owner's decisions 70 to 74 ("Preview first"); the mock-up's "Preview first"
variant; TH5's notes. Status: `docs/status/WP7-TH6.md`. Code: `Ideil/UI/PxThemeEd.lean`,
`Ideil/UI/PxPicker.lean` (the card's strips), `Ideil/UI/PxThemeSample.lean`, the mouse arms of
`Ideil/UI/ThemeEditor/Keys.lean`, `IdeilGui/Probe.lean` (`themeslot`). Tests:
`LeanTests/ThPixel.lean`, `tests/gui/theme_mouse.txt` and the other theme scripts.

The GUI preview is still the scene's terminal rendition: **the designer is not releasable in the
GUI before the GUI compositor (TH15) lands.**

## 1. Where the code differs from the record

1. **Preview targets are part of the frame's targets.** The record asks for `theme.preview:<region>`
   to be produced only when a script or probe asks. The GUI shell writes every frame's targets for
   the drivers (`Backend.setTargets`, through `VM.Hit.Map`, which another package owns), so an
   on-demand path would need a change there. The targets are cheap (the visible scene's region
   table is already in the scene port; about thirty boxes moved to points) and come from the region
   table, never from the decode, which is the point of the rule (no circular end-to-end check).
2. **The status bar's slot depends on the point.** The record's example expects `chrome.status`'s
   background for the centre of the status bar in the terminal rendition. The centre falls on the
   bar's text or on a blank depending on the host's layout (the preview's width), so the script
   expects `themeslot ~ chrome.status` (either channel) and the probe line `~ chrome.status bg`
   (which it names in both cases: as the element or as its surface); `LeanTests/ThPixel.lean` checks
   the selection against the perturbation oracle at the point, at 1440 × 900 and 1200 × 800.
3. **No designer golden and no compositor** (TH15's).

## 2. Choices between real alternatives

1. **The pixel chrome is drawn over the cells it stands for**, not in its own point geometry with a
   point-to-cell map (the pre-TH5 list had 22 point rows and a `cellAt?`). Every press, wheel and
   the pointing hand then keep the cell rules unchanged, the terminal and the GUI share one
   reducer path, and `VM/Hit.lean` is not touched. The cost: rows are a cell high (18 points at the
   default font) rather than VS Code's 22.
2. **The card's controls are two rows of cells** (`Enter colour · r reset · p pin` and
   `l link · g source · f fix`) in every front end, drawn as small buttons in the GUI, so each is
   clickable through its cell; the single row did not fit the 39-cell list column.
3. **The OKLCH strips are the GUI card's rows 2 to 4**, between the value and the pair lines; in
   the terminal those rows keep the pair lines (a strip needs a gradient). A press on a strip sets
   the component at that point (the cell's fraction from `Mouse.frac`), `◂ ▸` nudge it by 0.01
   (L), 0.005 (C) or 2° (h); the colour is brought into sRGB by `Color.gamutMap`.
4. **The hover outline is the run of cells in the row that the same values paint** (one scan of
   the row per frame), not the owner's merged regions (a scan of the whole map per frame).
5. **Counts and ratios once per frame**: the pills, the toolbar and the list's ratio column took
   0.52 ms per pointer move (`failures` recomputed for every pill, every list row scanning all
   measured pairs); computing the failures once and a per-slot ratio table in one pass brings the
   designer's pixel ops to 0.20 ms (median, load 12; section 10's budget is 0.5 ms).
6. **The list scrolls by points on FE13's `RowScroll`**, and a press in the list reads the drawn
   row from the event's window point (`Mouse.pt`) in the designer's own press arm, instead of a
   `nextRow` arm for the designer in `VM/Hit.lean` (the hit map's owner's file): the cell rules see
   the drawn row, the row shown in part at the foot included. The pointing hand
   (`ThemeEditor.clickable`) still reads the cell under the point, so it can be a row off by up to
   the points scrolled out.
7. **The editor pane has nothing to scroll on the designer's tab** (`State.scrollInfo`): the
   designer's list scrolls itself; the hidden buffer's scrollbar took the presses at the preview's
   right edge.

## 3. Defaults taken, pending the owner's review

1. Seed targets are named by the seed's key (`theme.seed:accent`), not its position.
2. A region's target name drops ` bar` and joins words with `-` (`status bar` → `status`,
   `editor, line 3` → `editor-line-3`).
3. The page pills take full labels when the row holds them with the counts, else short labels,
   else the current page alone between `◂` and `▸` (VS Code's tab overflow is a scroll; the
   designer has no tab strip of its own).
4. The selection's outlines are in `list.highlightForeground`, the hover's in `focusBorder` (the
   mock-up's `--mod` and `--foc`).
5. The mock-up's elements whose function a later package adds are not drawn yet: the filter (`/`),
   the Mode switch, Follow macOS and the Contrast control of the header, the Check page's list,
   colour-blindness and depth controls (TH7), Fit to theme `F` (TH7) and Pair `P` (TH9) in the tray,
   the card's `Hex…` and `HSL | OKLCH` toggle (the picker's hex field and the strips serve).
