# WP7-TX8 status: the web-view math renderer removed (LeAnTeX is the only engine)

Branch `wt-tx8` in `/Users/eric/Github/IDEIL-wt-tx8`, from main `02d86e10` (FX-TX, TX6, DM3 merged). Model: Opus.
Spec: the task brief, `docs/PLAN-7.md` sections 1, 2, 3.5 "TX8", 4.2, 5, 6; FX-TX's "For TX8" list
(`docs/status/WP7-FX-TX.md`), QA-TX's answer 2 (`/tmp/ideil-qa/PASS-QA-TX.md`). Scratch `/tmp/tx8-*`.
Decision file: `docs/decisions/WP7-TX8-web-math-removed.md`.

## Plan

0. Worktree, symlinks, build directories cloned (`proofs/.lake` too); status file.
1. Lean: `MathImg`, `MathView.mathRequests` / `mathResults`, `State.mathRender` / `mathImgs` / `mathPrev` /
   `mathEngine`, `MathEngine`, the `auto` routing, the bitmap branches (editor, panes, hover), `ImageSrc.mem`,
   `Backend.mathAvailable` / `mathRender` / `mathPoll`, `katexDir`, the stub renderer; `IDEIL_KATEX` and
   `IDEIL_MATH_ENGINE` no longer read.
2. C: `c/ideil_gui_math.m` deleted; `c/ideil_gui_imgmem.c` keeps the mask store only; the WebKit scale hook
   in `c/ideil_gui_scale.c` goes with the math view; lakefile object table.
3. Tests moved onto LeAnTeX's path or removed (list below); `m1_math` on LeAnTeX; `math_parity.sh --regen`
   refuses.
4. Bundle: `vendor/katex/page.html`, `katex.min.js`, `katex.min.css` removed; bundle check; ledgers, credits,
   THIRD-PARTY; one product bundle build, size before and after, provenance check.
5. Goldens if any changed (own commit); gate; main merged.

## Step log

| Step | Commit | What |
|---|---|---|
| 0 | (this commit) | worktree, status file |

## Resume notes

- The worktree's three `leantex` package folders were cloned from the main checkout's (`c2a35fa`).
