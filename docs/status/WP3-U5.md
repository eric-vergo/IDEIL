# WP3-U5 status: project-wide search and replace

**Done.** Find in Files (TUI Alt-Shift-F / Ctrl-K Ctrl-F, GUI Ctrl-Shift-F, palette, Edit menu)
asks for a query in a QuickPick input and searches the workspace on a job thread (2000-hit cap,
binaries / invalid UTF-8 / big files / `.lake` / `.git` / `node_modules` / hidden suffixes
skipped; a newer search stops and supersedes the older one by id). Results are merged with the
open buffers and listed in the panel's Search tab (`relPath:line:col  text`, match highlighted,
`Search (N)` / `Search (2000+)`, `Searching…`); Enter or a click jumps with a nav push. Replace
in Files (palette, GUI Ctrl-Shift-H, Edit menu) asks for the replacement, confirms
`Replace N matches in M files?`, edits open documents as one undo step each and the other files
on disk (CRLF and final newline kept), says `Replaced N matches in M files` and searches again.

Files: `Ideil/UI/SearchHit.lean`, `Ideil/UI/Search.lean`, `Ideil/Project/Search.lean`,
`Ideil/UI/RunSearch.lean` (new); `Ideil/UI/{Panel,RunPanel,RunMenu,State,AppMsg,App,Commands,
KeyMap,Run,Update}.lean`, `IdeilGui/Menu.lean` (hooks); `LeanTests/Unit.lean` (`SearchT`),
`LeanTests/GuiFeatures.lean` (section 18), `tests/pty/harness_py.py` and `tests/harness/keys.mjs`
(`<A-F>`), `tests/scenarios/66_find_in_files.txt`, `tests/scenarios/README.md`, `docs/MAC-APP.md`.
Decision: `docs/decisions/WP3-U5-search.md`.

Deviations: scenario 66 (not 53); `SearchHit` in its own module (import cycle); the search state
lives in `PanelState`; one click jumps on the Search tab.
