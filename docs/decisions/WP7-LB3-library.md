# WP7-LB3: the Library page (Get, Update, Remove; links-only items)

## Problem
PLAN-7 §3.6 LB3: a Library tab listing Lean books and games with title, authors, licence, source and
size; **Get** (shows the licence and asks for acceptance, fetches the pinned revision, records trust for
the folder through the trust prompt), **Update** (the tag matching IDEiL's toolchain), **Remove**; a
cache under `~/Library/Caches/ideil/library` with an `IDEIL_LIBRARY=<dir>|off` override (test default
off, home-guard coverage); links-only items open in the browser; the catalogue follows the licence table
and is data in the bundle; tests on a local `file://` git repository only. The owner's limits: nothing
touches the network in tests or builds, games are links only and no GPL code is fetched or run
(decision 31), Functional Programming in Lean is a link "waiting for its author's licence answer",
Mathematics in Lean is the first item with Get, the two books LB1 built are shown as "included".

## Where the page lives
| option | for | against |
|---|---|---|
| a generated HTML page in a web tab, links handled by the web policy | rich layout for free | GUI only (the terminal would get the browser), and it goes through the web-tab hot files and the link gate |
| a side bar view, as VS Code's Extensions | VS Code's place | a new view in the side bar's hot files; the details still need an editor page |
| **a tab of its own kind (`DocKind.library`), drawn in cells with a pixel page over it, like the Welcome tab** (chosen) | both front ends; one mouse rule (each pixel button stands for its cells); keys for free from the buffer-line idiom; named targets for the GUI scripts | a new `DocKind` constructor touches a few `kind ==` lists (layout, breadcrumbs, cursor, tab icon) |

## The catalogue's format and place
| option | for | against |
|---|---|---|
| a Lean table in the code | type-checked | an author's answer would change code, which the plan rules out |
| JSON | common | IDEiL's settings formats are `key = value`; a JSON reader in the UI core for this alone |
| **`mac/library/catalogue.txt`: `[id]` headers and `key = value` lines (`Ideil.Core.KeyValue`)**, read from the bundle's `Contents/Resources/library/`, an `IDEiL.app` beside the binary, or the source tree (chosen) | the format of IDEiL's other files; a strict parser that reports unknown keys and demotes a `get` row without a stated licence or `https://` source to a link | the bundle copy is LB2's (the bundle script's owner after PV3) |

A test build hook (`IDEIL_LIBRARY_CATALOGUE`, `Ideil.Rt.TestHooks.Hook.libraryCatalogue`) names another
catalogue so a test's book can be a `file://` repository; the product honours no such variable, and
the product's parser accepts only `https://` and `file:///` sources.

## How the fetch runs
| option | for | against |
|---|---|---|
| `git clone --depth 1 --branch <ref>` | one call | cannot take a commit; the clone writes straight into the target |
| download an archive over HTTPS | no git | a second downloader to harden; no Update of a working copy |
| **`git init --template=` in a partial folder, one `git fetch --depth 1 --end-of-options <source> <ref>`, `git checkout --detach FETCH_HEAD`, then a rename into place** (chosen) | one path for a tag, a branch, a commit or the default branch; nothing appears until the whole fetch succeeded; no template means no hook | three calls instead of one |

Every call has TR2's guarded arguments (`Git.guardedArgs`: no file system monitor, the repository's
own filters off) and, for the fetch, `protocol.allow=never` with only the source's protocol allowed
(`https`, or `file` for a test), `core.hooksPath=/dev/null`, no submodules, and
`core.symlinks=false`, so a fetched repository holds no link that a later size walk or removal
could follow. The processes are FE7's spawn at utility class; git's progress (`--progress`, lines
ending in `\r`) is parsed and shown on the row; Cancel ends the process and its descendants. In the
trust model the fetch is `Effect.tool`: a program IDEiL chooses, on the user's action, in IDEiL's own
folder, given none of a workspace's code; the workspace root's trust does not apply to it (the note
from TR6 about checking the blueprint effect against the workspace root's level concerns the
auto-blueprint, which runs a project's code; Get runs only git). The downloaded folder's own trust is
asked for after the fetch through TR7's prompt.

## Update and Remove
| option | for | against |
|---|---|---|
| Update with `git fetch` and `git checkout` in the existing folder | keeps the user's untracked work in place | runs git in a folder the user may have changed and built in; a checkout over local changes can fail half way |
| **Update into a fresh partial folder; the old copy (with the user's changes) to the Trash, then the rename** (chosen) | the same path as Get; recoverable; nothing half-updated | the user's changes are in the Trash, not merged (the dialog says so) |

Remove moves the folder to the Trash. Both drop the trust record of the folder: Remove because the
folder is gone, Update because the new revision is other code, so the prompt asks again. Where there
is no Trash (`IDEIL_TRASH=off`) the Library deletes with its own `removeTree`, which removes a symbolic
link instead of following it: the shared fallback (`Tree.moveToTrashWith` over `Rt.IO.removeAll`)
follows links to directories (QA10-LB301, open).

## Defaults taken, pending the owner's review
1. **Mathematics in Lean has no commit pin yet**: Get fetches the default branch of
   `leanprover-community/mathematics_in_lean` and records the commit it got; this package may not fetch
   anything real, so the pin (`commit =`) is set from LB4's one allowed fetch. The row records the
   toolchain as the research read it (`v4.34.0`, Mathlib `5ed29652`).
2. **Update's tag is `v{lean}`** (`v4.35.0`); whether the book publishes such tags is unverified (the
   research's open point). Without the tag the fetch fails and nothing changes.
3. **The licence dialog's selection starts on Cancel** (Enter alone accepts nothing), as the trust
   prompt's starts on Stay restricted.
4. **Update and Remove ask first** in a dialog; Update says the old copy goes to the Trash.
5. **Update drops the folder's trust record** and the trust prompt asks again after it.
6. **One download at a time**; a second Get says to wait or Cancel.
7. **The included books' Open is Help: Documentation** until LB2 bundles them and gives each a page.
8. **The menu entry is Help ▸ Library** (palette: *Help: Library*); the page's heading is "Lean books
   (community)".
9. **The games listed are the Natural Number Game and the Lean Game Server's list**, as links with
   their licences (game content Apache-2.0, the server GPL-3.0).
10. **The size shown before Get is the catalogue's statement** (the repository's size as the research
    read it); after Get the page shows the measured size on disk.

## References
- `docs/PLAN-7.md` §3.6 and its licence table; `docs/research/round7/OFFLINE-LEARNING.md`.
- `docs/decisions/WP7-TR6-workspace-trust.md`, `WP7-TR7-trust-prompt.md`, `WP7-TR2-git-and-glob.md`,
  `WP7-FE7-qos.md`, `WP7-LB1-books.md`.
- `Ideil/UI/LibraryState.lean`, `Library.lean`, `RunLibrary.lean`, `PxLibrary.lean`,
  `Ideil/Project/Library.lean`, `CacheDir.lean`, `mac/library/catalogue.txt`; `LeanTests/Library.lean`,
  `tests/gui/t1b.sh` flow `library`.
