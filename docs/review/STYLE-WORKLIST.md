# Style pass work list (C2a … C2f)

What the style gate finds on the tree, cut into the style pass's packages, with the files that carry
the most work and a recommendation for who does each package. Measured by C1 on 2026-11-11 on
`wt-c1` (main `0ba0aff` plus the gate itself; the manual row after merging main `5589706`, which
added D3a's chapters, all clean) with `bash scripts/style-check.sh` (text rules) and
`lake exe ideil-doc-check --tsv` (docstrings); recount with the same commands, the numbers drift as
other packages merge. The rules are `docs/STYLE.md`.

## The packages (re-cut to the current tree)

| Pkg | Files (selector for `--package`) | Files | Lines |
|---|---|---|---|
| C2a | `Ideil/Core/`, `Ideil/Edit/`, `Ideil/Lang/`, `Ideil/Term/`, `Ideil/Rt/`, `Ideil/Kernel/` (+ `scripts/gen-abbrev.py` emits the header) | 55 | 9,932 |
| C2b | `Ideil/Engine/`, `Ideil/Engine.lean`, `Ideil/Project/`, `EngineMain.lean`, `Main.lean`, `Ideil.lean` | 40 | 8,585 |
| C2c | `Ideil/UI/Run*.lean`, `Ideil/UI/Px*.lean`, `Ideil/UI/Theme*.lean`, `Ideil/UI/ColorPicker.lean`, `Ideil/UI/VM/` (+ `scripts/gen-theme-vscode.py`) | 69 | 17,111 |
| C2d | the rest of `Ideil/UI/` (incl. `Layout/`; + `scripts/gen-codicons.py`) | 58 | 18,409 |
| C2e | `IdeilGui/`, `IdeilGui.lean`, `lakefile.lean` | 16 | 3,390 |
| C2f | `LeanTests/` | 73 | 20,567 |
| manual | `manual/` (Verso chapters, `Main.lean`, `Manual/Meta.lean`, `lakefile.lean`) | 45 | 10,445 |

`bash scripts/style-check.sh --list --package C2d` lists one package (the first matching row
owns a file, so C2d is "Ideil/UI minus C2c"). C2d's files: App, AppMsg, BlueprintFresh, BuildPanel,
Chrome, CodeActions, Codicon, Commands, Completion, Config, ContextMenu, Debounce, DeclStatus,
Dialog, Diff, DisplayMap, DocsUrl, EngineBridge, FileTree, Find, Fuzzy, Git, Highlight, Hover,
IconGap, Image, Infoview, KeyMap, Launch, Layout, Layout/Cells, Layout/Px, Layout/Rect, Markdown,
MarkdownState, MathImg, MathView, MenuTree, Nav, Outline, OutlineLean, Panel, PickKind, QuickPick,
Reduce, Scratch, Scrollbar, Search, SearchHit, Session, SessionText, Sorries, State, Terminal,
UiText, Update, View, Welcome. C2c's: ColorPicker, the 27 `Px*`, the 34 `Run*` (incl. `Run`), the
5 `Theme*`, `VM/Hit`, `VM/Types`.

## Counts per rule

Violations (a line can carry two ticket matches; "ticket lines" counts lines). "ll-code" /
"ll-comment": over-long lines that are mostly code / mostly comment. "tag-only": a ticket comment
with fewer than three other words (`-- round 5 B8`, `-- F-3`): delete. "prose": a comment that says
something besides the ticket: rewrite. "markers": hot-spot block markers (`-- M2 begin` / `end`).

| Rule | C2a | C2b | C2c | C2d | C2e | C2f | manual | Total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| header missing | 55 | 40 | 69 | 58 | 16 | 72 | 1 | 311 |
| module-doc (none, or no `# Title`) | 1 | 4 | 0 | 0 | 2 | 71 | 1 | 79 |
| line-length | 104 | 145 | 1,828 | 715 | 251 | 3,665 | 1 | 6,709 |
| — ll-code | 87 | 131 | 1,754 | 632 | 154 | 3,565 | 0 | 6,323 |
| — ll-comment | 17 | 14 | 74 | 83 | 97 | 100 | 1 | 386 |
| — of which in generated files | 0 | 0 | 922 (`ThemeVsCode`) | 105 (`Codicon`) | 0 | 0 | 0 | 1,027 |
| ticket (matches) | 117 | 317 | 959 | 2,111 | 527 | 690 | 1 | 4,722 |
| ticket lines | 103 | 255 | 815 | 1,815 | 454 | 582 | 1 | 4,025 |
| — tag-only | 12 | 66 | 181 | 512 | 102 | 94 | 0 | 967 |
| — prose (rewrite) | 91 | 189 | 634 | 1,303 | 352 | 488 | 1 | 3,058 |
| — hot-spot markers | 0 | 27 | 22 | 217 | 8 | 11 | 0 | 285 |
| blank-lines | 2 | 0 | 9 | 9 | 1 | 1 | 0 | 22 |
| tab | 0 | 0 | 0 | 2 (`SessionText` example) | 0 | 0 | 0 | 2 |
| trailing-ws, final-newline, crlf, syntax | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| comment lines (all, manual before D3a) | 1,413 | 1,930 | 3,229 | 4,885 | 1,051 | 2,532 | 238 | 15,278 |
| public declarations | 1,084 | 1,119 | 1,714 | 2,777 | 380 | 777 | — | 7,851 |
| undocumented | 565 | 473 | 740 | 945 | 122 | 453 | — | 3,298 |
| — def | 205 | 108 | 246 | 160 | 82 | 397 | — | 1,198 |
| — field | 139 | 224 | 183 | 435 | 22 | 54 | — | 1,057 |
| — constructor | 168 | 104 | 294 | 299 | 14 | 0 | — | 879 |
| — structure / inductive | 53 | 37 | 17 | 51 | 4 | 2 | — | 164 |
| naming reports | 1 | 0 | 0 | 0 | 0 | 0 | — | 1 |

Against P0's recount (`docs/PLAN-6.md` "Findings"): production lines over 100 were 3,053, now 3,043
(C2a–C2e); tests 3,401, now 3,665 (round 6's new test files). P0 counted ticket *lines* with the
pattern anywhere on the line (strings included) and without the bare package ids; the gate reads
comments only, adds the bare ids and the hot-spot markers, and finds 4,025 lines.
`--fix-safe` fixes 332 of the 11,845 violations (the headers outside the generated files, the blank
lines, the tabs); a dry run over every file changed no code token and left nothing fixable.

## Files with the most work

Lines; over 100 columns; ticket lines; undocumented declarations.

* **C2a**: `Term/Vt.lean` 794; 17; 3; 75 · `Term/Screen.lean` 300; 6; 20; 51 · `Rt/IO.lean` 433; 3; 4;
  69 · `Term/Input.lean` 349; 3; 14; 50 · `Lang/Lex.lean` 443; 8; 0; 48 · `Rt/Interp/Prim.lean` 384;
  29; 1; 31 · `Kernel/Types.lean` 79; 0; 2; 24. Generated: `Edit/AbbrevTable.lean` (header only, from
  `scripts/gen-abbrev.py`).
* **C2b**: `Engine/Types.lean` 579; 9; 38; 134 · `EngineMain.lean` 673; 9; 48; 49 (the `E1b:` / `E2b:`
  / `E3:` mode references describe CLI modes: rewrite as what the mode does) · `Engine/Supervised.lean`
  669; 2; 36; 37 · `Engine/Protocol.lean` 190; 3; 8; 56 · `Project/Build.lean` 502; 11; 15; 26 ·
  `Engine/External.lean` 478; 3; 10; 29 · `Project/BlueprintCache.lean` 571; 23; 2; 23. Module
  docstrings to write: `Ideil.lean`, `Ideil/Engine.lean`, `Main.lean`; `EngineMain.lean`'s needs a
  title. (C2a's one: `Ideil/Core/Version.lean`; C2e's two: `IdeilGui.lean`, `lakefile.lean`.)
* **C2c**: `ThemeVsCode.lean` 995; 922 (generated: wrap the rows in `scripts/gen-theme-vscode.py`,
  and emit the header); 3; 13 · `ThemeSlot.lean` 637; 7; 11; 189 (one docstring per slot
  constructor: mechanical, name what the slot colours) · `ThemeEditor.lean` 764; 24; 36; 34 ·
  `ColorPicker.lean` 487; 23; 25; 49 · `PxSide.lean` 469; 51; 27; 31 · `RunMenu.lean` 446; 23; 56; 0 ·
  `RunPanel.lean` 549; 20; 53; 4.
* **C2d**: `State.lean` 1,963; 60; 354; 145 · `EngineBridge.lean` 1,578; 46; 184; 62 ·
  `Commands.lean` 399; 6; 135; 115 · `View.lean` 1,351; 73; 159; 3 · `App.lean` 1,077; 39; 138; 12 ·
  `Update.lean` 541; 38; 107; 0 · `Layout/Cells.lean` 572; 21; 70; 59. 217 of the 285 hot-spot
  markers are here (`State`, `AppMsg`, `Commands`, `EngineBridge`, `App`). Generated: `Codicon.lean`
  (105 long table rows, header: `scripts/gen-codicons.py`).
* **C2e**: `IdeilGui/Raylib.lean` 496; 47; 91; 52 (each `@[extern]` names its C file and the package
  that added it: keep the C file, drop the package) · `IdeilGui/Loop.lean` 589; 58; 117; 3 ·
  `lakefile.lean` 355; 33; 76; 0 (the `c_objects` rows' trailing comments) · `IdeilGui/Backend.lean`
  253; 19; 44; 13 · `IdeilGui/Stub.lean` 218; 17; 25; 20.
* **C2f**: `Unit.lean` 3,788; 578; 119; 92 · `Gui.lean` 492; 27; 95; 3 · `Engine.lean` 775; 135; 29;
  15 · `M2Mouse.lean` 595; 221; 3; 11 · `M1Dialogs.lean` 351; 136; 3; 10 · `R6F1Fixes.lean` 410; 61;
  17; 21 · `GuiFeatures.lean` 509; 72; 25; 1. 71 of 73 test modules need a module-docstring title
  (most open with `/-! WP…: …` or `/-! F (round-3 …` blocks). The long lines are mostly `check`
  calls with a long name: put the name on its own line or split it with a string gap; the name's
  text must not change (it is what failures print).
* **manual**: `manual/lakefile.lean` (header, module docstring, one ticket in a docstring),
  `Guide/GettingStarted.lean` one line of 103. Nothing else: D1–D3 wrote the chapters to the rules.

## Mechanical vs judgement, and estimated hours

Estimates, not measurements: agent time at 0.15 min per code line rewrapped, 0.1 per comment line,
0.05 per tag deleted, 0.2 per field / constructor docstring, 0.5 per prose comment rewritten, 0.5 per
def / type docstring (or the check that it can be `private`), 4 per module docstring written, 1 per
file read through; plus 30 min where a generator changes, plus about 1.5 h per package for the
acceptance (common suites + bundle, zero-diff).

| Pkg | Mechanical | Judgement | Edit hours | + acceptance | Judgement share | Who |
|---|---:|---:|---:|---:|---:|---|
| C2a | 1.8 h | 3.9 h | 5.7 | 1.5 | 69 % | **Sonnet** (one agent), Opus review of `Term/Vt`, `Rt/IO` docstrings |
| C2b | 1.5 h | 3.7 h | 5.2 | 1.5 | 71 % | **Opus** (engine semantics, Lean internals; the CLI mode references in `EngineMain`) |
| C2c | 4.4 h | 8.6 h | 13.1 | 1.5 | 66 % | **Opus** lead + one **Sonnet** for the mechanical half (generator wrap, `ThemeSlot`'s 189 slot docstrings, rewraps) |
| C2d | 4.8 h | 13.6 h | 18.4 | 1.5 | 74 % | **Opus**; split in two if two slots are free: C2d1 = `State`, `EngineBridge`, `App`, `AppMsg`, `Update`, `Reduce`, `Commands`, `View`, `Layout`, `Layout/*` (12 files, 8,654 lines, 1,291 ticket lines, 447 undocumented); C2d2 = the other 46 files |
| C2e | 0.8 h | 4.0 h | 4.8 | 1.5 | 84 % | **Opus** (the comments describe the C side and the link setup; `lakefile.lean` is a hot spot) |
| C2f | 9.3 h | 13.3 h | 22.7 | 1.5 | 59 % | **Sonnet** (two agents in sequence, or split `Unit.lean` + `Engine.lean` + `Gui.lean` from the other 70), Opus review of the module docstrings |
| manual | 0 | 0.6 h | 0.6 | (docs-build) | — | **Sonnet**, with C2e or a docs package |

Where the judgement is: C2d and C2e are comment rewrites first (1,303 and 352 prose ticket lines,
many explaining *why* a branch exists in terms of a bug id: the explanation has to be recovered
from `docs/qa/BUGS.md` / the decision file, which is reading, not editing). C2f's judgement is the
test modules' docstrings and deciding `private` for ~400 helpers (`git grep -w` per name). C2a's
and C2c's mechanical share is high enough for Sonnet once the comment rules are clear.

## Order, conflicts and enforcement

* Pairs (disjoint files): **C2a ∥ C2b**, then **C2c ∥ C2e**, then **C2d ∥ C2f**; `manual` with C2e.
  `lakefile.lean` only in C2e; `scripts/style-enforced.txt` and `scripts/qa.sh` take append-only lines.
* Each package ends with its entries appended to `scripts/style-enforced.txt` (C2a: the six
  directories; C2b: the two directories and four files; C2c: its five globs / `VM/`; C2d:
  `Ideil/UI/` (C2c's files are clean by then); C2e: `IdeilGui/`, `IdeilGui.lean`, `lakefile.lean`;
  C2f: `LeanTests/`; manual: `manual/`), and `--enforce` of those entries and
  `lake exe ideil-doc-check --enforce` passing. From then on QA fails on a regression there.
* Hot-spot markers: the round's merge protocol uses `-- <pkg> begin` / `end` blocks in the hot spots.
  The gate flags them; remove them in the style pass, and later packages (QA fixes) append without
  markers to an enforced file (open question to the overseer: confirm).
* After C2f, `linter.missingDocs` can be switched on in `lakefile.lean` for `Ideil`, `IdeilGui` (the
  doc-check's exemptions are the linter's, so it should report nothing new; verify with one build
  before committing). D4's API gate reads `lake exe ideil-doc-check --tsv`.
* Generators first: in C2a `gen-abbrev.py`, in C2c `gen-theme-vscode.py`, in C2d `gen-codicons.py`
  emit the header (and wrap rows to 100); `purity-doc.py chapter` already emits the manual chapter's
  header. Regenerate, then the sync stages (`abbrev-sync`, `theme-sync`) and the gate agree.
