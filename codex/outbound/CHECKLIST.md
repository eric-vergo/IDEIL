# Outside review with Codex: the sender's checklist (what to give it, in which order)

Four briefs in this folder, one per repository, each written to be pasted as the first message of a fresh Codex
session. They name no person, no machine path and no internal process, and they ask about our code only.
The LeAnTeX and PILean briefs also ask for a review of each library's manual (the `manual/` package,
a Verso site, in the same repository and at the same commit); their findings go in the same file as the
code findings. Each brief opens with a line for you: review output stays private until the repository
is public.

| # | Repository | What Codex gets | Brief |
|---|---|---|---|
| 1 | LeAnTeX (library and its manual) | `https://github.com/eric-vergo/LeAnTeX`, `main` at `16dc570a2ebd65c4f30baab8a1caa6b846bae438` | `BRIEF-LeAnTeX.md` |
| 2 | PILean (library and its manual) | `https://github.com/eric-vergo/PILean`, `main` at `b1bb2ae20f33877ce6909a73cf914bd3c6467e45` | `BRIEF-PILean.md` |
| 3 | verso-blueprint fork | `https://github.com/eric-vergo/verso-blueprint`, branch `v4.35.0` at `9fa92b2bf1d3bf2071963157e077b011666c435d` | `BRIEF-verso-blueprint.md` |
| 4 | IDEiL | the **exported tree** only (step 4), from `claude/ideil-research-scope-az6yia` at source commit `58d6fdc213c245ec5e42068b19a2dfc717c86ca5`; the export's git tree `9f3ca30602ff04238b88102b5e9118af0dcaf640` (2,616 files) | `BRIEF-IDEiL.md` |

## Checklist

1. **Check the heads have not moved** (nothing is fetched):

   ```sh
   git -C <LeAnTeX checkout> rev-parse origin/main            # 16dc570a2ebd...
   git -C <PILean checkout> rev-parse origin/main             # b1bb2ae20f33...
   git -C <verso-blueprint checkout> rev-parse origin/v4.35.0 # 9fa92b2bf1d3...
   git -C <IDEiL checkout> rev-parse HEAD                     # 58d6fdc213c2... or a later head (below)
   ```

   If one moved, either review the new head (and change the commit in its brief) or give Codex the
   commit in the brief, not the branch. For IDEiL what counts is the exported tree, not the head:
   commits that change only `codex/` or other unpublished files leave it as it is, so a later head is
   fine when step 4 prints the tree hash the brief names. If it prints another one, the brief was not
   checked against that tree: export `58d6fdc2` itself (a worktree at that commit, step 4 from there),
   or have the brief checked again.

2. **LeAnTeX and PILean: at once, in two sessions.** Give each its URL and commit, and paste its brief.
   Each brief now has a section on the library's manual. Building a manual fetches pinned Verso
   dependencies (a large download), so Codex is told to ask you first; if you say no, it reviews the
   manual's sources and says so under "Not reviewed". Neither manual is published, and the manual
   workflow in each repository (started by hand only) has not been run on GitHub.

3. **The fork.** Give the URL and branch `v4.35.0`, and paste its brief. The brief tells Codex how to see
   the fork's additions against upstream (`git merge-base` with `leanprover/verso-blueprint`'s
   `v4.35.0`; `4943d3335ffa9221a39949e60836a8ad5dc2a456` when written). Note: the fork's own manifest
   pins LeAnTeX at `9badbe4`, an older revision than the one in item 1; IDEiL's generator pins
   `1a4a3d9`. A fork finding that depends on LeAnTeX's behaviour may differ between the two.
   IDEiL itself (root, `manual/`, `proofs/`, `generator/`) pins LeAnTeX at `1a4a3d93cb4e` and PILean
   at `03a97d848bc8`, not the heads of items 1 and 2: a library finding may not apply to the
   revision IDEiL builds, and the IDEiL brief tells Codex to read `pilean:` paths at IDEiL's pin.

4. **IDEiL: the exported tree, nothing else.** From the IDEiL checkout, on the branch above, with a new
   empty folder outside the checkout as `<EXPORT>`:

   ```sh
   cd <IDEiL checkout>
   git rev-parse HEAD                       # 58d6fdc213c2..., or a later head (step 1)
   bash scripts/release-build.sh <EXPORT> --name "IDEiL export" --email export@example.com \
     --date "<now, e.g. 2026-11-20T12:00:00+0000>" --message "IDEiL source tree for review" --commit-only
   #   prints "release-build: commit <C> (2616 files; tree 9f3ca30602ff04238b88102b5e9118af0dcaf640)",
   #   "release-check: 2611 files, 0 finding(s): PASS" and "release-build: COMMIT <C> (nothing built: --commit-only)"
   git -C <EXPORT> rev-parse 'HEAD^{tree}'  # must print 9f3ca30602ff04238b88102b5e9118af0dcaf640
   ```

   `release-build.sh --commit-only` runs `release-tree.sh`, makes the one commit with no setting of
   this machine (no global git configuration, hooks or signature) and runs `release-check.sh
   --tracked` on it; it builds nothing. The tree hash depends only on the files: two runs with other
   names and dates gave the same tree and different commits. The name and address keep yours out of
   the commit; give your own if you prefer. Then write the commit id it printed here and in your first
   message to Codex:

   > **IDEiL export commit:** `a075614d7c65619cce5b835516845d3eb5a41de5`
   > Exported from `bae82fefa6757ed1f47b00025e132d46b01097b5` with the date
   > `2026-11-22T22:36:00Z`. The later source head differs from the brief’s baseline only in
   > unpublished files. Both identify the published tree named above.

   Give Codex `<EXPORT>` only: run Codex
   with `<EXPORT>` as its working folder and its file access limited to that folder, or push `<EXPORT>`
   as the only content of a new, empty, private repository and give Codex that. **Give nothing else of
   the private repository**: no history, no `.claude/`, no other branch, no worktree, no other file from
   the checkout, and do not start Codex in the checkout or in a folder that contains it.

5. **Collect the answers** in `codex/inbound/`, one file per reply, named
   `YYYY-MM-DD-<repo>-NN.md` (`codex/README.md` has the naming and the round), each Codex's final
   answer as it gave it (the briefs ask for one Markdown file with severity, file and line, reproduction,
   a list of overstated sentences, and "Not reviewed"). Then write the response in `codex/responses/`
   and update the index in `codex/README.md` and `codex/LOG.md`. The embargo: review output stays
   private until the repository is public; for IDEiL that is until you publish it.

## Before you send anything from the private repository

1. `git -C <EXPORT> rev-parse 'HEAD^{tree}'` printed `9f3ca30602ff04238b88102b5e9118af0dcaf640`, the
   tree the brief names, and the commit id is filled in above.
2. The release check of step 4 printed `PASS` with 0 findings (`bash scripts/release-check.sh .` in
   `<EXPORT>` prints the same). What Codex gets is exactly what passed; do not add, edit or copy
   anything into `<EXPORT>` afterwards (if you must, export again).
3. `git -C <EXPORT> log --oneline` shows exactly one commit.
4. In `<EXPORT>` none of these exist: `.claude/`, `codex/`, `docs/AGENT-RULES.md`, `docs/HANDOFF.md`, and none of
   the untracked files of the checkout (screenshots, a screen recording, `logo_values.txt`,
   `native-test/`). The export is read from the commit with `git archive`, so untracked files cannot
   be in it; check with `ls -a <EXPORT>` and
   `ls <EXPORT>/codex <EXPORT>/docs/AGENT-RULES.md <EXPORT>/docs/HANDOFF.md` (all must fail).
5. The commit's author line is what you want an outside service to see (step 4's `--name` and
   `--email`).
6. Codex's working folder and file access are `<EXPORT>` (or the new private repository), not the
   checkout, its parent, or your home folder.
