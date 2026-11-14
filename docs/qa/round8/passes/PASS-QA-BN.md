# QA pass QA-BN of round 7 (QA10-QABN): what the bundle carries

Build: `91db8396` (main), QA worktree `/Users/eric/Github/IDEIL-wt-qa2`, built with `lake build --wfail`, the test
executables and both product executables. Date: 2026-11-14. Display: none used (hidden background instances only;
no real input, no Finder, no GUI lock taken). Covers PLAN-7 section 3.9 rows QA-LB, DM4 and QA-PV, plus BP4c, EN9 and
TR9 as the bundle carries them. Evidence: `/tmp/ideil-qa/QA-BN/` (small shots, logs, the independent layout reader
`qabn_dsstore.py`).

## The bundles of this pass

| Bundle | Command (in the QA worktree) | Size |
|---|---|---|
| product + image | `LEAN_NUM_THREADS=8 IDEIL_DOCS_COVERAGE=off IDEIL_BOOKS_DIR=/tmp/lb2-books bash scripts/bundle-app.sh --dmg --out /tmp/qabn-prod` | app 784,275,129 bytes (du 770,784 KiB); image 195,874,006 bytes (753 MiB staged) |
| test | `LEAN_NUM_THREADS=8 IDEIL_DOCS_COVERAGE=off IDEIL_BOOKS_DIR=/tmp/lb2-books bash scripts/bundle-app.sh --flavour test --out /tmp/qabn-test` | app 784,297,942 bytes |

Parts (product): IDEiL 220,272,288; ideil-engine 190,062,752; ideil-engine-rt 51,920; libideil_engine.dylib 13,929,472;
libideil_vbp.dylib (generator) 53,358,240; manual 131,962,582; books 166,666,526 (fonts in it 41,535,388); KaTeX
260,899; src 5,779,763; licences 325,823; codicon.ttf 149,508; BUILD-OUTPUTS.json 307,269; terminal editor beside
the app 217,772,992. Identity: `0.0.1 (commit 91db8396d5ef, source 42bbadc34835, inputs 9324e1b91b2b, Lean 4.35.0,
2026-11-14)` (test: inputs e9b2834a391a). Both: provenance PASS (clean tree, Source links `blob/91db8396…`).

`IDEIL_DOCS_COVERAGE=off`: at this head the manual builds (510 pages) but `docs-coverage` fails on two modules no
Architecture chapter names (`Ideil.Core.JsonDepth`, `Ideil.Project.JsonCap`), and `bundle-app.sh` refuses; the
script's own switch skips only that gate. First attempt also hit a stale `leantex` checkout in the worktree's
`manual/.lake` (Lake tried GitHub, authentication failed, nothing downloaded); replaced with an APFS clone at the pin.

## Verdict

Pass with defects: 1 x P2, 5 x P3 (QA10-QABN-01 … 06). No crash, no hang, no data loss, nothing written outside the
scratch folders, nothing downloaded by the product.

| Id | Sev | Finding |
|---|---|---|
| QA10-QABN-01 | P2 | `t1b.sh bundle-books` fails at main: the flow still expects the pre-FX-TR1 focus and Enter behaviour |
| QA10-QABN-02 | P2 | Verify This Build says "matches" for a terminal editor whose identity bytes were changed and re-signed, or with bytes appended |
| QA10-QABN-03 | P3 | `ideil --verify-build` prints control characters of file names raw to the terminal |
| QA10-QABN-04 | P3 | the image build mounts its volume under `/Volumes` (`/Volumes/IDEiL 1` here) during `hdiutil create -srcfolder` |
| QA10-QABN-05 | P3 | dialog lines cut with "…": Update's "goes to the Trash", the identity's `inputs` hash, the toolchain line |
| QA10-QABN-06 | P3 | a catalogue with one non-UTF-8 byte shows an empty Library with no error |

## A. Verify This Build and the manifests

- `--provenance-only`, `build-manifest.py check`, `product-check.sh static` (product PASS; test bundle FAIL as it
  must), no `/Users/` string but the toolchain's 8 runner paths: pass.
- `ideil --verify-build` (product, test, mounted image), Help ▸ Verify This Build in a hidden GUI of the test bundle
  (dialog by picture: `gui-vb_result.png`, small window `gui-vb_result_small.png`) and in the terminal UI (pty):
  every group matches; Cancel in both UIs ends with "cancelled", a new run then matches.
- Adversary on copies (`verify-adversary.txt`): one flipped byte in the GUI program, a resource, a source file, a
  manual page, both workers, the engine library, the generator, a book page, the catalogue, the terminal editor; a
  file removed; files added (plain, dot file, in `Contents/MacOS`, in `_CodeSignature`, in the manual, in the books,
  at the top); links planted for a file, the books folder, the manual folder, the editor: each reported, in its
  group and (inside the app) by the signature. A changed file with its hash edited into the manifest: only the
  Signature group catches it; re-signed ad hoc as well, "matches" (Verify protects against damage and against
  changes by someone who does not re-sign; not against anyone who can write the app and sign it again, since the
  signature is ad hoc). Manifests huge, truncated, not JSON, nested 100,000 deep, with a big number, `..`, an
  absolute path, a non-plain extra name, a link, a FIFO, missing: "could not be verified … damaged" with the rule;
  the Python reference hangs on the FIFO (tool only). Paths with spaces, non-ASCII and a bidi mark, and relative
  paths: matches. Nothing outside the app is opened by reading the code (fs_usage needs root: not used).
- `tests/build/rebuild-compare.sh` once: PASS, the five programs identical (100 s wall, load 8 to 16).

## B. Excerpts, ratchet, Source links

In a standalone local clone (not the QA worktree): a changed line of the quoted `relOk` with the facet stale fails the
chapter build naming it; after the facet refresh the chapter builds; the renamed declaration fails ("Unknown
constant"); a planted plain span fails `docs-ratchet.py` naming file, line and kind. The bundled manual: 1,020 links
at `blob/91db8396…`, the meta tag on all 510 pages, footer Source (repository root) and Issues, no `blob/main`;
`manual/_out` keeps `main`. `identity.sh srclinks` on a clone: clean → commit; tracked change → `blob/main (dirty
tree)`; untracked shipped file → dirty; untracked non-shipped file → commit.

## C. Books

Hidden runs on the test bundle: listing from Help ▸ Documentation and from the activity-bar button; manual and
Reference from it in the same tab; the tutorials link to the browser hook only; no resource from another origin;
theme follows (light and dark shots); Open in Scratchpad fills without taking focus, shows the code from its start,
Enter refuses, Run runs (a patched copy of the bundle flow, 49 expects); `t1b.sh books` (fixture and TPIL, refused
link), `docs` and `gate` on the bundle app, `d4_bundle_source` (8 expects): pass. `bundle-books` as committed: FAIL
(QABN-01). `IDEIL_BOOKS=off` and a bundle copy without books: "Included with IDEiL, but not in this build", no Open.
Fonts: five families (Source Sans 3, Source Serif, Source Code Pro, Noto Sans Mono, KaTeX's), each with its text,
Credits and THIRD-PARTY row; the four OFL texts identical to the site's. `licence_problems`, `books_problems`,
`generator_problems` on both bundles: nothing.

## D. Library

Both front ends list the catalogue's rows as given (terminal: `tui-library.txt`). Local `file://` only: licence
dialog with Cancel selected (Enter fetches nothing), progress, Cancel (git and upload-pack end, nothing left),
success (trust prompt names exactly the new folder; Stay restricted leaves the trust file empty), Update and Remove
into a scratch Trash, two Gets ("Another download is running: wait for it, or Cancel it"), folder missing (created),
read-only (git's message), a file in its place (error 17). Update with unsaved edits in a book file: the tab keeps
them, says the file changed on disk, Save asks Overwrite / Revert / Cancel. Normal quit during Get: no partial
folder; SIGKILL during Get: `.big.partial-<ns>` left and never swept (AB4, for a crash only). `IDEIL_TRASH=off`:
both dialogs promise the Trash and the copy with a user change is deleted (AB5, by run). Hostile repository (hooks,
fsmonitor, filter, textconv, packObjectsHook, alternates, submodule, links out, control and bidi names, a 150 MB
file, a linked `lean-toolchain`): no marker ran, links became plain files, nothing written outside the Library
folder. Hostile catalogue (other schemes, `-` first, option-like refs, `..`, bad ids, duplicates, long fields,
`javascript:` and `file:` pages): every bad row a link with its error; nothing ran. Owner's `~/Library/Caches/ideil`
and `~/.config/ideil`: unchanged.

## E. Disk image

Independent re-check with macOS tools and `qabn_dsstore.py` (own reader of the published format): UDZO, HFS+ volume
IDEiL, checksum VALID, `.sha256` OK; root exactly `.DS_Store .VolumeIcon.icns .background Applications IDEiL.app`;
`Applications → /Applications`; picture 640x400 and 1280x800; volume icon = the app's, hidden, custom-icon bit;
bwsp `{{200, 120}, {640, 400}}`, toolbar, sidebar, status bar, path bar, tab view off; icons 128, labels 14,
IDEiL.app (170,168), Applications (470,168); alias CNIDs equal to the mounted files; codesign of the app inside
passes; its Verify matches. The package reader agrees (PASS). DM3's image: same layout (only CNIDs and dates
differ), identical picture. Art regenerated byte for byte; the stroke variant equals the committed art; icns has all
ten sizes; `dmg_layout_test.py` 11/11, `dmg_build_test.py` 11/11, `dmg-art --check`, `icon-sync` PASS; `--flavour
test --dmg` refused. `/Volumes/IDEiL` (the owner's) never touched; the build mounted `/Volumes/IDEiL 1` (QABN-04).

## F. Generator and engine worker

`t1b.sh bundle-codesite` on the test bundle: PASS (app with Homebrew's dot named, stand-in dot, no dot laid out in the
page). The bundle's GUI starts `ideil-engine-rt` with `libideil_engine.dylib` on the toolchain's runtime and runs a
Lake plugin natively ("native 42"); the built-in engine cannot. Altered APFS copies of the toolchain (a library
missing, one replaced) via `LEAN_SYSROOT`: one `engine note`, the built-in engine, the same diagnostics;
`--runtime-check` names the problem; the generator refuses with the reason; `~/.elan` unchanged.

## Measurements

| What | Value | Load (1 / 5 min) |
|---|---|---|
| `ideil --verify-build`, product bundle, 5 runs | 3.12, 2.35, 2.09, 2.20, 2.18 s | 4.8 to 8.7 / 10.6 to 10.9; to re-measure on a quiet machine |
| the same, test bundle | 3.22, 2.20, 2.31, 2.83, 2.45 s | same stretch |
| `build-manifest.py check` | 1.49 s | same stretch |
| Verify in the terminal UI (pty), product | 2.44 s | about 15 |
| `ideil-engine --runtime-check` | 100.8 ms first, 0.1 ms kept | about 15 |
| `rebuild-compare.sh` | 100 s wall, identical | 8 / 14 at start |
| product bundle with image (docs fresh) | 224.6 s wall | 10 to 18 |
| test bundle | 51.6 s wall | about 14 |

## Independent re-check

By a second agent that neither found these defects nor built the code. Build: the same QA worktree
`/Users/eric/Github/IDEIL-wt-qa2` at `91db8396` (clean, no modified tracked file), with fresh bundles of its own:
`bundle-app.sh --flavour test --out /tmp/qabn-rc-test` (identity `… inputs e9b2834a391a …`, provenance PASS) and
`bundle-app.sh --dmg --out /tmp/qabn-rc-prod` (`… inputs 9324e1b91b2b …`, provenance PASS, image check PASS), both with
`IDEIL_DOCS_COVERAGE=off IDEIL_BOOKS_DIR=/tmp/lb2-books` and run inside a macOS sandbox profile that refuses every
outgoing connection but to localhost (nothing could be downloaded; nothing tried). Every launch in a scratch HOME; GUI
runs hidden (background instances) under the GUI lock, released between flows; no real input, no Finder, no
`bundle-app.sh --test`, no `qa.sh` / `accept.sh`. Evidence: `/tmp/ideil-qa/QA-BN/recheck/`.

| Id | Verdict | Severity | Tries |
|---|---|---|---|
| QA10-QABN-01 | CONFIRMED | P2 | 2 of 2; a corrected copy passes |
| QA10-QABN-02 | CONFIRMED | P2 | slot 1 of 1, append 1 of 1; also two damage cases without re-signing |
| QA10-QABN-03 | CONFIRMED | P3 | 2 of 2 (pipe and pseudo-terminal); also through Info.plist's identity |
| QA10-QABN-04 | CONFIRMED | P3 | 2 of 2 (the bundle's image and a stand-in) |
| QA10-QABN-05 | CONFIRMED | P3 | 3 of 3 (Update at 1280 pt; Verify at 1280 and 700 pt), by drawn text and by picture |
| QA10-QABN-06 | CONFIRMED | P3 | 3 of 3 (GUI with the hook, GUI bundle copy, terminal UI) |

**QA10-QABN-01.** `GUI_DRIVE_NOBUILD=1 IDEIL_BUNDLE_APP=/tmp/qabn-rc-test/IDEiL.app bash tests/gui/t1b.sh <out>
bundle-books`, twice: `t1b: FAIL (t1b_bundle_books: exit 3 after 22 expects)`, `expect failed (step 32, 10000 ms):
kind = text; got: web 1` both times (`rc01-try1.txt`, `rc01-try2.txt`). A copy of the flow with lines 42-48 replaced by
`t1b_books.txt`'s steps (focus stays on the book, `kind = web 1`, Enter answers "came from a page" and runs nothing,
the Scratchpad's Run runs it; `rc01-patch.diff`, `rc01-t1b_bundle_books_patched.txt`), run with t1b.sh's own settings
on the same bundle: exit 0, 47 expects, the browser stand-in got exactly the tutorials' address once. (A first try of
my copy also checked `chrome ~ supervised ✓` before Run; that fails by design while the web tab is active, whose
status bar says `engine: -`, so the fix must not add it.) By reading, not by running: `bundle-app.sh --test` and
`--test-only` (accept.sh's `bundle-test` row) run this flow and `exit 1` on its failure, before their
`bundle-codesite` check.

**QA10-QABN-02.** On copies of the product dist (`rc02-editor-variants.txt`). Slot forged and re-signed: the editor
prints `IDEiL 0.0.9-FORGEDt 91db8396d5ef, …`; `ideil --verify-build <copy>/IDEiL.app` (the original editor) and the
forged editor's own `--verify-build` both say "This build matches its build manifests.", `Terminal editor matches`,
exit 0. Eight bytes appended, not re-signed: `codesign --verify --strict` "main executable failed strict
validation", the editor runs, Verify exit 0, matches. Beyond the steps, two cases of damage with no re-signing at all
(Verify's narrowest promise): one byte of the slot flipped makes `codesign` call the signature invalid and the editor
is killed on `--version` and on `--help` (exit 137), yet Verify says matches, exit 0; one byte in the middle of the
editor's code signature (442,736 bytes from `dataoff` 217,330,256, 0.20 % of the file): `codesign` invalid, Verify
matches. Control: one byte of the usage text flipped and re-signed: `Terminal editor differs`, `ideil (beside the
app): changed`, exit 1, so the gap is exactly the slot, the signature and anything after it. No decision says the
editor's slot or signature are left unchecked (PV4 default 4 covers only a missing editor).

**QA10-QABN-03.** `ideil --verify-build` on a product copy with the planted name exits 1 and writes the bytes `033 ]
0 ; P W N E D 007 033 [ 2 J 033 [ 3 1 m` raw. Run in a pseudo-terminal whose screen is modelled with pyte (two
earlier lines printed first): the title becomes `PWNED`, every row above the planted name is erased, the headline
"This build differs…" and the `Other files differs` line with it, and the rest is red; what remains is the later
Signature lines and the exit code. The terminal UI's own dialog on the same copy shows `x␛]0;PWNED␇␛[2J␛[31mred`
with the title untouched. Also: a control sequence put into Info.plist's `IDEiLBuildIdentity` is printed raw on the
`Identity:` line (`plistIdentity` filters nothing). Evidence `rc03-printed-escapes.txt`.

**QA10-QABN-04.** A watcher polled `mount` every 0.2 s and named the image behind each new `/Volumes/IDEiL <n>` with
`hdiutil info`. During `bundle-app.sh --dmg`: `/Volumes/IDEiL 1` (hfs, nobrowse) was this build's own
`/tmp/ideil-dmg.Ro7OL1/rw.dmg`, attached by `hdiutil create -srcfolder`; the script's two own attaches were under
`/private/tmp/ideil-dmg.Ro7OL1/`. The same with `dmg-build.sh build` on a small signed stand-in app (the code path of
`dmg_build_test.py`'s `builds` case; the test itself was not run because its first case invokes `bundle-app.sh --test
--dmg`), with `IDEIL_DMG_SCRATCH` under `/tmp`: `/Volumes/IDEiL 1` held the stand-in's `rw.dmg`. The owner's
`/Volumes/IDEiL` stayed attached and unchanged in every sample; nothing was left attached. DM3's decision 7 says
"Scratch and mounts under /tmp only". That the name would be `/Volumes/IDEiL` itself on a machine without the owner's
image is inferred from macOS's renaming, not observed. A blank image made by `hdiutil create -type UDIF -fs HFS+
-volname QABNRC -size 20m` (no `-srcfolder`) showed no mount at all while it was created (polled every 50 ms); attached
under `/tmp` with `-nobrowse` and filled by `ditto`, it held the stage with its link kept. Evidence
`rc04-mounts-bundle-dmg.log`, `rc04-mounts-standin.log`.

**QA10-QABN-05.** Hidden runs of the test bundle's app; `probe chrome` returns the dialog's texts as drawn. Update
(1280 × 800 pt): `IDEiL downloads v4.35.0 from file:///private/tmp/qabn-rc/lib5/sr…` and `The current copy, with any
changes you made in it, goes to the …` (the Remove dialog's shorter lines fit). Verify at 1280 × 800 pt: `Identity:
0.0.1 (commit 91db8396d5ef, source 42bbadc34835, …` then `2026-11-14)` (`inputs e9b2834a391a, Lean 4.35.0,` never
drawn); at 700 × 450 pt: the same first line, then `Lean 4.35.0, 2026-11-14)`; at both sizes `the test build …` and
`the engine chec…`. The group columns do not line up in the proportional font. The terminal UI's dialog wraps the
identity and the runtime line whole. The pixel dialog is at most 480 points wide and cuts each body line at 396
points, while the bodies are wrapped for cells (Verify at up to 96 characters); the V3 chrome decision specifies
wrapping for toasts only. Evidence `rc05-drawn-text.txt`, `rc05-lib-update.png`, `rc05-vb-1280.png`,
`rc05-vb-700.png`.

**QA10-QABN-06.** One 0xFF byte at offset 804 of the shipped catalogue. Test build with `IDEIL_LIBRARY_CATALOGUE` and
a copy of the test bundle with the byte in its own `Contents/Resources/library/catalogue.txt`: `probe library` empty,
`probe message` empty, the page shows its heading, the downloads line and the key help only
(`rc06-ff-bundle.png`); the valid catalogue lists its eight rows. Terminal UI (pty): valid catalogue, the rows; the
0xFF catalogue, nothing; a missing catalogue, `Catalogue: No Library catalogue in this build of IDEiL`
(`rc06-tui-and-gui.txt`).

Left as they were: the owner's `~/.config/ideil` and `~/Library/Caches/ideil` (nothing newer than this re-check's
first file), `/Volumes/IDEiL`, `/tmp/lb2-books` (read only: both books builds found the site fresh). Build times, for
the record only (load 13 to 26, to re-measure on a quiet machine): test bundle 125.8 s wall, product bundle with image
206.1 s wall.
