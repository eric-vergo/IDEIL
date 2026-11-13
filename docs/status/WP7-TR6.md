# WP7-TR6 status: workspace trust: model, store, chokepoint, restricted mode (SECURITY S-1)

Branch `wt-tr6` in `../IDEIL-wt-tr6`, from `e5c2be6d`. Model: Opus.

## Plan

1. Pure model `Ideil/UI/TrustPolicy.lean` (`Trust`, `Effect`, `Cmd.effect`, `allowed`, the store's
   text), the store `Ideil/Project/Trust.lean` (`IDEIL_TRUST=<file>|off`, `IDEIL_HOME/trust`,
   subjects), the chokepoint in `runJob` (git) and the bridge's start path (`createEngine`,
   `openOp`, `onOpen` / `onDocSwitched`, `onBuild`, `onBlueprint`); full submodule status in
   trusted folders only (decision 38). Default: trust off (`Trust.onByDefault = false`).
2. Tests: unit tests of the predicate over every `Cmd` and of the store; the chokepoint in
   process (git jobs refused, full submodule status only when trusted, engine refused);
   GUI flow `t1b.sh trust` on a marker fixture, restricted then trusted.
3. Docs: SECURITY S-1 row, guide, architecture chapter, decision file, FEATURES, BUGS.
4. Gates, `qa.sh --quick`, main merged.

## Steps

- [x] 1. Model, store, chokepoint (builds)
- [ ] 2. Tests
- [ ] 3. Docs
- [ ] 4. Gates and merge
