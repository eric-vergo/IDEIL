# WP7-FX-THa: the theme designer's fixes from its review and QA pass

Spec: the task brief (no block in `docs/PLAN-7.md`); the review RV-TH (`AB2`, `AB3`, `AB7`, `AB9`)
and the QA pass QA-TH (`QA10-QATH-01`, `-02`, `-03`, `-06`, `-08` and two notes). Status:
`docs/status/WP7-FX-THa.md`. Tests: `LeanTests/ThFixes.lean` (`IDEIL_THFIX_ONLY=1`), the new rows of
`ThBudget.timing`, `tests/scenarios/THFIX_theme_fixes.txt`, a step in `tests/gui/th18_header.txt`,
the theorems in `proofs/IdeilProofs/UI/ThemeRecipe.lean`.

## 1. The Fix that is proved is the Fix that runs

- **Chosen: theorems about `ThemeRecipe.fixOn` and `fixJointOn`**, the functions every Fix of the
  designer calls (the card, `f`, the Check page's Fix and Fix all), stated first and proved after
  (`setInk_*`, `fixOn_pinned`, `fixOn_fixed`, `fixOn_keeps_pins`, the same three for `fixJointOn`);
  `fixPairIn`, `fixPair`, `Edit.fix` and `Edit.fixJoint`, which nothing in the product called, are
  removed; the TH3 and TH5b checks go through `ThRecipe.fixLive`, `fixOn` on a slot pair's colours.
- *Route the card's Fix back through `fixPairIn`*: the slot pair is not what is drawn (a reversed
  cell draws its background as the ink; TH7 measures the drawn colours). Rejected.
- `fixJointIn` stays: generating the other mode (`pairUp`) fixes declared pairs with it.

## 2. A pin is an undo step

- **Chosen: an edit that changes the design but no style (a pin, a link to a value of the same
  colour) pushes an undo entry** (`applyDerived`, `ThemeEditor.design`: the recipe without its
  names, which every edit renames).
- *Push only when a style changes* (before): `z` then took back the edit before the pin with it.

## 3. The filter and the selection

- **Chosen: when the filter hides the selected row, the selection moves to the first row the
  filter keeps** (as a page change already did), the probe line following; a filter that keeps
  nothing leaves it. VS Code's lists move their focus to the first match of a filter.
- *Refuse the keys while the selection is hidden*: the user would not see why. Rejected.

## 4. The reach and the values that follow the selection

- **Chosen: the reach nudges the selection's channels and every channel that follows one of them
  through a recipe link or a rule's link** (`ThemeRecipe.readsCh`, `followers`; an overridden value
  follows nothing), with the designer's recipe; the reach key carries a digest of those channels
  (a link made or removed changes the reach though no colour changes).
- *Also the text solved on an edited surface*: such text lies on the surface's own cells, which the
  surface's reach already holds. Not added.

## 5. Text on a themed fill

- **Chosen: `ThemePalette.controlText`**: a control's text is the theme's text colour for it when
  the theme sets one, else (where the drawing code fell back to a fixed white) white or black,
  whichever contrasts more with the fill as the GUI draws it. Used by the designer's primary buttons
  and the Mode switch's lit segment, the dialogs' and the Library's primary buttons, the side bar's
  Open Folder, the badges and the quick pick's selected row.
- *Resolve and judge every control's text, the theme's included*: the decision would then depend on
  the slot's own value, and paint provenance (which codes slot values) would find a colour no slot
  gives wherever the coded value judged differently. Rejected; a theme that sets an unreadable text
  colour is reported by the Check page, as for any pair.
- The value probe leaves a default text slot's fallback in place, so the probe's coded fill can
  choose the other of white and black than the real fill: the decoder names that `KnownSite.readable`
  (white or black where the real frame has white or black).
- *Give the fill a fallback too* (VS Code's `button.background` default): not asked; the text rule
  makes the control readable whatever its fill. Left for the owner (below).

## 6. Contrast High for IDEiL Dark and IDEiL Light

- **Chosen: chrome.accent is solved as text** (the `syntax` tier: kept as picked where it reaches the
  text target, else solved) **on its panes and the tab bar** (it is drawn as text on the hover and the
  find widget, `ThemeSlot.info` lists the tab bar now). At Normal the presets' accent already reaches
  4.5 on every surface, so the Normal themes are unchanged (their `specHash` is recorded in the test).
- Two pairs were measured on the wrong surface, and failed at High only: the dialog's focus ring,
  drawn two points outside the button, was judged on the button's fill (the rect under its centre);
  a menu's frame was judged on its top-left cell (the selected first row). **Chosen: an outline drawn
  apart from the fill under its centre is judged on what lies under the middle of its left edge; a
  frame's line on the cell under the middle of its left edge.** *Judge every outline under its edge*:
  that moved the bracket border onto the selection at High (4.40) and would have changed IDEiL's
  Normal colours to fix it. Rejected.
- Digests: IDEiL Dark's and Light's specs at High moved (chrome.accent); the Normal ones did not.
  The recorded frame digests of TH14 (120 of 300 differ) and TH15 (27 of 34 scenes) were already out
  of date on main before this package and differ by the same counts after it.

## 7. The import's count

- **Chosen: the import line counts the measured failures (the Check page's and the pills'), `…`
  until the scenes are measured.** *Name the item for what it counts (declared pairs)*: two numbers
  about contrast on one screen would still differ. The report keeps the import's own count.

## 8. The slow keys

Measured first (hidden GUI, frame trace `tl - t0` at 2560 × 1440, median of 3 to 5, the same flow
before and after under the timing lock, load 4 to 18; the step alone in `ThBudget.timing`):

| Key | Frame before | Frame after | Frames in the 400 ms after the key, before → after |
|---|---|---|---|
| `m` making the other mode | 64-71 | 5.3 | 80-86 → 45-49 |
| `z` after `m` | 56-57 | 9.7-10.2 | 71-73 → 30-31 |
| `o` | 13-15 | 5.1-5.3 | 13-15 → 10 |
| `C` | 10-12 | 5.4-5.5 | 10-12 → 14 (the answer's frame 8.5) |
| `M` | 5.5 | 5.4-5.7 | 5.5-5.8 → 5.5-5.9 |
| `s`, a scene not shown yet | 22-23 | 14-15 | 35-36 → 32-37 |

At 1440 × 900: `m` 54 → 3.5, `z` after `m` 52 → 6.7, `o` 24 → 3.6, `C` 8.2 → 3.8, `M` 3.8 → 3.8,
`s` 11.5 → 7.7. A frame with no work costs about 5.4 ms at 2560 × 1440 and 3.8 at 1440 × 900 (the
window's own frame), so after the change the keys add little to it; the frames after them are the
jobs' answers (the theme switched, the map taken), each a step of its own.

- **Chosen: the recipe job's work** (`AppJob.themeWork`, `ThemeRecipe.work`): a mode switch, the
  other mode generated, following the macOS appearance and a contrast level generate the other mode
  (`pairUp`) and derive the theme shown off the main thread; the key shows the pending state at once
  (the hint row says the edit is being prepared), edits made meanwhile wait and are applied in order
  after the answer, `z` takes the edit back before it is applied, an answer for a theme no longer in
  use is dropped.
- **Chosen: the map job** (`AppJob.themeMap`, `ThemePreview.runMap`): the value probe of a scene not
  shown yet, or after a value-key change (a mode switch changes how the drawing code's light/dark
  tests answer), is decoded off the main thread; the frame is drawn at once, nothing in the preview is
  pointed at until the map arrives, and a press made meanwhile is made when it does.
- **The jobs' work runs in their tasks.** The designer's jobs (`themeOwner`, `themeProbe`,
  `themeReach`, `themeDepth`, `themeRecipe`, and the two new ones) built their answer while the task
  was made, on the main thread (a pure expression in the task's `do` block is evaluated when the
  action is made): each now goes through `IO.lazyPure`, as the outline job already did. This is
  most of the gain above (the reach, owner and probe jobs ran on the main thread at every key that
  asked for them).
- *Make the probe decode cheaper and keep it in the step* (the record's 10 ms budget for probes):
  the brief asks for 4 ms per key. Rejected.
- `ThBudget.timing` has a row for the key and for each answer's step, at both sizes, budget 4; the
  "probes on a value-key change" row now times the step that asks the map job (budget 4, from 10).
  Measured at load 10: every row within its budget (`m`: 0.07 / 1.58 / 1.93 ms for the key, the
  recipe job's answer and the map job's answer at 2560 × 1440; `s` 2.55 and 1.91). A run at load 23
  went over on four rows (two of them TH18's own), above the load limit (not comparable).

## Defaults taken, pending the owner's review

1. A selection the filter hides moves to the first row the filter keeps (a filter that keeps
   nothing leaves it where it was).
2. A control's text is the theme's when it sets one, else white or black by contrast with the fill;
   the fill itself has no new fallback. The quick pick's selected row in Dark+ (its fill falls back
   to the accent, `#3794FF`, where white reaches 3.07 : 1) now draws black text.
3. The import line shows `contrast problems …` until the imported theme's scenes are measured.
4. `P` in a window with no room for two previews keeps the Pair view on and says that it needs a
   wider window (it shows once the window is wide enough).
5. While a heavier edit is prepared the theme stays as it is and the hint row says
   `<edit>: being prepared…`; a Save asked for meanwhile saves the theme as shown.
6. A press on the preview while its map is decoded selects when the map arrives.
