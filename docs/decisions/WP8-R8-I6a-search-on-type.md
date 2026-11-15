# R8-I6a: Find in Files searches as you type; Go to Symbol in Workspace waits 200 ms

The owner's decision 108 (`docs/PLAN-8.md`; rows 1.1 and 1.2 of `docs/qa/round8/OWNER-LIST.md`) takes
two behaviours to VS Code's.

## What VS Code does

- **Find in Files** (`search.searchOnType`, on by default; `search.searchOnTypeDebounce`, 300 ms):
  the query box searches 300 ms after the last key; a newer query cancels the older search; Enter
  searches at once; an empty box clears the results; Replace is never run by itself.
- **Go to Symbol in Workspace**: the workspace symbol quick access asks its providers 200 ms after the
  last key (`docs/decisions/WP7-FE16-workspace-symbols.md`).

## The rule now

- **Find in Files.** `State.searchTypeTick` (`Ideil/UI/RunSearch.lean`), run on every tick and after
  every key, keeps the box's text and the time it last changed in `State.searchTyped?`, using the
  rule of `Ideil.UI.Debounce.decide` with the reducer's clock (`State.nowMs`): no timer, no work per
  frame beyond comparing the text. `Search.typeDelayMs` (300 ms) after the last key it starts the
  search (`startSearch`; focus stays in the box). The newer search's id stops the older job at its next
  file (`Search.latest`), so at most one search runs. An empty box sends `AppJob.searchCancel` (new;
  it sets `Search.latest` to 0) when a search runs and clears the list. Enter searches at once and
  forgets the wait and searches again even when a search of the same text runs (VS Code's Enter does).
  Only the Find in Files query step searches by itself: Replace in Files' steps never do.
- **Go to Symbol in Workspace.** `State.wsSync` (`Ideil/UI/RunSymbols.lean`), also run on every tick,
  asks `QuickPick.wsDelayMs` (200 ms) after the last key that changed the query
  (`QuickPickState.wsPending`); the empty query, which only starts the index's reading, is asked at
  once. The bridge still runs one search at a time, for the newest query. While the wait runs the
  picker says "Searching the workspace's declarations…".

## Defaults taken, pending the owner's review

- The Search tab's toggles (`Aa`, `ab`, `.*`) still search the last query at once (as before), not
  after 300 ms.
- Find in Files has no include or exclude boxes, so nothing else waits.
- A half-typed regular expression that does not compile reports "Invalid regular expression" as it is
  typed (VS Code shows the error in the box).
- The key-to-row figures recorded for Go to Symbol in Workspace were measured before the wait and were
  not measured again.
