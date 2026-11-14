# The first general proof tranche

> Later: some reasons below no longer hold (functions that are now terminating definitions, theorems
> restated about what the product calls). `docs/decisions/WP7-FX-PF-proofs-gate.md` and the status file
> `docs/status/WP7-FX-PF.md` (its table of every theorem and its call site) have the current state.


Context: `docs/PLAN-7.md` TR13; the owner's decisions 57 (the three standard axioms only, no
`native_decide`, no `bv_decide`) and 58 (the "Proved Properties" part lists every public theorem);
`docs/research/round7/PROVABLE-PROPERTIES.md` §4; the notes FE5, FE8, TH1, TH2, TH3, TH4 and TR12
left for this package. The tranche proves properties of the definitions the app runs, unchanged, in
`proofs/IdeilProofs/`, one file per IDEiL module. No product code changed.

## Targets and what became of them

| Target | Where | Outcome |
|---|---|---|
| Undo: undo after redo, redo after an edit, undo on an empty history, trimming keeps a prefix, a group keeps its first snapshot, the history within its limit through edits, undos and redos | `Core/Undo.lean` | proved (`undo_redo`, `redo_record`, `undo_eq_none_iff`, `keepWithin_prefix`, `recordGrouped_past`, `bounded_*`) |
| Buffer invariant (a line, the stored cursor in range) for every edit and every movement | `Core/Buffer.lean` | proved (`valid_*`, `valid_move`); `insertText` from a valid buffer (see below) |
| Buffer line counts after insertions | `Core/Buffer.lean` | proved (`lineCount_insertInline`, `lineCount_insertNewline`, `lineCount_insertText`) |
| Round trips: a character then Backspace, Enter then Backspace, an insertion then the deletion of its range | `Core/Buffer.lean` | proved for text without a line break (`insertChar_backspace`, `insertNewline_backspace`, `insertInline_deleteRange`) |
| `insertText` with line breaks then `deleteRange` restores the lines; `ofString` / `toString` round trip | `Core/Buffer.lean` | not proved: needs `String.splitOn` and `splitLines` byte-scan facts core Lean lacks (no Batteries added) |
| `Rect` / `PxRect`: `contains` ↔ inside; empty contains nothing | `UI/Layout/Rect.lean` | proved |
| The split helpers: the two groups and the border tile the editor's columns, gutter and text tile each group, the text areas are disjoint | `UI/Layout/Cells.lean` (`place`) | proved |
| Packed mouse words (`decode ∘ header`), the pair of one scroll event, the "pointer left" word | `Gui/Mouse.lean` | proved, by hand over `UInt32` bits (no `bv_decide`) |
| Packed key and character words | `Gui/Keys.lean` | proved, by hand |
| Wheel: the remainder is less than one row; one event and any run of events lose no distance; a notch is 50 points | `UI/Wheel.lean` | proved |
| SplitView: after a layout every view is within its limits | `UI/Layout/SplitView.lean` | proved (`layout_inLimits`) |
| SplitView: the sizes sum to the container whenever the limits allow | same | proved (`layout_contentSize`) |
| SplitView: show / hide and `resizeView` keep the limits | same | proved (`setViewVisible_inLimits`, `resizeView_inLimits`) |
| SplitView: a proportional layout depends only on the saved proportions and the size | same | proved for every view with a saved proportion and one of them not 0 (`layout_layout_proportional`) |
| SplitView: a resize changes only the High view while it stays within its limits; path independence without clamping; a sash drag keeps the content | same | not proved: they need the order `priorityOrder` visits views in and the delta bookkeeping of `resizeCore` traced step by step; the property tests (`LeanTests/SplitView.lean`, part 4) check them |
| `ChromeOp.translate` has an identity | `Term/Screen.lean` | proved for every op that is not a `shift` and is not wholly outside (`translate_zero`) |
| `ChromeOp.translate` composes | same | dropped as an equation: it does not hold as one (below) |
| The editor's scroll position in normal form | `UI/State/Layout.lean` | proved (`scrollByPt_normal`) |
| `solveL` meets its target; its `ok` colour is the asked hue and chroma at its lightness; `unreachable` names the extreme | `Core/Color.lean` | proved (statements about the Boolean `meets`, not about `Float` arithmetic) |
| `Rgb.hex` is `#` and six upper-case hex digits | `Core/Color.lean` | proved |
| The gamut mapping stays inside sRGB | `Core/Color.lean` | not proved: a statement about `Float` comparisons (TH1's note); the result is clamped by `clampUnit`, whose `NaN` branch is also `Float` |
| The recipe's Fix moves lightness only, meets the target, changes only that slot's override, never moves a pin | `UI/ThemeRecipe.lean` | proved (`fixPairIn_fixed`, `fixPair_pinned`) |
| Seeds: set then get; other seeds unchanged | `UI/ThemeRecipe.lean` | proved |
| `ThemeMode.other` is an involution; `Rule.inMode` leaves no `dual` and is idempotent | `UI/ThemeRules.lean` | proved |
| No slot on a virtual tab; a foreground drawn on other surfaces names a surface | `UI/ThemeSlot.lean` | proved (by cases over every slot) |
| `guiOnly sl → ¬ drawnIn .terminal` | — | dropped: it is the definition of `guiOnly`, so a theorem would say nothing |
| `ThemeFile.cleanName` idempotence; the `#@` recipe round trip | — | not proved: core Lean has no lemmas about `trimAscii` (only that it gives a piece of the string, TR12) and the recipe parser splits on `String.splitOn` |
| `putSorted` sorted, `link?` acyclic, `drawnOn` a sublist (TH3's list) | — | not attempted in this tranche; candidates for the next |

Totals: 62 new theorems (118 in 30 modules), the three standard axioms only.

## Choices

### The packer is C: a model of it

The mouse and key words are packed in `c/ideil_gui_input.c`, `c/ideil_gui_mbtn.c`,
`c/ideil_gui_keys.c` and `c/ideil_gui.c`. The theorems state the C expression as a Lean function
(`Mouse.header`, `modBits`; `Keys.keyWord`, `charWord`, `modWord`) over the same bits, each field in
its range, and prove that `decode` / `decodeEvents` (the product's) gives every field back. That
the C code computes what the model states is read off the source, not proved; the docstrings say
so.

| Option | For | Against |
|---|---|---|
| `bv_decide` over the model | short | refused by decision 57 (its proofs trust compiled code) |
| `decide` over every packed word | no hand proof | the key word has 2¹⁶ codes × 16 modifier sets, the mouse word a 16-bit size: the kernel does not finish |
| **by hand: the word as a number (disjoint bit fields: `or` is `+`), then `&&& 2^n - 1` as `% 2^n`, `>>>` as `/`, one-bit masks through `Nat.testBit`, and `omega`** | strict axioms, a few private lemmas | longer proofs |

Taken: by hand. The small bit lemmas are private in each file (`Gui/Mouse.lean` and
`Gui/Keys.lean` repeat three of them) because the chapter lists every public theorem and these are
not properties of IDEiL.

### Private product helpers

`Buffer.splitAt` and `setLineKeepGoal` are private in `Ideil.Core.Buffer`, and Lean 4 core has no
`open private`. The proofs restate each edit that uses them as an equation proved by `rfl`
(`insertInline_eq`, `insertNewline_eq`, `moveUp_eq`), which unfolds the private definition by
computation. No product definition was made public.

### Mirrored path for `IdeilGui`

`IdeilGui.Mouse` and `IdeilGui.Keys` are proved about in `proofs/IdeilProofs/Gui/Mouse.lean` and
`Gui/Keys.lean` (namespace `IdeilProofs.Gui.*`), as `Ideil.X` maps to `IdeilProofs.X`.
`docs/STYLE.md` "Proofs" says so.

### Statements adjusted while proving

- `valid_insertText` asks the buffer to be valid, not only to have a line: the definition returns
  the buffer unchanged when `String.splitOn` gives no piece, which never happens but is not proved
  in core.
- `valid_insertNewline` and `lineCount_insertInline` lost their hypothesis: they hold for every
  buffer.
- `layout_layout_proportional` gained "one saved proportion is not 0": with every proportion 0 the
  proportional rule leaves the sizes as they are, and the result then depends on the path.

### `ChromeOp.translate` does not compose as an equation

A whole-point op moved by whole points keeps its constructor when its fields can hold the result,
and is wrapped in a `shift` otherwise. So `rect` at x = 5 moved by −3 and then −3 is
`shift (-300) 0 (rect at 2)`, and moved by −6 at once is `shift (-600) 0 (rect at 5)`: the same
drawing, two different ops. The identity is proved; composition would need an equivalence "draws
the same" (`unshift` and the backend's `shiftPx`), which is left for later.

### Non-vacuity

Beside each main statement a proved `example` or a `#guard` shows its hypotheses can be met and
that it does not hold because a definition is constant: the split view's examples check the
hypotheses themselves (every view within its limits, the size between the minimums and maximums,
the saved proportions), the Fix one that Fix does move a foreground, the scroll one a state with
pixel chrome and a text tab, the mouse ones a press and a two-axis scroll.

## Defaults taken, pending the owner's review

None product-visible: the tranche changes no product code.
