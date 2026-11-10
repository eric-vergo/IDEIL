# WP5-F3: Explorer delete goes to the Trash; QA8-319's split / last-tab rows (QA8-319)

## Delete

VS Code's Explorer delete moves the item to the Trash (`files.enableTrash`, on by default) after
"Are you sure you want to delete '<name>'?" / "You can restore this file from the Trash." with
[Move to Trash] [Cancel]. IDEIL now does the same (`Project.Tree.moveToTrash`):

| `IDEIL_TRASH` | where the item goes | dialog |
|---|---|---|
| unset | macOS's `/usr/bin/trash` (Finder's Trash, "Put Back" works) when it exists | VS Code's wording, [Move to Trash] |
| a directory | moved into it (tests) | VS Code's wording |
| `off` | deleted for good, as before | "Delete <name>? This cannot be undone." [Delete] |

Without `/usr/bin/trash` (Linux, macOS before 15) the old permanent delete and its honest wording
stay. The test harnesses (`tests/pty/harness_py.py`, `scripts/gui-drive.sh`, `tests/gui/golden.sh`)
set `IDEIL_TRASH=off`: the user's Trash is under HOME (home-leak check) and the scripted dialog
geometry is unchanged. `NSWorkspace recycleURLs:` was not used: the terminal `ideil` links no
Objective-C, and `/usr/bin/trash` is the same service.

## Split and the last tab (recorded, not changed)

- The second group's split button no longer joins the groups: it is Split Editor, which says
  "The editor is already split (two groups at most)" — IDEIL's maximum is two groups.
- Split Editor still opens a blank `untitled-N.lean` in the new group, and closing the last tab
  still leaves the blank untitled tab: IDEIL never shows one file in two groups
  (`docs/decisions/WP4-C4-split.md`), and the blank tab is how a group exists without a file; VS
  Code's "the same editor in both groups" and "an empty group" need both rules changed (and the t1b
  flows and the C4 checks that pin them). Left for a later round.
- Whole-word / regex find and more than two groups: recorded limits (QA8-319), unchanged.
