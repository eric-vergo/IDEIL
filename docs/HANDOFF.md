# Handoff: the start of round 8

The resume point for the next session. Read this file, then [`docs/NIGHT-REPORT-7.md`](NIGHT-REPORT-7.md) (what
round 7 delivered, what is not done or not verified, the owner's hand checks), [`docs/AGENT-RULES.md`](AGENT-RULES.md)
(the standing rules), [`docs/PLAN-7.md`](PLAN-7.md) decision 104 and section 3.14 (round 8's rules and its first
items), [`docs/TIME-SPENT-ROUND-7.md`](TIME-SPENT-ROUND-7.md) (its recommendations) and
[`docs/qa/round8/OWNER-LIST.md`](qa/round8/OWNER-LIST.md) (the defaults that wait for the owner). Earlier rounds'
hand-offs are in git history and in their night reports (`docs/NIGHT-REPORT*.md`).

## The state of main

- Branch `claude/ideil-research-scope-az6yia`. Round 7 closed with CL2 (`docs/status/WP7-CL2.md`); 145 packages of
  round 7 merged before it (markers in `/tmp/ideil-merged/`, wiped by a restart). The final acceptance run
  (`docs/qa/round8/accept/`, run 2 on `b15e8c45`) passed 22 of 24 checks; both failures were one stale fixture,
  fixed by CL2, after which the whole GUI smoke suite passed.
- Two builds of one tree: the product (`lake build ideil-product ideil-gui-product`, what `scripts/bundle-app.sh`
  ships, no test hooks) and the test build (`lake build ideil ideil-gui`) the suites run on.
- Pins: Lean `v4.35.0` (`lean-toolchain`); LeAnTeX `9badbe4c` in the root, `manual/` and `proofs/` manifests (the
  owner's public repository; agents never fetch it, they clone it from the main checkout's
  `.lake/packages/leantex`); PILean `372f5dee` in the root, `manual/` and `proofs/` manifests (the owner's
  public repository, used at build time by `ideil-art`; cloned from the main checkout's `.lake/packages/pilean`); the forks verso `ea2e2ab3` (`sbs`), subverso `f53c070f` (branch `release/verso-v4.35.0`, not on the
  fork's `main`), verso-blueprint `b2399ad3` (the trunk `v4.35.0` with pull requests #5 to #10 of `eric-vergo/verso-blueprint`: a kernel replay of the project's compiled modules behind every "proved" and check mark of a site, build-time math with MathML, wrapping and per-page glyphs, the prelude table and KaTeX script on every page, the exact wording of what was checked with informal text shown by source, and the formulas of node views and of code-site statements typeset at build time and kept in the graph page's templates), with its dependency `leantex` at IDEiL's own pin; Mathlib `v4.35.0` (`56a00585`) in the test projects.
- `/Applications/IDEiL.app` is round 6's install; round 7 installed nothing (installs on the owner's request:
  `bash scripts/bundle-app.sh --dmg --install`).
- Checks at the end: unit 1,083; GUI stub 5,849 in four shards plus 74 timing units; engine unit modes 680; terminal
  suite 326 tests; engine suite 457; 152 theorems in 33 modules; the manual 514 pages; FEATURES 1,013 rows.

## One command each

```sh
cd /Users/eric/Github/IDEIL && source scripts/env.sh
bash scripts/accept.sh                 # everything, both builds (never under nohup or a detached &)
bash scripts/qa.sh --quick             # the sentinel's gate on main
bash scripts/bundle-app.sh --dmg       # dist/IDEiL.app and dist/IDEiL-0.0.1-arm64.dmg (the product build)
bash scripts/proofs-check.sh           # the proofs package, replayed by the pinned toolchain's kernel checker
```

## After a reboot: the fixtures

A restart wipes `/tmp`. Before any suite that needs them, check the marker `/tmp/ideil-testprojects.ready` and
rebuild what is missing. Nothing below is a large download; stop a step that starts fetching more than a few MiB.
`<session>` below is the overseer's session folder,
`~/.claude/projects/-Users-eric-Github-IDEIL/1b450261-e415-4fa5-af49-8e03106044a4` (read and copy only).

1. **The three test projects** `/tmp/rok5`, `/tmp/noper5`, `/tmp/ideil-preflight-mathlib`: the offline-friendly
   recipe in `docs/PLAN-6.md` "Test projects" (corrected in round 7: check each fork clone out at its pin before
   `lake update`, and set its remote URL to the lakefile's, or Lake clones it again; the pins are in that section's
   table). The sources are the owner's Rokicki checkout's `.lake/packages` and the fork clones, read or
   APFS-cloned only.
2. **The scale fixture** `/tmp/pnt7` (PrimeNumberTheoremAnd at `938912b`): `docs/research/round7/SCALE-PNT.md` §1. Its
   three small package fetches (PrimeCert, leancert, LeanArchitect: about 10 MB) need the owner's word first.
3. **The built Language Reference** (the bundle's offline book) is not rebuilt (decision 102): an APFS copy of the
   kept build, `mkdir -p /tmp/lb2-books/site && cp -c -R <session>/keep/lb2-books/site/reference /tmp/lb2-books/site/`,
   then `IDEIL_BOOKS_DIR=/tmp/lb2-books` for `bundle-app.sh` (its default is `.lake/books`). The `keep/` folder is
   outside the repository and not guaranteed to last; without it, rebuild the Reference with `scripts/books-build.sh`
   at its pinned source, which downloads that source (a 30 MiB shallow clone of leanprover/reference-manual at
   v4.35.0) and needs the owner's permission first.
   The kept copy was rebuilt at pins verso `ea2e2ab3`, subverso `f53c070f`, VersoBlueprint `10e889c1`,
   LeAnTeX `9badbe4c`, with the Reference at `54e83e8e` and Lean 4.35.0 (fingerprint `29d1a9f5`; 235 pages, 864
   files, 163128 KiB). It was produced by `books-build.sh --fetch reference` (offline after the fetch; the
   packages are the manual's own clones) with `IDEIL_BOOKS_DIR=/tmp/lb2-books-new`, then only `site/reference` was
   kept. `books-build.sh --fingerprint reference` prints the fingerprint the copy must carry (its
   `site/reference/.fingerprint`); the books-build fingerprint covers the Reference's pin, the manual's verso and
   subverso revisions, `lean-toolchain`, `scripts/books-build.sh`, `manual/BookLinks.lean`,
   `Ideil/Project/BookLinks.lean`, `Ideil/Core/Url.lean` and `Ideil/UI/Scratch.lean`, so a move of the subverso pin
   (or of verso) makes the script refuse the kept copy and rebuild it. A pin move whose book output cannot change
   may instead stamp the new fingerprint into the kept copy's `.fingerprint` after comparing a rebuilt site with it
   (the rebuild at subverso `f53c070f` was byte-identical to the one at `7202fb62`, apart from the stamp).
4. **The generator's three sources** that live nowhere else on the machine (`lean_vir`, `proofwidgets`,
   `verso-slides` at the generator's pins) are kept in `<session>/keep/generator-sources/` (outside the repository,
   not guaranteed to last; they are also part of a rebuilt `/tmp/rok5`, by the test-project recipe in
   `docs/PLAN-6.md`, so rebuild that if the folder is gone): point
   `IDEIL_GENERATOR_SOURCES` (colon-separated folders of checkouts) at a copy of that folder for
   `scripts/generator-build.sh` and `bundle-app.sh`; without them the bundle needs `--no-generator`.
5. **The gate-slot helper** is `scripts/gate-slot.py` in the repository (nothing to restore).
6. **The VS Code test copy** (`/tmp/ideil-vscode`) is not re-created (decision 103): it is a download the owner
   allows; the parity runner reads VS Code's recorded figures (`docs/qa/round8/parity/VSCODE.md`).

Then `touch /tmp/ideil-testprojects.ready`.

## The rules round 8 starts from

- **Decision 104** (2026-11-14 13:30): three Opus agents at once, each with one Sonnet subagent; an agent takes
  several tasks per batch, with one gate at the end of a batch (the build with warnings as errors, its own tests,
  the fast static checks), none per task; the owner starts round 8 after round 7 completes.
- **The time analysis's recommendations** (`docs/TIME-SPENT-ROUND-7.md` section 10): every agent counted against
  the cap; the light gate from the first package; reviews and QA beside the packages as soon as a track is
  complete; a sentinel on main every three or four landings (one run at a time, Sonnet); no re-gate after a clean
  merge; generated registries instead of appended lists (the test registry, `LeanTests/Gui.lean`, the ledgers);
  one documentation rule; gates load-proof before the round starts; a token budget tracked beside the agent count.
- **`docs/AGENT-RULES.md`** as it stands (the worktree set-up, the gates, the shared-machine rules, the "Never"
  list). Added by CL2 and documented in `docs/QA-GUI.md` and the testing chapter: the GUI flow gate refuses a pinned
  line number of IDEiL's own source (the runner computes the line); a test that crashes its own child on purpose
  starts it under `crashpad_off.QuietCrashes` (`App(quiet_crash=True)` in the terminal harness) and never uses an
  app bundle such as Python as that child.
- Unchanged and never relaxed: never restart, shut down, log out or sleep the machine; hidden instances, real input
  only through the guarded tools under the GUI lock; never touch the owner's settings, installed app, editor or
  other checkouts; never kill by a name pattern; nothing about weaknesses in other people's software in any file;
  no downloads or installs without the owner's word; no time estimates.

## First items of round 8

1. **The fork pull requests, inside the owner's forks only** (never against upstream): agents prepare every `sbs`
   change of subverso, verso and verso-blueprint as reviewable branches and open the pull requests in
   `eric-vergo/<fork>`. To settle with the owner first, through the choice UI: the target (fork `main` or `sbs`),
   one pull request per feature or per fork, squash or merge, whether fork `main` is first synced with upstream.
   Matters under embargo stay out of every pull request until the owner clears them (the forks are public).
2. **The blueprint UI's polishing items**, on that clean base.
3. **The five packages moved by decision 100**, their briefs kept: PV2, CL1, TX7, LB4, BP6.
4. **Performance**: the whole-frame keystroke with the chrome on (about 10.7 ms on a small file against 8; a quarter
   of the Lean side is the named-targets file written on every changed frame, in the product too); typing on a
   2,000,000-character line (about 29 ms a key: the stub phases of a frame under the timing lock, 28.6-30.5 ms; not measured in the running app); the first key of an undo step in a 500,001-line file (11–13 ms);
   the parity rows reported as misses (M3 medians and woken input, M5, M6 at the file's start, M9, M10, M11 on small
   files); the theme designer's `z` after `m`, `s` to a new scene and a job's answer frame in the real app.
5. **The rest of SC1** on a quiet machine (`docs/qa/round8/PASS-SC1.md` lists what was not re-measured) and the
   other quiet-machine items below.
6. **The owner's list** (`docs/qa/round8/OWNER-LIST.md`) and the hand checks of `docs/NIGHT-REPORT-7.md` (g): the
   owner answers; the changes become packages.

## Carried to round 8

Open items collected during round 7 that no package closed (the same list is in `docs/PLAN-7.md` section 3.14):

- **Math**: a project's own TeX prelude for the editor, hovers and the infoview (136 of the 146 formulas the preview
  rejects in the two test blueprints use the project's macros; bounds and trust apply); the math scanner pairing
  `$` across a closing `$` after a space or a line break and reading code in comments; a large negative kern capped
  from below in LeAnTeX; the Markdown preview re-laying its rows every frame while its width differs by one column
  from the text area's.
- **Theme**: 17 colour slots wait for features IDEiL lacks (`docs/decisions/WP7-TH12-undrawn-slots.md`); the
  designer's slow frames in the real app.
- **Quitting at log-out**: a proper answer to macOS's quit request needs a few lines of Objective-C; a pressed
  `mailto:` link reloads the tab's page first (a one-condition Objective-C change): both the owner's call under the
  no-new-Objective-C rule.
- **Proofs**: `putSorted` sorted, `link?` acyclic, `translate` composition up to "draws the same", the split view's
  resize and sash rules; every response of the site server carries the content policy.
- **Verify This Build**: per-file hashes of the manual so the changed page is named; what a match should claim with
  a Developer ID signature (the release audit).
- **Search and navigation**: Find in Files as you type and a 200 ms wait in workspace symbols (VS Code's defaults;
  in the owner's list); a locale-aware tie-break; Go to File on a file open in the other group (VS Code opens it in
  the active group); build output shown at once rather than on the next background frame.
- **Feel, observed without a VS Code record**: Page Down from the top moves the view one row; a maximised panel
  keeps its height when the window grows; the infoview's width changes by a few points across zoom levels; config
  saves cost about 10 ms each on the main thread (move them to a job); the OUTLINE section's wheel position is
  global, not per document.
- **Blueprint**: the memory a regeneration of a large generated site costs (the server reads a requested file whole
  and copies it; the graph page fetches its data again); a `vbp` crash seen in a crash report during the Blueprint
  QA's runs, to be traced to its input; fork follow-ups (the contents backdrop's click bound from the page's script
  file, since the content policy blocks the inline handler; a `vbp code-site` option for the reason a headline was
  not compared).
- **Open defects left by FX13**: a press on the infoview's "All messages" heading in the GUI (not reproduced in 17
  runs since), the find widget past a narrow group, a press on the status bar's middle not closing an input prompt.
- **Tests**: on a quiet machine, TH18's timing rows, the 50,000-line first frame, FX16b's embed row, FX7's keys
  during the background lexing; the crash reports that children IDEiL starts itself still leave in the owner's
  DiagnosticReports during the suites (a test-build switch in the C spawn would let a test's own handler answer
  them); the research probes under `docs/research/round7/c/probe/` have 15 style violations (move them out of the
  repository or fix them).
- **The forks' own tests**: two `SorryImport` tests of verso-blueprint need GNU coreutils and bash 4 or later first
  on `PATH`.

## Where everything is

Plan `docs/PLAN-7.md`; status `docs/status/WP7-*.md`; decisions `docs/decisions/WP7-*.md`; reviews
`docs/review/round7/`; QA `docs/qa/round8/` (passes, acceptance, parity, SC1, the owner's list, the time tables);
bugs `docs/qa/BUGS.md`; security of IDEiL's own code `docs/research/round7/SECURITY.md`, `HARDENING.md`; features
`docs/FEATURES.md`; the manual `manual/` (also in the app: Help ▸ Documentation), its Architecture part the code map;
GUI testing `docs/QA-GUI.md`; non-Lean files `docs/PURITY.md`; third-party code `docs/THIRD-PARTY.md`.
