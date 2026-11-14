# WP7-FX-END status: the last fixes of round 7

Branch `wt-fx-end` in `../IDEIL-wt-fx-end`, from main `43983b84`. Model: Opus. Spec: the task brief (no
block in `docs/PLAN-7.md`); the record QA-CLOSE (`/tmp/ideil-qa/QA-CLOSE-result.json`,
`/tmp/ideil-qa/PASS-QA-CLOSE.md`). Preconditions FX-FE2c, FX-THa, DOC6 merged.

## Steps

- [x] 0. Worktree set up (symlinks, APFS-cloned `.lake`, `manual/.lake`, `proofs/.lake`; LeAnTeX at the
      pinned `856cb93b` in all three).
- [ ] 1. QA10-QACLOSE-01: the stub main installs a hook table that reads no hook; no single failing
      check ends a shard; a stub check that one step leaves a frame the probe reads.
- [ ] 2. QA10-QACLOSE-02: WorkspaceTrust's job table complete; constructor counts derived from the types.
- [ ] 3. QA10-QACLOSE-04: ThFixes in the stub main and the timing stage; a check that every `run` /
      `timing` entry point under LeanTests/ is claimed by a main.
- [ ] 4. QA10-QACLOSE-03: display formulas whose head row is above the view are drawn (preview,
      infoview); tests.
- [ ] 5. The stub suite (four shards and gui-timing) and the terminal suite on the merged head.
- [ ] 6. Notes: scale-1 key frame measured; `accept.sh` stops when `env.sh` fails.
- [ ] 7. Gate (light), main merged.
