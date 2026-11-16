# WP7-FX8: links in the workspace scan, shown names, delete dialogs, bootstrap, the raylib pin

The owner's decisions 84, 87, 90, 92 and 93 (2026-11-13). Five items that share no code; each has
its own commit and its tests (`LeanTests/SymlinkScanDeleteDialogs.lean`, run alone by `IDEIL_FX8_ONLY=1 ideil-gui-test`).

## 1. The workspace scan and symbolic links (decision 84: "Inside the workspace only")

**Rule.** `Tree.walkCapped` (Go to File, Find and Replace in Files, `filesMentioning`, `findDecl`,
the sorry scan) follows a link when its target, every link along it resolved (`realpath(3)` at the
time of the walk, `ConfigDir.realPath?`), is the workspace's real path or lies below it
(`Tree.insideReal`). A link out, a dangling link and a link cycle (`realpath` fails with `ELOOP`)
are skipped. The permanent delete keeps FX5's rule: it never follows a link.

**Order and loop detection.** The walk goes through the real directories first, depth-first in
listing order, with no `realpath` call (a real directory's real path is its parent's plus its
name); the links to directories it meets are queued and followed after, in the order found, and a
folder reached through one may queue more. A set of the real paths walked makes each real
directory walked once: a link to an ancestor (the workspace itself included), a cycle and two
links to one folder all end, and a folder walked for real is not listed again under a link's path.

Alternatives considered:

- *Follow links in listing order* (ripgrep's order). A folder reachable both directly and through a
  link would then be listed under whichever came first in the listing, often the link
  (`alias/…` before `sub/…`). Rejected: the real path is the better name, and the two-pass order
  costs nothing.
- *Loop detection by ancestors only* (ripgrep's `--follow`: a link to one of the folders above is
  skipped). Two links to one folder would list it twice and Replace in Files would rewrite the same
  file twice through two names (the second time skipped only because its line changed). Rejected
  for one visit per real folder.
- *(device, inode) pairs instead of real paths.* Equivalent for loop detection, but `Rt.IO.Stat`
  has no inode field, and the real path is needed anyway for the inside check.

**Files.** A link to a file inside is listed under its own path, as FX5 did (and VS Code does);
"one visit per real location" is applied to folders. A file that is also listed under its real
path is therefore found twice by Find in Files, as in VS Code; Replace in Files rewrites it once
(the second hit's line has changed and is skipped).

**Replace in Files.** `Search.replaceOnDisk` now takes the workspace root (`Cmd.replaceInFiles`
carries `search.root`) and checks each file's real path against the root's real path before it
loads the file and again immediately before it writes. A link swapped in between the search and
the write is refused. *Residual race:* between that last check and `open(2)` another process could
still swap the link; closing it needs the descriptor-based write (`open` the file, then
`fcntl(F_GETPATH)` on the descriptor before writing), a C wrapper this package does not add.

## 2. Invisible characters in shown names (decision 87)

**(a) Web tab paths.** `WebLocation.unsafeChar` adds the soft hyphen U+00AD and every character of
`Invisible.isFlagged` (TR14's set: the bidirectional controls, U+200B–U+200D, U+2060–U+2064,
U+FEFF), so the shown site path stays raw when its decoded text holds one. The fuzz oracle
(`LeanTests/Fuzz/Net.lean`, `unsafeShown`) keeps its own list, extended the same way, and its
generator has escapes of these characters; four shrunk failures of the old code are stored as
regression cases.

**(b) The pixel chrome.** One shared function, `Ideil.Term.Screen.safeText` (`safeChar` over a
string: the markers `⇄` and `▯` of the editor and the terminal UI, controls as a space or U+FFFD),
applied where the GUI draws a text that is not a cell rather than in each painter:

| Call site | What it covers |
|---|---|
| `IdeilGui/Render.lean` `drawOp`, `.text` | every `ChromeOp.text` of every painter: tab titles, the Explorer, Problems, the breadcrumbs, the title bar, the status bar, lists, dialogs, the web toolbar |
| `IdeilGui/Loop.lean`, the window title (`guiTitle`) | the native window title (Mission Control, the Window menu) |
| `IdeilGui/WebSync.lean`, `webViewDetach` (two places) | a detached web window's title |
| `Ideil/UI/UiText.lean` `UiMetrics.advance`, `UiMetrics.width` | the layout measures each character as drawn, so ellipsis and widths stay right |

`UiMetrics.extraChars` gains `⇄` and U+FFFD so the measured table has their real advances (`▯` was
there). A text without such characters is drawn byte for byte as before.

Alternative: apply the function at each painter's call site (about 130 `.text` ops). Rejected:
every new painter would have to remember it, it collides with the painters other packages own, and
measurement and drawing could disagree; the draw op is the one place every chrome text passes.

## 3. Delete dialogs (decision 90: "VS Code wording and Retry, Cancel selected")

Observed in the pinned VS Code copy (1.145.3, `tests/parity/vscode/`, its `nls.messages.json` and
the Explorer's delete function in `workbench.desktop.main.js`):

- permanent delete of a file: "Are you sure you want to permanently delete '{0}'?", detail "You
  can restore this file using the Undo command.", button "Delete";
- of a folder: "Are you sure you want to permanently delete '{0}' and its contents?", detail "This
  action is irreversible!", button "Delete";
- a failed permanent delete: the error as the message, no detail, button "Retry"; Retry deletes
  again (skipping the confirmation, ignoring a path that is gone);
- a failed move to the Trash: "Failed to delete using the Trash. Do you want to permanently delete
  instead?" (FX5 has it).

IDEiL: the permanent delete asks VS Code's question; the detail is "This action is irreversible!"
for a file too, because IDEiL has no Undo of a delete. A failed permanent delete opens
`treeDeleteFailedDialog`: "Could not delete 'x': <error>" with `[Retry] [Cancel]`. Every delete
dialog starts on Cancel (VS Code selects the delete button), so Enter and Esc delete nothing.

## 4. `scripts/bootstrap.sh` (decision 93)

It reads the toolchain from `lean-toolchain` (no second copy of the version), installs it with
`elan toolchain install`, leaves elan's default alone and prints `elan default <toolchain>` for
those who want it; `--toolchain-only` stops after that step. Rule G of
`scripts/toolchain-suites-check.py` (the `toolchain-suites` gate stage) fails on `elan default` run
by any script, the exempt bootstrap included, and on macOS runs `bootstrap.sh --toolchain-only`
under a scratch `ELAN_HOME` whose `elan` only records its arguments. Alternative: a case in
`scripts/elan-default-check.sh`, which runs the suites under a scratch default and is part of the
full acceptance only; the static stage runs on every quick gate.

## 5. The raylib pin's message (decision 92)

Checked on a fake prefix (one byte of `libraylib.a` changed): the refusal already named each file
that differs with the sha256 found and the one pinned (and both versions), and the pin's place,
but not how to move the pin. The message now ends with the step: in `raylibPin` set the version to
the one found and each file's sha256 to what the printed `shasum -a 256 <the five files>` command
prints, then `lake build raylib_pin`. Only `raylibCheck` changed.

## Defaults taken, pending the owner's review

1. Real folders first, links after; one visit per real folder; a link to a file inside listed under
   its own path even when the file is listed under its real path too (VS Code lists both).
2. A link into a folder the scan skips by name (`.lake`, `.git`, `node_modules`) is followed when
   it is inside the workspace: the link's own path is not skipped (ripgrep matches ignore rules on
   the path as reached, too).
3. The permanent delete's detail is "This action is irreversible!" for a file as for a folder
   (VS Code offers Undo for a file; IDEiL has none).
4. Retry runs the permanent delete again as it was; a path that is gone by then fails again with
   its error (VS Code ignores a missing path on retry).
5. The "and its contents" form is chosen by the Explorer row's folder flag, so a link to a folder
   gets it (VS Code's Trash form leaves it out for a link; its permanent form does not).
6. The pixel chrome draws the marker glyph alone, without TR14's warning-coloured box around it
   (the box belongs to the cells).
7. The native window title shows the markers too.
