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

- [ ] 1. Probe
