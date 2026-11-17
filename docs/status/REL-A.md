# REL-A: status

Worktree `/Users/eric/Github/IDEIL-wt-rel-a`, branch `wt-rel-a`, from main `049d33aa`; main `26fc2846`
merged in (2026-11-16 21:09 EST).

Gate: `BATCH GATE PASS` on `82158c9f` (main `26fc2846` merged in), 2026-11-16 22:03 EST, with `--frames --manual --proofs`,
the unit suite and the terminal suite (354 tests) as its own tests; not run (qa.sh --quick stages):
auto-blueprint crashdump dmg-build engine-unit fuzz gui-<k> gui-timing provenance pty unit unit-timing. Two
earlier runs: the first failed on docs-coverage (two plain `README.md` spans in the blueprint guide once the
file existed; reworded), the second passed before the non-author re-check's fixes.

Also run on the branch: `bash scripts/qa.sh --quick` once (every stage ok but `gui-2`, one check: the
manifest compiled into `Ideil/Project/Scaffold.lean` was stale after the merged pin change, since Lake does not
rebuild a module for a file it includes; with that module rebuilt the unit and the shard pass, 1,596 checks);
the engine unit tests (683 passed); `proofs-check.sh` (186 theorems); `generator-build.sh`; `docs-build.sh`
(540 pages); `bundle-app.sh --no-docs --no-generator` and `bundle-app.sh --no-books`; the README's build and
bundle commands in a clean clone with the pinned packages and `vendor/lean4lean` placed from this machine
(nothing fetched). A non-author re-check (Sonnet) read the change; its findings are fixed or listed in the
hand-back.

Not run: `accept.sh`, the GUI smoke flows, `scripts/bootstrap.sh` and any `--fetch` (they download), a second
`qa.sh --quick` after the last fixes (the gate above ran instead).

| Item | State |
|---|---|
| 1 Comments and documents describe what IDEiL does | done: the listed places and the batch's own search of the trees that stay |
| 2 Neutral paths and wording | done: `docs/style_guide.png` removed with its ledger row; the `git_log` terminal fixture recorded in a sample repository the generator makes (`scripts/gen-vt-fixtures.py` `sample_repo`); sample paths in `LeanTests/SameFileRegressions.lean`, `LeanTests/Unit.lean`, `scripts/brand-check.sh`; "the user" in scripts, test tools and documents; the manual's shots are taken on a volume named `Home` (`scripts/docs-shots.sh`), the trust and Library shots regenerated; all 30 shots viewed |
| 3 The Library's catalogue | done: kinds `get`, `included`, `link`; a link-only item shows its title, authors and address (`Library.facts`, `Library.status`); tests, the manual and FEATURES follow |
| 4 Licence notes | done: the Apache appendix as the template has it (both copies); the theme extractor's fixture is a hand-written stand-in; THIRD-PARTY names the Code - OSS sources first; the KaTeX reference's source note; one line for the blueprint fixture pages; the header checks' wording |
| 5 README | done: `README.md`, with its ledger row |
| 6 Product source comments | done: marker comments and work ids out of `Ideil/`, `c/`, `mac/`, `lakefile.lean` |

Not touched, for the batch that restructures the documents: `docs/decisions`, existing files of `docs/status`,
`docs/qa`, `docs/review`, `docs/research`, plans and reports; the pointers to them in code; test check names;
the marker comments of `docs/THIRD-PARTY.md`; the three workflow sentences of `docs/QA-GUI.md` that name the
owner; the rows of `scripts/brand-allow.txt` for dropped folders.
