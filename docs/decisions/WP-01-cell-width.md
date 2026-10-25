# WP-01: one terminal cell per codepoint

**Superseded by `WP2-D-wide-chars.md`** (round 2): cells now follow `charWidth`.

Columns are codepoints and each codepoint occupies one screen cell. East Asian wide
characters and emoji (2 cells) and combining marks (0 cells) will misalign the rest of
their line. Control characters, including Tab, render as one space (the Tab key inserts
two spaces, so this only affects files that already contain tabs). Fix later with a Lean
`wcwidth` table (research doc section 10, row 10: stay in Lean).
