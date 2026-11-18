# Outside review with Codex: the sender's checklist (what to give it, in which order)

Four briefs in this folder, one per repository, each written to be pasted as the first message of a fresh Codex
session. They name no person, no machine path and no internal process, and they ask about our code only.
The LeAnTeX and PILean briefs also ask for a review of each library's manual (the `manual/` package,
a Verso site, in the same repository and at the same commit); their findings go in the same file as the
code findings. Each brief ends with the line for you: review output stays private until the repository
is public.

| # | Repository | What Codex gets | Brief |
|---|---|---|---|
| 1 | LeAnTeX (library and its manual) | `https://github.com/eric-vergo/LeAnTeX`, `main` at `dd07b4d98b328872b31f770cb4d3bd2a7c7b1452` | `BRIEF-LeAnTeX.md` |
| 2 | PILean (library and its manual) | `https://github.com/eric-vergo/PILean`, `main` at `e776bb20fbaaaf4a2a430a5dddfa8a88f0b2f44e` | `BRIEF-PILean.md` |
| 3 | verso-blueprint fork | `https://github.com/eric-vergo/verso-blueprint`, branch `v4.35.0` at `08a5079dfc7967b6a01fa5f54b8809e203557185` | `BRIEF-verso-blueprint.md` |
| 4 | IDEiL | the **exported tree** only (step 4), from `claude/ideil-research-scope-az6yia` at a commit to be updated when the release candidate is settled | `BRIEF-IDEiL.md` |

## Checklist

1. **Check the heads have not moved** (nothing is fetched):

   ```sh
   git -C <LeAnTeX checkout> rev-parse origin/main            # dd07b4d98b32...
   git -C <PILean checkout> rev-parse origin/main             # e776bb20fbaa...
   git -C <verso-blueprint checkout> rev-parse origin/v4.35.0 # 08a5079dfc79...
   git -C <IDEiL checkout> rev-parse HEAD                     # to be updated when the release candidate is settled
   ```

   If one moved, either review the new head (and change the commit in its brief) or give Codex the
   commit in the brief, not the branch.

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

4. **IDEiL: the exported tree, nothing else.** From the IDEiL checkout, on the branch above, with a new
   empty folder outside the checkout as `<EXPORT>`:

   ```sh
   cd <IDEiL checkout>
   git rev-parse HEAD                       # must print the IDEiL head (to be updated when the release candidate is settled)
   bash scripts/release-tree.sh <EXPORT>    # prints "<head> exported to ...: <n> files, <size>" (the figures to be updated when the release candidate is settled)
   cd <EXPORT>
   git init -q
   git add -A
   git -c user.name="IDEiL export" -c user.email="export@example.com" commit -q -m "IDEiL source tree for review"
   bash scripts/release-check.sh .          # must print "... 0 finding(s): PASS"
   ```

   The `-c user.name/-c user.email` pair keeps your name and mail address out of the export's one
   commit; drop it if you prefer your own identity there. Then give Codex `<EXPORT>` only: run Codex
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

1. `git rev-parse HEAD` in the checkout printed the IDEiL head (to be updated when the release
   candidate is settled), and `release-tree.sh` printed its first eight characters.
2. `release-check.sh .` in `<EXPORT>` printed `PASS` with 0 findings. What Codex gets is exactly what
   passed; do not add, edit or copy anything into `<EXPORT>` afterwards (if you must, export again).
3. `git -C <EXPORT> log --oneline` shows exactly one commit.
4. In `<EXPORT>` none of these exist: `.claude/`, `codex/`, `docs/AGENT-RULES.md`, `docs/HANDOFF.md`, and none of
   the untracked files of the checkout (screenshots, a screen recording, `logo_values.txt`,
   `native-test/`). The export is read from the commit with `git archive`, so untracked files cannot
   be in it; check with `ls -a <EXPORT>` and
   `ls <EXPORT>/codex <EXPORT>/docs/AGENT-RULES.md <EXPORT>/docs/HANDOFF.md` (all must fail).
5. The commit's author line is what you want an outside service to see (step 4's `-c` pair).
6. Codex's working folder and file access are `<EXPORT>` (or the new private repository), not the
   checkout, its parent, or your home folder.
