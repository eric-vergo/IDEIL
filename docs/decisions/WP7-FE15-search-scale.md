# WP7-FE15: search box and pickers at scale

Package FE15 of round 7 (`docs/PLAN-7.md` §3.1, SCALE-PNT-7, -10, -11; decision 34). Status:
`docs/status/WP7-FE15.md`.

## 1. Inputs take the text as typed

Decision 34 settles the behaviour: search and picker inputs take the text as typed; abbreviations
expand only in the editor. The quick pick's key path (`State.quickPickKey`, `Ideil/UI/Update.lean`)
is the plain one for every mode: the Find / Replace in Files prompts, the command palette, Go to
File (with its `>` `@` `:` modes), Go to Line, the one-line prompts (rename, commit message, the
path prompt). `QuickPickState.abbrevAt?`, `QuickPickState.typed?` and `SearchState.typed?` (the
earlier work-around that kept the text as typed for `.*`) are gone with it.

Alternatives considered: keep abbreviations everywhere but off while `.*` is on (the state before,
SCALE-PNT-7's failure: `\chapter` → `χapter`); keep them only in rename (a Lean identifier can hold
`α`). Rejected: VS Code's rename box is not a Lean document either and takes the text as typed, and
one rule for every input is the decision. A Unicode character still reaches an input by paste or by
the selection the prompt starts with.

Find in Files no longer waits for Enter: it searches as you type, 300 ms after the last key (decision
108, `docs/decisions/WP8-R8-I6a-search-on-type.md`); Enter searches at once.

## 2. Go to File: Enter before the workspace scan

SCALE-PNT-11 said "the query and Enter in the same frame close the picker without opening anything".
Reproduced in a stub test, the cause is not the order of the frame's events (the reducer applies each
typed character, re-filtering, before Enter) but the workspace scan: Go to File asks for it when it
opens, and until it arrives the list holds only the open tabs and recent files, so Enter found no
row and closed the picker. With a frame between, the scan had arrived.

The fix: Enter in Go to File while the scan is running and nothing matches sets
`QuickPickState.acceptOnScan` and keeps the picker open; the scan's answer (`State.scanArrived`)
then accepts the query's top match. Typing clears the flag; Esc closes as before. When something
matches already (an open tab, a recent file), Enter accepts at once, as VS Code accepts its active
item.

Alternatives: wait for the scan before taking keys (blocks typing); accept "best effort" at Enter
time (opens nothing, the original fault); a full file-search provider with incremental results
(VS Code's) is out of scope for this package.

## 3. Streamed Find in Files and the cap

The search job (`Project.Search.searchFiles` with `emit`) hands its hits on in batches: the first
as soon as a file has a hit, then at most every 10 ms. The batches reach the reducer through a new
shell inbox (`Ideil.UI.streamed`, `pushStreamed`), which `drainJobs` reads after it has collected
the finished jobs, so a job's batches always come before its own answer. Alternatives: a job per
batch chained by the reducer (would walk the tree again per batch, or keep the walk in the state);
a polling message from the reducer (needs a timer). The inbox is the smallest change to the shell's
job model and is generic for other long jobs.

The first batch waits, at most 100 ms, until the loop has collected it and drawn the frame after
it (`pushStreamedShown`: two more `drainJobs`), so the first hit is on screen before the search goes
on. Without it the loop takes the batch only at its next idle wake (up to 16 ms after input, 200 ms
later), and the job, which is faster than a frame, could pass a tenth of its files first (one of
three runs did). A wake of the loop from a job would do it without pausing the job; that is the
frame loop's (FE6's) code.

The reducer (`Search.addBatch`) appends each batch: the walk goes in path order, which is the list's
order, so no re-sort per batch. The open documents' buffers are searched when the search starts;
their hits wait in `SearchState.pendingOpen` and join the list when a batch passes their path, in
place of their disk hits. The end (`searchDone`) merges as before with the buffers as they are then.

The cap is VS Code's `search.maxResults` default, 20,000 (`Search.cap`), with a last row
`Results cut at 20,000: refine the query to see the rest`. At this size the pixel list's grouping
(`PxPanelList.drows`) was quadratic in the number of hits (a copy of the rest of the list per file
row); it now counts each file's rows in one pass.

## Defaults taken, pending the owner's review

1. **Every quick-pick input takes the text as typed**, including the rename prompt and the commit
   message (decision 34 read as "all inputs", as in VS Code). Option: keep abbreviations in rename.
2. **Go to File, Enter before the scan with no match after it**: the picker stays open showing "No
   matching files" (VS Code's Enter on an empty list does nothing). Option: close it.
3. **The cut row's text**: `Results cut at 20,000: refine the query to see the rest` (VS Code: "The
   result set only contains a subset of all matches. Be more specific in your search to narrow down
   the results."). The tab still reads `Search (20000+)`.
4. **While the search runs** the tab reads `Search (n)` as soon as there is a hit (VS Code shows the
   growing count); before the first hit it reads `Search` and the body `Searching… (query)`.
