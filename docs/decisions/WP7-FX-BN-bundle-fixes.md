# WP7-FX-BN: choices in the fixes of the bundle QA pass

The fixes of QA-BN's defects (Verify This Build, the Library, the disk image) and of acceptance run
1b's findings left a few real alternatives open. This file records each choice and why.

## 1. What Verify This Build protects against, and the terminal editor

In the QA pass's words: Verify This Build protects against accidental damage, and against changes
by anyone who does not sign the app again. It does not protect against someone who can write the
app and sign it again: the signature is ad hoc, with no identity to check, so whoever changes a
file can record its new hash in BUILD-OUTPUTS.json, sign the app anew, and the check then reports
a match.

The report says so (`VerifyBuild.scopeLine`, in the dialog and in `ideil --verify-build`): "It
finds damage and any change made without signing again; the signature is ad hoc, so someone who can
change the app and sign it again can make it match." The headline keeps its form ("This build
matches its build manifests."), which states a comparison and claims no more.

The terminal editor beside the app lies outside the app's seal, and the normalisation that makes
its hash stable across stamping and signing (the code signature cut off, the identity slot blanked)
left exactly those parts unchecked. They are now checked on their own (`editorProblems`), and the
reference (`scripts/build-manifest.py check`) does the same:

* the identity slot holds exactly the identity Info.plist records, and its `#` padding: what
  `scripts/identity.sh stamp` writes (a slot of another identity, or one flipped byte, differs);
* nothing follows the code signature: the file ends at `LC_CODE_SIGNATURE`'s `dataoff + datasize`
  (a thin Mach-O file allows nothing after it), and the signature does not run past the end;
* the editor's own signature verifies: `/usr/bin/codesign --verify --strict <editor>` by full path,
  as the app's is checked (without `--deep`: a single program).

The alternatives were to hash the editor without any normalisation (it is stamped and signed after
BUILD-OUTPUTS.json is written, so the manifest would have to be written after the editor is signed,
moving the bundle step's order and the reference with it), or to record the editor's stamped and
signed hash in a second manifest field. The rules above keep the manifest's one normalisation for
every program and add only checks a reader can state.

## 2. Unsafe characters in the printed report

Every line of `Report.text` goes through the terminal UI's rule (`Ideil.Term.Screen.safeChar`: C0
controls and DEL as control pictures, C1 controls as U+FFFD, bidirectional and invisible characters
as their markers), in the UI core (`VerifyBuild.safeLine`), so the command line, the dialog and any
later consumer share it. The alternative, escaping only paths, would leave the identity line (read
from Info.plist) and the app's path raw.

## 3. Dialog bodies in pixels: wrap, grow, then scroll

The rule, for every pixel dialog:

* the body is wrapped by measured width, between words; a word wider than the line (a long path)
  is broken between its characters, as VS Code's dialog text does (`word-wrap: break-word`); a
  wrapped line keeps its indent;
* the box stays 480 points wide (VS Code's dialog is 500 at least and as wide as its content's
  narrowest form, which for wrapped text is that minimum) and grows in height with the body, up to
  the window's height less 20 points above and below;
* a body taller than that shows the lines that fit and scrolls with the wheel over the dialog
  (`Dialog.scroll`), with a slider at its right edge. VS Code's dialog has no limit of its own; a
  message taller than the window runs off it. Scrolling keeps every line reachable at the smallest
  window (640 × 420 points), where Verify This Build's report with problems is taller than the box.

Verify's group table lines up in the proportional font by measured columns (`Dialog.stops`, the
character columns where `groupLine` pads to the verdict and the detail; each column as wide as its
widest cell, 12 points apart; the detail wraps within its column). Drawing the table in the
editor's font was the other option the brief named; the pixel chrome has no monospaced text
operation, and measured columns keep the dialog in one face.

## 4. The disk image without /Volumes, and the `.DS_Store` flake

`hdiutil create -srcfolder` attaches the new volume under /Volumes while it copies. The build now
creates a blank read-write image of the stage's size (`-type UDIF -size`, which attaches nothing),
attaches it under its own scratch folder with `-nobrowse -noautoopen`, and copies the stage in with
`ditto` (links, extended attributes and the app's signature kept).

The flake ("the window layout .DS_Store is missing", once, at load 19-30, passing alone) was not
reproduced. The cause by reading: the read-write volume was detached with a forced fallback, and
under load something (fseventsd, Spotlight) can hold a fresh volume busy for a moment; the plain
detach fails, and a forced unmount may drop what was written last, the layout. The build now waits
on the facts instead: it flushes (`sync`), detaches without force and retries while the volume is
busy (failing rather than forcing), then waits until `hdiutil info` no longer lists the image
before converting it, and it refuses when dmg-layout.py left no `.DS_Store`.

## 5. Small choices

* **The stand-in Trash** (`IDEIL_TRASH=<dir>`): a second item of one name gets the first free name
  `name 2`, `name 3`, … with the number before the extension (`a 2.lean`), as Finder names
  duplicates; nothing already there is replaced.
* **A Library record that cannot be read** (a link, larger than a control file): the download is
  still listed, with a line of its own ("Library folder: the record of <id> could not be read:
  …"), not a "Catalogue:" line, since the catalogue is fine.
* **The Update dialog and unsaved tabs**: up to three tab names, then a count ("Unsaved changes in
  a, b, c and 1 more: the tabs keep them, and Save asks before it writes over the new copy."). The
  Explorer's delete question counts the files of a folder and names a single file; naming the tabs
  tells the user which ones to save first.
* **The GUI lock's wait** is measured by `gui-lock.sh run --waited FILE` around taking the lock,
  for the tail and each retry, so the time a command holds the lock is never counted as waiting.

## Defaults taken, pending the owner's review

1. Dialog bodies taller than the window less 40 points scroll with the wheel (VS Code lets them run
   off the window).
2. Verify This Build's report says what a match shows and what it does not (`scopeLine`).
3. The stand-in Trash's duplicate names (`a 2.lean`).
4. The Update dialog names up to three unsaved tabs, then counts.
