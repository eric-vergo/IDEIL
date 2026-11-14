# WP7-DM3: the designed disk image in the bundle step

`bash scripts/bundle-app.sh --dmg` now makes the disk image the owner chose (the Blueprint drafting
sheet, two 128-point icons, the app icon on the volume) from DM1's layout writer and DM2's art,
without scripting or opening Finder. The work is in a new script, `scripts/dmg-build.sh`; the
bundle script's `--dmg` block (marked `DM3 begin/end`) calls it after the bundle is complete and
signed. The design is `docs/research/round7/DMG-WINDOW.md`.

## Choices

1. **A separate script, called by the bundle script.** `dmg-build.sh build APP IMG` is the whole
   image step and `dmg-build.sh check IMG` its check, so the test (`tests/build/dmg_build_test.py`)
   runs exactly the code path of `--dmg` on a small stand-in app instead of the 700 MB bundle, and
   the `EXIT` trap that detaches every attached image and removes the scratch belongs to the image
   step alone (the bundle script sets no trap). Alternative: the steps inline in `bundle-app.sh`
   (rejected: a test would have to build a real bundle, and a trap there would cover the whole
   bundle build).
2. **The shipped image is what is checked.** After the conversion to UDZO the image is attached
   read-only (its checksums verified, as a user's attach does) and checked: exactly the five root
   entries (`.DS_Store`, `.VolumeIcon.icns`, `.background`, `Applications`, `IDEiL.app`), the link
   to `/Applications`, the picture (hidden, two images of 640 x 400 and 1280 x 800, equal to the
   TIFF the build made), the volume icon (hidden, equal to the app's own `IDEiL.icns`, custom-icon
   bit set), the app's signature (`codesign --verify --deep --strict`), the volume name and the
   layout read back by DM1's independent reader with the design's arguments (which checks the
   alias's folder and file ids against the mounted files). A failed check removes the image. Checking
   only the read-write image before conversion was rejected: the conversion is a step that could
   lose something.
3. **The volume's custom icon is set by plain file means**: `.VolumeIcon.icns` at the root and the
   `kHasCustomIcon` bit (0x0400 in the Finder flags, bytes 8 and 9 of `com.apple.FinderInfo`) on
   the root folder, written with `xattr -wx` keeping any other bytes. On a scratch image,
   `GetFileInfo` reports the attribute `C` (custom icon) afterwards, as `SetFile -a C` would leave
   it; the deprecated `SetFile` is not used.
4. **The read-write image is made from a stage folder with room to spare** (`hdiutil create -fs HFS+
   -format UDRW -srcfolder STAGE -size <staged size + 10% + 16 MiB>`): the layout is written after
   the image is attached, because the background alias records the folder and file ids of the
   mounted volume, and an image sized exactly to the stage may have no room for it. The free space
   costs nothing after compression.
5. **Compression: UDZO at zlib level 9.** The brief names UDZO; level 9 gives the smallest UDZO,
   at the cost of compression time in the build only. LZFSE (`ULFO`) would be smaller and faster
   but is a different format from the one asked for.
6. **The sha256 is written beside the image** as `IDEiL-<version>-arm64.dmg.sha256`, in `shasum -a
   256`'s own form, so `shasum -a 256 -c` in that folder checks a copy. `BUILD-OUTPUTS.json` and the
   provenance checks stay about the bundle: the image is made from the finished, signed bundle and
   is not listed in it (listing it would need the manifest to be written after the signature, which
   the signature seals).
7. **Scratch and mounts under /tmp only.** Every attach uses `-nobrowse -noautoopen` and a mount
   point inside a fresh `mktemp -d /tmp/ideil-dmg.XXXXXX`; `IDEIL_DMG_SCRATCH` may move the scratch
   only to another folder under `/tmp` (the test uses its own). The system folders a read-write
   mount may get (`.fseventsd`, `.Trashes`, `.Spotlight-V100`) are removed before detaching, so
   the shipped root holds only the five entries.
8. **The architecture is a variable of the bundle script (`arm64`)**, used for the image's name and
   passed to the art, which letters it in the title block; the app is built for Apple silicon only.
9. **Both disk-image tests are `qa.sh` test stages** (`dmg-layout`, `dmg-build`), queued beside
   `dmg-art-sync`, so they run in parallel with the other test stages.

## What is and is not byte-reproducible

The same sources give the same layout file (DM1's test: `deterministic`) for the same folder and
file ids, and the same picture bytes: `dmg-art.py` is deterministic (DM2's `--check`) and
`tiffutil -cathidpicheck` gave identical bytes on repeated runs. The image as a whole is not
reproducible: HFS+ stores the build's clock in the volume header (creation, modification, backup
and checked dates) and in every file's and folder's creation, change and access dates, and the
alias in the layout carries the volume's and the picture's creation dates; the compressed chunks
and the image's checksums follow from those bytes. The recorded sha256 therefore identifies one
build's image, not the sources.

## Defaults taken, pending the owner's review

1. **The window's content is 640 x 400 points** as DM1 writes it (`WindowBounds` holding the
   content size, as appdmg and dmgbuild pass it). If Finder treats it as the frame, the content is
   about 28 points short; the fix is `--window 640x428` in `LAYOUT` of `scripts/dmg-build.sh`.
2. **UDZO at zlib level 9** (choice 5).
3. **A `.sha256` file beside the image** (choice 6), rather than the hash only in the build log.
