# R8-D2: pins on the merged fork trunks; two fork fixes (round 8)

Seat O2, worktree `IDEIL-wt-r8-d2`, branch `wt-r8-d2`. Forks pushed to `origin` only; nothing upstream;
no pull request merged; the verso fork untouched.

## Fork state after the owner's merges (2026-11-15)

| Fork | Trunk | Head | Same tree as `sbs`? |
|---|---|---|---|
| subverso | `main` | `a7c17e56` (merge of `sbs-main`) | no: `main` is upstream `main` (Lean 4.36 line) plus the lookup |
| verso-blueprint | `v4.35.0` | `8f9b8458` (merge of `sbs`) | yes (`cd3f3c51`) |

## The subverso decision

subverso fork `main` (`a7c17e56`) builds with Lean 4.35.0 and its internal tests pass, but Verso
`v4.35.0` (and the fork's `sbs`) do not build against it: upstream subverso added a field to
`Highlighting.Context` that no released Verso fills (`VersoManual/Docstring/DocName.lean`:
"Insufficient number of fields"). Every Verso release up to `v4.36.0-rc2` uses subverso `892d6dc`
(tag `verso-v4.35.0`). So a 4.35 consumer needs a release-line branch: **`release/verso-v4.35.0`**
on the subverso fork, `f53c070f` = `sbs` (`7202fb62`: the tag plus the lookup) plus `490be6a`
(`declSourceAt?` returns `Option`). The test-only commit `fcf17e4` needs a helper only upstream's
later commits add, so it stays on `main`. Built and internal tests passed on 4.35.0, 4.36.0-rc2,
4.34.1, 4.29.0-rc7. Pushed to `origin`.

verso-blueprint: branch `chore/subverso-release-line` (`2ed11f5d`) requires subverso at `f53c070f`;
`lake build`, `LAKE_RESTORE_ARTIFACTS=true scripts/lean-low-priority lake test`, `lake build vbp`
exit 0; browser suite 134 passed, 6 failed (the known six), 134 skipped. Pull request
https://github.com/eric-vergo/verso-blueprint/pull/2 (not merged).

## Progress

- [x] Part A item 2 (above)
- [ ] Part C fixes (branch on top of `chore/subverso-release-line`)
- [ ] IDEiL pins, generator, test sites, flows
- [ ] documents
