# WP7-FX-SC: kept engines that always show their tab's text, and IDEiL's JSON nesting cap

Status: accepted (round 7, package FX-SC), from the independent review RV-SC of the Scale track
(EN5-EN8, EN5b, FE15, FE16, BP7, TX9) and its verifier's runs.

## What was wrong

The document pool (`docs/decisions/WP7-EN6-document-pool.md`) keeps an engine per open tab. The
review found that what a kept tab shows could belong to another text (the record of what an engine
holds was written only at an open or a switch), that a member's key changed when its file went
away (so its worker was stopped while the tab stayed), that Stop Trusting and a change of engine
kind left kept workers running, and that JSON read from a project went to a recursive parser with no
bound on its nesting.

## Choices

1. **A key for the life of the tab.** Alternatives: keep recomputing the real path (the defect);
   store the key in the tab's `EditorDoc` (a UI-core field written from the bridge, which only
   reads tabs); or remember, in the bridge, the key computed for each tab path while a tab holds it.
   Taken: the last (`Shared.keys`), with `ConfigDir.canonicalPath` for the first computation (a
   path that does not exist is its nearest existing folder's real path and the rest, as workspace
   trust spells it), so even a file missing at its first look keys as it will once it exists. The
   active engine's member is known by the key stored when it became active (`Shared.activeKey`),
   never recomputed. As defence in depth, a shut-down supervised engine starts no worker any more
   and reports `Supervised.stoppedError`, so its tab shows ✗, not ✓; and a Restart on an active
   pooled engine that is no longer in the pool creates a new pooled engine instead of restarting the
   old one.
2. **Every hand-over recorded.** Every text handed to an engine (open, debounced edit, the edit
   that rides along with a restart, the text sent on a return) is recorded beside it with the tab's
   `editGen` (`noteActive`). A tab that is not the focused one gets its text sent by the pool's
   upkeep when its `editGen` moved (`sendHidden`): a hidden tab reloaded from the disk, or an edit
   not sent before the tab was left, reaches its engine at once, as VS Code sends a document change
   to the language server whatever editor is shown. The alternative, sending only on the return,
   would leave a hidden tab's worker (and its Problems rows) on the old text until then. The return
   still compares the full text, so a change that did not move `editGen` is caught there.
3. **Stop Trusting.** `onRestart` (the end of Stop Trusting) closes every kept engine whose
   document the trust gate now refuses, whatever tab is shown, and cancels a build or a served site
   of a refused folder. Alternative: a separate hook for the revocation; the restart already runs on
   every revocation and costs one trust lookup per kept engine on Ctrl-R.
4. **A change of engine kind** closes the document's member of the other kind (`closeOtherKinds`)
   when the switch or the open picks the new kind; a per-project member lets the document go.
5. **The late Lake answer's restart** resets the check bookkeeping as a switch does: `check: -`
   again, the kernel results dropped, the check after open run again on the new engine.
6. **JSON nesting cap.** One byte scan (`Ideil.Core.JsonDepth.depthWithin`, strings and escapes
   honoured) before Lean's parser, through `Project.JsonCap.parse`, at every parse of a project's
   JSON (the `.ilean` readers, the Verso manifest and HTML cache, the built site's prelude, the
   code-site and blueprint caches, `comparator.json`, `lake-manifest.json`, Lake's `setup-file`
   answer). Measured: Lean's parser overflows its stack and ends the process at 8,000,000 levels
   (16 MB); 1,000,000 levels parse in 84 ms. The cap is 512 levels; the real files reach 10 (a
   Verso manifest) and 5 (an `.ilean` file). Alternative: an iterative parser of our own (a parallel
   implementation of Lean's); rejected.
7. **Scenario 95**: the OUTLINE's last row is covered by the external route's banner when it wraps
   upward over the panes, which the message line does by design (`Layout.message`). Fixed in the
   scenario (a terminal wide enough for the banner), not in the product.
8. **The memory total** stays the sum of the workers' resident sizes (EN6's figure, compared with
   `ps`); the heading says `resident in total` and the hover says the pages the workers share count
   in each. Counting shared pages once would need a footprint per process (`proc_pid_rusage`, new C)
   and still not count the shared `.olean` pages once; measured on two `lean` processes importing
   `Lean`: 1,260 MB resident, 210 MB footprint each.
9. **A pasted query.** The workspace-symbol picker prepares its query once per refresh and reads
   at most `FuzzyScore.maxQueryLen` (8 × VS Code's 128) characters; Go to File's scorer gives up on
   a query with more characters than the candidate before reading it. A 300,000-character paste
   over 1,000 rows: 18 s (`#`) and 4 s (Go to File) per keystroke before, under 10 ms after (load
   7.9).

## Defaults taken, pending the owner's review

1. A hidden tab reloaded from the disk (or left with an unsent edit) has its text sent to its kept
   engine at once, not on its return (VS Code sends every document change to the server).
2. The engine item's hover: `N engine workers, M MB resident in total`, then the workers, then
   `Pages the workers share (the imported .olean files) count in each worker's size` (with two or
   more workers); a project's Lean server is listed as `Lean server: <folder>`.
3. Workspace-symbol rows of a file edited since its build (saved after it, or unsaved in its tab)
   end with `(edited since its build)`, the References panel's wording.
4. IDEiL reads JSON from a project nested at most 512 levels deep; a deeper file is refused with
   "its arrays and objects are nested more than 512 levels deep (IDEiL reads at most 512): not
   read", handled as a malformed file is by each reader.
5. The workspace-symbol picker scores at most 1,024 characters of its query (a query of more than
   eight 128-character pieces is the only one that could rank differently).
6. After the restart for a late Lake answer the check item shows `check: -` and the check after
   open runs again on the new engine.

## Known limits

- `RunSymbols.openSymbol` still finds an open tab by its path's spelling; a row of a tab opened
  through another spelling has its UTF-16 column converted from the file on the disk.
- The message line still wraps upward over the panes' bottom rows; nothing marks a covered row.
