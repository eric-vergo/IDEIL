# The disk-image window: design record

The design record of the window IDEiL's disk image opens in: the owner's request, how the window can be
laid out without scripting Finder, the three designs and the chosen one, every decision with the owner's
answer, and the four packages. None of the packages is merged yet; when one lands, its status and
decision files are the truth where they differ from this record.

## The request

The owner, 2026-11-12: "this is what it looks like when you try to install the app from the disk image:
… can we make this look like it does on other class-a software by having a background and two large
icons?" (with a screenshot of today's window: a plain dark Finder window with two small icons and no
background).

## What exists today

- `bash scripts/bundle-app.sh --dmg` (the product build only) writes `dist/IDEiL-<version>-arm64.dmg`:
  it stages `IDEiL.app` and an `Applications` link in a folder under `/tmp`, runs one
  `hdiutil create -volname IDEiL -srcfolder <stage> -format UDZO` (default file system, APFS), then
  attaches the image read-only with `-nobrowse` under `/tmp` and checks that the visible items are
  exactly `Applications IDEiL.app` and that the link points at `/Applications` (`scripts/bundle-app.sh`,
  the `if [ "$dmg" = 1 ]` block, lines 439–456 on main `985659ae`). No window layout is written, so
  Finder opens a default window (924 × 472 in the discovery's reading).
- `docs/MAC-APP.md` describes the image; `docs/qa/BUGS.md` row QA9-113 records the earlier fix (the
  Applications link) and "no window layout".
- The app icon: `scripts/mac-icon.py`, variant `ideil`, as LG1 left it (`docs/status/WP7-LG1.md`): the
  background gradient at 18° (stops `#068084` at 0, `#14486E` at 0.45, `#0A1030` at 1) and the gold
  turnstile with its own gradient (extent 512, stroke 77, angle 198°, stops `#FFD98A` to `#D9952B`;
  the owner's tuned values, `logo_values.txt`). The settings are importable by other generators as
  `IDEIL_BACKGROUND` and `IDEIL_TURNSTILE`; the qa stage `icon-sync` (`mac-icon.py --check`) keeps
  `mac/IDEiL.icns` and `mac/logo.png` equal to the generator. Running `mac-icon.py` with only `--png`
  also rewrites the tracked `mac/IDEiL.icns`: every caller passes an output path under `/tmp`.
- Rules that shape the technique: no agent scripts Finder or opens a Finder window (AGENT-RULES "Testing
  a GUI without disturbing the owner", `docs/QA-GUI.md`); no installs; PV3's bundle check refuses a
  `/Users/` string in shipped files.

## How the layout is written without Finder (the discovery's technique)

1. Build a read-write image: `hdiutil create -fs HFS+ -format UDRW -volname IDEiL -srcfolder <stage>`;
   attach it with `-nobrowse -noautoopen` at a mount point under `/tmp` (the mount path is recorded in
   the alias, and no home path may appear).
2. Copy in `.background/background.tiff` (a Retina TIFF made with `tiffutil -cathidpicheck` from the 1×
   and 2× PNGs) and `.VolumeIcon.icns`.
3. Hide both with `chflags hidden`; set the custom-icon bit on the volume root's `com.apple.FinderInfo`
   with `/usr/bin/xattr -wx` (the deprecated `SetFile` is not used).
4. Write `.DS_Store` with our own writer: the buddy-allocator header (its offset written twice), the
   `DSDB` directory entry and one B-tree leaf with the records `Iloc` (positions of `IDEiL.app` and
   `Applications`), `bwsp` (window bounds; toolbar, sidebar, status bar and path bar off), `icvp` (icon
   size, label size, labels at the bottom, no arrangement, a picture background referenced by a version-2
   alias to `/.background/background.tiff`), `vSrn` and `icvl`, sorted as Finder sorts them.
5. Detach, `hdiutil convert -format UDZO`, and keep today's read-only check, extended to the hidden
   files and the layout.

## The three designs

Each was rendered as a window mock-up in the light and dark appearance (`/tmp/dm0/`; the chosen one is
also in the private gallery artifact the owner looked at). All three share the content size 640 × 400
points and 128-point icons.

1. **Quiet.** A low-contrast slate teal-to-blue field following the icon's 18° gradient, one thin gold
   arrow, no text and no plates; labels 13 points, the app at (180, 180) and Applications at (460, 180).
   The closest to well-known commercial installers and the simplest to keep in step with the icon; the
   thin arrow is easy to miss.
2. **Branded.** A deep teal-to-navy slice of the icon gradient with a faint turnstile watermark, a bold
   gold arrow, slate plates under the labels and the line "Drag IDEiL onto Applications to install";
   labels 14 points, icons at (170, 178) and (470, 178). The strongest identity; in the render the
   watermark read as two stray bands, and the text depended on a system font.
3. **Blueprint.** An engineering drawing sheet. Its geometry: content 640 × 400 points; icons 128
   points; labels 14 points; `IDEiL.app` centred at (170, 168) and `Applications` at (470, 168), 300
   points apart; a double frame inset 10 and 20 points with zone marks 1 to 4 along the top and bottom and
   A to C down the sides; a fine grid (10-point minor, 50-point major) in pale teal-white drafting ink on
   a field taken from the icon's teal, navy and midnight stops; registration targets at the left and
   right edges on the icons' centre line; part balloons 1 and 2 with leader lines above the two icon
   positions and corner brackets around each; teal plates 132 × 24 points under the two Finder labels,
   their fill chosen so black and white label text both reach about 4.6 : 1; a gold dimension-line arrow
   from x 256 to 384 on the centre line, lettered "DRAG TO INSTALL" above and "(1) → (2)" below; a NOTES
   block at the lower left ("1. DRAG PART (1) ONTO PART (2)." "2. EJECT THE DISK WHEN DONE." "3. OPEN
   IDEiL FROM APPLICATIONS."); and a title block at the lower right, (392, 318) to (620, 380): TITLE
   "IDEiL" in gold with "A LEAN 4 IDE", then the cells DRAWING "INSTALL", VERSION (the build's version),
   ARCH "arm64" and SHEET "1 / 1". The most distinctive of the three and tied to proofs and blueprints;
   the busiest, and its version line makes the art differ per release. The mock-up was drawn with the
   icon before LG1 (a solid gold turnstile); the shipped art follows the icon as LG1 left it.

**Chosen: Blueprint** (the owner: "oh my god, the one with the blueprint is sublime"). The discovery had
recommended Quiet with a bolder arrow.

## Decisions

| # | Question | Owner's answer |
|---|---|---|
| 1 | Window design | **Blueprint** |
| 2 | Words in the art | **The lettering follows the design** (DRAG TO INSTALL, the notes, the title block), in drafting lettering from a font whose licence permits shipping it in art, or drawn as strokes; the discovery had recommended an arrow only |
| 3 | How the `.DS_Store` and alias writer is obtained | **Our own, Python standard library only** (as `scripts/mac-icon.py`); the MIT-licensed `ds_store` and `mac_alias` projects may be read as a reference for the format; nothing is vendored or copied, and a closely ported routine is named with its notice |
| 4 | The mounted disk's own icon | **The app icon** (`mac/IDEiL.icns` as `.VolumeIcon.icns`) |
| 5 | Image file system | not asked; the overseer's default **HFS+** (what the alias format records; background aliases on APFS images are not verified) |
| 6 | Art generation | not asked; DM2's brief: the art is drawn at build time from parameters (colours from `mac-icon.py`, version and architecture as arguments), with a default render for the current version committed under `mac/` and a drift test that regenerates and compares it byte for byte |
| 7 | Place of the integration in the round | not asked; the overseer's order: **DM3 after EN9 and LB2, before TX8** (the bundle script's chain is PV3, EN9, LB2, DM3, then TX8 after the end-of-round QA); the discovery's "after TX8" was set before EN9 existed |
| — | The logo | the art follows the icon: when the logo changed (LG1, the owner's tuned values), the disk-image art follows it by reading `mac-icon.py`'s settings |

## Packages

Model Opus for every package. Finder is never scripted in any of them.

| Id | Title | Agent | Size | After | State |
|---|---|---|---|---|---|
| DM1 | The layout file (`.DS_Store` and alias) and an independent reader | ideil-worker | M | — (new files only) | queued |
| DM2 | The Blueprint art: generator and committed render | ideil-worker | S | — (new files only; reads LG1's settings) | queued |
| DM3 | A designed HFS+ disk image in `bundle-app.sh` | ideil-worker | M | DM1, DM2, EN9, LB2; before TX8 | queued |
| DM4 | Independent re-check of the built image; the owner's hand check | ideil-worker | S | DM3 | queued |

**DM1 — The layout file.** *Owns:* `scripts/dmg-layout.py` (new), its independent reader and its test.
*Spec:* a `.DS_Store` writer (buddy-allocator header with the offset written twice, the `DSDB` entry,
one B-tree leaf, records sorted case-insensitively by name, then by code) with the records of the
technique above; a version-2 alias writer for `/.background/background.tiff` on the volume `IDEiL`
whose inputs come from `os.stat` on the mounted image, never a home path; the geometry as arguments (for
Blueprint: 640 × 400, icons 128, labels 14, the app at (170, 168), Applications at (470, 168)). Python
standard library only; no Finder, no `osascript`. *Acceptance:* written to `/tmp` and read back by the
independent reader: the magic, matching offsets, the sort order, each `Iloc` point, the `bwsp` keys, the
`icvp` values and the alias fields, and no `/Users/` anywhere; the reader rejects truncated and oversized
files without crashing; the ledger row; build, own tests and `qa.sh --quick`.

**DM2 — The Blueprint art.** *Owns:* `scripts/dmg-art.py` (new), `mac/dmg-background.png`,
`mac/dmg-background@2x.png`, the reference pictures under `docs/qa/round8/dm/`, the drift test. *Spec:*
reproduce the chosen look exactly, not redesign it (the geometry and lettering above); the colours come
from `scripts/mac-icon.py`'s `IDEIL_BACKGROUND` and `IDEIL_TURNSTILE` (imported without writing bytecode
into `scripts/`; `mac-icon.py` is never run without an output path under `/tmp`); version and
architecture are arguments; 1× (640 × 400) and 2× (1280 × 800) renders, deterministic; the lettering from
a font whose licence permits it, recorded with that licence, or drawn as strokes. *Acceptance:*
regenerating into `/tmp` gives files byte-identical to the committed ones; black and white label text on
the plates measured at 4.5 : 1 or more; `tiffutil -cathidpicheck` on the pair succeeds and `tiffutil
-info` shows two representations; `mac/IDEiL.icns` unchanged; the ledger row; build, own tests and the
quick gate.

**DM3 — Integration.** *Owns:* the `--dmg` block of `scripts/bundle-app.sh`, the disk-image lines of
`docs/MAC-APP.md`, the QA9-113 row of `docs/qa/BUGS.md`. *Spec:* replace the single UDZO create step by
the technique above (HFS+ read-write image, mount under `/tmp`, background TIFF and volume icon, hidden
flags, the custom-icon bit, DM1's writer, convert to UDZO, temporary images removed); the art drawn by
DM2's generator with the build's version and architecture; extend the read-only check: the visible items
are still exactly `Applications IDEiL.app`, the hidden files exist with the hidden flag, the custom-icon
bit is set, `hdiutil imageinfo` reports HFS+, and the `.DS_Store` read back from inside the image passes
DM1's assertions; the build fails on any miss. `BUILD-OUTPUTS.json` (PV3) is written after the last
change to any bundle file. *Acceptance:* a `bundle-app.sh --dmg` log with every check passing; build and
the quick gate.

**DM4 — Re-check and hand check.** *Owns:* no source file; the verification report and the hand-check
list. *Spec:* an agent other than DM3's author builds the image from main, attaches it read-only with
`-nobrowse` under `/tmp`, re-runs the read-back with a separate script, confirms no home path in any file
of the image and that it is HFS+ and UDZO, and prepares the owner's numbered hand check: (1) a double
click opens a window of the planned size; (2) the background is sharp on a Retina screen; (3) both icons
are 128 points at their places, with no toolbar, sidebar or status bar; (4) labels are readable in light
and dark appearance and sit on their plates; (5) the volume icon shows on the desktop and in the sidebar;
(6) dragging to Applications installs and the app launches. *Acceptance:* the verifier's log and the
owner's item-by-item replies.

## Risks

- A byte-layout mistake in the alias or the allocator header fails silently: Finder shows a plain window.
  Only the owner's look catches it, because agents may not open Finder.
- Finder on macOS 26 may need a `pBBk` bookmark or treat alias fields differently from older systems;
  then DM1 also needs a bookmark writer.
- Where Finder draws the labels, and in which colour over a picture in dark appearance, is unknown, so the
  plates' position is an estimate.
- The volume name `IDEiL`, the item names and the `.background` path become contracts once the alias is
  written; renaming any of them silently breaks the layout.
- `WindowBounds` is an absolute screen rectangle, so the window may open elsewhere on smaller screens;
  whether it includes the title bar is not settled (the window could come out about 28 points off).
- The lettering's font licence must be checked before any font enters the art.
- The version line makes the art differ per release: the committed render is the default for the current
  version and the build draws its own.

## Not verified

- How Finder renders any of the designs: label colour and position, title-bar height, window size.
- That Finder on macOS 26 reads the background alias without a bookmark, and that the root folder's
  birth time can stand in for the volume's creation date.
- Background aliases on APFS images (avoided by HFS+).
- That `xattr -wx` on `com.apple.FinderInfo` sets the volume's custom icon as `SetFile -a C` does.
- The mock-up generators' determinism comes from the designers' reports; the synthesis did not re-run
  them. No disk image was mounted and no Finder window was opened during the design.
