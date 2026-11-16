# QA-1 findings (round 6, QA9-101 … QA9-116)

Build `65eac3b`. Source rows: `docs/qa/BUGS.md` "Round 6: QA-1 (QA9-1)". Pass report: `PASS-1.md`. Captures under
`qa1/` (this directory); tools under `tools/`. Severity: P1 wrong result, P2 usability (a common flow broken), P3
polish with a workaround, P4 cosmetic / tooling. All 16 are open.

| ID | Sev | Area | Title |
|---|---|---|---|
| QA9-101 | P2 | math | TeX typed inside `$$…$$`, `\(…\)`, `\[…\]`, Verso roles triggers Lean abbreviations |
| QA9-102 | P2 | journeys | Prompt opened by a shortcut does not get the keyboard while a web page is focused |
| QA9-103 | P3 | journeys | Doubled shifted character followed by Enter is reordered (real-input path) |
| QA9-104 | P3 | open items | Find / Replace in Files prompt expands abbreviations while `.*` is off |
| QA9-105 | P3 | open items | Key in the Explorer snaps the editor back to its caret after a scrollbar scroll |
| QA9-106 | P4 | math | TUI approximation gaps (`\binom`, `\sqrt[3]`, accents) |
| QA9-107 | P4 | math | At 1x inline fractions and stacked scripts are illegible |
| QA9-108 | P4 | math | Error hover repeats KaTeX's prefix |
| QA9-109 | P4 | open items | Disabled web back / forward under the pointer shows a blank grey pill |
| QA9-110 | P4 | open items | Web toolbar falls back to the cell style when the editor is split |
| QA9-111 | P4 | open items | Web view keeps its old frame for a few frames during the zoom animation |
| QA9-112 | P4 | journeys | `lean:decl` jump uses the built site's line, wrong after an unsaved edit |
| QA9-113 | P4 | rebrand | dmg holds only `IDEiL.app` (no `/Applications` alias, no layout) |
| QA9-114 | P4 | tooling | `mac-menu-check.sh` falls back to `/Applications/IDEiL.app` |
| QA9-115 | P4 | math | Up to one cell of space follows an inline formula |
| QA9-116 | P4 | journeys | `open -a` with a folder and a file opens only the folder |

## P2

### QA9-101 (P2, math): abbreviations fire inside display math. Blocks `mathPreview` = on by default.
- Repro: math preview on (`IDEIL_MATH_PREVIEW=on` or Lean: Toggle Math Preview). In a docstring type
  `$$\int_0^1 x^2\,dx = \frac{1}{3}$$`; in a `--` comment type `\(\frac{a}{b}\)`; in Markdown type `$$` Enter
  `\sum_{k=1}^n k^2`; in Verso text type `` $`\alpha + \beta` ``.
- Expected: the TeX stays as typed (as after a single `$`).
- Actual: `$$ℤ_0^1 x^2\,dx = ¼{1}{3}$$` rendered `ℤ₀¹x² dx = ¼13`; `\(¼{a}{b}\)`; `∑_{k=1}^n k^2`; `` $`α + β` ``.
  Same in the TUI (Ab.lean / Ab.md / AbDoc.lean: `$$α$$ \(α\) \[α\]`; `$\alpha$` intact). Inside an already closed span
  the guard works. Affects Lean comments, block comments, docstrings, module docs, Markdown, inner lines of a
  multi-line `$$` block, Verso roles; only a single `$…$` is protected.
- Evidence: `qa1/abbrev_display_scripted.png`, `qa1/abbrev_real_rendered.png`, `qa1/abbrev_real_source.png`,
  `qa1/markdown_preview_side.png`, `qa1/tui_math.txt` ("B typed into").
- Fix hint: M2's guard counts unescaped `$` on the line; use the scanner's open-delimiter state (`$$`, `\(`, `\[`,
  `` $` ``, across lines for blocks), in every `DocLang` including Verso text.

### QA9-102 (P2, journeys): prompt gets no keyboard over a focused web page
- Repro: Rokicki copy, Blueprint > Open, a press on a page link (or Reveal in Blueprint), then Cmd-Shift-F, type
  `zzqq\d`, Enter, `abc`, Esc, Cmd-P.
- Expected: the prompt takes the keys (VS Code: an overlay always has focus).
- Actual: typed text, Esc and Cmd-P go to the WKWebView; the prompt stays empty and open; Esc does not close it;
  Cmd-P does nothing. An in-process press into the prompt's input makes typing work.
- Evidence: `qa1/prompt_over_web_typed.png`, `qa1/prompt_over_web_cmdp.png`, `qa1/prompt_over_web_after_click.png`.
- Fix hint: make the GL view the window's first responder whenever an IDEiL overlay opens.

## P3

### QA9-103 (P3, journeys): doubled shifted character then Enter is reordered
- Status: open on the real-input path; physical keyboard not verified (see `PASS-1.md` "For Eric").
- Repro: editor: type `h((x))` Enter, `y))` Enter, `z}}` Enter; terminal tab: `echo $((1+2))` Enter (keys pid-posted
  by `mac-drive.sh type` / `key`, about 80 ms apart).
- Expected: `h((x))` and a new line; the shell runs `echo 3`.
- Actual: editor `h((x)` / `)` (`y)` / `)z}` / `}w]]`); terminal `echo $((1+2)` then `cmdsubst> )`. Unshifted doubles
  (`ll`, `00`, `]]`) and single shifted characters are fine.
- Evidence: `qa1/doubled_shift_editor.png`, `qa1/doubled_shift_terminal.png`.

### QA9-104 (P3, open items): Find in Files expands abbreviations with `.*` off
- Repro: Alt-Shift-F (TUI) / Cmd-Shift-F (GUI), type `t\d+` (or `foo\b`), Enter; then Search: Toggle Regular Expression.
- Expected: the query as typed.
- Actual: `No results for t↓+` (TUI), `No results found for 'fooβ'` (GUI); the toggle re-runs the corrupted query.
  The editor find bar does not expand. Both UIs affected (Find and Replace in Files).
- Evidence: `qa1/fif_abbrev_gui.png`, `qa1/tui_find.txt` ("project search 't\\d+'").

### QA9-105 (P3, open items): Explorer key snaps the editor back after a scrollbar scroll
- Repro: `Long.lean`, caret on line 1, focus in the Explorer (a press on a file row), drag the scrollbar thumb to the
  middle (in-process `drag 683 96 0 290 30 20`), press Up.
- Expected: the editor keeps its scroll (VS Code).
- Actual: the view jumps back to line 1 (`scroll:editor` y 375 to 87).
- Evidence: `qa1/scroll_thumb_mid.png`, `qa1/scroll_reset_after_tree_key.png`.

## P4

### QA9-106 (math): TUI approximation gaps
- Repro: `docs/qa/round7/tools/tui_math.py approx` (Markdown file, preview on).
- Expected: readable Unicode. Actual: `\binom{n}{k}` becomes `\binom nk`; `\sqrt[3]{x}` becomes `√[3]x`;
  `\hat{x} + \bar{y} + \vec{v}` becomes `x + y + v`; `\pmod{n}` kept.
- Evidence: `qa1/tui_math.txt` ("A Unicode approximations").

### QA9-107 (math): 1x inline fractions illegible
- Repro: `IDEIL_GUI_SCALE=1 IDEIL_MATH_PREVIEW=on`, `Long.lean`, Lemma 22's `\frac{a_{22}}{b+1}`.
- Expected: legible (VS Code's Markdown preview grows the line). Actual: about 6 px tall; at 2x small but readable.
- Evidence: `qa1/math_1x_fractions.png`, `qa1/math_2x_fraction.png`.

### QA9-108 (math): error hover repeats KaTeX's prefix
- Repro: `tests/fixtures/math/Bad.lean`, hover `$\frac{1$`.
- Expected: `KaTeX: Unexpected end of input …`. Actual: `KaTeX: KaTeX parse error: Unexpected end of input …`.
- Evidence: `qa1/error_hover.png`.

### QA9-109 (open items): disabled web back / forward shows a blank pill
- Repro: real Noperthedron site: open a chapter, press `@web:back` (history now empty), hover the arrow.
- Expected: the dimmed arrow. Actual: a blank grey pill.
- Evidence: `qa1/web_disabled_back_hover.png`, `qa1/web_disabled_forward_hover.png`.

### QA9-110 (open items): web toolbar in cell style when the editor is split
- Repro: Noperthedron, Blueprint > Open, `tabs.split`.
- Expected: the pixel toolbar (URL box, Codicons) as unsplit.
- Actual: mono `◀ ▶ ⟳  http://…  Lean  Open in Browser  Detach`, no URL box.
- Evidence: `qa1/web_toolbar_cell_style_split.png` vs `qa1/web_toolbar_pixel_style.png`.

### QA9-111 (open items): web view lags during the zoom animation
- Repro: web tab + split + panel, in-process `zoom`, captures during the animation.
- Expected: the page's view follows the live frames.
- Actual: a black area right of / below the page in 1 to 2 captures, right at the end.
- Evidence: `qa1/zoom_web_lag.png`, `qa1/zoom_web_settled.png`.

### QA9-112 (journeys): `lean:decl` jump line wrong after an unsaved edit
- Repro: Noperthedron `Exact.lean`: insert a line in the module doc (unsaved), in the blueprint press "open in editor"
  of `c1_norm_one`.
- Expected: the theorem's line (42 now). Actual: Ln 41 (a blank line); the built site's line is used.
- Evidence: `qa1/leandecl_after_edit.png`.

### QA9-113 (rebrand): dmg has no drag-to-Applications layout
- Repro: `bash scripts/bundle-app.sh --dmg`; `hdiutil attach -nobrowse -readonly -mountpoint /tmp/qa1/dmg …`.
- Expected: the usual drag-to-Applications window. Actual: one item, `IDEiL.app` (volume name `IDEiL` is right).
- Evidence: `PASS-1.md` section 3.6.

### QA9-114 (tooling): `mac-menu-check.sh` can launch the installed app
- Repro: read `scripts/mac-menu-check.sh:16-18`, or run it without an argument in a worktree without `dist/`.
- Expected: tests never launch the installed app. Actual: `app=/Applications/IDEiL.app` is the default (round 6 A4
  launched the installed app this way).
- Evidence: `docs/status/WP6-A4.md` "Incident".
- Fix: default `$root/dist/IDEiL.app` only; missing prints `FAIL (no dist/IDEiL.app: run bash scripts/bundle-app.sh)`
  and exits 2; refuse an app path under `/Applications` or `~/Applications` unless `--allow-installed`; print the
  launched path.

### QA9-115 (math): space after an inline formula
- Repro: `Long.lean`: `$\mathbb{R}^{23}$.`
- Expected: `ℝ²³.` Actual: `ℝ²³ .` (the width is rounded up to cells, up to one cell of space).
- Evidence: `qa1/math_2x_fraction.png`.

### QA9-116 (journeys): `open -a` with folder and file opens only the folder
- Repro: `open -n --env … -a dist/IDEiL.app /tmp/qa1/r1 /tmp/qa1/r1/Typing.lean` (both in one open-documents event, as a
  Finder drop of two items).
- Expected: the folder as root and the file in a tab (argv does this). Actual: the Welcome tab of the folder.
- Evidence: `PASS-1.md` section 4.0.

## Fixes (F-1)

Package F-1 (branch `wt-f1`, `docs/status/WP6-F1.md`) fixed every row; the tests are in
`LeanTests/MathTypingRegressions.lean` (run by `ideil-gui-test`) unless named otherwise; real-input checks under the
guards, captures in `docs/qa/round7/f1/`. With QA9-101 fixed, `mathPreview` is **on by default** (GUI
and TUI; `docs/decisions/WP6-F1-math-default.md`).

| ID | Sev | Status, commit, test |
|---|---|---|
| QA9-101 | P2 | fixed (F-1 `b850741`; R6F1Fixes `QA9-101 inMathAt: …` 46 cases, `QA9-101 typed (TUI / GUI, frames / no frames): …` 11 scenarios; QA's `tui_math.py abbrev` keeps every form now, `docs/qa/round7/f1/tui_abbrev.txt`) |
| QA9-102 | P2 | fixed (F-1 `eb8fcfa`; R6F1Fixes `QA9-102 …`; real input: a prompt over a focused page takes typing, Esc and Cmd-P on a local page and on the Rokicki site, `f1/qa9_102_prompt_over_page.png`; a cause found and fixed: a detached page's window stayed the key window; QA's docked case did not reproduce on F-1's build) |
| QA9-103 | P3 | fixed for pid-posted keys (F-1 `7c6e043`: key presses and characters in one ordered queue; real input: `h((x))`⏎ `y))`⏎ `z}}`⏎ `w]]`⏎ in the editor and `echo $((1+2))`⏎ in the terminal come out right, `f1/qa9_103_terminal.png`); physical keyboard: Eric's check |
| QA9-104 | P3 | fixed (F-1 `82fcae4`; R6F1Fixes `QA9-104 …`: turning `.*` on searches for the query as typed; abbreviations with `.*` off kept for QA6-304) |
| QA9-105 | P3 | fixed (F-1 `f6f050f`; R6F1Fixes `QA9-105 …`) |
| QA9-106 | P4 | fixed (F-1 `07829fd`; R6F1Fixes `QA9-106 approx …`) |
| QA9-107 | P4 | fixed by a fallback (F-1 `ebed562`: at 1× an inline bitmap that would shrink below 70 % keeps the Unicode approximation; R6F1Fixes `QA9-107 …`) |
| QA9-108 | P4 | fixed (F-1 `d677a08`; R6F1Fixes `QA9-108 …`, the R6M2 hover check; `m2_error_mouse` expects `KaTeX: Unexpected end`) |
| QA9-109 | P4 | fixed (F-1 `fe5bddf`; R6F1Fixes `QA9-109 …`) |
| QA9-110 | P4 | fixed (F-1 `369092a`; R6F1Fixes `QA9-110 …`) |
| QA9-111 | P4 | fixed, not verified by captures (F-1 `4920deb`: docked views autoresize with the window, their rects are re-sent after a size change; R6F1Fixes `QA9-111 …`) |
| QA9-112 | P4 | fixed (F-1 `5db56f7`; R6F1Fixes `QA9-112 …`) |
| QA9-113 | P4 | fixed: the Applications link, no window layout (F-1 `c85609f`; `bundle-app.sh --dmg` checks the mounted image) |
| QA9-114 | P4 | fixed (F-1 `e8763b6`; `tests/gui/menu_check_guard.sh`, qa.sh stage `menu-check-guard`) |
| QA9-115 | P4 | fixed (F-1 `bc4b407`: the slack goes next to a blank neighbour; R6F1Fixes `QA9-115 …`) |
| QA9-116 | P4 | fixed (F-1 `b4255df`; real input: `open -n -a dist/IDEiL.app <folder> <file>` opens both, `f1/qa9_116_folder_file.png`) |
