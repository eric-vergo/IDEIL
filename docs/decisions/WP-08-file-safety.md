# WP-08: saving and loading safely (QA1-04, QA1-07, QA1-14, QA1-18)

## What
* **External change (QA1-07).** `Document` records the file's mtime at load and after each save.
  `Document.save` returns `.changedOnDisk` (and writes nothing) when the mtime differs. The
  message line says `File changed on disk since it was opened. Ctrl-S again overwrites it;
  Ctrl-Q, then reopen, reloads`. An immediate second Ctrl-S overwrites. Any other key disarms it
  (`State.overwriteArmed`). There is no in-editor reload yet. We chose ask-then-overwrite rather
  than writing a `.ideil-conflict` copy because it keeps one file of truth and is one key.
* **CRLF (QA1-04).** The first line ending decides: if it is `\r\n`, the file is loaded with every
  `\r\n` turned into `\n` (`Document.crlf`), and every `\n` is written back as `\r\n`. So End stops
  before the line ending and the file stays CRLF throughout. A mixed file whose first ending is
  CRLF is normalised to CRLF on save; one whose first ending is LF is kept byte for byte (stray CRs
  stay visible as blank cells, as before).
* **Unreadable files (QA1-14).** A file that is not UTF-8, a directory, or otherwise unreadable
  opens as an empty buffer with `Cannot open <name>: <reason>. Empty buffer; saving is disabled`.
  Ctrl-S on it fails with a message and never overwrites the original.
* **Empty files (QA1-18).** An existing empty file has no final newline, so saving it unchanged
  keeps 0 bytes. "1 line" is now singular.

## Consequences
* The mtime check costs one `stat` per save. A tool that rewrites the file with identical content
  still triggers the prompt (mtime changes). That is the safe direction.
* Typing into an existing empty file and saving writes no final newline (new files still get one).
* Tests: scenarios `QA1-04_crlf_edit_end_of_line`, `QA1-07_external_change_not_overwritten`,
  `QA1-14_open_invalid_utf8_or_dir`, `QA1-18_empty_file_roundtrip`.
