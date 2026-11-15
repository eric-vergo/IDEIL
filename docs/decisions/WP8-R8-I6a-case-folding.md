# WP8-R8-I6a: case-insensitive search uses Unicode simple case folding

Case-insensitive search (the find bar, Find in Files and Replace in Files, the regular-expression
engine's literals and classes, the pickers' fuzzy scorer) used a hand-written fold for ASCII,
Latin-1 and basic Greek. It now uses Unicode's simple case folding in every script.

## The source

`scripts/gen-casefold.py` writes `Ideil/Core/CaseFold.lean` from the Unicode data of the Python
interpreter that runs it (`unicodedata`, UCD 15.0.0 on the development machine; the version is in
the generated file's docstring). Nothing is downloaded. The Lean toolchain ships no Unicode case
file and Lean's `Char.toLower` is ASCII only, so the table is generated, as the abbreviation
table is. The fold of a code point is the one-character `casefold()`, else the one-character
`lower()` for a character whose full fold is longer (status S: `ẞ` to `ß`, `ᾈ` to `ᾀ`). The
generator checks the known special cases (the Kelvin sign and `ſ` to `k` and `s`, final sigma,
`ϐ`, the Cherokee small letters to the capitals, `ẞ`) on every run, and `--check` compares the
committed file. To regenerate: `python3 -I scripts/gen-casefold.py > Ideil/Core/CaseFold.lean`.

## Simple, not full, folding

Folding maps one character to one character, so match positions in a line, the replacement
spans and the column arithmetic of the editor stay as they are. VS Code does the same: its
in-editor find uses JavaScript regular expressions with the `iu` flags and Find in Files uses
ripgrep, both simple and locale independent.

Consequences: `ß` and `ẞ` match each other, and `ss` matches neither. The Turkish letters are not
folded as Turkish: `I` folds to `i`; `İ` (U+0130) and `ı` (U+0131) have no fold and match only
themselves, so a query `i` finds `I` and `i` but not `İ` or `ı`. Smart case counts a character as
a capital when the fold changes it and it is not a lowercase letter (Unicode's `Lowercase`
property, emitted by the generator beside the fold table): the 108 lowercase letters the fold
changes (final sigma `ς`, long s `ſ`, micro `µ`, the Greek symbol variants `ϐ ϑ ϕ ϖ ϰ ϱ ϵ`, `ẛ`,
`ι`, the combining ypogegrammeni, the Cyrillic small variants U+1C80–U+1C88 and the small Cherokee
letters, whose fold is the capital) make no query case-sensitive, as in ripgrep's smart case. So
`σίσυφος` finds `ΣΊΣΥΦΟΣ`, `Σίσυφος` and itself, and `ſ` finds `s` and `S`.

## Missing

Full foldings (`ß` to `ss`, `ŉ`, the ligatures `ﬁ`), the Turkic foldings, and normalisation
(a composed letter does not match its decomposed form).
