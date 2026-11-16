# WP3-F3: fix pass for QA-3 (QA6-301..310, QA6-214)

Solo, on `7a96cbc`. Tests: `LeanTests/ComparatorSearchRegressions.lean` (run by `ideil-gui-test`), updated rows in
`LeanTests/Unit.lean`, `tests/engine/run.sh` (F-3 block), scenarios `70_comparator_audit`
(two new parts), `75_comparator_lake_search_path` (new), `66_find_in_files` (replace flow),
`tests/gui/qa6_214_nhds.txt` (in `scripts/gui-regress.sh`).

## QA6-302 (P1): the worker's search path

Root cause: `Project.searchPath ws file` is `lake setup-file <file>`'s import roots, i.e. only
the roots *that file's* imports live in. `Challenge.lean` imports only Mathlib, so its roots are
the `.lake/packages/*` libs and not `<root>/.lake/build/lib/lean`; the supervised engine computes
the worker arguments once per engine (one engine per project) and every respawn (tab switch)
reuses them, so the Solution (`import RokickiConstant`) failed `unknown module prefix`. The
embedded engine had the same bug.

Fix (`Ideil/Project/Setup.lean`): `computeSearchPath` appends `projectLibDirs ws`: the root's
`.lake/build/lib/lean` and every `lake-manifest.json` package's (`packagesDir/<name>[/subDir]`,
or `dir` for a path package), those that exist, after the setup-file roots (`appendNew`, no
duplicates by spelling). No `realPath`: the appended directories are spelled through the
workspace root as found (`/tmp/...`, a symlinked `.lake`), while setup-file prints real paths
(`/private/tmp/...`); a module found under two spellings resolves to the first one, which is
harmless, and a missing directory is what broke. Checked on a plain clone with a real `.lake`
(`/tmp/f3/plain`, `cp -cR` of the original `.lake`) and on a copy with a symlinked `.lake`
(`/tmp/f3/link`): Challenge then Solution in one supervised engine, no diagnostics (33 s each).
Before the fix, on the plain clone, the TUI audit from a fresh Challenge said `✗ Solution
differs: missing: rho, rho_irrational` (the Solution was empty).

`ideil-engine --then FILE2` (without `--watch`) opens FILE2 in the same engine after FILE is
idle and answers the query for FILE2 (the engine test's driver).

## QA6-301 (P1) / QA6-303 (P2): the audit verdict

- `EngineUpdate.auditReady` / `EditorDoc.auditReady`: the bridge reports whether
  `auditDecls` answered (`some`) or not (`none`: not fully elaborated); an engine error is
  "not ready".
- The audit asks a tab only when its progress bar is gone (`progressLine = none`), shows
  `Comparator: waiting for <file> to elaborate…`, asks again after an unready answer, and gives
  up after `Comparator.waitCapMs` (60 s) per file.
- `AuditCacheEntry` gains `ready` and `errors` (error diagnostics when the answer came);
  unready entries finish only the audit that made them (a new audit drops them).
- `Comparator.incomplete?` → `✗ Audit incomplete: <reason>` in the Audit tab and the message,
  no diff tab: `engine answered nothing for Challenge.lean (still elaborating?)` (also for the
  Solution), `Challenge.lean has no declarations`, `Solution.lean has errors: N`.
- No pair: `knownFile?` (an open tab loaded from disk or edited, else the scan) and, for a file
  the audit opened, a never-saved empty tab: the tab is closed and the message is
  `Comparator: no Challenge.lean next to Solution.lean`.

Deviation: the "engine answered nothing" reason names the file (two files can be unready).
"`Challenge.lean not found`" is the no-pair message above, as the brief's last sentence asks.

## Audit speed

Why a worker is spawned on each tab switch: by design. `Supervised.openDoc` of a second document
always respawns (imported environments are never freed in a process, WP2-F1a), and the two
files import different headers anyway (`Mathlib` vs `RokickiConstant`), so this is kept. What
changed: the audit now asks the **active** tab first when it is one of the pair (it is already
elaborated: no switch), then switches once to the other file, instead of always Challenge then
Solution (two waited switches from the Solution). A file not open yet is opened only when needed.
Measured on the TUI (`/tmp/f3/link`, Solution open and idle, audit until the verdict): old binary
(`e5e247e`) 6.0 s, F-3 3.5 s; cached second audit 0.5 s both. (QA's ~20 s was the GUI with a cold
page cache; the ratio is the point: one waited worker start instead of two.) The embedded
engine benefits too (fewer imports against `IDEIL_EMBEDDED_MAX_IMPORTS`).

## QA6-304 (P2): GUI input boxes

`quickPickKeyPlain` (old `quickPickKey`) takes Ctrl-V / Cmd-V (`requestPaste`; the clipboard
comes back as `.paste`, which the box already inserted), and `menuCommand .paste` with a quick
pick open pastes into it instead of closing it. The new `quickPickKey` wraps it with Lean
abbreviations (`QuickPickState.abbrevAt?`, `Ideil.Edit.Abbrev.step`): `\R` + Space → `ℝ ` (the
editor's rule: Space finalises and is inserted), Tab → `ℝ`, Enter → `ℝ` then the box's Enter,
eager `\alpha` → `α`, Backspace shrinks, Esc drops the pending state and keeps the box; off with
`abbrevEnabled`. Real input checked: `pbcopy ℝ`, Cmd-Shift-F, Cmd-V → `> ℝ` in the box; `\R`
Enter → `Search (137)` (= grep).

## P3s

- 305: the code-action mark wins the marker cell over an `I` marker, the progress bar and git
  marks; only `E`/`W` keep it. `statusChrome` first looks for a bar that keeps `N fixes` (dropping
  Spaces / UTF-8 / LF / `{} lean4`), then one without.
- 306: `git commit` without `-q`; `commitSummary` turns `[main c170035] subject` into
  `Committed: c170035 subject`.
- 307: `gitKick` wants a status on `ptyBusy _ false` (a terminal command finished) and on
  `Cmd.docSwitched` (a tab came to the front).
- 308: `DiffData.changeStarts` / `changeFrom?`; F8 / Shift-F8 (`diagNav`) in a diff tab go to the
  next / previous change, wrapping, `Change i/N`; the status shows `N changes`.
- 309: a diff tab's breadcrumbs are its title (`A.lean ⇄ B.lean`, left first).
- 310: a capped search ends with `… N+ matches, search truncated (refine the query)` (a list row,
  reachable; Enter on it does nothing); the label was already `Search (2000+)`. Replace in Files
  always shows the query step, pre-filled and selected (the same query with a finished search
  keeps its hits), and confirms with `Replace "foo" → "bar": N matches in M files? …`.
- 214: `c/ideil_gui_glyphs.c` loads the whole Mathematical Alphanumeric Symbols block
  (U+1D400–1D7FF) from STIX Two Math as its own font (at the start of the frame after the first
  request, again after a zoom) and `ideil_gui_font_for` asks it first. Reproduced before the fix
  in a real project run (CharacterSums.lean line 159, supervised engine: `=?[■ 2]`), not in a
  plain `gui-drive` of the same text; after: `𝓝` drawn in both (`/tmp/f3/shots/rok_line159.png`).
  The exact trigger of the old box was not isolated (the on-demand list path); the dedicated font
  sidesteps it.

## Not filed: the GUI that vanished after ⤢

20 rounds of ⤢ / restore by real clicks (`mac-drive.sh clickcell 137 28` / `137 5`) on a 3-tab
window (Defs, Chi4, CharacterSums of `/tmp/f3/link`, supervised): the pid stayed alive, plus 30 s
idle. Not reproduced; nothing filed.

## Open

- `ᶠ` (U+1DA0) still draws as `?` in the GUI (no fallback file has it loaded); `ℝ ℂ ℕ` draw small
  (fallback glyph scaled into the cell). Not filed by QA; left.
