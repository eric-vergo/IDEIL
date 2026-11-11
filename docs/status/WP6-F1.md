# WP6-F1 status: fixes for the QA-1 findings (QA9-101 … QA9-116)

2026-11-11, Opus agent; one Sonnet subagent wrote `docs/qa/round7/PASS-1.md` and `FINDINGS-1.md` from the
BUGS rows and QA-1's summary. I reviewed them and added the "Fixes (F-1)" sections. Branch `wt-f1`
(worktree `/Users/eric/Github/IDEIL-wt-f1`), cut from main `2862e60`. Main `689695e` (D1) was merged
before the acceptance run (`cadb8e8`; conflicts in `LeanTests/Gui.lean` kept both sides; in
`scripts/mac-menu-check.sh` F-1's guard was kept and D1's `Help` added to the expected menu bar).

## Outcome

All 16 rows are fixed. Each fix has a test: `LeanTests/R6F1Fixes.lean` (run by `ideil-gui-test`) unless
the row says otherwise. Real-input checks went through the guarded `scripts/mac-drive.sh`
(`docs/qa/round7/tools/q.sh`), with captures in `docs/qa/round7/f1/`. **`mathPreview` is now on by
default** in the GUI and the TUI (`docs/decisions/WP6-F1-math-default.md`). The setting, Lean: Toggle
Math Preview and `IDEIL_MATH_PREVIEW` are kept.

| Row | Outcome | Commit | Test / evidence |
|---|---|---|---|
| QA9-101 (P2) | fixed: the TeX guard asks the math scanner (`MathScan.inMathAt`): any delimiter, an unclosed opener being typed, the inner lines of a display block, Verso text; `\(` / `\[` no longer start an abbreviation where they open a formula | `b850741` | 46 scanner cases and 11 typed scenarios × TUI / GUI × with and without frames; QA's `tui_math.py abbrev` keeps every form (`f1/tui_abbrev.txt`); decision `WP6-F1-tex-guard.md` |
| QA9-102 (P2) | fixed: an overlay that opens while a page has the keys makes the main window key with the GL view as first responder; when it closes on that web tab, the page gets the keys back. Found during the S5 run: a detached page's window stayed the key window, so a menu-opened Go to Line got no keys. QA's docked repro did not reproduce on F-1's build (local page and Rokicki site: typing, Esc and Cmd-P all reach the prompt) | `eb8fcfa` | `QA9-102 …` (stub `go main` / `go refocus`); `f1/qa9_102_prompt_over_page.png` |
| QA9-103 (P3) | fixed for pid-posted keys. Root cause: raylib's key queue was read before the character queue, so an Enter landing in the same frame as a character typed before it overtook it. Now every key press goes into the same ordered ring as the characters (`c/ideil_gui_keys.c`) | `7c6e043` | real input: `h((x))`⏎ `y))`⏎ `z}}`⏎ `w]]`⏎ saved correctly; `echo $((1+2))` → `3` in the terminal (`f1/qa9_103_terminal.png`). Physical keyboard: Eric's check |
| QA9-104 (P3) | fixed: the Find in Files query keeps the text as typed; turning `.*` on searches for `t\d+`, not `t↓+`. Abbreviations with `.*` off stay (QA6-304) | `82fcae4` | `QA9-104 …` (TUI and GUI) |
| QA9-105 (P3) | fixed: a key in another pane that leaves the caret, text and tab unchanged does not scroll the editor | `f6f050f` | `QA9-105 …` |
| QA9-106 (P4) | fixed: `\binom`, `\sqrt[n]`, accents (precomposed where Unicode has the letter), `\pmod`, `\bmod` | `07829fd` | `QA9-106 approx …` |
| QA9-107 (P4) | fixed by a fallback: at 1×, an inline bitmap that would shrink below 70 % keeps the Unicode approximation | `ebed562` | `QA9-107 …` |
| QA9-108 (P4) | fixed: `KaTeX:` appears once | `d677a08` | `QA9-108 …`; `m2_error_mouse` |
| QA9-109 (P4) | fixed: a disabled ◀ / ▶ shows no hover pill | `fe5bddf` | `QA9-109 …` |
| QA9-110 (P4) | fixed: the other group's web tab keeps the pixel toolbar | `369092a` | `QA9-110 …` |
| QA9-111 (P4) | fixed, not verified with captures: docked views autoresize with the window between frames, and their rects are sent again after a size change | `4920deb` | `QA9-111 …` |
| QA9-112 (P4) | fixed: after unsaved edits, a `lean:decl` jump finds the declaration again in the open buffer (the pure `Search.declLine?`) | `5db56f7` | `QA9-112 …` |
| QA9-113 (P4) | fixed: the dmg holds `IDEiL.app` and an `Applications` link, checked by mounting it after creation. No Finder window layout (that needs Finder scripting or a `.DS_Store` writer) | `c85609f` | `bundle-app.sh --dmg` output |
| QA9-114 (P4) | fixed (QA's recommendation): the default is `dist/IDEiL.app` only (missing → exit 2); a path under `/Applications` or `~/Applications` is refused unless `--allow-installed`; the launched path is printed. D1's change (no fallback) merged with it | `e8763b6` | `tests/gui/menu_check_guard.sh` (a fake `open`: nothing is launched), qa.sh stage `menu-check-guard` |
| QA9-115 (P4) | fixed: the slack of an inline bitmap goes next to a blank neighbour (flush right / left), so `$\mathbb{R}^{23}$.` reads `ℝ²³.` | `bc4b407` | `QA9-115 …` |
| QA9-116 (P4) | fixed: the launch-time open-documents event passes every document to argv, not just the first one | `b4255df` | real input `open -n -a dist/IDEiL.app /tmp/f1/r1 /tmp/f1/r1/Typing.lean` → folder and tab (`f1/qa9_116_folder_file.png`) |

Other work:

| Item | Result | Commit |
|---|---|---|
| Math preview on by default | `State.mathPreviewDefault = true` at start-up and when the config has no key; scenario `101_math_tui` starts with the approximation | `234ba0c` |
| Scrollbar counts display-math rows (M2's leftover) | the editor's thumb top, total and drag count the block rows of the scanned lines (no whole-document scan per keystroke: below the scanned part one row per line) | `a0845c1` |
| Resident session idle timeout | ends after 20 idle minutes (`IDEIL_BLUEPRINT_RESIDENT_IDLE=<min>\|off`). Also fixed: the session's stdin was closed twice, which could close the next session's pipe (`uncaught exception: bad file descriptor` in the new test); decision `WP6-F1-resident-idle.md` | `7e429b1` |
| S5 scripts' Go to File step | cause: quick open matched a path query's directories from the first path segment only. `RokickiBlueprint/PartialSums` now finds `blueprint/RokickiBlueprint/PartialSums.lean` | `485a146` |
| Overseer additions | `t1b_web_noper` checks verso's `[data-verso-theme-toggle]` (Light / Dark choices), which replaced `.bp_theme_switch` on the moved site; no Rokicki sibling check exists. The terminal viewer says "Documentation viewer open" for the manual | `cec934d`, `21f1b4f` |

## Test projects

`/tmp/rok5` and `/tmp/noper5` now use verso `sbs` `bcdd9406`, verso-blueprint `sbs` `9624b32a` and
subverso `7202fb62` (Rokicki's `lakefile.toml` got the three `[[require]]` tables, local only; the
original is in `/tmp/f1/rok5-lakefile.toml.orig`). Both sites were rebuilt: Noperthedron `lake update`
25 s, `lake build` 154 s, `vbp build` 18 s; Rokicki 29 s, 5 s, 178 s. Disk went from 15 to 12 GiB. The
APFS clones `/tmp/f1-rok` and `/tmp/f1-noper` were used for the GUI runs.

## In-app blueprint flow (real app, real input, resident session)

Save in the editor → resident rebuild → page reload, with the page beside the editor in the other
group. Times are from `IDEIL_BLUEPRINT_TRACE` and `IDEIL_WEB_TRACE` (traces in
`docs/qa/round7/f1/bp-{rok,noper}.trace`) and from polling the built page file after the save.

| Project | First edit (new session) | Following edits: save → site written | build (check → end) | reload done after build end |
|---|---|---|---|---|
| Rokicki (`PartialSums.lean` prose) | 55.7 s (session start on the new pins) | 4.65 s, 4.65 s (×2) | 2.51, 2.51, 2.52, 2.51, 2.52 s | 0.03–0.09 s |
| Noperthedron (`Prelims.lean` prose) | 34.3 s | 3.21, 3.20, 3.19 s | 2.12, 2.01, 2.12 s | 0.10–0.51 s |

Edit-to-reload is ≈ 4.7 s (Rokicki) and ≈ 3.3–3.7 s (Noperthedron) from the second edit of a session.
Both include the save debounce. Shots: `f1/s5_rok_after_edits.png`, `f1/s5_noper_after_edits.png`.

## Acceptance (merged tree, `cec934d`)

| Check | Result |
|---|---|
| `scripts/qa.sh` (full, `IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`, merged tree) | **QA FAIL (620 s) only at `docs`**: build, unit 1076, gui stub 2787 (incl. R6F1Fixes, R6D1Help), gui-test-home, purity (34 C objects), brand, engine-unit 303, abbrev-sync, theme-sync, menu-check-guard, feature-coverage (86 env vars) and pty (Ran 225, OK) all ok. `docs` (D1's `docs-build.sh`, the first build of `manual/` in this worktree) failed with **"No space left on device"** |
| `qa.sh` before the merge (`cb482e4`) | everything ok except feature-coverage (a FEATURES reference to an interpolated check name, fixed in `cec934d`); pty Ran 225, OK |
| `home-leak-check.sh` (in qa.sh for ideil-gui-test) | ok |
| `gui-smoke.sh` (GUI lock) | **not completed**: stopped after the disk ran out of space (the steps up to `quickpick_mouse` had passed) |
| `gui-regress.sh`, `bundle-app.sh --test`, `mac-menu-check.sh`, `mac-smoke.sh` | **not run** (disk full). The F-1 bundle was built twice (`bundle-app.sh`, `--dmg` with the image check) before the merge |
| `tests/engine/run.sh` | not run (F-1 is not an engine package) |

**Disk.** Free space fell to 458 MiB during the run (15 GiB at the start of F-1, 12 GiB after the
test-project move, 10 GiB after the clones; other agents' builds used the rest). I deleted only my own
data: `manual/.lake` of this worktree, the clones `/tmp/f1-rok` and `/tmp/f1-noper`, and
`/tmp/f1q/shots`. That brought it back to 906 MiB. I stopped there, as the brief says, instead of
working around it.

## Goldens and flakes

No golden was regenerated: gui-regress did not run. The math default flips only fixtures that
contain `$`, and the math GUI scripts already run with `IDEIL_MATH_PREVIEW=on`. gui-regress still has
to show whether a golden changed. Flakes: none seen in the suites that ran. The first draft of the
resident idle test exposed the stdin double close (a real bug, fixed), not a flake.

## Left for the owner

- QA9-103 on the physical keyboard (`PASS-1.md` "For Eric").
- QA9-102 as QA saw it (a docked page): it did not reproduce here, so a hand check would help.
- QA9-111: a capture during a zoom animation (not taken).
- The first-click recipe and the live-resize drag from QA-1 (unchanged).
- Quick open's path matching now also searches from later segments. That is a small behaviour change
  (VS Code does the same).
