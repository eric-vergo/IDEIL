# WP7-FX-PV: choices in the fixes of review RV-PV

The fixes of the nine findings of RV-PV (Verify This Build, the Library, the disk image's layout
reader, the checked excerpts) left a few real alternatives open. This file records the choice made
for each and why.

## 1. Which app a path names in Verify This Build

`BuildVerify.check` resolves the path it is given once, with `realpath(3)`
(`ConfigDir.realPath?`), before it reads anything, and checks the app at that real path; the
folder the terminal editor is looked for in is that path's parent.

* `X.app/`, `X.app/.`, `X.app//`, `.` from inside the app: the app itself (the finding).
* **A symbolic link to the app** checks the app it points to, and the report's `App:` line names
  the real path, so the reader sees which app was checked; the terminal editor is looked for beside
  the real app, not beside the link. The alternative, refusing a link (the old `lstat` guard did, for
  a link without a trailing slash, while `link/` passed), was inconsistent and gives the user
  nothing to act on.
* A path that does not resolve is "there is no app at this path", as before.

Dropping trailing separators alone was not enough (`X.app/.` and `.` stay wrong); normalising the
text (`Path.normPath`) would not resolve `..` through a link. The real path covers both.

The folder argument of `ideil` and `ideil-gui` was checked in the same spellings
(`LeanTests/FolderArg.lean`): `Tree.rootOfDir` already normalises it, and the trust record, the
recent projects, the session file and the recovery copies' workspace all derive from that root, so
nothing needed fixing there.

## 2. The Library's record with a repeated key

**The first line of a key counts**; a later line with the same key is ignored. IDEiL writes each
key once, in a fixed order, so anything appended after its own lines cannot change what the page
shows. Refusing the whole record was the other option; it would make a downloaded book show as not
downloaded (and Get then refuse with "already in the Library"), which is worse for the user and no
safer.

Every value is validated when the record is written and when it is read (`recordSafe`): the
commit is 40 lowercase hex digits, the ref follows the catalogue's ref rule, and no value holds a
control character (C0, DEL, C1), a bidirectional or invisible character (`Invisible.isFlagged`),
leading or trailing blanks, or more than 256 characters. A value that breaks its rule is written
and read as empty, so the page shows nothing for it rather than refusing the download. A repository
in git's SHA-256 object format (64-digit commits) therefore records no commit; the brief fixed the
rule at 40 digits and no catalogue item uses that format.

## 3. Which partial folders a sweep may remove

A sweep (at every scan of the page and at the start of every fetch) removes a folder directly in
the Library folder whose name is exactly `.<id>.partial-<digits>`, that is a real folder by `lstat`,
and that no running fetch owns. A fetch owns its folder while it is in this process's `running`
list; beyond that, the fetch writes its pid into `.git/ideil-library-owner` right after `git init`,
and a folder whose owner is a living process other than this one is left alone (another IDEiL
fetching into the same Library folder). A folder that names no process is left alone for 60 seconds
after it was made (the moment between `git init` and the owner file). Without the owner file, a
second IDEiL's scan would remove the first one's download in progress; age alone cannot tell,
because git writes into `.git/objects` and the folder's own time does not move during a long
download.

Quit cancels every running fetch (`Library.stopAll`: git and everything it started end, the fetch
removes its partial folder) and waits at most 5 seconds; whatever is left goes to the next sweep.

## 4. The trust record after a failed move, and after a failed revoke

Update and Remove move the old copy first (to the Trash, or delete it without one) and drop the
trust record only once it has gone. When the move fails, the record stays and the message says so
truthfully ("…to the Trash: …; nothing changed" with a Trash; "Could not delete the old copy …; the
new copy was not put in place" without one, since a failed permanent delete may have removed part of
it). When the record of exactly the old folder cannot be dropped after the move, Update does not put
the new copy in place (the new revision would inherit the old trust), and Remove reports that IDEiL
could not forget the trust. A record of a folder above the book (which the user made, and which
covers everything below it) is not IDEiL's to drop and does not block the update.

## 5. The excerpt's staleness check

`declCommand` compares the highlighted command with the source at the range the environment
records now, for the quoted name or for any name its command defines (a structure's field has a
range of its own; the structure's range is the whole command). The command must end with exactly
that text, and only blank lines and line comments may come before it. A declaration whose range
Lean does not record fails the page. Requiring the text before the declaration to be empty would
fail on a line comment above a declaration, which SubVerso keeps with the command; allowing any
text there would let a stale command that merely contains the new text pass.

## Defaults taken, pending the owner's review

1. Verify This Build of a symbolic link to the app checks the app it points to and names its real
   path (section 1; the brief's default).
2. The Library's record: the first line of a key counts; an invalid value reads as empty (section 2).
3. The Update dialog keeps its button **Update** in both cases and words the body by the Trash:
   "The current copy goes to the Trash; you can restore it from there, with any changes you made in
   it." / "The current copy, with any changes you made in it, is then permanently deleted. This
   action is irreversible!". The Remove dialog follows the Explorer's Delete…: with a Trash
   "Are you sure you want to delete '<id>' and its contents?" / "You can restore this folder from
   the Trash, with any changes you made in it." and **Move to Trash**; without one "Are you sure
   you want to permanently delete '<id>' and its contents?" / "This action is irreversible! Any
   changes you made in it are lost." and **Delete**; both end "IDEiL also forgets that you trusted
   it." Cancel is selected in both (decision 90).
4. A partial folder that names a living process other than this one is left alone; one naming no
   process is left alone for 60 seconds (section 3).
