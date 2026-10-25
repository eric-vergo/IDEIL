# WP-01: undo granularity and cost

- One undo step per edit key (each typed character is its own step). Runs of typing are
  not coalesced. A paste is one step. History limit: 1000 snapshots.
- Lean `Array` is not persistent. A snapshot shares the array, so the next edit copies
  the pointer array (O(lines), ~40 KB for a 5k-line file). Line strings are shared, not
  copied. Good enough for now. A rope or persistent vector can replace `Array String`
  later without changing the Undo API.
- Edits that leave the text unchanged (Delete at EOF, Backspace at 0:0) record nothing.
- The dirty flag is set by every edit/undo/redo and cleared only by save. Undoing back
  to the saved text still shows `*`.
