# WP3-U5: project-wide search and replace

## Decision

- **Pure model** `Ideil/UI/Search.lean`: `SearchState {query replacement hits truncated running
  nextId root phase pendingReplace}`, `Search.inLines path lines q cap` (the find bar's
  `Find.search`: literal, single line, smart case), `Search.merge disk openDocs q` (an open
  document's buffer hits replace its file's disk hits; sorted by path then position; capped at
  `Search.cap = 2000`, the flag set when cut), `replaceHits` (skips a hit whose line no longer
  reads the hit's `text`), `row` (`relPath:line:col  text`, leading blanks dropped, a match far
  into a long line shown after `…`), `label` (`Search (12)`, `Search (2000+)`, `Search` while
  running).
- **`SearchHit` lives in its own module** `Ideil/UI/SearchHit.lean` (only `Pos`), because
  `AppMsg` sits below `Ideil.Term.Input`, which `Find` imports: `AppMsg → Search → Find → Input →
  AppMsg` would be a cycle.
- **IO** `Ideil/Project/Search.lean`: `searchFiles root q (cap := 2000) (maxBytes := 2_000_000)
  (live := pure true)` over `Tree.walk root` (so `.lake`, `.git`, `node_modules`, `.DS_Store` and
  the hidden suffixes are skipped, as in quick open), files sorted; a file is skipped when its
  `stat` size is over `maxBytes`, it has a NUL in the first 8 KiB, or it is not valid UTF-8. Lines
  are the editor's (`Document.parse` after `toLf`), so columns match an opened buffer.
  `replaceOnDisk edits r` groups by file, `Document.load` → `replaceHits` → `Document.save`
  (CRLF and the final newline as loaded); returns (files, hits) actually changed.
- **Cancelling**: a module-level `IO.Ref` `Search.latest` holds the newest search id; the shell
  sets it before starting a job and the job's `live` check (before each file) stops an older
  search early. Its answer, if any, is dropped by the reducer anyway (`running != some id`).
- **Jobs / messages**: `AppJob.searchFiles id root q`, `AppJob.replaceInFiles id edits r`
  (`IO.asTask (prio := .dedicated)`, answers through `drainJobs`); `AppMsg.searchDone id hits
  truncated`, `AppMsg.replacedOnDisk id files hits`. `RunSearch.searchMsg` runs in
  `Update.updateCore`'s `.app` branch before `termMsg`.
- **State**: the search state is `PanelState.search` (with `searchSel`, `searchScroll`), so
  `Panel.draw`'s signature did not change; `State.search` / `setSearch` are accessors.
- **Panel**: `PanelTab.search`, after Terminal. The header lists it only once a search was made
  (or the tab is active), and Left/Right skip it until then (`PanelState.nextTab`), so the other
  tabs' scenarios and their header hints are unchanged. Body: `Searching… (q)` while running,
  `No results for q`, or the rows; the match is `findMatchBg` (selected row: bold + underline over
  `panelSel`). Up/Down/PgUp/PgDn/Home/End as Problems; Enter jumps (nav push, an open tab of the
  file matched by absolute path, else `Cmd.openFile`), and **one click** on a row jumps (Problems
  needs a double click). Context menu: `forPanel` (Jump, Hide Panel); `panelJump` handles
  `.search`.
- **Find in Files** (`findInFiles`, "Search: Find in Files…"): a QuickPick input titled
  `Find in Files (Enter searches, Esc cancels)`, pre-filled (selected) with a one-line selection,
  else the last search query, else `findLast`. Enter starts the search (fresh id, hits cleared),
  shows the tab and focuses the panel. The root is `tree.root`, else `tree.cwd`.
- **Replace in Files** (`replaceInFiles`): with no query it asks for one first (then goes on);
  then `Replace q in files with (Enter continues, Esc cancels)` (pre-filled with the last
  replacement); then `Replace N matches in M files? (Enter confirms, Esc cancels)`, counted from
  the open buffers (re-searched now) plus the last search's hits in files that are not open. The
  steps are `SearchState.phase`; each prompt's Enter runs the command again with `pickAccepted?`
  (rename's pattern). Open, writable documents are changed through `State.edit` with the undo
  group broken before and after (one undo step per document; `active` restored; only the active
  doc's `docChanged` is kept); the rest go to the job. The message `Replaced N matches in M files`
  comes when the job answers (with the buffer counts added), then the search runs again. A search
  still running refuses the confirmation with a message.
- **Keys**: TUI `Alt-Shift-F` (`ESC F`, `.char 'F'` with Alt) and chord `Ctrl-K Ctrl-F`; GUI
  `Ctrl-Shift-F` (find) and `Ctrl-Shift-H` (replace), `gui := true`; palette entries; macOS Edit
  menu: Find in Files…, Replace in Files…. Harness key `<A-F>` = `"\x1bF"` in both harnesses.

## Deviations

- Scenario `66_find_in_files` (the plan said 53; the brief pins the first free number ≥ 66).
- `SearchHit` in `Ideil/UI/SearchHit.lean` (import cycle, above); `SearchState` has the extra
  fields `root`, `phase`, `pendingReplace`; `searchFiles` has the extra `live` argument.
- The search state is in `PanelState` (not a new `State` field).
- One click jumps on the Search tab (the brief's "Enter/click jumps").
- A disk hit whose line changed since the search is skipped (counted out of `Replaced N`).
- After a replace the re-run search focuses the panel (as any search does).

## Tests

Unit `SearchT` in `LeanTests/Unit.lean` (smart case, hit fields, cap/truncated, merge prefers
buffers and caps, label, row, keys incl. chord, the whole flow on a two-doc state: query box,
job id, `Searching…`, a second search makes the first answer stale, merge, rendered label and
row, Enter jumps with a nav push / opens a closed file, the confirmation text, two buffers
changed + one disk job, stale replace answer dropped, message + new search, Ctrl-Z per doc;
on a temp directory: skip rules for `.lake`, `.olean`, NUL, invalid UTF-8, size; cap; a dead
search stops; disk replace keeps CRLF and a missing final newline; changed lines skipped). GUI
stub section 18 (`LeanTests/GuiFeatures.lean`): raylib Ctrl-Shift-F opens the box and the stub
draws its title. Pty scenario `tests/scenarios/66_find_in_files.txt`.
