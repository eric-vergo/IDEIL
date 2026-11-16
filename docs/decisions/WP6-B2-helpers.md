# WP6-B2: one home per shared helper, and the variants kept on purpose

Package B2 of round 6 (`docs/PLAN-6.md`), following the review `docs/review/ROUND6-REVIEW.md` (B1).
Behaviour-preserving except the three owner-decided changes in `WP6-B2-decl-heads.md` (Q2) and
`WP6-B2-fixes.md` (Q5, Q6, Q8). Every edge case where two copies differed is pinned in
`LeanTests/SharedHelpers.lean` (`lake exe ideil-b2-test`), written and committed **before** the copies
were merged (each "pins …" commit precedes its merge commit).

## New modules and what they replaced

| Module | Holds | Replaced (sites) |
|---|---|---|
| `Ideil/UI/Theme.lean` (`Theme.bgOr`, `Theme.fgOr`) | slot colour with a default | 14 `bgOf` + 15 `fgOf` one-liners in 15 Px modules, `PxFrame.sl/bgOr/fgOr`; 228 call sites now `s.theme.bgOr` / `fgOr` |
| `Ideil/Core/Hex.lean` | `hexVal?`, `isHexDigit`, `digitUpper`, `hexByteUpper`, `rgbHexUpper`, `hexLower` | 6 nibble parsers (`ColorPicker`, `ThemeSpec` ×2, `Markdown`, `Regex`, `Serve`), `Lex.isHex`, 7 digit tables / formatters (`ThemeSpec` ×2, `ColorPicker`, `Palette`, `Serve.encodeSegment`, `MathImg.hex16`, `Stub.hex8`, `BlueprintCache.hex` — the public names stay as one-line wrappers) |
| `Ideil/Core/Num.lean` | `clampTo` | `Config.clampTo`, `Session.clampTo` (private copies) |
| `Ideil/Core/KeyValue.lean` | `boolStr`, `parseBool?`, `dropBom`, `isSkipped`, `splitKV?`, `render`, `lines` | `UIConfig` and `Session` text formats (private `boolStr`/`parseBool?` ×2, BOM ×4, split ×4, join ×3) and `ThemeSpec.ofLines/ofLinesReport/toText` |
| `Ideil/Core/Text.lean` | `spaces`, `padRight`, `padLeft`, `takeWithin`, `plural`, `leadingSpaces`, `oneLine` | `Diff.pad`, `Markdown.pad`, `Indent.spaces/indentOf`, `Comment.indentOf`, `View.padLeft/oneLine`, `Infoview.plural`, `RunSearch.plural`, `ColorPicker`'s pad, 3 inline space runs; the prefix loop of both `ellipsize`s |
| `Ideil/Core/Ident.lean` | `isIdentChar` (moved from `Regex.lean`), `Buffer.identWordAt?`, the table of the six identifier predicates | `RunDocs.wordAt` / `State.identAt` word test (×2), `Search.isIdentChar` alias |
| `Ideil/Lang/Chars.lean` | `at?`, `isWs`, `chars`, `strOf`, `skipWs`, `matchAt`, `insertAfter`, `deleteAt` | `Lex`'s private `at?`/`isWs`/`strOf`, `ScanUtil`'s copies (re-exported), the splice bodies of `LexCache` and `Scan.Cache` |
| `Ideil/Core/Path.lean` | `withSlash`, `normPath`, `normPathRooted`, `isStrictlyUnder`, `isUnder`, `relTo?`, `relToOr`, `absOf` | `FileTree.normPath/absOf/isAncestor/relTo`, `Git.relTo`, `Setup.normPath/isUnder`; ~45 call sites moved (subject first: `Path.relToOr p root`); 9 trailing-slash idioms; `EngineBridge.absolutize` → `Project.absolutize` |
| `Ideil/Project/ConfigDir.lean` | `configHome`, `resolve`, `canonical`, `readText?`, `writeText` (atomic) | the path rule, read and write of `Config` (+ commands), `ScratchFile`, `Session`, `ThemeFile` (`save` + `saveHome`), `Tree` recent + projects, `BlueprintCache` write; `Session.canonical` |
| `Ideil/Lang/LeanDecl.lean` | `declKeywords`, `modifiers`, `dropPrefix`, `nameOf?`, `head?` | `Search.declaredName?` + its table, `Sorries.declName?` + its table, `OutlineLean`'s two tables (Q2) |
| `Ideil/UI/Debounce.lean` | `Action`, `decide` | the state machines of `State.configKick` and `State.sessionKick` |
| `Ideil/Core/Url.lean` | `percentDecode` (moved from `Serve`) | `RunMarkdown`'s `%20`-only replace (Q6) |
| `State.say` / `withMessage` / `clearMessage` (+ `addMessage` moved from `Session.lean`) | message-only updates | 147 `({ s with message := m }, #[])`, 112 `{ s with message := m }`, 13 `message := ""` in 40 files (mechanical; multi-field updates and the engine-side `message` records left) |
| `State.jumpTo` (`RunPanel.lean`, beside `pushNav`), `FileTree.rootOrCwd` | jump with Go Back; the scan root | `RunChrome.jumpTo` = `RunInfoview.jumpTo`; `RunSearch.searchRoot` = `RunSorries.sorryRoot` |
| `Severity.word` (`Theme.lean`) | `error` / `warning` / `info` | `Infoview.severityWord`, `Panel.severityWord`, `View.severityName`, two inline codicon matches |
| `PanelTab.ring` / `step` (`RunPanel.lean`) | the panel's tab cycle as a table | the 16-arm `nextPanelTab'` match (every arm pinned) |
| `PxIcons` (shared painter section) | `cpClose`, `cpChevR`, `cpChevD`, `cpRefresh`, `hovered`, `sliderFadeMs`, `sliderUnblend` | `cpClose` ×3, `cpChevR/D` ×2, `cpRefresh` ×2, `cpPreview` ×2, `hovered` ×3, `fadeMs` ×2, `unblend` ×2 (`PxTabs.PxScrollUnblend`) |
| `Run*.handle` | one signature `(c : Command) (s : State)` | 11 point-free handlers (`match c, s with` over unchanged arms); `RunM2` (in `RunMouse.lean`) split into `RunTerminal.handle` / `RunSearch.handle`; `RunCodeActions` → `CodeActions.handle` |

## Variants kept on purpose (do not merge)

- **The two `ellipsize`s** (`Layout.ellipsize` cells, `UiMetrics.ellipsize` points): the cell rule keeps one cell for `…`
  (width 1 is `…`), the point rule reserves `…`'s real advance and gives `""` when nothing else fits. Both are thin
  rules over `Text.takeWithin`.
- **The two normalisations** (owner decision Q4: unify only where provably equal): `Path.normPath` (the tree's, textual:
  `../a` and `/..` kept, `""` is `.`) and `Path.normPathRooted` (setup's: `..` clamps at the root, a leading `..` of a
  relative path is dropped, `""` is `/`). They differ on absolute paths too (`/a/../..`: `/..` vs `/`; the review's
  "agree on absolute paths" was wrong there), so no caller was moved between them.
- **The two `relTo`s**: `Path.relTo?` (git's: `none` outside or at the root) and `Path.relToOr` (the tree's: the path
  itself outside, `""` for the root written with a slash).
- **Hex output case per caller**: upper case for theme files, the colour picker, palette logs and percent-encoding;
  lower case, zero-padded, for cache keys (`MathImg.key`, `BlueprintCache.fileIn`) and the stub's `ui …` lines.
- **The empty-value rule per settings file** (table in `Project/ConfigDir.lean`): empty = the default path for config,
  scratch, sessions, theme (also `light`/`dark`), empty = **off** for recent/projects, the blueprint cache its own chain.
- **`key = value` with `=` in the value**: refused by `UIConfig` (a line with two `=` is ignored), allowed by the session
  and theme files (split at the first `=`): `KeyValue.splitKV? (eqInValue := false)`.
- **Identifier predicates and Latin-1 letters** (owner decision Q3: leave): six predicates, documented in
  `Ideil/Core/Ident.lean`. `Lex.isIdRest` accepts `é`, whole-word find's `isIdentChar` does not, word motions'
  `Buffer.isWordChar` accepts any non-ASCII non-symbol (`≔`). `ScanUtil.isIdRest` renamed `isAsciiIdRest`.
- `isBlank` ×3 (spaces only / spaces and tabs / an untitled empty tab) and `firstLine` ×3 (to the first newline / the
  first non-blank line trimmed / a scroll position): same names, different meanings — not merged.
- `Verify.clip` (codepoints, no room reserved for `…`), `RunTreeOps.pathUnder` (not normalised, no slash rule),
  `EngineBridge.isUnder` / `realOr` (IO, `realpath`; `Ideil/Rt/` may not use `IO.FS`, so no `Rt/Path`),
  `MathScan.closesFence` / `Markdown.closesFence` (different input types), `Stub.colorStr` (a log format, not the theme
  format): left alone.
- `TexUnicode.lookupAbbrev` keeps its binary search: `Abbrev.lowerBound` lives in `Edit/Abbrev`, which imports
  `Term.Input` and through it `UI.AppMsg` — a `Lang` module must not depend on that (documented at the function).
- On-disk names: `Session.fileName` (unpadded hex of `String.hash`, no extension) and `BlueprintCache.fileIn` (16 lower
  hex digits of another hash, `.json`) unchanged and pinned.

## Dead code

Deleted (25, B1 §3.1): `Verify.firstNonEmptyLine`, `LexCache.rescan` (docstrings now name `rescanN`),
`Chrome.statusRight`, `ContextMenu.itemAtBodyRow`, `EngineBridge.engineCwd`, `EngineBridge.goalsLines`,
`Find.caseSensitive`, `Infoview.wrapLineCells`, `Layout.pxOf`, `PxChrome.edgePad`, `PxIcons.cpBook`, `PxTabs.cpLeft`,
`PxTabs.cpRight`, `PxTargets.at?`, `State.bpCheck`, `State.curImage?`, `State.mdSourceIdx?`, `State.scrollbarDecos`
(module doc fixed), `nextPanelTab`, `RunWeb.isLeanUrl`, `RunWeb.parseFrame?`, `State.otherHas`, `State.goalsWidth`,
`State.infoMaxScroll`, `View.severityStyle`. Later steps also removed `nextPanelTab'` (→ `PanelTab.step`).

Kept from the 31: `Codicon.chevronRight/chevronDown/circleFilled` — `Ideil/UI/Codicon.lean` is generated by
`scripts/gen-codicons.py`, which lists them (removing them is a generator change in `scripts/`, not B2's); the Px modules
use `PxIcons`' named codepoints. `IdeilNative/MIR.lean`'s three: the owner removes `IdeilNative/` (Q7, package B4).
The 14 keep-with-reason and 54 test-only names of B1 §3.2–3.3 are unchanged.

## Deprecated aliases (for the tests; remove when B4 has migrated `LeanTests/`)

Not marked `@[deprecated]` (that warning would fail `lake build --wfail` of the test executables); each carries a
docstring "Deprecated alias (round 6 B2) …". List in `docs/status/WP6-B2.md`.
