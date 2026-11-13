# WP7-PV1 status: excerpts from compiled modules and checked roles, behind a ratchet gate

Branch `wt-pv1` in `../IDEIL-wt-pv1`, from `e5c2be6d`. Model: Opus.

## Plan

1. Probe: SubVerso's `highlighted` facet on an IDEiL module from the manual's workspace (where the JSON
   lands, what one item's text looks like against the source).
2. `{declSource N}` / `{declSig N}` (excerpts with hovers; signature-only and fields-only elisions), built
   from the facet's JSON, checked against the source file at every docs build.
3. Checked roles `{file}`, `{env}`, `{cfun}`.
4. `scripts/docs-build.sh`: build the facets the manual needs before its build; rebuild the chapters that
   quote a module whose JSON changed.
5. The ratchet: a report of plain spans that could be roles, committed per-chapter counts, a self-test.
6. Evidence: a renamed declaration, file, variable and C function each fail the docs build; the ratchet
   self-test; a chapter showing the new elements.
7. Docs (Architecture chapter on the manual, Meta module docs), ledgers, gates; main merged;
   `qa.sh --quick`.

## Steps

- [x] 1. Probe: `lake build +Ideil.Core.Buffer:highlighted` in `manual/` works (2.2 s; JSON in
      `manual/.lake/build/highlighted/`); a command's code carries the blank lines before it
- [x] 2-3. `manual/Manual/Meta/{Checks,Roles,Excerpt}.lean` (`4e70c216`)
- [x] 4. `scripts/docs-build.sh`: `highlight` (facets, wanted list, retry), `checks_stamp` and trace
      removal for pages with checked roles, `role_checks` (`manual/tests/RoleChecks.lean`) (`4c8906c0`)
- [x] 5. `scripts/docs-ratchet.py` (gate in `docs-coverage.sh`, self-test in `docs-build.sh --selftest`)
- [x] 6a. Chapter `manual/Manual/Architecture/Docs.lean` ("The Manual and Its Checks"); decision file
- [x] 6b. Full docs build PASS; `manual/ratchet.tsv` lists the new chapter (0 of every kind);
      evidence: the first build without `manual/ratchet.tsv` tracked failed on `{file}` in the chapter
      ("not tracked by git"); `manual/tests/RoleChecks.lean`: 6 broken uses (file, variable, C
      function, declaration for declSource and declSig, field), 6 errors, each as expected;
      freshness: a comment added on a quoted line of `Ideil/Core/Buffer.lean` showed in the built page,
      and removing it alone (no page changed) removed it from the page on the next docs build
- [x] 7. First `qa.sh --quick`: build, docs, docs-selftest ok; brand (a word in the ratchet's
      docstring) and api (Buffer's page links the new chapter) fixed; pty timed out under load (load
      average 50-130): `test_qa6_a10_big_paste_is_fast` (723 s wall) and
      `test_QA1_07_external_change_not_overwritten` pass alone. Main merged (36 commits, no conflict);
      `lake build --wfail` ok, API pages current. Second `qa.sh --quick`: QA FAIL with every stage ok but
      `engine-unit` and `pty`, both timeouts (124) at load average 40-100. `engine-unit` alone, twice:
      350 passed, 4 failed, all "B6 evalScratch" answering "file still elaborating, try again" (the test
      gives the embedded engine 5 s; the run took 8 min). `pty`: `test_engine_off_blueprint_open_viewer_off`
      passes alone; `test_qa6_a10_big_paste_is_fast` failed alone at load about 40 (509 s), where before the
      merge it passed alone in 1.8 s at load 28. The merge's only change to IDEiL's code is
      `Ideil/Lang/Lex.lean` (TX9); whether that or the load is the cause was not determined. PV1 changes no
      IDEiL code (only `manual/`, `scripts/docs-*`, ledgers).

- [ ] 8. Continuation: main merged three more times (to FE8/EN1; no conflict, none of the merges touched
      a PV1 file); `lake build --wfail` and every test executable built; generated files current.
      Third `qa.sh --quick` (`/tmp/pv1-qa3.log`, load 50): FAIL on `engine-unit` (timeout; 3 failures in
      the run alone) and `fuzz`. Fourth (`/tmp/pv1-qa4.log`, load about 60): every stage ok
      (`engine-unit` passed 363/363 when re-run alone) except `fuzz=FAIL(1)`, and that failure is on main:
      `web-location: shown "/Ð%2F" for the site path "/%c3%90%2F"`. `WebPolicy.decodePart` leaves the
      `%2F`, `%3F`, `%23` and `%25` escapes as they are on purpose, but the fuzz oracle in
      `LeanTests/Fuzz/Net.lean` (`webLocation`) accepts only the raw path or its full percent-decoding.
      The failure is deterministic (seed 7) and reproduces alone. PV1's branch has no code diff from main
      (`Ideil`, `IdeilGui`, `LeanTests`, `c`, `tests`, lakefile), so main fails the same way. The file
      belongs to TR10 and FU1, so PV1 left it as it is. On the final head: `docs-build.sh --selftest`
      PASS (ratchet self-test included); `docs-build.sh` PASS (377 pages; ratchet and coverage PASS;
      343 plain spans in 51 chapters, 0 in the 1 gated); `ideil-fuzz --seed 7` still fails as above.

Not run (end-of-round batch): `accept.sh`, the golden suite, the independent QA and review passes.
