# WP5-B8 status: in-app web viewer

Branch `wt-b8` (worktree `/Users/eric/Github/IDEIL-wt-b8`). Spec: `docs/PLAN-5.md` §B8. Decision
files: `docs/decisions/WP5-B8-webview-embed.md` (spike: child view works, host view for keys).

## Milestones

| # | Milestone | Commit | State |
|---|---|---|---|
| 0 | night log 18:55–21:00 | `4bd3dc0` | done |
| 1 | spike + decision file | `d2946b3` | done |
| 2 | web tabs, WebSync, detach/dock, in-process server, jumps, Reveal, viewer mode | `62da007` | done, real-input checked: Blueprint: Open → tab (Noperthedron copy), viewer window + Cmd-W |
| 3 | tests: stub/unit/server, pty 96, gui script `web_tab_mouse.txt`, old tests moved | — | next |
| 4 | retire `c/ideil_gui_web.m` (round-4 window) | — | |
| 5 | docs (MAC-APP, HANDOFF, QA-GUI, PURITY), acceptance | — | |

## Resume notes

- Test sites: `/tmp/b8-site/html-multi` (copy of `/tmp/noper5/_out/site`), project copy
  `/tmp/b8-proj` (Noperthedron `.lean` files + the site under `_out/site/html-multi`). As of 21:40
  neither noper5 nor rok5's built site carries `data-lean-decls` yet (the fork anchors landed after
  those builds): the manifest fallback is what Reveal uses on them.
- Hand launch: `/tmp/ideil-b8/run.sh` (isolated env, `ENGINE=embedded` default: the blueprint
  mirror needs an engine bridge).
