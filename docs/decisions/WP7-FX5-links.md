# WP7-FX5: symbolic links in recursive file operations, and the Trash fallback

## The defect (QA10-LB301)

`Ideil.Rt.IO.removeAll` decided whether to descend by `isDir`, which is `stat(2)` and follows
symbolic links. Deleting a folder that held a link to a directory listed and removed the contents
of the directory the link named, wherever it was, then failed on the link itself with
`not a directory`. The reproduction (`LeanTests/SymlinkOperations.lean`, run on the parent's code) showed
worse than the report: a folder holding `a/top → ../..` lost the folder above it as well, because the
walk went up through the link and removed everything there.

## What changed

**One removal, by `lstat`.** `c/ideil_sys.c` gains one wrapper, `ideil_sys_lstat` (the shared
`stat4` reports kind 3 for a link; `stat` and `fstat` never see one). `Ideil.Rt.IO` gets
`Kind.link`, `lstat`, `isLink` and `isRealDir`. `removeAll` lists and descends only into a real
directory; anything else, a link to a directory included, is `unlink`ed, so nothing behind a link is
touched and the removal never leaves its root. `remove` (one entry) decides the same way. The
Library's own `removeTree` (which compared canonical paths for the same purpose) is removed; the
Library calls `removeAll`, so there is one implementation.

Alternatives considered: resolving every entry's real path and comparing it with the root (what
`removeTree` did) costs a `realpath` per entry and still misreads a root reached through a link;
`IO.FS.removeDirAll` from the toolchain is barred from `Ideil/Rt/` (`scripts/purity-check.sh`); a
descriptor-based removal (`openat` with `O_NOFOLLOW`, `fdopendir`, `unlinkat`) closes the race
below but needs several more C wrappers. `lstat` is the one-syscall answer that fits the layer.

**Residual race.** Between the `lstat` of a directory and its listing another process could replace
it with a link; the listing would then follow that link. This needs someone writing into the folder
while it is being deleted, as for `rm -r` without `openat`. The descriptor-based removal above
closes it; it is left as a possible follow-up.

## The Trash fallback

**What the product did before.** The Explorer's Delete chose its dialog from `trashOn`, decided at
start (`/usr/bin/trash` present, or `IDEIL_TRASH=<dir>`):

- with a Trash: "Are you sure you want to delete 'x'?" / "You can restore this file from the
  Trash." / **Move to Trash**, Cancel selected. The job (`Tree.moveToTrash`) moved the item; if
  `/usr/bin/trash` failed or timed out the error was shown (`Could not delete x: trash: …`) and
  nothing was deleted. But if the Trash was not available at the time of the delete, the same call
  deleted the item for good, silently, after a **Move to Trash** confirmation.
- without a Trash (`IDEIL_TRASH=off`, as the harnesses set, or no `/usr/bin/trash`): "Delete x and
  everything in it?" / "This cannot be undone." / **Delete**, Cancel selected; then `removeAll`,
  which followed links (above).

**Now (VS Code's behaviour).** VS Code's Explorer, when the move to the Trash fails, asks "Failed to
delete using the Trash. Do you want to permanently delete instead?" with the detail "This action is
irreversible!" and the button **Delete Permanently**, and deletes for good only on that yes. IDEiL
does the same: the dialog action and the job say which delete the user confirmed
(`DialogAction.deletePath p toTrash`, `Cmd.deletePath p toTrash`); a Trash delete goes through
`Tree.trashWith`, which never deletes for good (it throws when there is no Trash or the move fails);
the failure comes back as `AppMsg.pathTrashFailed` and opens `treeTrashFailedDialog`, Cancel
selected, so Enter and Esc delete nothing. A permanent delete runs only from a dialog that said so.
`Tree.moveToTrashWith` (Trash when there is one, else for good) stays for the Library, whose Remove
asks first.

## Audit of every recursive file operation

"Follows" means: a symbolic link to a directory is listed or descended into as a directory.
"Safe" means: a destructive operation never leaves its root through a link; a read-only walk
ends on a link cycle and does not report files outside the workspace as inside.

| Operation (code) | What it does | Follows links? (before → now) | Safe? (before → now) | VS Code |
|---|---|---|---|---|
| `Rt.IO.removeAll` (Explorer Delete without a Trash, the Library's Remove without a Trash, the auto-blueprint's work folder, the kernel check's export folder, `cleanStale`'s probe folder, the Library's partial folder) | `rm -r` | yes → no (`lstat`; links unlinked) | **no** (QA10-LB301: deletes outside, even the folder above) → yes | permanent delete uses Node's recursive `rm`, which removes a link and does not follow it |
| `Rt.IO.remove` (recovery copies, `cleanStale`'s stale files, one entry) | one file or empty folder | `rmdir` through a link (failed `not a directory`) → unlinks the link | yes (it failed, nothing lost) → yes | n/a |
| `Rt.IO.mkdirAll` | `mkdir -p` | yes (creates inside a linked folder) | yes: creates only, inside paths IDEiL chose | as `mkdir -p` |
| `Rt.IO.listDir`, `stat`, `isDir`, `fileExists` | one level / one path | yes, by design (a link to a folder is a folder to open) | yes: not recursive | same |
| `Rt.IO.writePrivate` (recovery copies, private files) | write a file | never through a link (`O_NOFOLLOW`) | yes | n/a |
| Explorer listing (`Tree.listEntries`) | one level per expanded folder | yes (a link to a folder shows as a folder) | yes: one level per user action, ends | the same: linked folders show and expand |
| Workspace scan (`Tree.walkCapped` / `walk`): Go to File's index, Find in Files, Replace in Files, `filesMentioning`, `findDecl`, the sorry scan | recursive, cap 20000 files and 12 levels | yes → no: `Tree.walkEntry` never descends into a link; lists a link only when it names a file inside the workspace | **no** (QA10-FX501): a cycle without files ran exponentially to the depth cap (did not end); a link out listed, searched and, for Replace in Files, rewrote files outside → yes | ripgrep with `search.followSymlinks` (default on): follows links with loop detection and lists files through them under the link's path |
| Find in Files' reads (`Search.textLines?`) and Replace in Files' writes (`Search.replaceOnDisk`) | per listed file | through the scan's list only | was unsafe through the scan → safe | n/a |
| File watching | none recursive: open tabs are compared with their files by `stat` (`App.checkDisk`) | n/a | yes | parcel watcher; not applicable |
| Recovery folder clean-up (`dropRecoveryOf`, `clearRecovery`; `Recovery.ensureDir`, `privateDir`) | remove single recovery copies by name | `remove` (now by `lstat`); the folder itself must be a private real directory | yes → yes | hot exit backups; n/a |
| Blueprint cache (`BlueprintCache.compute`, `findGenerator`, `layout`) | reads named files, one level of the root, the import closure | through named paths only; the closure ends (a seen set) | yes | n/a |
| Blueprint site pages (`BlueprintCache.pageHashes` over `_out/site`) | recursive, no bound | yes → no (`isRealDir`) | **no** (QA10-FX502: a cycle did not end) → yes | n/a |
| Blueprint anchors (`BlueprintAnchors.pages`; `resolveSource`) | recursive pages, no bound; sources confined by real path (`within`) | yes → no (`isRealDir`); `resolveSource` resolves links and checks the result is inside | pages: **no** (QA10-FX502) → yes; sources: yes | n/a |
| Auto-blueprint cache (`AutoBlueprintCache`, `AutoBlueprint`'s work folder) | one JSON per module; a temporary work folder removed after the run | `removeAll` on the work folder (a script with the project's search path writes there) | **no** before (a link planted in the work folder would have been followed) → yes | n/a |
| Reference index (`Ilean.walk` over `.lake/build/lib/lean`, `Ilean.walkLean`, `Ilean.packages`) | recursive, no bound; packages one level | yes → no (`isRealDir`) for the walks; `packages` one level, follows (a package folder may be a link) | walks: **no** (QA10-FX502) → yes; packages: yes | n/a |
| Engine source path (`SrcPath.workspaceFallback`) | one level of `.lake/packages` | yes | yes: one level | n/a |
| Session pruning (`Session.prune`, `loadPruned`) | drops tabs whose file is gone; a corrupt file renamed aside | no tree walk | yes | n/a |
| Log pruning (`Launch.cleanStale`) | at start, removes stale per-process files in `$TMPDIR` (the stderr logs, the frame targets) whose process is gone, one level | `remove` by name: a link is unlinked (before: `rmdir` through a link to a folder failed) | yes → yes | n/a |
| The Library (`removeIn`, `fetchInto`'s partial folder and Update, `sizeOf`) | Trash or `removeAll`; size of a folder | removal: own `removeTree` → `removeAll`; `sizeOf`: yes → no (`lstat`) | removal: yes (own guard) → yes; `sizeOf`: **no** (QA10-FX504: counted outside, walked a cycle to depth 64) → yes | n/a |
| Explorer rename / move (`renamePath`) | `rename(2)` | renames the link itself | yes | the same |
| Explorer copy / paste | none in IDEiL | n/a | n/a | copies a link as a link |
| Explorer Delete to the Trash (`Tree.trashWith`) | `rename` into `IDEIL_TRASH`, or `/usr/bin/trash` | moves the link itself | yes; a failure now asks (above) | the same |
| The site server (`Serve.locate`) | serves files under a root | resolves links, refuses a real path outside the root | yes | n/a |
| Upward searches (`Workspace.find?`, `Setup.engineWorkspace?`, `Trust.canonical`) | walk up the parents | follow (a real path is wanted) | yes: bounded by the path | n/a |
| Settings writes (`ConfigDir.writeAtomic`) | `<file>.tmp` renamed over the file | written through a link on purpose (dotfile managers) | yes | the same |
| Test captures (`IdeilGui/Raylib.lean`, `IdeilGui/Script.lean`) | remove single files they wrote | n/a | yes | n/a |

## Defaults taken, pending the owner's review

1. **The workspace scan does not descend into a link to a folder**, and leaves out a link to a file
   outside the workspace; a link to a file inside is listed. VS Code's `search.followSymlinks`
   (on by default) follows both kinds with ripgrep's loop detection. IDEiL follows the safety rule
   instead: nothing outside the workspace is listed, searched or rewritten by Replace in Files as if
   it were inside, and a cycle cannot trap the scan. A folder reached through an inside link is
   still listed once, under its real path.
2. **The fallback dialog starts on Cancel** (the owner's rule for destructive dialogs); VS Code's
   own confirmation focuses its primary button.
3. **The no-Trash dialog keeps IDEiL's wording** ("Delete x and everything in it?" / "This cannot be
   undone."); VS Code says "Are you sure you want to permanently delete 'x'?" / "This action is
   irreversible!". Changing it is outside this fix (scenarios pin the current text).
4. **A failed permanent delete still shows the error**; VS Code offers **Retry** there.
5. **The Explorer still shows a link to a folder as a folder** you can expand, as VS Code does.

## References

* `docs/qa/BUGS.md`: QA10-LB301 (closed), QA10-FX501 to QA10-FX504.
* `LeanTests/SymlinkOperations.lean`; `tests/scenarios/FX5_delete_link.txt`,
  `tests/scenarios/FX5_delete_link_trash_failed.txt`.
* `docs/decisions/WP7-LB3-library.md` (the Library's earlier `removeTree`).
