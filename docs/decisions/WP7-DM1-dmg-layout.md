# WP7-DM1: the disk image's window layout, written by our own Python

The owner decided that the mounted disk image shows a designed window (the Blueprint drafting sheet,
two large icons, the app icon on the volume), that the window layout is written by our own writer in
Python on the standard library alone, and that Finder is never scripted. This package adds the
writer (`scripts/dmg-layout.py`), an independent reader (`scripts/dmg-layout-read.py`) and their
test (`tests/build/dmg_layout_test.py`). The integration into `scripts/bundle-app.sh` is a later
package's (DM3).

## Choices

1. **The alias is written as macOS's own Alias Manager writes it, not as the reference projects
   do.** On a scratch HFS+ image attached under /tmp, `FSNewAliasFromPath` (CoreServices, through
   ctypes; no Finder) gives the reference record. Where the details were not settled from the
   format's descriptions, the writer follows macOS: the disk type is 5 (ejectable), the volume attributes are 0x0D02, the header's
   two dates are local time (the high-resolution tags are UTC), and the Carbon path has a zero byte
   before the file name (`IDEiL:.background:` NUL `background.tiff`). The test compares the two
   records header byte for byte and tag for tag on every run where `hdiutil` exists. Alternative:
   follow the reference projects (rejected: the record macOS makes on the same volume is the
   stronger evidence of what macOS resolves).
2. **The alias leaves out the Alias Manager's tag 20**, the alias of the disk-image file itself:
   it records where the read-write image lay on the build machine, a path that means nothing on
   the user's machine and could be a home path.
3. **The mount path recorded is `/Volumes/IDEiL`, not the build's /tmp mount point.** The image
   mounts there on the user's machine, so the path the alias names exists when Finder resolves it,
   and the file carries no build-machine path. Alternative: the real mount point under /tmp, as the
   Alias Manager records it (kept as `--alias-mount PATH`).
4. **The reader is a separate script that shares no code with the writer**, so a mistake in the
   writer's understanding of the format is not repeated by the check. It bounds-checks every read,
   rejects files over 1 MiB, guards the B-tree against cycles and depth, and raises only its own
   error on hostile input (the test runs every truncation, crafted counts and 4000 seeded
   mutations).
5. **One B-tree leaf only.** The layout's six records take 1211 bytes of the 4096-byte leaf; the
   writer refuses a layout that would not fit instead of writing internal nodes. The reader reads
   trees of any depth.
6. **Geometry is all arguments**; nothing of the Blueprint design is built into the writer. The
   test uses the design's values (content 640 by 400, icons 128, labels 14, `IDEiL.app` at
   (170,168), `Applications` at (470,168)).

## Defaults taken, pending the owner's review

1. **WindowBounds holds the content size** (`{{x, y}, {640, 400}}`), with no title-bar height
   added, as the widely used disk-image tools (appdmg, dmgbuild) pass it. If Finder takes it as the
   frame, the content is about 28 points short; the fix is one argument (`--window 640x428`).
2. **The window opens at (200, 120)** on the screen (`--origin`).
3. **No `pBBk` bookmark** besides the alias, and no `vstl` view-style record: the discovery's
   record list is written as it stands. If Finder on this macOS ignores the alias, a bookmark
   writer is the next step.
4. **Icon view options beyond the design**: icon previews on, item info off, grid spacing 100,
   white background colour under the picture.
5. **The test is not wired into a gate yet**: DM3 adds it (and the reader's check of the
   `.DS_Store` inside the built image) to the bundle step and the quick gate.
