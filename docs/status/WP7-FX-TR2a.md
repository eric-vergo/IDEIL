# WP7-FX-TR2a status: unsaved work is never lost without a word

Branch `wt-fx-tr2a` in `/Users/eric/Github/IDEIL-wt-fx-tr2a`, from `5557c9f1`. Model: Opus. Spec: the
task brief (the confirmed RV-TR2 findings A2, A3, B3, B4 and the minor A12, A13, B5; record in
`/tmp/ideil-review/RV-TR2-*`). Preconditions TR15, FX8, TR10 merged (`/tmp/ideil-merged/`). Scratch
`/tmp/fx-tr2a-*`. Light gate (no `qa.sh`, no `accept.sh`).

## Steps

- [x] 0. Worktree, symlinks, `.lake` clones (root, manual). Read the rules, the plan, TR15's records.
- [x] 1. Reproduced on the unfixed build (`/tmp/fx-tr2a-repro/check.py`, `b3.py`, the reviewers'
      scripts pointed at this worktree): A2 h1 (recovery folder 0500), bfile (a regular file in its
      place), h2 (`notes.lean ` with a trailing blank): each quits at once, the text is gone; A3
      branch 1 (Ctrl-S overwrote the newer non-UTF-8 file without a question) and branch 2 (the
      copy's text in a tab that cannot be saved, the copy removed within 5 s); B3 (Explorer Delete
      of a dirty file: the plain dialog, the typed text gone, the copy removed).
- [ ] 2. A2: copy writes report their outcome; quit asks for uncopied buffers; `backupsOn` live;
      one message on a failed write.
- [ ] 3. A3: restore of a copy whose file no longer reads as text.
- [ ] 4. B3: Explorer delete of a dirty file or folder asks VS Code's question.
- [ ] 5. B4: structured generators, reach counts, planted faults.
- [ ] 6. A13, A12, B5.
- [ ] 7. Light gate; main merged; status and decision file.

## State

In progress.
