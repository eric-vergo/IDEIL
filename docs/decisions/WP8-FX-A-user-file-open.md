# WP8-FX-A: opening a file the user names

## The problem

An image tab on a FIFO hung the window: the header probe made a blocking `open(2)` on the main loop
(`docs/review/round8/REVIEW-RV-A.md`, F1). The same was true of every text open (`Document.load`), the
session's tabs and the command line, and an unbounded read of a huge file or a device.

## Alternatives

1. **Patch each call site** (the image probe, `Document.load`, the session loop) with its own checks.
   Rejected: the audit found about 45 unbounded whole-file reads; a new one would come back.
2. **Make the shared readers bounded** (chosen). `Rt.IO.readUser` opens without blocking, decides on the
   opened descriptor (a regular file only) and caps the size; `readBytes` and `readFile`, which almost
   every caller used, are built on it. A static check (`scripts/open-check.py`) names every other open
   of a file for reading.
3. **Move every open into a task.** Kept for the image tab (its manifest lookup and hash are real work)
   and not for text tabs: a text open is synchronous throughout the reducer and its tests, and with (2)
   it can no longer block; a large regular file is a stall bounded by the cap, as before.

## Choices inside (2)

- Links are followed for files the user opens, as VS Code does (a project's sources may be links);
  the descriptor check makes a link to a device or a FIFO as safe as the thing itself. `readControl`
  (control files read before trust) still refuses links.
- A link that leads nowhere (a loop, a missing target) is refused with its reason rather than opened
  as a new file.
- Caps: 256 MiB for a file opened whole (`userFileMax`), 64 MiB for an image (the texture load's own
  cap, `c/ideil_gui_image.c`), 2 GiB for the app's programs in Verify This Build.
- The image tab opens at once in a "checking…" state and closes with the reason when the file is not a
  picture; the probe is stopped (a flag its task reads) when the tab closes, and an answer for another
  probe number is dropped.
