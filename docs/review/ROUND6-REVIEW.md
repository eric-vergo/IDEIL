# IDEiL round 6 review (B1): duplication, dead code, module size, API consistency

Package B1 of `docs/PLAN-6.md`. Reviewed tree: `claude/ideil-research-scope-az6yia` at `2536560` (after F-1),
worktree `IDEIL-wt-b1`, docs only (no product or test edits, nothing built). `wt-x1` (scripts) and `wt-d2`
(manual) were read in their worktrees: `wt-x1` touches only `scripts/` (adds `crashpad-off.sh`,
`crashdump-check.sh`, `crashpad_off.py`, one `source` line in 11 scripts, 5 lines in `qa.sh`) and its
`lakefile.lean` differs only by lacking `R6F1Tests` (it branched before F-1), so nothing here conflicts with it.

Every count below comes from a grep or the script run on `2536560`; the command or the tool is named where it
matters. Line numbers drift: **re-grep before editing**. Tools: `docs/review/tools/leandefs.py` (declaration
index, dead-code finder, identical-body finder, clone finder; method in its docstring), its dead-code output
`docs/review/tools/dead-candidates-2536560.txt`, and the raw test/lakefile/C/script sweep
`docs/review/raw/sweep-tests-lakefile-c.md` (made by a Sonnet subagent; I re-counted its headline numbers:
`evs` 31, `Check` abbrev 53, `press` 15, `keys` 9, `click` 13, `mouse` 13, `gui` 20, `createTempDir` 26,
`buildO` 35 lines, `lean_lib` 49, `lean_exe` 12, `target` 41, `ideil_gui_on_main` re-declared in 14 `.m`
files, `lean_io_result_mk_ok(lean_box(0))` 45 — all confirmed).

Size of what was reviewed: 245 tracked production Lean files (`Ideil/ IdeilGui/ IdeilNative/ IdeilSys/` and
the roots) ≈ 59,400 lines (+ `lakefile.lean` 573); `LeanTests/` 63 files, 18,996 lines; `c/` 44 files,
3,351 lines.

---

## 0. Executive summary

The code is less copy-pasted than its history suggests: an exact-clone scan (5-line windows, comments and
strings blanked) finds only 33 clone groups, most of them in the generated `ThemeVsCode.lean`. The duplication
is **structural**: the same small helper re-typed per file (30 identical `bgOf`/`fgOf` lines, 6 hex-digit
parsers, 7 settings-file modules, 5 identifier predicates), the same *shape* re-implemented per surface (19
`cellAt?` back-mappings, 20 `targets`, 23 `ops`, 7 `Geo`/`geo?` pairs), and test scaffolding re-declared per
test file (31 `evs`, 53 `Check`, 47 mouse helpers). The view-model work (B5) is where most of the lines are;
the helper work (B2) is where most of the *readability* is.

**The ten changes with the highest payoff** (order = payoff per risk):

1. **Test support library** (B4): `LeanTests/Support/{Events,Mouse,Fixtures,Check,TempDir}.lean` replaces 31
   `evs`, 11 `cmd`, 10 `hasJob`, 8 `frame`, 9 `keys`/8 `key`/10 typing helpers, 47 mouse helpers, 20 `gui` /
   14 `tui` builders, 53 `Check` abbrevs and 26 hand-cleaned temp dirs (5 never removed). ≈ −600 lines, and
   every new test file shrinks by ~25 lines.
2. **Generated lakefile stanzas** (B4): 43 identical one-root `lean_lib` test stanzas and 33 `buildO` targets in
   6 flag groups become two lists. `lakefile.lean` 573 → ≈ 300 lines; adding a C file or a test file becomes
   one list entry.
3. **One hit path for the pixel GUI** (B5a): `PxFrame.toCell`'s 19-step `cellAt?` ladder, `actionAt?` and
   `PxTargets.targets` collapse into one target list per frame (computed once, not per query: today every
   `cellAt?`/`ops`/`targets` call recomputes `geo? s` and `layout s`; `layout s` is called 197 times in
   production and is not cached).
4. **Settings-file plumbing** (B2): `Ideil/Project/ConfigDir.lean` for the 7 env-override / `off` /
   `disabled` / load / save copies (Config, ScratchFile, Session, ThemeFile, BlueprintCache, Tree recent,
   Tree projects) — and their *differences* written down (empty value means default, off or fallback
   depending on the file). ≈ −90 lines.
5. **Engine client core** (B3): `Ideil/Engine/Client.lean` for the pending table, id allocation, await with
   timeout, fail-pending, reader-EOF epilogue and stderr tail shared by `External` (530 lines) and
   `Supervised` (733). ≈ −150 lines; transport stays per engine.
6. **`bgOf`/`fgOf` ×29 → `PxFrame.bgOr`/`fgOr`** which already exist (B2): 14 `bgOf` + 15 `fgOf`
   one-liners, byte-identical. −29 lines, zero risk.
7. **Lean declaration-head parsing ×3** (B2): `Search.declaredName?`, `Sorries.declName?` and
   `OutlineLean`'s byte scanner each carry their own keyword and modifier lists, and the lists disagree
   (`meta`, `local`, `coinductive`, `irreducible_def`). One `Ideil/Lang/LeanDecl.lean` (tables + `head?`).
   ≈ −60 lines and a real consistency fix (needs an owner decision, §1.9).
8. **Debounced save ×2** (B2): `Session.kick` and `RunBounds.configKick` are the same state machine
   (pending value + first-seen time + delay + quitting) → `Ideil/UI/Debounce.lean`.
9. **`State.withMessage`** (B2): 299 `with message :=` updates in 40 files, 119 of them
   `{ s with message := … }, #[]`; plus 19 clears. Two helpers (`say`, `withMessage`) make the handlers read
   as what they do.
10. **Module splits** (B5j, partly earlier): `State.lean` 1,958, `EngineBridge.lean` 1,601 (its `poll` is one
    300-line function), `View.lean` 1,359, `App.lean` 1,077 (its `runCmd` is one 400-line, 63-arm `match`).

**Expected reduction** (measured where possible, else estimated from the sites): B2 ≈ −450, B3 ≈ −150,
B4 ≈ −850 (tests ≈ −600, lakefile ≈ −250), B5 ≈ −800 ± 400 (the uncertain one), dead code ≈ −120 (measured: the 31 declarations with their docstrings). **Total
≈ −2,400 lines** (≈ 3 % of production + tests) — the value is in one home per concept, not in the count.

**Main risks.** (a) B5's "unit-independent box model" is not viable as written (§5.1): the pixel layout is
VS Code's point constants, not a scaled cell grid; the VM must carry content and *semantic* targets, each
painter keeps its own geometry. (b) Merging helpers that look identical but are not (both `ellipsize`s differ
at width 1, both `normPath`s differ on relative paths and `""`, hex output differs in case, the empty-env rule
differs per settings file). Every such difference is listed in §1 with the decision it needs. (c) On-disk
names (session file names, blueprint-cache file names) must not change; they look like the same hash code
but are not (§1.4, §6). (d) B2 touches ~60 files lightly; it must land before B5 and not overlap B4 in
`LeanTests/` (§7).

**Counts.** 29 duplication clusters (the plan's 13, re-verified, and 16 found here: §1.1–1.25, §2.1–2.4),
≈ 1,300 verified sites (≈ 700 in production, 299 of them the message updates; ≈ 600 in tests, lakefile, C and
scripts); dead code: 99 candidates from the script, 31 confirmed deletions, 14 keep-with-reason (one of them a script
false positive), 54 test-only (kept, listed); 16 hand-written files over 600 lines (+ 2 generated), 9 of them with a
proposed split.

---

## 1. Duplication clusters — production code

Columns: **sites** (verified), **differences** (what a merge must preserve), **home** (module, name,
signature), **pkg**, **risk**, **pinning tests** (what must stay green unchanged; "suite" = the stub /
`ideil-test` suites).

### 1.1 Theme slot colour with a default (`bgOf`/`fgOf`) — plan item

| | |
|---|---|
| Sites | `def bgOf` ×14: `PxDialog:29 PxFind:34 PxHelp:22 PxHover:39 PxMenu:29 PxPanel:27 PxPick:31 PxScroll:26 PxSide:43 PxTabs:139 PxThemeEd:23 PxTitle:33 PxWeb:21 PxWelcome:29`; `def fgOf` ×15: the same files + `PxCrumbs:81` (fg only). All byte-identical one-liners (`leandefs.py dupbodies`). Already existing: `PxFrame.bgOr :31`, `fgOr :34`, `sl :28` (same body). |
| Differences | none |
| Home | `Ideil/UI/Theme.lean`: `Theme.bgOr (th : Theme) (x : ThemeSlot) (d : Color) : Color`, `Theme.fgOr`; `PxFrame.bgOr/fgOr` become `s.theme.bgOr`. Call sites inside the 15 modules keep the short name through `open` or become `s.theme.bgOr` (prefer the latter: 1 grep-able spelling). |
| Pkg / risk | B2 / none |
| Tests | suite, GUI goldens 0 px |

### 1.2 Path helpers — plan item (`relTo` ×2), grown

| | |
|---|---|
| Sites | `relTo` ×2: `FileTree.relTo :102` (returns `p` itself when outside), `Git.relTo :205` (`Option`). `normPath` ×2: `FileTree.normPath :81`, `Project.Setup.normPath :159`. `isUnder`/ancestor ×4: `Setup.isUnder :168` (pure), `EngineBridge.isUnder :1092` (IO, also after `realPath`), `FileTree.isAncestor :96` (proper ancestor), inline `RunTreeOps:241`. Prefix tests inline: `RunDiff:139`, `Reduce:759`, `EngineMain:302`, `FileTree:116`. Trailing-slash idiom `if x.endsWith "/" then x else x ++ "/"` ×12 (`RunWebJump:87 DocsUrl:68,92 FileTree:98 Git:207 RunWorkspace:125 RunBlueprintFresh:84 Tree:109 Setup:171 Raylib:148,481`, grep `endsWith "/" then`). `absolutize` ×2 identical (`Workspace:58`, `EngineBridge:167`). `realOr` private in `EngineBridge:880`. |
| Differences | **`normPath` differs**: FileTree keeps a leading `..` of a relative path and maps `""` to `"."`; Setup drops a leading `..` and maps `""` to `"/"`. Both agree on absolute paths (checked by hand on `/a/../..`, `/a/./b/`, `/`). `relTo`: FileTree drops `r.length + 1` and returns `""` for `p == root`; Git returns `none` for `p == root`. `isAncestor` is strict, `isUnder` is not. |
| Home | `Ideil/Core/Path.lean` (pure, no IO): `normPath (p : FilePath) : FilePath` (FileTree semantics; B2 checks every `Setup.normPath` caller passes an absolute path, else keeps a `normPathAbs` alias with Setup semantics), `isUnder (p dir : FilePath) : Bool` (normalised, inclusive), `isStrictlyUnder`, `relTo? (p root : FilePath) : Option String` (`none` outside or equal), `relToOr (p root) : String` (FileTree's), `withSlash (s : String) : String`, `absolutize (p cwd)`. IO variant `Ideil/Rt/Path.lean`: `realOr`, `isUnderReal (p root) : IO Bool` (EngineBridge's). |
| Pkg / risk | B2 / low (medium for `normPath`) |
| Tests | `LeanTests/WebPageRegressions.lean:84` (normPath/isUnder), `W1`/`Unit` tree tests, suite; new unit tests for every difference above |

### 1.3 Text: ellipsize, padding, small string helpers — plan item

| | |
|---|---|
| Sites | `ellipsize` ×2: `Layout.ellipsize :29` (cells, `charWidth`), `UiText.ellipsize :86` (points, font advances). `Verify.clip :79` (codepoints, private). Pad: `Diff.pad :177` (private), `Markdown.pad :495` = `Indent.spaces :22` (identical bodies), `View.padLeft :52`; inline `List.replicate n ' '` / `pushn ' '` ×19 in 15 files (grep). `firstLine` ×3 (`BuildPanel:93`, `EngineBridge:259` private, `RunGit:68`), `isBlank` ×3 (`Comment:16`, `Markdown:108`, `State:1230` on `EditorDoc`, different meaning), `plural` ×2 (`Infoview:254`, `RunSearch:132`), `indentOf` ×4 (`Comment:14` = `Indent:19` identical, `Chrome:179`, `Outline:32`), `oneLine` (`View:55`). |
| Differences | The two `ellipsize`s: the cell one reserves exactly one cell for `…` and returns `"…"` at width 1; the point one subtracts the real advance of `…` and returns `""` when nothing but the ellipsis would fit. A generic `ellipsizeBy (adv : Char → Nat) (ellW : Nat) (t) (w)` with an `emptyWhenOnlyEllipsis` flag keeps both. `isBlank` on `EditorDoc` means "untitled and empty", not "whitespace": rename, do not merge. |
| Home | `Ideil/Core/Text.lean`: `spaces`, `padRight (s) (n)`, `padLeft`, `ellipsizeBy`, `firstLine`, `plural (n) (word) (pl := word ++ "s")`, `indentOf (s) : Nat`, `oneLine`. `Layout.ellipsize` and `UiText.ellipsize` stay as two-line wrappers (callers unchanged). |
| Pkg / risk | B2 / low |
| Tests | `ellipsize` is pinned by many golden strings (tab labels, rows): suite + pty byte-identical; new unit tests at widths 0, 1, 2, exact fit |

### 1.4 Hex digits and colour text — plan item (×5), grown to ×6 + 7 formatters

| | |
|---|---|
| Sites | hex-nibble parsers ×6: `ColorPicker.hexVal :109`, `ThemeSpec.hexNibble? :138`, `ThemeSpec.hexVal? :405` (two in one file), `Markdown.hexVal? :59`, `Regex.hexVal :224`, inline in `Serve.percentDecode :36`; `Lex.isHex :98`. Formatters: `ThemeSpec.hexByte :158` + `hexDigitsU :156`, `ThemeSpec.hex2 :395` + `hexDigits :393` (same table twice in one file), `ColorPicker.hexDigit :101`/`hexOf :104`, `Palette.hexOf :53`, `MathImg.hex16 :60`, `Stub.hex8 :102`, `BlueprintCache.hex :151`, `Arm64.hex :81`. `colorStr`/`styleStr` ×2: `ThemeSpec:398,427` vs `Stub:64,71`. |
| Differences | **Case**: `ThemeSpec`, `ColorPicker`, `Palette` print upper case; `MathImg.hex16`, `Stub.hex8`, `BlueprintCache.hex` print lower case (via `Nat.toDigits`). `MathImg.hex16` and `BlueprintCache.hex` are the same function (16 lower-case digits, zero-padded). `Stub.colorStr` is a **log format** (`fg=…`), not the theme-file format: keep it separate. |
| Home | `Ideil/Core/Hex.lean`: `hexVal? (c : Char) : Option Nat`, `hexByteUpper (v : Nat) : String`, `hexLower (n : Nat) (digits : Nat) : String`, `rgbHex (r g b : Nat) : String` (`#RRGGBB`). |
| Pkg / risk | B2 / low (output case must stay per caller: cache keys and log lines are compared byte-wise) |
| Tests | theme round trip (`T1Coverage`, `Unit` theme tests), stub logs, `R6M2Math` keys |

### 1.5 Clamp and range — plan item (`clampTo` ×2)

`Session.clampTo :81` and `Config.clampTo :143` are identical private one-liners; `Config.clamp :47,147`
use it. Home: `Ideil/Core/Num.lean`: `clampTo (r : Nat × Nat) (v : Nat) : Nat`, `clampIdx` (the common
`min i (n - 1)` / `n - min n 1` idiom: 40+ inline sites, leave inline unless touched). B2, none.

### 1.6 Identifier / word predicates — plan item (`wordAt` ×3, ident-char ×4), grown to 6 predicates

| | |
|---|---|
| Sites | Predicates: `Core.isIdentChar` (`Regex.lean:44`, Unicode ranges), `Lex.isIdRest :68` (the Lean lexer's exact rule: `isLetterLike`, subscripts), `Buffer.isWordChar :207` (motions: any non-ASCII non-symbol), `ScanUtil.isIdRest :20` (ASCII), `Regex.isWord :164` (`\w`), `OutlineLean.isAsciiIdRest` (bytes). Aliases: `Completion.isIdChar :57` = `Buffer.isWordChar`, `Search.isIdentChar :67` = `Core.isIdentChar`, `Indent.identChar :28`. "Identifier word at a position" ×2 with the same rule: `RunDocs.wordAt :43`, `RunNav.identAt :62` (+ comment check). Other `wordAt`s: `Buffer.wordAt :241` (motion word, different), `OutlineLean.wordAt :120` (bytes). |
| Differences | They are **not** one predicate: `Lex.isIdRest` is a copy of Lean 4.35's own rule (`isLetterLike`: Greek but `λΠΣ`, Coptic, polytonic Greek, letter-like block, script/double-struck, **Latin-1 and Latin Extended-A letters**; numeric and letter subscripts); `Core.isIdentChar` accepts `0x370–0x3FF` minus `λΠΣ` and `0x2070–0x209C` but **no Latin-1/Extended-A letters** (`é` ends a word for whole-word find but not for the lexer); `Buffer.isWordChar` accepts any non-ASCII character outside a symbol list (e.g. `≔`). Whole-word find (A3) uses `Core.isIdentChar`; highlighting uses `Lex.isIdRest`. |
| Home | `Ideil/Core/Ident.lean`: move `isIdentChar` there from `Regex.lean` and document all six with their purposes; `identWordAt (b : Buffer) (p : Pos) : Option (Nat × Nat)` for RunDocs/RunNav. **Do not merge the predicates** in B2 (behaviour change); see open question Q3. Rename `ScanUtil.isIdRest` → `isAsciiIdRest` (two different `isIdRest` in one namespace tree is a trap). |
| Pkg / risk | B2 / low (moves, renames) |
| Tests | `R6A3Find` whole-word cases, `C1Lang`, completion tests |

### 1.7 Settings-file plumbing — plan item (×5), actually ×7

| | |
|---|---|
| Sites | `Project/Config.lean:19–46` (`pathFor`, `disabled`, `path`, `load`, `save`; also the `commands` sibling), `Project/ScratchFile.lean:17–74` (13-line clone of Config's head, `leandefs clones`), `Project/Session.lean:20–96` (`dirFor`, `disabled`, `testDir`, `dir`, `loadFrom`, `saveTo`), `Project/ThemeFile.lean:26–100` (`pathFor`, `disabled`, `themeEnv`, `read?`, `save`, `saveHome` — `save` and `saveHome` share a 5-line write block), `Project/BlueprintCache.lean:359–425` (`disabled`, `dirFor` with XDG and macOS rules, atomic `saveIn`), `Project/Tree.lean:90–104` (`recentDisabled`, `recentFile`) and `:155–165` (`projectsFile`). `initialize disabled` ×5 + `recentDisabled`; `.config / "ideil"` literal ×6. |
| Differences | **Empty value**: Config/ScratchFile/Session treat `IDEIL_X=""` as "the default path"; Tree treats it as **off**; BlueprintCache as "fall back to `IDEIL_CONFIG`'s sibling, then the platform dir". ThemeFile also accepts `light`/`dark` as "default path". Session has a `testDir` override. Only BlueprintCache (and `Raylib.lean:455`) write atomically (tmp + rename); the others write in place. Read errors: Session moves a bad file to `.bad`; the others return `none`/`#[]`. |
| Home | `Ideil/Project/ConfigDir.lean`: `structure SettingFile where env : String; name : String; emptyMeans : EmptyRule := .default` with `EmptyRule = default | off`, `resolve (f) (env home : Option String) : Option FilePath` (pure; the `pathFor`s become instances of it — unit-testable as today), `path (f) (disabled : IO.Ref Bool) : IO (Option FilePath)`, `readText? (p) : IO (Option String)`, `writeText (p) (t) (atomic := false) : IO Bool`, `configHome (home) : FilePath`. Each module keeps its public API (`Config.load` etc.), shrinking to the parse/print part. Atomic writes everywhere = behaviour change → owner question Q5, not B2. |
| Pkg / risk | B2 / medium (each rule pinned by home-leak and harness defaults; `scripts/home-leak-check.sh` must stay green) |
| Tests | `home-leak-check.sh`, `W3Mru`, session tests (`Unit` session block, `R6S5…`), `T1Coverage` theme, BlueprintCache tests (`B9Fresh`, `R6S5Resident`) |

### 1.8 Status message updates — plan item (×112), actually ×119 / ×299

`grep 'with message :='` in production: **299** lines in 40 files (top: `RunWebJump` 23, `RunPanel` 22,
`RunTreeOps`/`RunNav`/`RunGit` 15, `Reduce` 14, `CodeActions` 13); **119** are the exact
`{ s with message := … }, #[]` return (13 wrapped in `some (…)`); 19 clear the message (`:= ""`); 5 combine
it with other fields. Existing helpers: `Session.addMessage :201` (append with `; `), `PxDialog.noteMessage`.
Home: `Ideil/UI/State.lean` (or `State/Message.lean` after the split): `State.withMessage (s) (m : String)
: State`, `State.say (s) (m) : State × Array Cmd := (s.withMessage m, #[])`, `State.clearMessage`, and move
`addMessage` next to them. B2, none (pure sugar). Tests: suite.

### 1.9 Lean declaration heads and keyword tables — found here

| | |
|---|---|
| Sites | `Search.declaredName? :158` + private `declKeywords :153`; `Sorries.declName? :77` + `declKeywords :71`; `OutlineLean.declKeywords :128`, `modifiers :131`, `otherCommands :136` (byte scanner); `Lex.keywords :74` (highlighting). Two word-split parsers (Search, Sorries) are 25-line near-copies. |
| Differences | Keyword lists: Search/Sorries include `irreducible_def`, Outline includes `coinductive` and not `irreducible_def`. Modifiers: Search lacks `local`, `meta`; Sorries lacks `meta`; Outline has all. Results: Search returns `none` for an unnamed `instance :`; Sorries returns `"instance"`. The `fuel` loops in Sorries vs `while true` in Search. |
| Home | `Ideil/Lang/LeanDecl.lean`: `declKeywords`, `modifiers`, `commandKeywords` (one table each, documented), `head? (line : String) : Option (kw : String × name? : Option String)`; `declaredName?` = `head?` then `name?`, `declName?` = `head?` then `name?.getD kw`. OutlineLean keeps its byte scanner but takes its tables from here. |
| Pkg / risk | B2 / medium: unifying the tables changes which lines count as declarations in Search/Sorries/Outline. Q2. |
| Tests | `B5Sorries`, `WP5-O1` outline tests (`LeanTests/O1*`), `R6F1Fixes` QA9-112 (`declLine?`) |

### 1.10 Lexer helper copies — found here

`Lex.lean` has private copies of `ScanUtil`'s `at? :94`, `isWs :96`, `strOf :221` (identical bodies), because
`ScanUtil` imports `Lex` (for `Span`/`Kind`). `Lex`/`Scan` both have `insertLines`/`deleteLines` (`Lex:389,398`,
`Scan:76,84`, identical splices over different cache types). `MathScan.closesFence :273` vs
`Markdown.closesFence :140` (different input types, same rule — check: MathScan allows trailing blanks, the
Markdown one requires only fence chars after trimming: same). Home: `Ideil/Lang/Chars.lean` (no imports):
`at?`, `isWs`, `strOf`, `skipWs`, `matchAt`; `Lex` and `ScanUtil` import it. A generic
`Ideil/Lang/LineCache.lean` `splice` for the two caches. B2, low. Tests: `C1Lang`, `lex_sample`, R6M1 scanner
cases.

`TexUnicode.lookupAbbrev :66` re-implements `Abbrev.lowerBound :27` (same binary search, `leandefs clones`).
Use `Abbrev.lowerBound`. B2, none.

### 1.11 Severity words and icons — found here

`severityWord` ×2 identical (`Infoview:208`, `Panel:89`) + `View.severityName :37` (identical; used at `View:1071`) + the same
`match` inline as a codicon name in `PxInfoBody:114`, `PxPanel:181`; `severityStyle` ×2 (`Infoview:206` real,
`View:35` dead alias). Home: `Theme.lean` `Severity.word : Severity → String`. B2, none.

### 1.12 Engine enum names — found here

`symbolKindName` and `completionKindName` in both `EngineMain.lean:311,330` and `EngineBridge.lean:1076,1081`.
They differ on purpose: EngineMain prints `.theorem | .constant` as `other` (the `tests/engine` goldens).
Home: `Ideil/Engine/Types.lean` `SymbolKind.name`, `CompletionKind.name`; EngineMain maps the two new kinds
itself. `tokenKindName`, `fmtSpanKind` (EngineMain only) move with them. B3, low. Tests: `tests/engine/run.sh`.

### 1.13 Small codicon and hover helpers in the Px modules — found here

`hovered` ×3 identical (`PxPanel:29`, `PxSide:45`, `PxTabs:136`); `PxScroll.unblend :74` and
`PxTabs.PxScrollUnblend :116` identical (the second says so in its docstring); codicon constants re-declared per
module: `cpClose` ×3 (`PxFind:30 PxPanel:25 PxTabs:26`), `cpChevR`/`cpChevD` ×2 (`PxFind:23,24 PxSide:34,35`),
`cpRefresh` ×2, `cpPreview` ×2, while `Codicon.chevronRight/chevronDown/circleFilled :261–271` exist unused and
`PxIcons` has more. `font : Nat := 13` ×9, `rowH` ×6, `fadeMs` ×2 (`PxScroll:103`, `PxTabs:113`). Home:
`Ideil/UI/PxIcons.lean` (named codepoints, one place), `PxFrame` / `VM/Types` (`hovered`, `unblend`), a
`PxMetrics` namespace for the shared font sizes. B2 (constants, `hovered`, `unblend`), the rest B5. None.

### 1.14 Debounced save — found here

`Session.lean:178–193` (session) and `RunBounds.lean:103–113` (`configKick`) are the same 12-line state
machine: skip when off; equal to saved → clear pending; else remember `(value, firstSeenMs)`, save after
`2000 ms` unchanged or at quit. Home: `Ideil/UI/Debounce.lean`: `structure Pending (α) where value : α;
since : Nat`, `step [BEq α] (saved : Option α) (pending : Option (Pending α)) (cur : α) (now delay : Nat)
(quitting : Bool) : Option (Pending α) × Bool` (new pending, save now). B2, low. Tests: session and config
debounce tests (`Unit` W-blocks, `F4Fixes`). Related but different: `RunChrome` throttles (`synThrottleMs`,
`retryMs`), `Undo` gap, `Loop` background frame rule — leave.

### 1.15 Two panel-tab cycles — found here

`RunPanel.nextPanelTab' :409` and `nextPanelTab :425` (dead) encode the tab ring twice; `PanelState.nextTab`
uses the primed one. Delete `nextPanelTab`, rename the primed one, and express the ring as one array
(`PanelTab.order`) with `next`/`prev` by index — the `match` ladder wants a table. B2, low. Tests: panel-cycle
tests in `Unit`/`B5Sorries`.

### 1.16 Jump to a position — found here

`RunChrome.jumpTo :229` and `RunInfoview.jumpTo :104` have identical bodies. Home: `State.jumpTo` next to
`pushNav`. Also `RunSearch.searchRoot :35` = `RunSorries.sorryRoot :36` (identical; `State.workspaceRoot`).
B2, none.

### 1.17 Config / session text format — found here

`UIConfig` (`UI/Config.lean`) and `Session` (`UI/SessionText.lean`) share `boolStr`/`parseBool?` (identical
private copies, `Config:82,84`, `SessionText:63,65`) and the same `key = value` line format with
`toLines`/`ofLines`/`toText`/`ofText`; `ThemeSpec` has a third `ofText`. Home: `Ideil/Core/KeyValue.lean`:
`boolStr`, `parseBool?`, `parseLine? (l) : Option (String × String)`, `render (pairs)`. B2, low (format pinned
by round-trip tests). Tests: config and session round trips, `home-leak`.

### 1.18 `ps` sampling ×3 — found here

`Supervised.sample :422` (rss+time), `EngineMain.rssMb? :430` (rss), `EngineMain.watch :460` (time inline).
Home: `Ideil/Rt/Proc.lean` `psSample (pid) : IO (Option (rssKb : Nat × cpuMs : Nat))`. `runWithTimeout` ×2
(`Verify:124`, `Setup:51`) are thin wrappers of `Rt.IO.run` with different result shapes: leave. B3, low.
Tests: `tests/engine/run.sh` watch test, `LeanTests/Engine` watch tests.

### 1.19 Supervised watchdog formula twice — found here

`Supervised.watchLimit :361` (tested, unused) and the inline `limit` in `watchDecide :382` compute the same cap
(the latter from `ref` instead of `baseline`). Make it `watchLimit cfg baseline ref` and call it. B3, none.
Tests: `LeanTests/Engine.lean:417–419`.

### 1.20 Percent decoding — found here

`Serve.percentDecode :35` is the only decoder; `RunMarkdown:224` replaces only `%20` before opening a link
(a bug for `%23`, `%C3%A9`). Move `percentDecode` to `Ideil/Core/Url.lean` and use it there — a behaviour
fix, so **not B2**: a QA row for the next fix pass (`QA9-…`), or B2 with the owner's OK (Q6).

### 1.21 `Run*.handle` signatures — plan item (10 + 17), actually 11 + 21

`grep '^def handle : Command → State'` = 11 (RunWeb, RunWebJump, RunDocs, RunSplit, RunWebTab, RunImage,
RunBlueprint, RunMarkdown, RunSorries, RunDisk, RunBlueprintFresh); `grep '^def handle (c : Command) (s :
State)'` = 21. 32 handlers in `Run.lean:55` `handlers`. Rule: `def handle (c : Command) (s : State) : Option
(State × Array Cmd)` everywhere (the named form reads better in the `match`; point-free bodies become
`match c with`). Also: `RunM2` (terminal + search-again commands) lives inside `RunMouse.lean:306` — move it to
`RunTerminal`/`RunSearch` (its two commands) and drop the namespace. `RunCodeActions.handle` lives in
`CodeActions.lean` (namespace ≠ file): rename the file or the namespace. B2, none. Tests: suite.

### 1.22 Engine clients `External` vs `Supervised` — plan item (B3)

Verified shared names (10): `Conn`, `State`, `send`, `request`, `await`, `failPending`, `readerLoop`,
`stderrLoop`, `kill`, `spawn`, `shutdown`, `create`. Identical: `failPending` (`External:105`,
`Supervised:163`); near-identical: `await` (External also sends `$/cancelRequest`), the reader-EOF epilogue
(wait for the exit code with a deadline, compose `… exited (exit code N): <stderr tail>`, clear busy,
fail pending), the stderr tail (20 lines), the generation counter. **Differences a core must keep**: transport
(`IO.Process.Child` + LSP framing vs `Rt.IO` fd + one JSON line; External stays on `IO.Process` by decision
WP-09-external-io), id type (`RequestID` vs `Nat`) and **id allocation** (External uses `n` then `n+1`,
Supervised `n+1`), a request on a dead worker (Supervised resolves `"no worker"` at once; External sends into
nothing), `kill` (External kills only when not yet exited; Supervised always kills and closes stdin), EOF
deadline 500 ms vs 1000 ms (+ stderr-done wait and the stack-overflow message in Supervised), progress rate
limiting (External only). Home: `Ideil/Engine/Client.lean`: `Pending (Id Resp) := IO.Ref (HashMap Id
(Promise (Except String Resp)))` with `register`, `resolve`, `failAll`, `awaitFor (timeoutMs) (onTimeout : IO
Unit)`; `Tail` (bounded stderr lines); `exitReport (code? tail : …) (who : String) : String`;
`awaitExit (exitCode : IO.Ref (Option UInt32)) (deadlineMs)`. Both engines keep their `Conn`/`State` and call
these. B3, medium. Tests: `tests/engine/run.sh`, `ideil-engine-test`, the rok engine check, CPU measurement
(QA8-318).

### 1.23 Hit-testing across `PxTargets`/`RunMouse`/`RunBounds`/`Loop` — plan item (B5a)

Verified shape: `PxFrame.toCell :70–105` asks 19 `cellAt?`s in a fixed priority (status, dialog, help, title,
menu, pick, find, hover, scroll, tabs, side, crumbs, welcome, theme editor, infoview strip, infoview body,
panel lists, image, panel; `leandefs dupnames`: `cellAt?` ×19, `targets` ×20, `ops` ×23, `Geo`/`geo?` ×7);
`PxFrame.actionAt? :251` asks `PxFind.toggleAt?`, `PxTabs.actionAt?`, `PxSide.actionAt?`; `PxTargets.targets
:43` concatenates the 20 `targets`; `Loop.remapMouse :167`, `pixelAction :177`, `legacyCell :194`,
`resolveTargets :212` glue it to the cell reducer. On the cell side, per-surface `buttonAt` ×6 (`Dialog:97
Find:339 Panel:220 RunImage:45 RunMarkdown:56 RunWebTab:86`), `buttonCells` ×4, `Layout.hit :555`,
`Scrollbar.hit :60`. Each Px query recomputes `geo? s` (and through it `layout s`). Plan and corrections in §5.

### 1.24 Page-tab chrome — found here

`area` ×5 (`RunImage:28 RunMarkdown:53 RunWebTab:71 ThemeEditor:115 Welcome:83`; identical normalised bodies),
`Action`/`buttons`/`buttonAt` per page (`RunImage:34,38,45`, `RunMarkdown:44,48,56`, `RunWebTab:48,…,86`).
One `Ideil/UI/PageBar.lean` (`area (s) : Rect`, `Button`, `buttonAt`) — B5h.

### 1.25 List-popup arithmetic — found here

`scrollBy` ×5 (`ContextMenu:321 Hover:72 Infoview:650 QuickPick:370 Scratch:212`), `maxScroll` ×4, `moveSel` ×3,
`selected?` ×3, `rowAt` ×7, `maxRows` ×3. Shapes agree (clamp scroll to `[0, n - visible]`, keep the selection
visible) but each holds its own state type. Home: `Ideil/UI/ListView.lean`: `structure ListPos where sel scroll
: Nat`, `scrollBy`, `moveSel (wrap : Bool)`, `ensureSel (visible)`, `rowAt?`; the five states embed a
`ListPos`. B5c/B5e (with their surfaces), medium (field paths change in tests).

### 1.26 Process spawning, file IO, JSON — checked, mostly fine

Spawning is centralised in `Ideil/Rt/IO.lean` (`spawn`, `run`) and `Rt/Pty`; the only other spawner is
`External` (on purpose). File reads/writes go through `Rt.IO` except `IdeilGui/Raylib.lean:456`
(`IO.FS.writeFile`, GUI side, allowed). JSON: Lean's `Json` everywhere; `BlueprintManifest.str/arr :26,31` vs
`Rt/Interp/Prim.str/arr :33,37` share names only. No cluster.

### 1.27 Regex engine vs existing search (round 6) — checked, already unified

A3 put both searches on `SearchQuery` (`Find.lean:44`) and `Find.search`; `Project.Search.searchFiles` calls
`Search.inLines` → `Find.search`. Two leftovers: `Find.caseSensitive :124` (smart case, dead: `SearchQuery.caseOn`
replaced it) and `SearchQuery.compiled? :60` compiles the regex **per call**, i.e. once per file in
`searchFiles` and per frame in highlighting (perf, not duplication: cache the compiled regex in the query or
the find state; B2 may do it, zero output change).

### 1.28 Round-6 modules (math, keyed serve, resident blueprint, live resize, web views, injectors)

- `MathScan` (515), `DisplayMap` (177), `MathView` (168), `MathImg` (86), `TexUnicode` (262): no copies besides
  §1.10 (`closesFence`, `lookupAbbrev`); `MathScan.Cache` vs `Scan.Cache` follow the same invalidate-with-the-
  lexer rule but differ in payload — leave.
- `Serve` keyed: `Serve.get? :272` unused in production (test-only, keep); clean.
- Resident blueprint session (`Build.lean`, `BlueprintCache.lean`): uses `Session.canonical` for the root key —
  good reuse; `BlueprintCache.hex` duplicates `MathImg.hex16` (§1.4).
- Live resize (`Loop.liveResize :483`, `c/ideil_gui_live.m`): clean.
- Web view C files 1–5, injectors 1–3: see §2.3; they are split only to respect the 100-line rule and redeclare
  the same prototypes.

### 1.29 Hash / file names on disk — do not unify

`Session.fileName :38` (`Nat.toDigits 16 root.hash`, unpadded, no extension) and `BlueprintCache.fileIn :386`
(`hex (hash canon) ++ ".json"`, padded, a different hash) name existing users' files. Unifying them would orphan
sessions and caches. Keep; document side by side in `ConfigDir`.

### 1.30 Layering smells found while reading (no duplication, but they block clean homes)

- `Layout.lean` imports `BuildPanel` (geometry depends on a panel's UI module), `State.lean` imports 30 modules
  (every UI state type), `View.lean` imports four `Run*` reducer modules (`RunImage`, `RunMarkdown`,
  `RunWebTab`, `RunDialog`) because their `draw` functions live there. The VM layer must sit between `State`
  and `View`; drawing functions in `Run*` modules move to `VM/` or `View/` in B5h.
- `Engine/Types.lean` hosts `Ideil.Kernel.Route` and `Ideil.Kernel.Verify` types (`:388–451`): move to
  `Ideil/Kernel/Types.lean` (B3).
- 65 trailing comments on `import` lines (`-- round N`, `-- M1`, …; `grep '^import .*-- '`): C2's ticket sweep.

### 1.31 Not duplication, though the names repeat

`handle`, `draw` (×12), `ops`, `targets`, `State` (×11, per lexer/engine), `scanLine` (×9, one per language),
`load`/`save` (×6), `parseArgs`/`usage`/`main` (×4/×3/×4, one per executable): same role, separate types.
Fine as is (namespaces carry the meaning). `Theme.Severity` vs `Engine.Severity`: two types on purpose (the
UI core stays free of the engine).

---

## 2. Duplication clusters — tests, lakefile, C, scripts

Raw lists with every `file:line`: `docs/review/raw/sweep-tests-lakefile-c.md`.

### 2.1 Test scaffolding — plan item (`press` ×15, `keys` ×8, ~95 temp dirs)

| Helper | Defs (verified) | Identical | Home (`LeanTests/Support/…`) |
|---|---|---|---|
| `evs` (fold events through `update`) | 31 (29 files; `Unit` has 2) | 30 byte-identical; `W5ThemeMouse:18` returns `State` | `Events.evs`, `Events.evsS` |
| `cmd` | 11 | 7 (`evs s [.app (.command c)]`) | `Events.cmd` |
| `hasJob` | 10 | 10 | `Events.hasJob` |
| `frame` | 8 | 7 | `Events.frame` |
| `keys` / `key` / `typed`/`typeStr`/`typeIn` | 9 / 8 / 4+8 | 4 / 5+2 / 4 | `Keys.keys`, `Keys.key`, `Keys.typed` (one name, two arities) |
| `mouse` / `press` / `release` / `click` | 13 / 15 / 6 / 13 (47 total) | 8 / ~3 / – / – (≥ 8 shapes for `press`) | `Mouse.{mouse,press,release,click}` with `pt? : Option (Nat × Nat)` for the GUI forms |
| `gui` / `tui` / `tdoc` / `doc` | 20 / 14 / 6 / 5 | the `FileTree.ofRoot "/w" "/" … withChrome (some "on")` body ×24 | `Fixtures.gui`, `tui`, `doc` |
| `abbrev Check := String → Bool → String → IO Unit` | 53 files | 53 | `Check.Check` + `Check.Counter` (the three counter runners `Gui:71`, `Engine:23`, `Unit:33` share one `Result`) |
| temp dirs | `createTempDir` ×26 in 18 files, ad-hoc `/tmp` paths ×3, `$TMPDIR` ×3; cleanup inline (`removeDirAll` ×21, `Rt.IO.removeAll` ×8); **none in `try/finally`**; never removed: `F1Round4:104 FVRound4:44 F2Round4:42 Unit:2865 Unit:2881` | — | `TempDir.withTempDir (f : FilePath → IO α) : IO α` (removes in `finally`) |
| `disabled.set true` block | 6 lines, in `Gui` and `Unit` mains | 2 | `Support.disableHomeFiles : IO Unit` (also used by `Engine`) |

Runner: no runner module; `LeanTests/Gui.lean:375–494` lists 56 `X.run (fun n ok d => check r n ok d)` by
hand. Keep the explicit list (it is the order and the registry) but make it `#[("name", X.run), …]`. B4;
risk low; oracle: **every suite's check count printed before/after must be equal**. Note:
`press` names three different things (a key, a cell mouse press, a point press) — the support module must not
force one name onto all three: `pressKey`, `pressAt`, `pressPt`.

### 2.2 `lakefile.lean` — plan item (29 `buildO`, 53 stanzas), actually 34 + 61

`grep -c buildO` = 35 lines = 34 calls (one comment): 33 `target` blocks + the `guiObj` helper (`:304`)
behind 7 more targets; 41 `target`s in all; 31 hand-kept `moreLinkObjs` entries; flag groups: 9× `-O2 -fPIC
-Werror -fobjc-arc -I inc`, 8× `… -I inc -I raylib/include`, 7× `… -fobjc-arc`, 3× `… -I inc`, 2× `… -I inc -I
rl/include`, 2× `… -fobjc-arc -Wno-deprecated-declarations -I inc`, 3 singletons. Stanzas: `lean_lib` 49 (5
production, 44 test: 43 one-root identical + `GuiFeatures` with 12 roots), `lean_exe` 12 (3 production, 3
tooling/bench, 6 tests). Home: a `cFiles : Array (name × src × flags)` list folded into targets (Lake allows
`target` declarations only at top level, so B4 must check whether a loop can declare targets; if not, a
`buildC (name) (src) (flags)` helper keeps each target to one line) and a `testLibs` list for one-root libs.
Output target names and flags unchanged. B4, low–medium (Lake DSL limits). Oracle: `lake build --wfail`, the
link line of `ideil-gui` (`lake -v`) diffed before/after.

### 2.3 C / Objective-C

44 files, 3,351 lines, all < 100 lines (the purity rule), 111 `@[extern]`s, 94 `LEAN_EXPORT`s, no orphan on
either side. Duplication comes from the 100-line split: `void ideil_gui_on_main(void (^b)(void));` re-declared
in 14 `.m` files, `ideil_webview_push` ×6, `GetWindowHandle` ×5, `ideil_gui_wake`, `ideil_webview_get/main/host`
several times; `(__bridge NSWindow *)GetWindowHandle()` ×8 (only `inject3` wraps it); `IDEIL_GUI_SCALE` parsed
3 ways (`ideil_gui.h:75`, `ideil_gui.c:13`, `ideil_gui_math.m:22`); two LRU texture caches with the same
pattern (`ideil_gui_image.c:27`, `ideil_gui_imgmem.c:24`); the tab-separated event queue push/drain twice
(`webview.m:17,80`, `math.m:17,95`); `lean_io_result_mk_ok(lean_box(0))` ×45 in 18 files. Home: one header
`c/ideil_gui_mac.h` (the shared prototypes, `IDEIL_NSWINDOW()`, `IDEIL_UNIT` macro, `ideil_gui_scale()`
declared once) and `c/ideil_gui_queue.{h,c}` (a line queue used by webview and math). The LRU caches differ in
key type (path vs key) and eviction bookkeeping: leave. **Package**: none of B2–B5 owns C; give it to **E**
(purity) or a small B2 sub-step, risk low, oracle: goldens 0 px + `mac-smoke`.

### 2.4 Scripts

No script handles the GUI lock (it is the caller's job, as the rules say). Repeated: repo-root idiom ×13 (4
variable names), `source env.sh` ×7 (4 spellings), `export PATH="$HOME/.elan/bin:$PATH"` ×4, isolation env
blocks hand-written in 5 scripts + 7 `tests/gui` scripts, `gui-smoke.sh` has 40 near-identical drive lines and
16 `mktemp`s without `trap`, ~8 hand-rolled pass/fail counters. Home: `scripts/lib.sh` (`repo_root`,
`isolate_env <pkg>` printing the `IDEIL_*=…` prefix, `pass`/`fail`/`summary`). Package **E** (non-Lean files),
after `wt-x1` lands (it edits the top of 11 scripts). Low.

---

## 3. Dead code

Script: `python3 -I docs/review/tools/leandefs.py dead` (output `docs/review/tools/dead-candidates-2536560.txt`).
Rule: a production declaration is a candidate when its short name does not occur as a token (comments and
strings blanked, `s!` interpolations kept) in any **production** file that can see it (the same file, or a file
importing it transitively; `private` = same file only), outside its own text. Excluded: instances, theorems,
`main`, `@[export]`/`@[extern]`/`@[simp]`/`@[implemented_by]` and other attribute-registered decls. Test and
`manual/` uses counted separately. Conservative on shared short names (a dead `foo` sharing its name with a
live `foo` it can see is not reported). **99 candidates**; each was checked by hand with `git grep -w`.

### 3.1 Delete (31) — no use in production, tests or docs examples

| Where | Name | Note |
|---|---|---|
| `Kernel/Verify.lean:76` | `firstNonEmptyLine` (private) | |
| `Lang/Lex.lean:383` | `LexCache.rescan` | `insertLines`/`deleteLines` docstrings say "follow with `rescan`": update them to `rescanN` |
| `UI/Chrome.lean:267` | `Chrome.statusRight` | |
| `UI/ContextMenu.lean:342` | `itemAtBodyRow` | |
| `UI/EngineBridge.lean:173` | `engineCwd` | wrapper of `Project.engineCwd` |
| `UI/EngineBridge.lean:211` | `goalsLines` | |
| `UI/Find.lean:124` | `Find.caseSensitive` | superseded by `SearchQuery.caseOn` |
| `UI/Infoview.lean:488` | `wrapLineCells` | |
| `UI/Layout.lean:730` | `Layout.pxOf` | |
| `UI/PxChrome.lean:61` | `edgePad` | |
| `UI/PxIcons.lean:38` | `cpBook` | |
| `UI/PxTabs.lean:30,31` | `cpLeft`, `cpRight` | |
| `UI/PxTargets.lean:85` | `PxTargets.at?` | (tests use `find?`) |
| `UI/RunBlueprintFresh.lean:132` | `State.bpCheck` | |
| `UI/RunImage.lean:63` | `curImage?` | |
| `UI/RunMarkdown.lean:113` | `mdSourceIdx?` | |
| `UI/RunMouse.lean:67` | `State.scrollbarDecos` | alias of `scrollbarDecosView`; fix the module doc :28 |
| `UI/RunPanel.lean:425` | `nextPanelTab` | §1.15 |
| `UI/RunWeb.lean:43,48` | `isLeanUrl`, `parseFrame?` | |
| `UI/State.lean:1188,1388,1719` | `otherHas`, `goalsWidth`, `infoMaxScroll` | |
| `UI/View.lean:35` | `severityStyle` | alias of `Theme.diagDefault`, §1.11 |
| `UI/Codicon.lean:261,263,271` | `chevronRight`, `chevronDown`, `circleFilled` | **or** keep and make the Px modules use them (§1.13): B2 picks one; I recommend keeping named codepoints in `PxIcons` and deleting these |
| `IdeilNative/MIR.lean:23,72,85` | `Width.mask`, `Inst.uses`, `Fn.instCount` | experimental backend: see Q7 |

(31 names, counting the `Codicon` trio, which B2 may keep instead.) A first run of the script
without the `s!` rule also listed `Stub.colorStr/edgeStr`, `Arm64.spr/xr/hex`, `MathImg.hex16` and
EngineMain's formatters: they are used inside `s!"{…}"` interpolations and are live. Two names I first
marked dead by hand are live too: `Git.«show»` (`App.lean:629`) and `View.severityName` (`View.lean:1071`).

### 3.2 Keep with reason (14 names)

`Term/Screen.lean:28,33,35` `Color.black/magenta/white` (the complete ANSI palette); `IdeilSys/Object.lean:23–37`
`tagPromise tagStructArray tagMPZ tagTask tagExternal setCsSz` (mirror `lean.h`'s object layout; a table, not
code) — counted as one entry; `Rt/IO.lean:91` `Fd.seek` (the C shim exports it; the `Fd` API is a library);
`Term/Input.lean:271` `decodeOne` (documented as kept API, `Input.lean:13`); `UI/ThemeVsCode.lean:37`
`vsCodeVersion` (generator provenance, generated file); `Project/Setup.lean:295` `CacheEntry` and
`Rt/Bignum`'s module-level question (Q7) are not counted here; `CacheEntry` is a script false positive (used
under `private builtin_initialize`, which the script's region rule misses);
`Lang/Lang.lean:52` `commentPrefix` (test-only today, but the toggle-comment command should use it: Q8).

### 3.3 Test-only (54) — keep; production does not call them

These are test seams or library API exercised only by tests; deleting them deletes tests. Listed in the
candidate file with `test=N`. Groups: `Rt/Bignum` (10: the whole module is used only by `LeanTests/Rt` and
`rt-test`; Q7), pure helpers behind IO code (`External.fastProgress?`, `Supervised.watchLimit` (see §1.19),
`Engine.isScratchRssRestart`, `BlueprintCache.forget/verdictText`, `Build.previewPort?`, `Serve.get?`,
`Input.decodeString/decodeStringEv`, `Width.prefixWidth/colAtWidth/displayWidth`, `ColorPicker.hslNat`,
`Dialog.cancelIdx`, `DocsUrl.docsUrl?`, `EngineBridge.isUnder`, `Hover.unescapeMd`, `Image.bytesText/sizeText`,
`KeyMap.keysFor`, `PxGeom.windowFor`, `Layout.hitPt`, `Markdown.headingToggles`, `PxDialog.toast?`,
`PxSide.rowRectS`, `RunGit.commitSummary`, `RunMouse.reorderTab`, `SessionText.ignoreReason`,
`Sorries.sorryCount`, `ThemeSpec.isComplete/blend/guiOverlay/presets`, `Menu.keySpec`, `Palette.hexOf`,
`Codicon.bell`, `PxIcons.green/red`, `Diff.diffLines`), test constructors (`State.ofDoc` ×111 test uses,
`setDiagnostics`, `setGoalsText`, `revealed`, `textLeft`, `gutterWidth`, `editorCols`, `PxLayout.cellAt` ×67).
`IdeilGui/Stub.lean` `new`/`backend`/`take` are the stub backend used by the test executables (production
directory, test role). One finding inside this list: `Diff.diffLines` is the documented entry
(`Edit/Diff.lean:4`) while production calls `diffWith` — fix the module doc.

### 3.4 Not caught by the script

The script cannot see dead **fields**, constructors, or a live function whose result is ignored; nor a
duplicate that is live in both places (that is §1). `IdeilNative`/`IdeilSys` are a self-contained native
backend experiment: whether the whole tree is product code is Q7.

---

## 4. Oversized and tangled modules

Hand-written files over 600 lines (+ generated `Edit/AbbrevTable.lean` 1,897 and `UI/ThemeVsCode.lean` 994,
which stay). Splits are by responsibility; every new module keeps the old namespace (`Ideil.UI.State` etc.),
and the old file becomes a re-export (`import` of the parts) so outside imports keep working until C2.
Import-cycle check = the parts form a chain or a tree below the old module; verified against the current
import lists (no part needs a module that imports the old file).

| File (lines) | Responsibilities today | Split (new modules, what moves) | Pkg |
|---|---|---|---|
| `UI/State.lean` (1,958; 126 defs) | every UI state type; doc accessors; math view state; editor groups; tab-strip metrics; layout; scrolling; engine-update application; frame preparation; problems rows | `State/Jobs.lean` (`AppJob`, `BlueprintOp`, `Cmd`: :50–234), `State/Nav.lean` (`NavKind` … `NavAnswer`, code-action types: :279–384), `State/Blueprint.lean` (:385–450), `State/Doc.lean` (`EngineUpdate`, `EditorDoc`, `EditorGroup`: :451–632), `State/Core.lean` (`WebState` … `State`: :633–985), `State/Access.lean` (:985–1030 accessors), `State/Math.lean` (:1041–1165), `State/Groups.lean` (:1169–1240), `State/TabStrip.lean` (:1241–1380; → `VM/Tabs` in B5c), `State/Layout.lean` (`layout`, `syncPanePts`, `hitAt`, `tabAt`, `ensureVisible`, `resize`, `popupRect`: :1384–1600), `State/Engine.lean` (:1603–1745), `State/Frame.lean` (decoration hooks, enclosing symbols, `prepareFrame`: :1786–1904), `State/Problems.lean` (:1905–1956). Chain: Jobs → Nav → Blueprint → Doc → Core → the rest. Replaces the plan's `State/{Types,Doc,Tabs,Panels,Selection,Frame}` (there is no "Panels" or "Selection" code in State today: panels live in `Panel.lean`, selection in `Buffer`). | B5j (types part may go first, see §7) |
| `UI/EngineBridge.lean` (1,601) | engine kind and guards; config; goal/diag conversion; `Shared`/`Local`/`Bridge` state; open/switch/edit ops; kernel check; decl status; blueprint build+poll; semantic tokens; nav requests; `poll` (:1266–1569, one function); hooks | `EngineBridge/Guard.lean` (:65–200), `EngineBridge/Convert.lean` (all `ui*Of`, `convertDiag`, kind names: :201–260, :1023–1100), `EngineBridge/Types.lean` (`BpRun`, `Shared`, `Local`, `Bridge`: :267–452), `EngineBridge/Ops.lean` (open/switch/edit/save/restart: :453–660, :985–1005), `EngineBridge/Kernel.lean` (:628–760), `EngineBridge/Blueprint.lean` (:758–985), `EngineBridge/Requests.lean` (goals, sem tokens, nav: :1006–1250), `EngineBridge/Poll.lean` (`poll` cut into its numbered steps — the code already labels them 0–3: `pollSwitch`, `pollRestart`, `pollEdit`, `pollStatus`, `pollAnswers`), `EngineBridge/Hooks.lean` (:1570–). | B5j after B3; can run **parallel to B5b–i** (no Px/View overlap) |
| `UI/View.lean` (1,359) | status text (:88–260); editor row and math rows (:260–548); every surface's cell drawing; decorations; composition | after B5b–i: `View/Status.lean` (status text, until B5i turns it into `VM/Status`), `View/EditorRow.lean` (:260–548, not a twin), `View/Compose.lean` (`decorations`, `renderCells`, `render`). The surface functions leave with their VMs. | B5b–i, B5j |
| `UI/App.lean` (1,077) | hooks/platform/shell types; terminal pty plumbing; disk check; `runCmd` (:393–792, 63 arms); event loop | `App/Shell.lean` (types :39–220), `App/Terminal.lean` (:257–342), `App/Disk.lean` (:343–392), `App/Effects.lean` (`runCmd` split by `Cmd` family: file/save, engine, blueprint/build, web, git, terminal, misc — one function per family, `runCmd` a 63-arm dispatch to them or, better, `Cmd` grouped into sub-inductives), `App/Loop.lean` (`runCmds`…`run`). | B5j |
| `UI/Layout.lean` (806) | `Rect`, prefs, `PxRect`/`PxGeom`/`PxLayout` (pixel geometry), `Layout.compute`, hit regions, bars | `Layout/Rect.lean` (`Rect`, `PxRect`: no imports — also the home for `VM/Types`' boxes), `Layout/Px.lean` (`VsM`, `PxGeom`, `PxTile`, `PxLayout`: :109–315), `Layout/Cells.lean` (`Layout`, `compute`, `hit`). Drop the `BuildPanel` import (only for `BuildPanel.height`? B2 checks; move the constant). | B5a (needed for `VM/Types`) |
| `UI/Reduce.lean` (782) | dialogs, tabs, focus/scroll, overlays, abbreviation pre-dispatch, mouse | `Reduce/Tabs.lean`, `Reduce/Focus.lean`, `Reduce/Overlay.lean`, `Reduce/Mouse.lean` (:528–782; joins `RunMouse` logic in B5a). | B5a / B5j |
| `UI/Infoview.lean` (686) | UI goal/diag types; state; styles; row builder; wrapping; render | `Infoview/Types.lean` (:28–145; used by `State`), `Infoview/Build.lean` (row builder), `Infoview/Render.lean` (→ `VM/Infoview` in B5e). | B5e |
| `EngineMain.lean` (697) | CLI of `ideil-engine` (test tool): arg parsing, formatters, watch/kill tests | `EngineMain/Format.lean` (`fmt*`, kind names), the rest stays. Low priority (tool). | B3 |
| `Engine/Types.lean` (646) | engine data + Kernel route/verify types | move `Kernel.Route`/`Kernel.Verify` types (:388–451) to `Kernel/Types.lean` | B3 |
| `Term/Vt.lean` (794), `UI/ThemeEditor.lean` (764), `Engine/Supervised.lean` (733), `Core/Regex.lean` (666), `UI/ThemeSpec.lean` (658), `UI/Markdown.lean` (641), `UI/ThemeSlot.lean` (637) | each one subsystem, sectioned (`/-! ##`) | no split: cohesive. `Supervised` shrinks in B3; `ThemeEditor` loses its drawing to `VM/ThemeEd` in B5h; `ThemeSpec`'s two hex tables go (§1.4). | — |

Tests: `LeanTests/Unit.lean` is 3,799 lines (`Engine.lean` 776, `M2Mouse.lean` 605): split by subject in B4
(`Unit/{Buffer,Edit,Theme,Panel,Session,…}.lean`), one `run` each, after the support library.

---

## 5. Cell/pixel twins and the view models (B5)

### 5.1 Correction to the interface contract

PLAN-6 pins `structure <Surface>VM` as "content + hit targets in a **unit-independent box model**" with cell
and point projections. Reading the twins, the pixel geometry is **not** a projection of the cell geometry:
`PxFind` is 419 × 34 points 14 in from the right with 22-point button steps; `Find.draw` right-aligns
`[↑] [↓] [Aa] …` labels in cells and shrinks the hint first. `PxTabs` measures labels in font advances;
`drawTabBar` in cells. The same is true for every pick, menu, dialog and side-bar row. A shared box model would
either be wrong for one painter or carry both geometries. What *is* computed twice is the **content and its
semantics**: which buttons exist, their state (on, hovered, enabled), labels and their truncation rules
(where the unit-agnostic part is "shorten the hint first, then the count"), counts and error flags, selection
and scroll window, and the mapping from a hit back to a meaning. So:

- `<Surface>VM` = content + a list of **semantic** targets (`inductive <Surface>Target`, e.g.
  `FindTarget = button (b : FindButton) | input (field) | toggle`), no geometry;
- `cells (scr) (vm) (r : Rect) : Screen × Array (Target × Rect)` and `ops (vm) (geo : PxGeo) : Array ChromeOp ×
  Array (Target × PxRect)` — each painter returns its own hit rects;
- `VM/Hit.lean`: one priority list of surfaces per frame (today's `toCell` order), each with its rects from the
  last paint; a hit yields `Target`, and `Target → Event` is the surface's function (`FindTarget.button b ↦
  .findButton b`), **not** a cell to re-hit. Until a surface's reducer accepts targets, its `Target → Event`
  may still produce today's cell press (that is what keeps the stub and pty logs byte-identical); B5x may only
  remove the cell detour for a surface when its scenarios stay identical.
- `PxTargets.targets` = the concatenation of the painters' rect lists with today's names (`find.case`, …): the
  T1b target list stays identical by construction.

`PxGeo` (what the pixel painters need: `PxLayout`, `UiMetrics`, theme) and `VM/Types.lean` hold `Rect`,
`PxRect`, `Target`; frame-level targets (`card:*`, `tile:*`, `split.sash`) as the plan says.

### 5.2 Twin table, refined (line numbers at `2536560`)

"Twice" = what both sides compute today. "Shared already" = cell code the pixel side already calls.

| Surface | Px (lines) | Cell side | Computed twice | Shared already | VM fields (proposed) |
|---|---|---|---|---|---|
| Find | `PxFind` 159 (`geo?`, `ops`, `cursor?`, `cellAt?`, `toggleAt?`, `targets`) | `Find.draw` :354, `buttonCells` :326, `buttonAt` :339, `View.drawFind` :866 | button list + order (`rowButtons` vs `Geo.buttons`), "on" state (identical 2-line expression in both), count text / "No results", field text and cursor, replace row shown | nothing | `rows, fields[{text, cursor, active, selectAll}], count, countIsError, buttons[{btn, on, label, icon}], replaceKey` |
| Tabs | `PxTabs` 399 | `View.drawTabBar` :549, `tabDecos` :1183, `State.tabBarItems` :1317, `tabAt` :1519, `pxTab*` :1260–1316, `RunMouse` tab press | labels (both via `tabLabel`), active/dirty marks, scroll window, close/arrow targets, group actions | `tabBarItems`, `pxTabWidth`, `pxTabScroll` | `tabs[{idx, label, dirty, active, icon, closeShown}], scrollFrom, more{left,right}, groupActions` |
| Breadcrumbs | `PxCrumbs` 128 | `View.drawBreadcrumbs` :570, `Chrome.breadcrumbParts/Layout` | segments and their targets | `Chrome.breadcrumbParts`, `breadcrumbLayout` | already almost a VM: `Chrome.breadcrumbParts` becomes `CrumbsVM.compute` |
| Quick pick | `PxPick` 311 | `QuickPick.drawItem/drawAnchored/drawCursor`, `View.quickPickRect` :1100 | rows (label, detail, match highlights, keys), selection/scroll window, input text and cursor, "no results" | nothing | `input{text,cursor}, rows[{label, detail, hl, keys, icon}], sel, scroll, visible` (uses `ListView`, §1.25) |
| Context menu | `PxMenu` 149 | `View.drawContextMenu` :989, `contextMenuRect` :982, `ContextMenu.lean` | items, separators, enabled, key hints, submenu, hovered row | `ContextMenu.rect` | `items[{title, key, enabled, sep, sub}], sel, scroll, anchor` |
| Dialog / toast | `PxDialog` 226 | `Dialog.draw` :123, `View.drawDialog` :908, `View.drawMessage` :1055 | title/body wrap, buttons and default, toast severity from text prefix (`PxDialog:111` re-parses the message string!) | `Dialog.buttonCells`, `buttonRow` | `title, body, buttons[{label, default}], sel`; `ToastVM{lines, severity}` with severity carried, not re-parsed |
| Key reference | `PxHelp` 140 | `View.drawHelp` :880, `KeyMap.helpRect` | lines, scroll, close target | `KeyMap.helpLines/referenceLines/helpMaxScroll/helpCloseCells` | `lines, scroll, maxScroll` |
| Hover / completion / popups | `PxHover` 579 | `View.drawHover` :928, `drawCompletion` :961, `drawPopup` :913, `drawNavPopups` :1040, `Hover.lean`, `Completion.lean` | wrapped markdown lines, scroll, completion rows + kinds + selection, placement side | `Completion.prefixOf` | split per kind: `HoverVM`, `CompletionVM`, `NavPopupVM` |
| Infoview | `PxInfo` 92, `PxInfoBody` 153 | `View.drawInfoview` :751, `Infoview.lean` | title buttons, body lines (body shared) | `Infoview.render`, `titleBase`, `titleButtonAt` | `InfoTitleVM{buttons}`; body stays `Infoview.render` |
| Panel | `PxPanel` 294, `PxPanelList` 361, `PxScroll` 154 | `View.drawPanel` :839, `drawPanelHeaderButtons` :826, `Panel.draw` :332, `BuildPanel.draw`, `Terminal.draw`, `Scrollbar.lean` | tab names + counts (`Problems (3)` split again at `PxPanel:31`), header buttons, list rows (Problems/Search/Sorries/Audit: icon from the row text prefix `?`/`✗`, `PxPanelList:97–100`), scroll thumbs | `Panel.buttonCells/buttons/headerButtonAt/buttonRows`, `State.scrollThumbs` | `tabs[{name, count}], buttons, rows[{icon, text, sev}], thumb` (rows carry severity, not a prefix to re-parse) |
| Side bar | `PxSide` 481, `PxIcons` 69 | `View.drawSidebar` :775, `FileTree.draw` :285, outline/git/search side views | tree rows (indent, chevron, icon, label, git mark), outline rows, header actions | `FileTree.draw` (rendered and read back), `Chrome.outlineRect/outlineScroll` | `header{title, actions}, rows[{depth, chevron, icon, label, mark, sel}]` |
| Pages | `PxWelcome` 144, `PxThemeEd` 218, `PxPicker` 150, `PxThemeSample` 67, `PxWeb` 111, `PxImage` 72, `PxDiff` 65 | `Welcome.draw`, `ThemeEditor.draw` :409, `ColorPicker.draw` :422, `RunWebTab.draw` :253, `View.drawImage` :642, `drawDiffRow` :614 | page bar buttons (`area` ×5, §1.24), list rows | Welcome/ThemeEditor/ColorPicker/Infoview are drawn into cells and reused | `PageBarVM` + per-page rows; `PxPicker`/`PxThemeSample` already reuse cell drawing: no VM needed |
| Title / command bar | `PxTitle` 125 | `View.drawCommandBar` :1109 | centre text, back/forward, layout toggles | nothing | `TitleVM{centre, nav, toggles}` |
| Status bar | `PxChrome` 265 | `View.drawStatus` :1090, `statusText` :232, `statusChrome` :184, `statusPlain` :94, `Chrome.lean` | the item list (PxChrome calls `View.statusText` then re-splits it into items by separators) | `View.statusText` | `StatusVM{left[], right[]}` of typed items (lang, position, engine, git, blueprint, sorries) — the cell painter joins them, the pixel painter lays them out; ends the text round trip |
| Gutter | `PxGutter` 63 | `View.drawEditorRow` gutter | decl marks | `Chrome.declGlyph/declMark/markStyle` | none needed (already shared) |
| Frame | `PxFrame` 262, `PxTargets` 157 | `View.renderCells` :1290, `decorations` :1208, `Layout`, `RunMouse`, `RunBounds`, `Loop:167–226` | hit priority, frame targets | — | `VM/Hit.lean` (§5.1) |

Surfaces where the twins already share the content (crumbs, help, gutter, picker, theme sample, infoview body)
need little: their B5 step is mostly moving `cellAt?`/`targets` onto `VM/Hit`. The real twins (computing content
twice) are **find, quick pick, context menu, dialog/toast, hover/completion, panel, side bar, title, status**.

### 5.3 Order (confirmed with two changes) and zero-diff checks

Order: **B5a** foundation (`Layout` split into `Layout/{Rect,Px,Cells}`, `VM/Types`, `VM/Hit`, frame targets;
one frame-level cache: `layout s` and each surface's VM computed once per frame and passed down — this alone
removes most of the 197 `layout s` calls on the paint path) → **B5b Find + Help** (changed: a pilot on the
smallest complete twin with the strongest new tests, A3's `R6A3Find`, instead of tabs; it fixes the VM pattern
before the most-tested surface) → **B5c Tabs + crumbs** → **B5d Pick + context menu + dialog/toast**
(`ListView` lands here) → **B5e Hover/completion/popups + infoview** → **B5f Panel** → **B5g Side bar** →
**B5h Pages** (`PageBar`, draw functions out of `Run*` modules) → **B5i Title + status + gutter + frame**
(`StatusVM`; `View.render`/`renderCells`/`decorations` reduced to composition) → **B5j** module splits (State,
View, App, Reduce; EngineBridge may go earlier, §7).

Merge condition per step (unchanged from PLAN-6, made exact):
1. `lake exe ideil-test`, `ideil-gui-test`, `ideil-engine-test`: pass count equal to before (print it), stub
   log files of the GUI tests byte-identical (`diff -r` of the logs the tests write);
2. pty suite: every scenario's captured screen byte-identical (`IDEIL_MATHLIB_DIR` set);
3. GUI goldens: 0 px difference (`gui-regress.sh`);
4. `PxTargets.targets` on the T1b flows: same names, same rects, same order (dump before/after, `diff`);
5. no new `layout s` call on the paint path (grep count not higher);
6. B5x's own `R6B5<x>VM.lean`: the VM for fixed states (content and target list).
Any diff → revert the step, never patch a golden.

### 5.4 Do not unify (the twins that should stay two)

- Pixel and cell **geometry** of any surface (§5.1).
- `PxPicker`/`PxThemeSample`/`PxInfoBody`/`PxGutter`: already draw through the cell code; a VM adds a layer for
  nothing.
- `OutlineLean`'s byte scanner vs `Lex`: two Lean lexers on purpose (the outline runs on every keystroke over
  whole files; `Lex` builds spans per line). Keep both; share the keyword tables (§1.9) and add a property test
  that they agree on comment/string boundaries for the fixture files.
- `Theme.Severity` vs `Engine.Severity`, `UISymbol` vs `Engine.Symbol` (layering).
- `External` vs `Supervised` transport (decision WP-09-external-io).
- On-disk names (§1.29); log formats (`Stub.colorStr` vs `ThemeSpec.colorStr`).
- The two texture LRUs in C (different keys).
- `EngineMain` kind names vs `EngineBridge` (golden output differs on purpose).

---

## 6. API consistency rules (for B2–B5 now, C2 later)

1. **Names.** `?` suffix = returns `Option` (`geo?`, `cellAt?`); `…At` = by position (`tabAt`), `…Of` = by value
   (`iconOf`); predicates `is…`/`has…`; no `'` names for different functions (`nextPanelTab'`); no type name as
   a function prefix inside its own namespace (`PxTabs.PxScrollUnblend`). One concept, one name across the tree
   (`relTo?`, `isUnder`, `withMessage`, `Severity.word`).
2. **Argument order.** The value being transformed first (`s : State` or `st`), then the selector, then options
   with defaults: `f (s : State) (x : X) (opt := d)` — the dot-notation order. Path helpers disagree today
   (`relTo root p`, `Setup.isUnder p dir`, `EngineBridge.isUnder root p`); rule: *subject first*, as
   dot-notation reads: `p.isUnder dir`, `p.relTo? root`. B2 applies it to the new `Core/Path` names (all call
   sites move in B2 anyway).
3. **Absence.** `Option` for "may be absent"; no `""` / `0` / `(cols, rows)` sentinels in new code. Existing
   sentinels: `PxFind.cellAt?` returns `(s.cols, s.rows)` for "on the widget, no cell" (and `remapMouse`
   uses the same) — B5 replaces it with a `Target.none`-like constructor; `Sorries.declBefore` returns `""`.
4. **Errors.** Pure parsers return `Except String α` (as `Regex.compile`) or `Option α`; IO code throws, and the
   **edge** (the `App` effect runner) turns exceptions into `AppMsg`s with a user string; reducers never see an
   exception. Status strings as error values (`Bool × String`) are allowed only at that edge (`Config.save`).
   `try … catch _ => pure none` must name why the error is ignored in a comment.
5. **State updates.** Reducers return `State × Array Cmd`; a handler that only sets the message uses `say`;
   a nested update of more than one field level gets a small named function on the inner type
   (`PanelState.withTab`, `BuildState.show`) instead of `{ s with build := { s.build with visible := true } }`
   (`RunMouse:311` style; 95 lines match `with x := { s.x with`: B2 adds the helpers it needs, C2 sweeps).
6. **Visibility.** Helpers used in one file are `private`; a helper needed by two files moves to its home
   (§1) instead of being made public in place; `protected` for names that would shadow common ones (`get`,
   `set`, `end`). The script's `private` rule makes dead private code visible.
7. **Namespaces.** One namespace per file named after it (`Ideil.UI.Find` in `Find.lean`); extensions of
   another type via `_root_.Ideil.UI.EditorDoc.x` only in the type's own `State/Doc.lean` (today 30 production
   `def _root_.…` are scattered through `State.lean`, `ThemeSpec.lean` (`ThemeVsCode.blend` defined in
   `ThemeSpec`), `RunPanel.lean`). No second namespace hidden in a file (`RunM2` in `RunMouse`,
   `RunCodeActions` in `CodeActions`, `Kernel.*` in `Engine/Types`).
8. **Constants.** Timing constants (`…Ms`, 30+) and pixel metrics (`font`, `rowH`, `padX`) are named, documented
   defs in the surface's module or `PxMetrics`; never re-declared per module.
9. **Handlers.** `def handle (c : Command) (s : State) : Option (State × Array Cmd)`; `…Msg (s) (m : AppMsg) :
   Option (State × Array Cmd)` for answer handlers (today both `Option` and plain forms exist).
10. **Tests.** Tests use `LeanTests/Support`; a test file declares no helper that exists there.

---

## 7. Work lists for B2, B3, B4, B5 (ordered, sized)

Line deltas are estimates from the counted sites (± 30 %). "Hot" = files several steps touch.

### B2 — shared helpers + dead code (≈ −450 lines production, +≈ 200 test lines)

Order (each step its own commit; suite after each):
1. Dead code §3.1 (−≈ 120, measured). Hot: none.
2. `Theme.bgOr/fgOr`; delete the 29 copies and `PxFrame.bgOr/fgOr/sl` (−35). Touches 16 Px files.
3. `Core/Hex` (§1.4) (−40), `Core/Num.clampTo` (−4), `Core/KeyValue` (§1.17) (−15).
4. `Core/Text` (§1.3) (−40), `Core/Ident` moves/renames (§1.6) (−10), `Lang/Chars` + `TexUnicode` (§1.10) (−25).
5. `Core/Path` + `Rt/Path` (§1.2) (−45).
6. `Project/ConfigDir` (§1.7) (−90). Hot: the 6 Project modules.
7. `LeanDecl` (§1.9) after Q2 (−60).
8. `Debounce` (§1.14) (−15), `State.jumpTo`/`workspaceRoot` (§1.16) (−10), `Severity.word` (§1.11) (−10),
   `RunPanel` tab ring as a table (§1.15) (−20), small Px helpers (§1.13) (−30).
9. `State.say/withMessage/clearMessage` (§1.8): 299 sites in 40 files (≈ −20 lines, many lines shorter);
   uniform `handle` signatures, move `RunM2` (§1.21). Hot: every `Run*` file — do this **last** in B2.
10. Compile-once regex in `SearchQuery` (§1.27), if the owner agrees it is in scope (output unchanged).
Unit tests for each new Core module in **one** new file `LeanTests/SharedHelpers.lean` (+1 `lean_lib` line) — the
only `LeanTests`/lakefile edit B2 makes, so B4 rebases trivially.

### B3 — engine client core (≈ −180)

1. `Engine/Client.lean` (§1.22) and port `Supervised` first (Nat ids, fewer quirks), then `External`.
2. `watchLimit` (§1.19), `Rt/Proc.psSample` (§1.18), kind names to `Engine/Types` (§1.12), `Kernel/Types` (§1.30),
   `EngineMain/Format`.
3. New `LeanTests/EngineClient.lean` (framing split across reads, out-of-order replies, timeout, dead process).
Hot: `Engine/*`, `EngineMain.lean`, a few `EngineBridge` call sites.

### B4 — tests + lakefile (≈ −850)

1. `LeanTests/Support/{Events,Keys,Mouse,Fixtures,Check,TempDir}.lean` (§2.1) (+≈ 250).
2. Migrate test files in batches of ~10 (Sonnet sweep, Opus review), printing every executable's check count
   before/after (−≈ 850 in tests).
3. Split `LeanTests/Unit.lean` by subject.
4. `lakefile.lean`: `testLibs` list and C target helper (§2.2) (573 → ≈ 300).
Hot: `LeanTests/*`, `lakefile.lean`, `LeanTests/Gui.lean` runner list.

### B5 — see §5.3 for the order; sizes

| Step | Moves | Δ lines (est.) | Hot |
|---|---|---|---|
| B5a | `Layout/{Rect,Px,Cells}`, `VM/Types`, `VM/Hit`, frame VM cache, frame targets, `Loop` glue onto `VM/Hit` | −80 | `Layout`, `PxFrame`, `PxTargets`, `RunMouse`, `RunBounds`, `Loop` |
| B5b | Find + Help | −120 | `Find`, `PxFind`, `PxHelp`, `View` |
| B5c | Tabs + crumbs (+ `State/TabStrip` → `VM/Tabs`) | −120 | `PxTabs`, `State`, `View` |
| B5d | Pick, menu, dialog/toast, `ListView` | −200 | `QuickPick`, `ContextMenu`, `Dialog`, Px* |
| B5e | Hover, completion, popups, infoview | −150 | `PxHover`, `Infoview`, `View` |
| B5f | Panel, lists, scrollbars | −150 | `Panel`, `PxPanel*`, `PxScroll` |
| B5g | Side bar | −100 | `PxSide`, `FileTree` |
| B5h | Pages, `PageBar` | −100 | `Welcome`, `ThemeEditor`, `RunImage/Markdown/WebTab` |
| B5i | Title, status (`StatusVM`), gutter, frame | −150 | `View`, `PxChrome`, `Chrome` |
| B5j | splits (§4) | ≈ 0 (moves) | `State`, `View`, `App`, `Reduce` |

### What can run in parallel (two slots)

- **B2 ∥ B4**: disjoint (B2 = production + one new test file; B4 = `LeanTests/` + lakefile). B4's migration of
  files that import a renamed helper is after B2 merges — or B2 keeps old names as `@[deprecated]` aliases
  until B4 lands (recommended: no ordering needed then).
- **B3 ∥ B4** (B3 touches `Engine/*` and adds one test file).
- **B3 ∥ B5a** (disjoint files; both need B2).
- **EngineBridge split (from B5j) ∥ B5b…B5i**: no overlap with Px/View/State; it needs B3.
- B5b…B5i strictly serial (all touch `View`, `PxTargets`, `PxFrame`, often `State`). D2 or the S track in the
  other slot.
- The C header cleanup (§2.3) and `scripts/lib.sh` (§2.4) with **E**, any time after `wt-x1` merges.

Resulting order: **B2 ∥ B4 → B3 ∥ B5a → B5b → … → B5i (∥ EngineBridge split) → B5j (State, View, App,
Reduce)**.

---

## 8. What PLAN-6 has wrong or out of date (refactor sections)

1. `Run*.handle`: 11 + 21 = 32 handlers, not 10 + 17 = 27; plus `RunM2` hidden in `RunMouse.lean`.
2. `{ s with message := … }, #[]`: 119, not 112 (299 `with message :=` in all).
3. `bgOf` ×14 but `fgOf` ×15 (PxCrumbs); and `PxFrame.bgOr/fgOr` already exist — the target name
   `Theme.bgOr/fgOr` in B2 is right, B5a's "shared `bgOf`/`fgOf` (if B2 did not)" can go.
4. Settings plumbing is ×7, not ×5, and the copies differ on the empty value (§1.7).
5. `lakefile.lean`: 34 `buildO` calls (41 targets) and 49 `lean_lib` + 12 `lean_exe`, not 29 / 53.
6. `External.lean` is 530 lines (plan: 409).
7. Tests: `keys` ×9 (plan 8); temp dirs: 26 `createTempDir` + 6 ad-hoc, not "~95"; the real problem is
   cleanup without `finally` and 5 leaks.
8. The B5 "unit-independent box model" (Interface contract, B5) should be "content + semantic targets; each
   painter its own geometry" (§5.1).
9. B5j's `State/{Types,Doc,Tabs,Panels,Selection,Frame}` names do not match State's contents (§4).
10. B5b should not be the first surface: Find (+Help) as the pilot, tabs second (§5.3).
11. B2's scope omits: path helpers beyond `relTo` (`normPath`, `isUnder`), the declaration-head parsers, the
    debounced save, the key-value text format, `Lex`'s private copies — all added in §1.
12. The plan has no owner for the C/ObjC and shell duplication (§2.3, §2.4): give it to E.

---

## 9. Open questions for the owner

- **Q1.** B5 VM shape: accept §5.1 (semantic targets, painters keep geometry) instead of the pinned box model?
- **Q2.** One table of Lean declaration keywords/modifiers for Search, Sorries and Outline (§1.9)? It changes
  which lines count as declarations (e.g. `meta def`, `irreducible_def`), visible in the Sorries tab and Go to
  Symbol. Recommended: yes, with the union.
- **Q3.** Should whole-word find use the Lean lexer's identifier rule (`Lex.isIdRest`) instead of
  `Core.isIdentChar`? They differ on some Greek and sub/superscript characters. Recommended: yes, later (not B2).
- **Q4.** `normPath`: adopt FileTree's semantics everywhere (§1.2)?
- **Q5.** Write every settings file atomically (tmp + rename) as BlueprintCache does? Behaviour change (safer).
- **Q6.** Fix `RunMarkdown`'s `%20`-only link decoding (§1.20) inside B2, or as a QA row?
- **Q7.** Are `IdeilNative/`, `IdeilSys/` and `Ideil/Rt/Bignum.lean` product code (keep, document) or an
  experiment to move out of the production libraries (≈ 1,600 lines; Bignum is used only by tests)?
- **Q8.** `Lang.commentPrefix` is tested but unused, and `Edit/Comment.toggleComment` hard-codes `--` (so
  Toggle Comment writes `--` into TOML, YAML, Python, shell files): use `commentPrefix` (behaviour fix: QA row)?
- **Q9.** OK to keep deprecated aliases for renamed helpers until B4 lands, so B2 ∥ B4 needs no ordering?
