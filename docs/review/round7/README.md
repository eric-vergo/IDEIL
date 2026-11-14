# Round 7: the independent reviews

One review per track of round 7, run beside the packages and on main (the owner's decisions 43 and 100).
Two reviewers read each track's diff (reports `-A` and `-B`; one reviewer wrote `-AB`), and a third agent, told
to refute, ran the serious findings and kept those it confirmed (`-verdicts`). The fix packages then fixed what was
confirmed; minor findings went to the fix packages unverified. The reports are the record of what was found at the
head named; the product has changed since, as the fix packages' status files say.

| Track | Head | Verdicts (reviewers) | Confirmed findings (severity) | Fixed by | Files |
|---|---|---|---|---|---|
| Feel 1 (RV-FE1) | `c838533c` | A: sound with changes | AB1 (P2) | FX-FE1a | [RV-FE1-AB.md](RV-FE1-AB.md), [RV-FE1-verdicts.md](RV-FE1-verdicts.md) |
| Feel 2 (RV-FE2) | `62907642` | A: sound with changes; B: sound with changes | A1 (P2); B1 (P2); B2 (P2) | FX-FE2 | [RV-FE2-A.md](RV-FE2-A.md), [RV-FE2-B.md](RV-FE2-B.md), [RV-FE2-verdicts.md](RV-FE2-verdicts.md) |
| Trust 1 (RV-TR1) | `1e100b1b` | A: sound with changes; B: sound with changes | A1 (P1); A2 (P2); A3 (P2); A4 (P2) | FX-TR1 | [RV-TR1-A.md](RV-TR1-A.md), [RV-TR1-B.md](RV-TR1-B.md), [RV-TR1-verdicts.md](RV-TR1-verdicts.md) |
| Trust 2 (RV-TR2) | `4f24d848` | A: not sound; B: sound with changes | A1 (P1); A2 (P1); A3 (P2); A5 (P2); A6 (P2); A7 (P2); B3 (P2); B4 (P2) | FX-TR2a, FX-TR2b | [RV-TR2-A.md](RV-TR2-A.md), [RV-TR2-B.md](RV-TR2-B.md) (the verdicts are held by the owner) |
| Proofs (RV-PF) | `52c59dee` | A: sound with changes; B: sound with changes | A1 (P2); A2 (P2); A3 (P2); B2 (P2); B3 (P2) | FX-PF (running when this index was written) | [RV-PF-verdicts.md](RV-PF-verdicts.md) |
| Engine (RV-EN) | `9511aa0f` | A: sound with changes; B: sound with changes | A1 (P1); A2 (P1); A3 (P2); A4 (P2); A5 (P2); A6 (P2); A7 (P2); B1 (P2) | FX-ENa, FX-ENb | [RV-EN-A.md](RV-EN-A.md), [RV-EN-B.md](RV-EN-B.md), [RV-EN-verdicts.md](RV-EN-verdicts.md) |
| Scale (RV-SC) | `2afb5fbd` | A: sound with changes; B: sound with changes | A1 (P1); B1 (P1); A2 (P2); B2 (P2); B3 (P2) | FX-SC | [RV-SC-A.md](RV-SC-A.md), [RV-SC-B.md](RV-SC-B.md), [RV-SC-verdicts.md](RV-SC-verdicts.md) |
| Blueprint (RV-BP) | `6588a273` | A: sound with changes; B: sound with changes | A1 (P2); A2 (P2); A3 (P2) | FX-BP, FX-TR2b | [RV-BP-A.md](RV-BP-A.md) (the second report and the verdicts are held by the owner) |
| Theme designer (RV-TH) | `31a5740b` | A: sound with changes | AB1 (P2); AB2 (P2); AB3 (P2) | FX-THa, FX-THb | [RV-TH-AB.md](RV-TH-AB.md), [RV-TH-verdicts.md](RV-TH-verdicts.md) |
| TeX (RV-TX) | `0e2d422a` | A: sound with changes | AB1 (P1); AB2 (P1); AB3 (P2); AB4 (P2) | FX-TX2 | [RV-TX-AB.md](RV-TX-AB.md), [RV-TX-verdicts.md](RV-TX-verdicts.md) |
| Provenance, Library and disk image (RV-PV) | `91db8396` | A: sound with changes | AB1 (P1) | FX-PV | [RV-PV-AB.md](RV-PV-AB.md), [RV-PV-verdicts.md](RV-PV-verdicts.md) |

## The confirmed findings

**RV-FE1** (Feel 1: instrumentation and the parity runner, the VS Code side-by-side harness, scroll kept on resize, the one wheel path, frame pacing, spawn and scheduling classes in C, the Documentation button and the logo):

- AB1 (P2, `c/ideil_spawn.c`): Children inherit every descriptor that is not close-on-exec, and the editor holds such descriptors. Fixed by FX-FE1a.

**RV-FE2** (Feel 2: the split-view layout port and sessions in points, sub-point drawing, pixel scrolling on every surface, smooth scrolling, the large-file edit path and its caches, far jumps, the goal poll):

- A1 (P2, `Ideil/UI/PanelRows.lean`): The panel lists keep the wheel's sub-row offset when the list shrinks, so the first row is drawn cut off. Fixed by FX-FE2.
- B1 (P2, `Ideil/UI/RunLexAhead.lean`): A catch-up answer is adopted by another document with the same path and generation. Fixed by FX-FE2.
- B2 (P2, `Ideil/UI/App/Loop.lean`): A press during a smooth-scroll ease lands on the next frame's row, not the one drawn. Fixed by FX-FE2.

**RV-TR1** (Trust 1: the site server, IDEiL's git calls, toolchain names and globs, web tabs failing closed, logs and input caps, suites independent of elan's default, visible bidirectional and invisible characters, the shown site path):

- A1 (P1, `Ideil/UI/RunWebJump.lean`): Any page in a web tab can put code into the Scratchpad with one press; it takes the focus (from a detached page, the keyboard), shows only the end of the code, and the next Enter runs it. Fixed by FX-TR1.
- A2 (P2, `c/ideil_errlog.c`): S-8 fixed only for a private TMPDIR: in a shared TMPDIR the stderr log opens through a hard link to one of the user's own files. Fixed by FX-TR1.
- A3 (P2, `Ideil/Engine/Supervised.lean`): The 16 MiB line cap silently drops the worker's whole diagnostics push: the editor shows a finished check with stale diagnostics. Fixed by FX-TR1.
- A4 (P2, `scripts/env.sh`): env.sh fails open to elan's proxies, and derives ELAN_HOME from $HOME instead of IDEIL_REAL_HOME as its Python twin does. Fixed by FX-TR1.

**RV-TR2** (Trust 2: workspace trust, the product build, fuzzing, recovery copies and hot exit, deletes and searches around links):

- A1 (P1, `c/ideil_gui_cocoa.m`): App launch runs elan in the opened folder before any trust check. Fixed by FX-TR2b.
- A2 (P1, `Ideil/UI/RunCore.lean`): Quit without a prompt silently loses unsaved buffers whose recovery copy was not written. Fixed by FX-TR2a.
- A3 (P2, `Ideil/UI/RunBackup.lean`): Restoring a copy of a file that exists but no longer reads as text: Save overwrites without asking, or the copy is deleted. Fixed by FX-TR2a.
- A5 (P2, `Ideil/Project/BlueprintCache.lean`): Project Stats input walk (statsInputs) follows links out of the workspace and never ends on a link cycle. Fixed by FX-TR2b.
- A6 (P2, `Ideil/Project/Tree.lean`): Replace in Files rewrites .git files through a link inside the workspace (FX8 default 2, worse than recorded). Fixed by FX-TR2b.
- A7 (P2, `Ideil/Engine/Supervised.lean`): Product still honours environment variables that name programs IDEiL runs (the S-12 class TR9 targets). Fixed by FX-TR2b.
- B3 (P2, `Ideil/UI/RunTreeOps.lean`): Deleting a file with unsaved changes drops them without a word (VS Code warns). Fixed by FX-TR2a.
- B4 (P2, `LeanTests/Fuzz/Project.lean`): The recovery-copy and settings-session fuzz oracles are never reached. Fixed by FX-TR2a.

**RV-PF** (Proofs: the proofs package (security theorems, the general tranche) and the theorems that later packages added or restated - do the statements say what the product does, about the functions the product runs):

- A1 (P2, `proofs/IdeilProofs/Core/Buffer.lean`): Enter/Backspace round-trip theorems are about functions the editor's keys do not run. Fixed by FX-PF (running when this index was written).
- A2 (P2, `proofs/ProofsCheck.lean`): The gate passes a theorem the kernel never checked. Fixed by FX-PF (running when this index was written).
- A3 (P2, `scripts/proofs-check.sh`): The proofs stage reaches elan's proxy after env.sh failed closed (toolchain download). Fixed by FX-PF (running when this index was written).
- B2 (P2, `proofs/IdeilProofs/Project/Recovery.lean`): Recovery-folder theorems are about dirFrom, which the app never calls. Fixed by FX-PF (running when this index was written).
- B3 (P2, `proofs/IdeilProofs/UI/Layout/SplitView.lean`): Split-view 'within limits' theorems assume a start the app does not have. Fixed by FX-PF (running when this index was written).

**RV-EN** (Engine: the external routes (lean-beam on 4.36+, plain lean --server on older toolchains), every request on both, their hardening and messages, elan's default for projects without lean-toolchain, the shared-runtime worker and its fallback):

- A1 (P1, `Ideil/Project/Engines.lean`): The missing route builds the project with IDEiL's own Lean 4.35.0. Fixed by FX-ENa.
- A2 (P1, `Ideil/Project/ElanToolchain.lean`): lean-toolchain reads can freeze or exhaust the editor on the UI thread before trust. Fixed by FX-ENa.
- A3 (P2, `Ideil/Project/Workspace.lean`): The project's own lean-toolchain in elan's short form or naming a channel is reported not installed. Fixed by FX-ENa.
- A4 (P2, `Ideil/Project/Engines.lean`): IDEiL's 4.35.0 projects run `lean` found on PATH. Fixed by FX-ENa.
- A5 (P2, `Ideil/Engine/External.lean`): A stopped worker's fatalError report is lost when two files of a project are open. Fixed by FX-ENb.
- A6 (P2, `Ideil/Engine/External/Nav.lean`): The crash switch-off blames whatever request was in flight, judged on the current file. Fixed by FX-ENb.
- A7 (P2, `Ideil/Engine/External.lean`): Writes to the server have no deadline and share one lock across the op, request, reader and UI threads. Fixed by FX-ENb.
- B1 (P2, `Ideil/Project/Engines.lean`): External server inherits LEAN_SYSROOT/LEAN_WORKER_PATH: a project on another toolchain runs IDEiL's 4.35.0 worker, which builds its imports with the wrong Lean. Fixed by FX-ENa.

**RV-SC** (Scale: elaboration parity, the reused Lake lookup, a worker per open tab, worker memory, project-wide references from .ilean files, search input as typed with streamed results, Go to Symbol in Workspace, leanblueprint folders, math in attribute docstrings):

- A1 (P1, `Ideil/UI/EngineBridge/Ops.lean`): A return to a kept document sends nothing although its worker holds another text. Fixed by FX-SC.
- B1 (P1, `Ideil/UI/EngineBridge/Ops.lean`): Deleted or moved file under a linked folder: its tab's worker is stopped but stays active, and the bar shows ✓. Fixed by FX-SC.
- A2 (P2, `Ideil/UI/EngineBridge/Poll.lean`): Stop Trusting leaves the folder's kept workers running. Fixed by FX-SC.
- B2 (P2, `Ideil/UI/EngineBridge/Ops.lean`): A tab whose engine kind changes keeps its old worker alive, active while shown. Fixed by FX-SC.
- B3 (P2, `Ideil/UI/EngineBridge/Poll.lean`): The restart after a late Lake answer keeps the previous engine's check result. Fixed by FX-SC.

**RV-BP** (Blueprint: the extractor, the site generated from code, statements beside Lean, the generator in the bundle, leanblueprint folders, the Project Stats page):

- A1 (P2, `Ideil/Project/CodeSite.lean`): Generated site written under one cache folder, looked up and freshness-checked under another when the open folder is not the Lake workspace root. Fixed by FX-BP.
- A2 (P2, `Ideil/Project/BlueprintCache.lean`): statsInputs follows symbolic links: leaves the project, never ends on a link cycle, on the UI loop for Verso blueprints. Fixed by FX-TR2b.
- A3 (P2, `Ideil/Project/CodeSite.lean`): Freshness record omits the informal statements' sources: a TeX statement edit leaves the generated site fresh. Fixed by FX-BP.

**RV-TH** (Theme designer: the colour core, rules and recipe, the theme file, the designer in cells and pixels, paint provenance, the Check page, import and export of VS Code themes, the light and dark pair, following the macOS appearance, the terminal colour query, drawn slots, performance):

- AB1 (P2, `Ideil/Term/Input.lean`): An OSC string longer than 65 bytes is typed as keys, its BEL as Ctrl-G. Fixed by FX-THb.
- AB2 (P2, `Ideil/UI/ThemeRecipe.lean`): The proved and unit-tested Fix (fixPairIn) is not the Fix the designer runs. Fixed by FX-THa.
- AB3 (P2, `Ideil/UI/ThemeEditor/Edit.lean`): A pin (or a link to an equal colour) pushes no undo entry; z then reverts the previous edit and drops the pin. Fixed by FX-THa.

**RV-TX** (TeX: LeAnTeX as the only math engine - the editor back end, hovers and the infoview, attribute docstrings, the growing drawing store, glyph advances, the removal of the web-view renderer):

- AB1 (P1, `c/ideil_gui_imgmem.c`): The mask store's byte-cap eviction never ends: the main thread spins forever. Fixed by FX-TX2.
- AB2 (P1, `Ideil/UI/TexMath.lean`): Path masks have no size bound: 24 characters of TeX allocate gigabytes on the frame path. Fixed by FX-TX2.
- AB3 (P2, `Ideil/UI/State/Math.lean`): A tall display formula makes the preview and the infoview allocate rows by its height. Fixed by FX-TX2.
- AB4 (P2, `Ideil/UI/State/Frame.lean`): Pane formulas missing from texCache are laid out from scratch on every frame. Fixed by FX-TX2.

**RV-PV** (Provenance, Library and disk image: checked excerpts and the ratchet, build manifests and Verify This Build, the offline books and the Library page, the disk image's layout writer, art and build script):

- AB1 (P1, `Ideil/Project/BuildVerify.lean`): With a trailing slash, ideil --verify-build skips a changed terminal editor and reports matches. Fixed by FX-PV.

Severity: P1 a defect a user meets in normal use or a safety boundary crossed; P2 a real defect with a
narrower reach; P3 minor. Security matters in IDEiL's own code are also in `docs/research/round7/SECURITY.md`.
