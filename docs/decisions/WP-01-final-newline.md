# WP-01: final newline handling

`Document.load` strips one trailing `\n` and remembers it (`finalNewline`), so a file
of N newline-terminated lines shows N lines (big5k.lean: line 5001 is `def last`, not
an empty line 5002). `save` adds it back, so load/save round-trips byte-exactly.
New (non-existent) files default to `finalNewline := true` (POSIX text file), so
typing `a<Enter>b` and saving writes `a\nb\n`. CRLF is not converted: `\r` stays in
the line and renders as a space.
