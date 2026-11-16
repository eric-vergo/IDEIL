# WP4-C1: per-type language handling

## What

- `Ideil/Lang/Lang.lean`: `Lang | lean | markdown | toml | json | yaml | shell | python | text` with
  `all`, `ofPath` (lowercased extension; basenames `lakefile.lean → lean`, `lakefile.toml → toml`,
  `lake-manifest.json → json`, `lean-toolchain → text`), `name`, `ofName?`, `hasEngine` (Lean),
  `abbrevs` (Lean, Markdown), `commentPrefix`, `isProjectConfig`.
- Six scanners `Ideil/Lang/{Markdown,Toml,Json,Yaml,Shell,Python}Lex.lean` (shared helpers in
  `Ideil/Lang/ScanUtil.lean`) emitting the existing `Lex.Kind`s per the design table. Markdown fences
  with info `lean`/`lean4` are lexed by `Lex.scanLine` with the inner `Lex.State` carried
  (`MarkdownLex.State.fence … (inner : Option Lex.State)`); other fences are `string`. TeX `$…$` is
  plain text.
- `Ideil/Lang/Scan.lean`: `LineState` (`lean st | markdown st | toml st | yaml st | python st | shell |
  json | text`), `initState`, `scanLine lang st line`, `LineState.leanState?`, `Cache` (`build`,
  `insertLines`, `deleteLines`). `Lex.LexCache` stays for the lexer tests.
- `HighlightCache.lex : Scan.Cache`, `lang`, `forLang`, `startState`, `startOfLean`; `prepareFrame`
  resets the cache on a language change, scans per `d.lang`, applies the semantic overlay only when
  `lang.hasEngine`, brackets via `startOfLean`.
- `EditorDoc.lang` (appended) set by `EditorDoc.withLang` at `.openFile`, `initialState` and Save As
  (`RunDisk`); reload keeps it; New File stays Lean. `State.abbrevOn` used at the three Reduce sites and
  `pendingAbbrev?` (the quick pick's abbreviations stay global). `State.projectConfigNoticed`;
  `markSaved` of a project config file says `project config changed: Restart Engine (<Ctrl-R>) to
  reload the search path` once per session.
- `EngineBridge.noEngineFor` adds `!lang.hasEngine` (the tab stays editable); `pollNoEngine` sends
  `engine: -` and the goals note `(Markdown file; no engine)`; navigation answers say
  `No engine for this file (Markdown)`. `onOpen` / `onDocSwitched` already return before any `runOp`
  for such tabs, so no worker is spawned (scenario 79 checks the ideil process has no `ideil-engine`
  child; the real-input check confirmed it with `pgrep -P`). `infoState.restart` gated on `hasEngine`.
- `Ideil/UI/Outline.lean` `Outline.symbols` (Markdown headings with depth and ranges, TOML tables with
  dot depth, Python def/class by indentation, shell functions, YAML top-level keys; JSON/text none);
  `RunChrome.kick` fills `symbols` purely for non-engine languages; the OUTLINE says `(no symbols)`
  for such a tab without any.
- Status: `statusRightParts` ends `{} <Lang.name>` (`{} Lean 4`, `{} Markdown`, …);
  `RunChrome.langItemCols` finds the item in either bar; `statusHit` returns `.lang` in both chrome
  modes → `Command.changeLanguage`; the GUI pointer is the hand there (via `statusHit`).
- `Command.changeLanguage` ("Change Language Mode", palette, View menu `Change Language Mode…`) and
  `Command.setLanguage (name : String)` (the pick rows' action, not in the palette), handled in
  `Ideil/UI/RunLang.lean` (one line in `Run.lean`). Accept sets `lang`, resets `hl`, symbols, semantic
  tokens, diagnostics, and sends `.docSwitched` so the bridge attaches/detaches.
- Tree: only rows whose `Lang.ofPath` is `.text` are dimmed (images, `LICENSE`, `lean-toolchain`
  keep the dim look).

## Why these choices

- `setLanguage (name : String)` instead of a new `PickAction`: a pick action would need a hook in
  `Update.quickPickAccept` (the brief: no `Update.lean` change). A `String` payload keeps
  `Commands.lean` dependency-free. W3's `Command.key` should treat it as hidden (it is not in `all`).
- `HighlightCache.startOf` still returns a `Lex.State` (= `startOfLean`), so `Brackets.matchAt`,
  `RunMenu` and `RunNav` callers and the P3 cache tests stay unchanged; the per-language state is
  `startState`.

## Deviations

- **Plain status bar**: ` | <name>` is appended only for non-Lean tabs (dropped first, after the git
  part). A Lean tab's plain bar is unchanged, so the dozens of pty scenarios pinning it stay valid.
  The chrome bar always shows `{} <name>`.
- `{} lean4` became `{} Lean 4` (`Lang.name`): three strings in `LeanTests/Unit.lean` (U8 status) and
  one in `LeanTests/QuickOpenChromeRegressions.lean` (QA6-213 item list) were updated. The one extra character broke
  QA6-305 (`1 fix` kept at 140 columns) because the bar only fitted with one cell to spare;
  `statusChrome` now also tries each candidate without the supervised ` (pid N) rss=NM` tail (which
  `fitStatus` drops first anyway) before giving up the `fix` part.
- `Unit.lean` `cacheExact` compares against `Scan.Cache.build .lean` (type change of `hl.lex`).
- Tests live in `LeanTests/PerTypeLanguages.lean` (unit + stub + script cells), registered like `C3Image`
  (lakefile `lean_lib C1Tests`, one import + one run line in `LeanTests/Gui.lean`), not in `Unit.lean`.
- `U3Menus` pins only the menu titles and the entry count derived from `Menu.flat`, so no list
  changed there; `C1Lang` checks the View entry.
- Pty scenario number 79 (as the brief); the design note's `78_language_modes` / `lang_status.txt`
  names are superseded by `79_language_modes.txt` / `tests/gui/lang_mouse.txt`.

## Verso blueprint chapters

The Rokicki blueprint chapters are `.lean` files (Verso); they stay `Lang.lean`, engine-attached and
abbreviation-enabled. Only `blueprint/README.md`-style files become Markdown.

## What C2 reuses

- `MarkdownLex.inlines : String → Array Inline` (`text | code | bold | em | link text url | image alt
  url | html`) and `MarkdownLex.inlineToks` (with columns), the same tokenizer the highlighter uses.
- `Lang.markdown`, `EditorDoc.lang`, `Outline.symbols .markdown` (headings with depth and ranges) for
  heading folding / preview anchors, `MarkdownLex.State.fence` for code blocks (`inner` Lean state).

## Open issues

- Bracket matching in non-Lean files still uses the Lean lexer (via `startOfLean`, `.normal` outside
  Lean); brackets inside TOML/JSON strings may match.
- `RunNav` / `RunMenu` token lookups (word at cursor, context menu) still Lean-lex.
- In the first real-input run the app process disappeared right after a status-bar click (no crash
  report, no stderr captured); a fresh instance with stderr captured did the same click, menu and pick
  repeatedly without a problem. Probably external (another agent's run in parallel); worth a look in QA.
- A `Finder` AppleScript query issued while measuring the screen hung (likely an Automation
  permission prompt); it was stopped and the prompt (if any) left unanswered.
