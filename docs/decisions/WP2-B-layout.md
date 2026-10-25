# WP2-B: layout, focus, colour, theme, overlays: deviations from docs/plan2/core.md

## 1. `layout` lives in `State.lean`, the types in `Layout.lean`

`Ideil/UI/Layout.lean` holds `Rect`, `Focus`, `LayoutPrefs`, `Layout`, `Region`, `Layout.hit`
and the pure geometry `Layout.compute (prefs) (cols rows docCount) (build : BuildPanel)`.
`State` needs `LayoutPrefs`/`Focus` as fields, so `Layout.lean` cannot import `State`;
`Ideil.UI.layout (s : State) : Layout` is a one-line wrapper in `State.lean` (same name as
the contract). `State.docCount` returns 1; WP-C makes it `docs.size`, which shows the tab bar.

## 2. `Severity` moved to `Theme.lean`

`Theme.diag : Severity → Style` needs `Severity`, and `State` holds a `Theme`. `Severity`
keeps its name `Ideil.UI.Severity`. `View.severityStyle`/`View.messageFg` stay as aliases of
`Theme.diagDefault`/`Theme.messageFgDefault`. `wrapLine` moved from `View` to `State` (the
reducer clamps `infoScroll` against the wrapped goals rows); the name is unchanged.

## 3. Collapse order

Infoview first against the whole width (`cols ≥ infoWidth + 17`, today's 57-column rule),
then the sidebar (`cols ≥ 100` and room for 26 editor columns next to the infoview), then the
panel by rows (`rows ≥ 12`, today's rule). Shrinking therefore drops the panel first (rows),
then the sidebar (below 100 columns), then the infoview (below 57). The unit check walks
140x40 → 140x11 → 99x11 → 56x11. At exactly 40x12 the panel is still shown (12 rows is
today's limit and the pty build tests depend on it); sidebar and infoview are hidden there.
`prefs.panelRows` (set by dragging the panel header) is clamped to `[2, rows - 5]`.

## 4. Keys in a focused pane

Up/Down/PgUp/PgDn/Home/End (and Ctrl-Home/End) scroll; Esc returns to the editor (it does
not hide the build panel there; Esc in the editor still does); Enter in the panel jumps to
the selected entry (or the next error) and returns to the editor. Text-editing keys (chars,
Enter elsewhere, Tab, Backspace, Delete, paste, Left/Right) do nothing in a pane, so a
stray key cannot edit the buffer you are not looking at. Every other key (Ctrl-*, F-keys)
keeps its editor meaning, so Ctrl-S/Ctrl-Q/Ctrl-E/Ctrl-G work from anywhere. A pane that
becomes hidden (Ctrl-G, resize) hands the focus back to the editor. The sidebar placeholder
has nothing to scroll (`sidebar.scroll` stays 0 until P6).

`End` in the build panel goes back to following the tail (`scroll := none`, selection
cleared); scrolling down to the last line with no selection does the same.

## 5. Mouse

A wheel over the text scrolls `scrollLine` without moving the cursor; the terminal cursor is
hidden while it is out of view, and the next key brings it back (`ensureVisible`). Mouse
events still leave the message line alone (WP2-A rule). Only left presses focus/place/drag.

## 6. Colour capabilities

`Caps.ofEnv`: `IDEIL_COLORS` (16, 256, 24/truecolor) wins over `COLORTERM`, so the pty
harness's `IDEIL_COLORS=16` holds even in a terminal that exports `COLORTERM=truecolor`.
Without either, `TERM` containing `256color` gives 256 colours (Terminal.app), else 16.
`std`/`bright` are never changed, so today's output bytes are identical under every caps.

## 7. Theme fields beyond §5

`header`, `dim`, `confirm`, `promptBorder`, `panelHeader`, `panelSel`, `panelError`,
`helpBorder`: the remaining hard-coded styles of `View`/`BuildPanel`, with today's values.

## 8. Prompt box

Height is `items + 3` (border, input row, items, border); the title sits in the top border.
`Prompt.accept` only closes the prompt; feature packages add cases. A popup closes on a
press outside it and on any key other than Up/Down (with a selection) and Esc, which then
acts as usual.
