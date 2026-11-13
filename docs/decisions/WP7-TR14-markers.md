# WP7-TR14: how bidirectional and invisible characters are shown (SECURITY S-10)

## Context

Bidirectional controls reorder the text after them and invisible format characters take no room,
so text can read differently from what Lean reads ("Trojan Source"). IDEiL showed them as they
are: in the terminal UI they were even sent to the terminal, which gives them no width, so the rest
of the row shifted. VS Code shows bidirectional controls as `[U+202E]`-style placeholders
(`editor.renderControlCharacters`, on by default) and boxes invisible characters
(`editor.unicodeHighlight.invisibleCharacters`, on by default).

## Choices

1. **The set.** Unicode's `Bidi_Control` property (U+061C, U+200E, U+200F, U+202A–U+202E,
   U+2066–U+2069) and the invisible format characters U+200B–U+200D, U+2060–U+2064, U+FEFF
   (`Ideil.Core.Invisible.kind?`). This is the plan's set plus U+061C (the one remaining
   bidirectional control) and U+2060–U+2064 (word joiner and the invisible mathematical operators,
   which VS Code also highlights). Alternatives: the plan's list exactly (leaves two classes of the
   same trick open); VS Code's full invisible table (hundreds of entries, including spaces of other
   widths that IDEiL already draws as blanks of their own width).
2. **One cell with a marker glyph**, `⇄` for a bidirectional control and `▯` for an invisible
   character, in the warning colour; with pixel chrome the cell is also boxed in that colour (VS
   Code's `editorUnicodeHighlight.border` default is the warning colour). Alternative: VS Code's
   eight-cell `[U+202E]`. Rejected: every caret, scroll, hit-test and display-map computation in the
   editor measures through `Ideil.Term.charWidth`, and an eight-cell glyph for one codepoint would
   need a second width function threaded through all of them (including `State/Layout.lean`, which
   other packages own this round). One cell keeps every such computation unchanged: `charWidth` now
   gives each flagged character one cell (four of them were zero), and the caret steps over a
   marker as over any character.
3. **Where the substitution happens.** The editor painter (`drawEditorLine`, the diff halves) draws
   the marker with its style; `Screen.safeChar`, which every `putStr` and every terminal frame goes
   through, maps the characters to their marker too, so no other surface (file names, hovers, the
   infoview) sends one to the terminal. The GUI's other pixel-drawn texts are not changed here.
4. **The terminal panel** (`Vt.printChar`) drops them, as the terminal emulators that give them no
   width do (xterm.js, VS Code's terminal), instead of starting to draw cells for the four that were
   zero-width before.
5. **One Problems warning per open text tab** holding any, at the first of them, with the count
   and the first one's name (`State.problems`, `State.invisibleMessage`). The status bar's warning
   count includes it, as it counts every Problems row. The scan is cached in the tab
   (`EditorDoc.invisible`) and brought up to date by `prepareFrame` for every text tab, rereading
   only the lines between the common prefix and suffix of the old and new line arrays (unchanged
   lines compare by pointer); a document without any keeps no per-line counts, and a byte check
   with no allocation passes over a line before any character is decoded. `problems` reads the
   cache, as the views read the other frame caches. Alternatives: scanning in `problems` (every
   frame, since the status bar's counts call it; rejected) or only the visible rows (VS Code's
   decorations; no Problems row then). Measured (the unit suite's `highlight: 50k lines` row,
   the parent build against the branch, same minutes, load average 42–47): first frame of a
   50,000-line file 127–134 ms wall on both, the frame after a keystroke 0–1 ms on both.

## Defaults taken, pending the owner's review

- The two marker glyphs `⇄` and `▯` (VS Code uses `[U+XXXX]` text and a box).
- The extended set (U+061C, U+2060–U+2064 in addition to the plan's list).
- A U+FEFF at the very start of a file (a byte-order mark) is flagged like any other: IDEiL keeps it
  in the buffer and writes it back, and Lean reads it, so it is not hidden; VS Code strips it as an
  encoding mark.
- The Problems row is a warning (not information), so it counts in the status bar's `⚠`.
- The terminal panel drops the characters rather than showing markers.

## Evidence

`LeanTests/InvisibleChars.lean` (`behaviour` fails on the parent `e5c2be6d`),
`tests/scenarios/112_bidi_markers.txt` (the real `ideil` in a pty), `tests/gui/t1b.sh bidi` (a
hidden `IDEiL` instance).
