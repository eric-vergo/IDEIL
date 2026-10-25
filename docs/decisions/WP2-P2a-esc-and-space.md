# WP2-P2a: Esc outcome and the space rule

Context: `docs/plan2/editor.md` section 2 pins `Outcome = keep | replace | cancel thenHandle` and
says Esc "just drops the pending state, consuming the key".

Decisions:

1. **Esc → `cancel .unknown`.** No fourth constructor. `.unknown` is the existing no-op key
   (`normalKey` falls through to `(s, #[])`), so "cancel then handle `.unknown`" drops the pending
   state and consumes Esc without touching the rest of the Esc chain (find, selection, panel,
   message). P2b must keep `.unknown` a no-op in `normalKey`.
2. **Space always finalises (rule 4 before rule 1).** The table has one key containing a space,
   `"+ "` → `⊹` (and `"+"` itself is not a key). With rule 4 taking precedence, `\+` stays pending
   (it is a prefix of `"+ "`), then the space cancels, leaving `\+ ` as typed: `⊹` is unreachable by
   typing a space (`\+` then Tab also cancels). This matches the design's "`\to ` gives `→ `" reading and the VS Code
   extension's default behaviour of finalising on whitespace.
3. **Extra pure helpers** in `Ideil/Edit/Abbrev.lean` for P2b: `lowerBound`, `Pending.begin`,
   `textOf` (buffer slice after the `\`), `Pending.valid` (the `\` is still there and the cursor is
   at the end of the pending range), `applyReplace` (the buffer edit for `.replace`, to be passed to
   `State.edit` so the replacement is its own undo snapshot).
4. **Escaping in the generated file** uses a fixed rule (only C0/C1 control characters become
   `\uXXXX`; the table currently has none), not `unicodedata`, so `--check` does not depend on the
   Python version's Unicode database.
