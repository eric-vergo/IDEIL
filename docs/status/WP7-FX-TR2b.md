# WP7-FX-TR2b status: trust and the file-system walks (review RV-TR2's findings outside recovery)

Branch `wt-fx-tr2b` in `../IDEIL-wt-fx-tr2b`, from `5557c9f1`. Model: Opus. Preconditions TR6, TR9, FX8,
BP4: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-TR2-*`.

## Plan

1. A5: `BlueprintCache.statsInputs` through the workspace scan's rules (one shared walker), the
   blueprint build's fingerprint off the UI loop; one place for every tree walk of the product and a
   static check (`scripts/walk-check.py`) with an allow-list and reasons; every walk listed.
2. A6: never list or write a file whose real path is under the root's `.git`.
3. A1: `c/ideil_gui_cocoa.m` never asks elan in the document's folder (lines removed only); a
   launch test with a stub `lean` under a scratch `ELAN_HOME`; the site added to TR6's list.
4. A7/B6: `IDEIL_WORKER_EXE`, `IDEIL_GUI_BIN`, `IDEIL_BLUEPRINT_GENERATOR`, `IDEIL_TRUST` read
   through `Ideil.Rt.TestHooks` (test build only); product check names; SECURITY S-12 text.
5. Minor: A8 trust line format, A9 git subject by physical parents, A10 descriptor-based removal,
   A11/B8 terminal title, B9 shared path helpers, B10 trust docstrings and the fail-open default.
6. A4 note: one sentence in the trust prompt that the trust covers the folders below.
7. Light gate; main merged; status and Docs to write.

## Steps

- [x] 1. A5 and the walker: reproduced (statsInputs listed `out/Secret.lean` and `self/...` to the
      link limit; `a -> .`, `b -> .` never ended). `Tree.walkWith` is the one walk; statsInputs,
      pageHashes, BlueprintAnchors.pages, Ilean.walk/walkLean, DefaultTarget.modulesBelow and
      walkCapped go through it; the blueprint build's start runs on its own thread
      (`bpStarting`, reported as building). `scripts/walk-check.py` (qa stage `walk`) names every
      listing site. Tests: `LeanTests/TreeWalks.lean` (`IDEIL_WALKS_ONLY=1`).
- [x] 2. A6: reproduced (`x/HEAD` listed, `.git/HEAD` became `ref: refs/heads/otherother`).
      `walkEntry` skips a link into `.git`; `replaceOnDisk` refuses such real paths; proofs updated.
- [x] 3. A1: reproduced with `t1b.sh launch-elan` on the unfixed binary (stub `lean` ran in the
      folder with `--print-prefix`); fixed by removing lines; SECURITY S-16.
- [x] 4. A7/B6: four hooks; product-check 23 names; engine suite's missing-worker check without
      the variable; SECURITY S-12 corrected; S-17 for A6.
- [x] 5. Minor findings, each reproduced first (scratch `lake env lean` evaluation): A8 (the store
      recorded `/Users` for `/tmp/evil\n/Users`, the sibling for a trailing blank, nothing for `/`),
      A9 (gitSubject returned the link's path), A10 (planted path-based removal: 3997 files outside
      deleted in one run of three), A11 (U+202E and U+009C passed to the title). B9: `Core.Path.within`
      shared by `isUnder`, `Serve.inside`, `Tree.insideReal`; `ConfigDir.canonicalPath` for trust.
      B10: docstrings, `TrustMode.of`'s `offAllowed` defaults to false. Tests:
      `LeanTests/TrustRecords.lean`, `TreeWalks` section 4.
- [x] 6. A4: the prompt says "Trusting a folder also trusts every folder inside it." (folders only).
- [x] 7. Gate, merge: main (`1e100b1b`) merged (conflicts in the lakefile's test table and BUGS.md:
      both sides kept); the walk gate names the recovery listing main added. Light gate after the
      merge: `lake build --wfail` (default targets, ideil-test, ideil-gui-test, ideil-engine-test,
      ideil-fuzz, ideil, ideil-gui, ideil-product, ideil-gui-product, ideil-engine): PASS;
      `IDEIL_FXTR2B_ONLY=1 ideil-gui-test` 445/0; `ideil-test` 1078/0; engine lane misc 36/0;
      scenarios 97, 112, FX5_delete_link(_trash_failed), FX8_delete_retry, 66, 32, 39, 89, 96: OK;
      pty test_b1, test_b8, test_s5: OK; GUI flows (hidden) t1b launch-elan, library, fresh,
      blueprint_fresh, sorry_tracker: PASS; style, brand, purity, layer, local_headers,
      trust-suites, toolchain-suites, walk-check (+selftest), product-check static (+selftest),
      proofs-check: PASS.

Pre-existing failures on main (also with main's own built `ideil-gui`, 23:17): gui-smoke
`blueprint_build` (step 9: the Cancel click at cell 30,29 no longer hits the Build panel's Cancel,
which is in the panel's header now) and `t1b.sh trust` (`tr6_trust_restricted` step 30: "blueprint
builds are off" not on screen after Blueprint Build in a Markdown preview tab).

## Docs to write

- Guide, Environment (`manual/Manual/Guide/Environment.lean` lines ~88, 209, 234, 256, 311):
  `IDEIL_WORKER_EXE`, `IDEIL_BLUEPRINT_GENERATOR`, `IDEIL_GUI_BIN` and `IDEIL_TRUST` (file and `off`)
  are test-build hooks; the shipped app and `ideil-engine` ignore them (worker beside IDEiL; the
  app's or the project's generator; viewer beside or the installed app; the settings folder's trust
  file). FEATURES rows for these variables (`docs/FEATURES.md` lines ~748, 813, 847) say "test hook".
- Guide, trust (the prompt): for a folder the prompt now has the line "Trusting a folder also trusts
  every folder inside it."; Trust fails with "Could not record the trust: no trust file is set, it
  cannot be written, or the folder's name holds a line break, a control character or a blank at its
  end"; the message for trust switched off is "Workspace trust is off (a test run): everything runs".
- Guide, Files / search (`Guide/Files.lean`): Go to File, Find and Replace in Files never list,
  search or rewrite a file in the repository's `.git`, also through a symbolic link; links into
  `.lake` are still followed. FEATURES row: "Replace in Files never writes .git through a link" —
  test `TreeWalks: Replace in Files: .git/HEAD and .git/config byte-identical`.
- Guide, Explorer delete: a permanent delete refuses folders nested more than 100 levels deep (the
  error names the deleted folder).
- Architecture, Project (`Architecture/Project.lean` ~182, the walk text): `Tree.walkWith` is the one
  tree walk (`WalkRules`, `WalkLinks` inside/files/none, `walkEntryWith`, `underGit`,
  `depthFirstLt`); every recursive walk goes through it; `scripts/walk-check.py` (qa stage `walk`)
  names every listing site; table of walks in `docs/decisions/WP7-FX-TR2b-walks-and-hooks.md`.
  `walkEntry` skips links into `.git`. `ConfigDir.canonicalPath` is the canonical spelling of a path
  that may not exist; `Core.Path.within` the one textual inside test.
- Architecture, Sites/Blueprint (`Architecture/Sites.lean` ~427, 482): the generator and viewer
  variables are test hooks; `statsInputs` follows no link and is capped (20000 files, 12 levels);
  `pageHashes` and `BlueprintAnchors.pages` read no linked page outside the site; Blueprint: Build's
  fingerprint runs on its own thread (`Shared.bpStarting`, `Local.bpWasStarting`).
- Architecture, Engine (`Architecture/Engine.lean` ~330): "`IDEIL_WORKER_EXE` names a worker program
  of one's own" is test build only now.
- Architecture, Gui (`Architecture/Gui.lean` ~254): the app's start-up no longer asks elan for the
  prefix in the document's folder; it puts IDEiL's own toolchain's `bin` on `PATH` when installed
  and runs nothing.
- Architecture, Rt (`Architecture/Rt.lean`): `removeAll` is `c/ideil_rmtree.c` (descriptor-relative,
  100 levels); new C file in the Non-Lean list (the generated chapter is already regenerated).
- Architecture, UI state / trust: `TrustStore.recordable`, `lineOf` (`/` recorded as `/`);
  `TrustMode.of`'s `offAllowed` defaults to false; `Trust.gitSubject` walks the real path's parents;
  `TestHooks.Hook` has `workerExe`, `guiBin`, `blueprintGenerator`, `trust`; `active` counts the
  trust hook only when `off`.
- Terminal title (`Api/Ideil/Term/Ansi.lean`, Guide on the terminal UI): `osc2` goes through
  `Screen.safeText` (markers for bidirectional and invisible characters, controls as spaces).
- API pages: new public declarations `Tree.walkWith`, `WalkRules`, `WalkLinks`, `walkEntryWith`,
  `underGit`, `depthFirstLt`, `Core.Path.within`, `ConfigDir.canonicalPath`, `TrustStore.lineOf`,
  `TrustStore.recordable`, `Rt.IO.sysRemoveTree`, `Shared.bpStarting`, `Local.bpWasStarting`, the
  four `Hook` constructors; `Rt.IO.removeAll` is no longer `partial`; `Ilean.walk`/`walkLean` lost
  their `rel` parameter; `BlueprintAnchors.pages` lost its `rel` parameter
  (`bash scripts/api-coverage.sh --update`).
- FEATURES rows: the walk gate (`scripts/walk-check.py --selftest`); the start-up never runs elan in
  the opened folder (`tests/gui/t1b.sh launch-elan`).
- Screenshots: the trust prompt's dialog has one more line for folders (any screenshot of it).
