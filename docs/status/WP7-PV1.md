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
- [ ] 6b. Full docs build; ratchet file with the chapter listed; end-to-end mutations
- [ ] 7. Gates, main merged, `qa.sh --quick`
