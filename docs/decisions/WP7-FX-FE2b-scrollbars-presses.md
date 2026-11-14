# WP7-FX-FE2b: scroll bars in points, presses on what is drawn

Spec: the task brief (fixes from the QA pass QA-FE2, part "scroll bars and presses"; no block in
`docs/PLAN-7.md`). Status: `docs/status/WP7-FX-FE2b.md`. Bug rows: `docs/qa/BUGS.md`, block FX-FE2b.
Models: `docs/decisions/WP7-FE13b-vscode-scrolling.md`, `WP7-FX16b-visible-defects.md`,
`WP7-FX-FE2-view-ownership.md`. Reference: VS Code's `AbstractScrollbar` and `ScrollbarState` (the
slider's place is the scroll position's share of the deepest; a drag keeps the grabbed point under
the pointer; a press in the track off the slider centres it there and holds it).

## Choices between real alternatives

1. **The drag sets the position from the drawn thumb, not from a delta.** VS Code adds the pointer's
   travel, scaled by the scroll size over the track's room, to the position at the grab. IDEiL
   computes the position whose thumb is drawn where the pointer puts it (`PxScroll.posAt`: the least
   position `thumbY` draws at that point), which is the same map but cannot drift from what is drawn:
   the thumb's top is within 1 point of the pointer at every step, whatever the pane rounds a position
   to (whole rows inside a display formula, the terminal's rows). The grab offset is kept in points
   (`State.sbGrabPt?`, `State.overlayDrag?`). Cell events (the terminal UI, scripted cell presses) keep
   the row rules (`Scrollbar.topFor`, `Scrollbar.jump`).
2. **One rule for the panes and for the sliders drawn over a popup, a page or a section.** The panes'
   sliders (editor, other group, Explorer, infoview, panel lists, build output, the Markdown preview)
   go through the reducer (`State.scrollbarMousePt`); the sliders the point pass draws (the OUTLINE
   section, the key reference, the hover, the completion list) through the GUI shell's point pass
   (`PxScroll.overlayEvents`), because they have no cell track. Both use `posAt`; a second helper per
   surface was the alternative and was not taken.
3. **A batch's pointer button events go before its earlier wheel events** (`App.pointerFirst`). The
   other way was to resolve a press against a copy of the state that was drawn (as FX-FE2 does for the
   eases). Reordering is one place for every surface (editor, lists, tree, pickers, the terminal UI)
   and needs no second state; a key or any other event keeps its place, so text typed before a press
   still goes where it was typed. The wheel still applies, right after.
4. **A press keeps a list's wheel view while the pressed row is drawn; a key keeps it only while the
   new row is drawn whole** (`State.panelSelect`, `State.holdListView`). VS Code's lists do not scroll
   on a press (FE13b, observation 2c) and reveal on a key. Dropping the wheel's view only when the
   selection is out of view was the brief's rule; the whole-row test for keys matches the editor's
   reveal since FE13b.

## Defaults taken, pending the owner's review

- The OUTLINE section's slider is draggable and its track pressable (one more caller of the same
  rule), as VS Code's Outline view's is.
- The quick pick and the pickers, the Library page and the theme designer's list draw no scroll bar
  today (VS Code draws one on its quick pick and lists). No slider was added: the brief covers the
  scroll bars the app draws. The designer's list and the Library page do keep their view on a press.
- The Explorer's slider spans its whole range (the track is the view, its header rows included), so a
  drag from the top reaches the last row and never moves back when the root header scrolls out.
