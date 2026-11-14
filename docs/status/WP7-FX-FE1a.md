# WP7-FX-FE1a: processes and test tools (fixes from RV-FE1 and QA-FE1)

Branch `wt-fx-fe1a`, worktree `/Users/eric/Github/IDEIL-wt-fx-fe1a`.

## Steps

| # | Item | State |
|---|---|---|
| 1 | AB1: children get only 0-2, default signals, no mask; saved stderr and pty slave close-on-exec | code done; unit checks pass; pty and GUI checks pending |
| 2 | QA10-QAFE1-05: a build in its own process group that ends with the editor | code done; unit check passes; pty kill check pending |
| 3 | AB9: one clean-up for a failed spawn | done (unit checks with the 2nd and 3rd pipe failing) |
| 4 | AB12: NaN scroll delta | pending |
| 5 | AB8: settled by QA's runs; decision file sentence | pending |
| 6 | AB4, AB5, AB6, AB7, BG_NICE | pending |
| 7 | AB11, AB10 | pending |

## Docs to write

(filled at the end)
