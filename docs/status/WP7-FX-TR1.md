# WP7-FX-TR1 status: fixes from the Trust 1 review

Branch `wt-fx-tr1` in `../IDEIL-wt-fx-tr1`, from `2afb5fbd`. Model: Opus. Preconditions TR3, LB1,
FX-BP, FX-TR2c: merged (`/tmp/ideil-merged/`). Record: `/tmp/ideil-review/RV-TR1-result.json`,
`RV-TR1-A.md`, `RV-TR1-B.md`, `RV-TR1-verdicts.md`. Decision: `docs/decisions/WP7-FX-TR1-page-trust.md`.
Bug rows: `docs/qa/BUGS.md` RV-TR1-*.

## Steps

- [x] 1. A1: `WebSource` (book / own site / elsewhere) decides a page's links; the Scratchpad keeps a
      page's code inert (`fromPage`: shown from its start with its lines, Enter refuses, Run runs, no
      recovery copy); a fill moves no focus and raises no window. Reducer tests
      (`LeanTests/WebLinkSource.lean`, 64 checks), `Books`, `WebGate`, `B8Web`, FX4's
      `WebJumpTrust` updated; hidden GUI flows `t1b.sh books` (fixture served as the bundled
      Reference; a detached fill raises no window: no `go 1 main` in the log) and the new
      `t1b_books_refused` (a file's link refused); `gate`, `ownsrc`, `gesture` now serve their pages
      through the documentation server (a file's links no longer act).
- [x] 2. B5, A8: the delegate (Objective-C, lines removed only) hands every navigation to another
      origin and every new window to Lean; `WebScheme` decides; Open in Browser http(s) only.
- [x] 3. A3: `Worker.capMessages`; `Supervised.lostMessagesDiag`. Engine test `bigMessageTests`
      (17.5 MB `#eval`, then a type error; a scratch answer of that size).
- [x] 4. A4, B8: `env.sh` and `home_isolate.pin_toolchain` fail closed; rule F probes it (and fails on
      the old set-up); the elan-default proof with the network denied (`--probe` PASS).
- [x] 5. A2, B3: `c/ideil_errlog.c` private folder, `O_EXCL`, fresh name; two pty tests, the shared-tmp
      test cleans its log.
- [x] 6. A5, A6: `Git.callEnv`; `RepoHardening` part 5.
- [x] 7. A9, A12, B11, A11: the server; `ServeHardening` part 5. B7 not done (below).
- [x] 8. A10, B4, B6: the viewer's address on its standard input; `test_b8.py`.
- [x] 9. B9 (theorems restated), `WebSource` theorems, B10 (`chunksOf`), A7 (the rest of the zero-width
      characters).
- [x] 10. Main (`cfbcbcad`) merged (BUGS.md: both blocks kept). Light gate after the merge:
      `lake build --wfail` (default targets) and `ideil ideil-gui ideil-test ideil-gui-test
      ideil-engine-test ideil-engine ideil-fuzz ideil-product ideil-gui-product` green; stub units
      (20 modules) 771/0; `ideil-test` 1081/0; `ideil-engine-test --scratch` 34/0; fuzz (11 targets)
      PASS; pty `test_qa2`, `test_b8`, `test_crash` StderrLog and NoSettings 16 OK; hidden GUI flows
      `t1b.sh books gate ownsrc gesture web lean policy` PASS; `gui-smoke --flow` web_view, a3_web,
      web_tab, web_fail, split_blueprint, open_docs, scratchpad PASS; style, brand, purity, layer,
      local_headers, trust-suites, toolchain-suites (+ self-test), proofs-check, elan-default
      `--probe`, product-check static PASS.

## Not done

- **B7** (the flood half of S-6 has no committed test): a reliable test needs one call that floods the
  C queue and then queues a press and a jump (a page's own navigations reach the queue through IPC, so a
  scripted flood can be drained between pushes). That is a new test-build C entry in
  `c/ideil_gui_testhooks.c` with its stand-in in `c/ideil_gui_nohooks.c`, a binding and a script step.
  Left for a follow-up package.
- **A9** is not produced in a test (an accept loop out of descriptors would take the test process's
  descriptors too).

## Docs to write

- Guide, web tabs (`manual/Manual/Guide/…` web tab section): which pages' links act — Open in
  Scratchpad only on the bundled books' pages (Help ▸ Documentation, the Library's Open); `lean:decl`,
  `lean:source` and IDEiL's source links on IDEiL's own pages (manual, books, blueprint and generated
  sites); none on internet pages or files, with the message "Only IDEiL's own pages (its manual and
  books, a blueprint site) can open files: this page's link was ignored" / "Only the books that come
  with IDEiL can put code into the Scratchpad: this page's link was ignored".
- Guide, web tabs: links to other sites, a page's script or refresh going to another site, and new
  windows open the browser after a press in the page (http, https, mailto); other schemes are refused
  ("Not opened: a vnc: address (only http, https and mailto addresses are opened outside IDEiL)"); a
  page's navigation to another scheme is refused and the tab shows its page again ("The page tried to
  load a … address in the tab; only http and https pages load there"); a redirect of the address the user
  opened is followed; a local file may link to other local files; Open in Browser opens http(s) only.
- Guide, Scratchpad (Open in Scratchpad): the fill keeps the focus where it was and raises no window; the
  body shows "Code from a page: press Run to run it (Enter does not; once edited it is yours)" and the
  code's lines; Enter answers "This code came from a page: press Run in the Scratchpad to run it (or edit
  it first)"; Run beside a book runs in the Lean file of the other group and focuses it; the message after
  a fill is "The code is in the Scratchpad: press its Run button to run it in the active Lean file"; a
  page's code gets no recovery copy.
- `manual/Manual/Architecture/Sites.lean:551` says "Enter runs it after the last command of the Lean file
  beside the book": now the Run button runs it, Enter does not (and the fill no longer moves to the Lean
  file's group).
- Architecture, web tabs (`Sites.lean` or the web chapter): `Ideil.UI.WebSource` (`of`, `allows`),
  `WebScheme` (`verdict`, `navOk`, `outsideOk`), `WebTab.navTo` and `WebTab.loading`,
  `SiteState.docsBooks` (from `AppMsg.docsServed`'s new `books`), the delegate's change (every
  navigation to another origin and every new window reported as `open`), the viewer's
  `jump\t1\t<link>\t<page>\t<next>` line and `--viewer -` with the address on standard input.
- Architecture, Scratchpad: `ScratchState.fromPage`, `setPageInput`, `edited`, `pageRows`;
  `State.scratchFillFromPage`, `showScratchPanel`; `scratchRun`'s group switch; `copyPlan` skips a page's
  code.
- Architecture, engine (`Engine` chapter): the worker cuts message text (`Worker.msgMaxBytes` 256 KiB,
  `pushMaxBytes` 2 MiB, `msgTailBytes`, the "… [n more bytes of this message not shown: N in all]"
  line) in diagnostics pushes and scratch answers; a line cut at the parent's 16 MiB cap shows
  `Supervised.lostMessagesDiag` as the file's diagnostics.
- Architecture, sites (`Sites.lean`, the server section): `X-Content-Type-Options: nosniff` on every
  response; the head's end found in its bytes (`maxHeadBytes`, `answerHead`: 400 for a head that is not
  UTF-8, 431 past 64 KiB); the accept loop's retry after an error and `start` / `get?` replacing a
  finished loop.
- Architecture, git (`Git` chapter): `Git.callEnv` (`GIT_LITERAL_PATHSPECS=1`, `envCleared`) for every
  call, the Library's too.
- Architecture, logs (TR4's chapter): the stderr log in the private per-user folder only, created with
  `O_EXCL`, `-<pid>-<k>.log` when the name is taken; `Launch.processFilePid?` reads that form.
- Architecture, invisible characters (TR14's chapter): the set now includes U+180B–U+180F,
  U+206A–U+206F, U+FE00–U+FE0F, U+E0100–U+E01EF; `describe` writes `U+E0100` (no leading zero).
- Testing chapter / QA-GUI: the suites' set-up fails closed when the pinned toolchain is missing
  (env.sh status 1, the twin's RuntimeError, elan's proxies off PATH); ELAN_HOME defaults to
  IDEIL_REAL_HOME's; the elan-default proof denies the network; rule F's new probes.
- Proved Properties: regenerated (`guardedArgs_filters`, `guardedArgs_textconv` restated;
  `allows_scratch_book`, `allows_elsewhere` new; `isFlagged_iff` with the new set). The chapter is
  generated: no hand edit.
- FEATURES rows: "Open in Scratchpad only from the bundled books; a page's code runs only from Run" —
  `LeanTests/WebLinkSource.lean`, `tests/gui/t1b.sh books`; "page links by where the page comes from" —
  `LeanTests/WebLinkSource.lean`; "page addresses: http(s)/mailto outside, refused schemes" —
  `LeanTests/WebLinkSource.lean`; "large engine messages cut, never lost" — `ideil-engine-test --scratch`;
  "git paths literal" — `LeanTests/RepoHardening.lean`.
- SECURITY.md (round 7): S-5 / S-6 rows gain RV-TR1-A1, B5, A8 as fixed in FX-TR1; S-8 (the log) gains
  RV-TR1-A2; S-3 gains B11, A11; S-4 gains A5, A6 and the restated theorems.
- Screenshots: the Scratchpad after a book's fill now shows the page head and the code's lines (any shot
  of the books flow or the guide's Scratchpad picture after a fill is stale).
