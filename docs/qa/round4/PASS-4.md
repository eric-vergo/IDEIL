# QA pass 4 (QA6-4): draggable boundaries, command bar, theme editor and colour picker, persistence

Build: `claude/ideil-research-scope-az6yia` at `84fa1a2`, `lake build --wfail` (274 jobs) + `lake build ideil-gui` (296)
green, `bash scripts/bundle-app.sh --install` (tail: `== codesign (-)`, `   354M …/dist/IDEIL.app`, `== installed
/Applications/IDEIL.app`, `bundle-app: OK …/dist/IDEIL.app`). macOS 26 Retina (display 1728 × 1117 pt), Lean 4.35.0.
GUI driven with real input through `scripts/mac-drive.sh` (plus a small JXA helper for press / hold / release, so a
drag could be captured mid-way), `IDEIL_PID` pinned to each instance I launched (`open -n --env IDEIL_RECOVERY=off
--env IDEIL_RECENT=off --env IDEIL_CONFIG=/tmp/qa10/config --env IDEIL_THEME=/tmp/qa10/theme.conf …`; no user instance
was running). TUI through `tests/harness` (`IDEIL_HARNESS_PORT=47914`, `IDEIL_CHROME=on`, `IDEIL_COLORS=16`, mouse via
SGR escape sequences). Solo, no product code changed. Wall clock 14:20–15:00.

Files: `/tmp/qa10/p` = copies of `tests/fixtures/{ok,unsolved,theme_sample,goalhover,wide}.lean` (made a git repo with
one commit for the git marks / diff view); `/tmp/qa10/rok` = `rsync -a --exclude .lake` copy of
`~/Documents/GitHub/Rokicki-s-Constant` with `.lake` symlinked (the original only read; its `git status` is still the
three files). Window 1120 × 832 pt = 140 × 40 cells unless stated. Evidence: `docs/qa/round4/shots/q4_*.png`
(git-ignored).

**`~/.config/ideil/`**: at the start it existed and held one file, `recent` (30 bytes, a `/tmp/ideil-app.…/ok.lean`
path). During the pass the orchestrator removed that file as a leak of `bundle-app.sh --test` (it patched the script);
I had restored it once before I understood that, then removed my copy again, so the directory is as the orchestrator
left it (empty). Every instance of this pass used `IDEIL_CONFIG=/tmp/…` or `off` and `IDEIL_THEME=/tmp/…`/`off`: no
`config` or `theme.conf` was ever written there (checked after every step). Because the directory existed beforehand,
**I did not run the one allowed default-path test**.

Result: **18 new bugs** (QA6-401..418): 2 × P2, 16 × P3. QA6-111 looks fixed (quick pick, palette and the bar's quick
open are rounded boxes with the pane lines and tab lift kept); QA6-112 half fixed (Light+ pane borders now visible, the
macOS title bar still dark); QA6-120 still holds (Ctrl-Cmd-F opens Find). QA6-102 hit again and **blocked the F-3 audit
check**: after the reinstall (new ad-hoc signature) the Rokicki copy's `.lake` symlink into `~/Documents` triggered the
"IDEIL would like to access files in your Documents folder" prompt; `lake`'s `git remote get-url origin` children hung
in it, the worker never started, the status showed `supervised ○` with no hint for 3+ minutes, and the audit ended
`Audit incomplete: engine answered nothing for Challenge.lean (still elaborating?)` (correctly not a ✓). I did not
answer the system prompt (a permission decision for the user); it is still on screen. The core of every feature works:
borders drag with the right pointer and an accent line, clamp at sensible limits, reset on double-click and persist;
the command bar's quick open, history and layout glyphs work at every size; the theme editor recolours every pane
live, Esc/Enter/Save/restart behave. The failures are about space (the sample and the picker box do not fit the
default layout) and about hand-edited files (no clamping, no messages).

## 1. Boundaries (U9)

| step | expected | GUI | TUI (120×36, chrome on) | evidence |
|---|---|---|---|---|
| sidebar border → past the left edge | clamp at the minimum | pass: stops at 16 columns (names `goalhover…`) | pass | `q4_sb_min` |
| sidebar border → past the right edge (x = 1400 pt) | clamp | pass: stops at half the window (70) | — | `q4_sb_max` |
| double-click sidebar border | 28 | pass | — | `q4_sb_reset` |
| infoview border → onto the sidebar / past the left edge | clamp, tree stays | infoview stops at 87 columns, **the sidebar disappears** (QA6-404); dragging back restores it | same: the editor keeps 32 columns, the tree vanishes (QA6-404) | `q4_iv_min`, `q4_iv_max` |
| infoview border → past the right edge | clamp at 20 | pass (minimum 20, `n goals` wraps) | — | `q4_iv_max` |
| double-click infoview border | 40 | pass | pass (SGR double press on the `│` cell; the sidebar came back too) | `q4_iv_reset2` |
| panel header → above the window | editor keeps 3 rows | pass: 3 editor rows, breadcrumbs dropped | — | `q4_pn_max` |
| panel header → below the window | panel 2 rows | pass | — | `q4_pn_min` |
| double-click panel header (empty part) | default height | pass | — | `q4_pn_reset` |
| pointer while dragging | `resize-ew` / `resize-ns`, accent line | pass: ↔ cursor and a thick blue line on the sidebar border; ↕ cursor and a blue line on the panel header (full-screen capture with the cursor) | the dragged `│` turns `fg=4` (`borderActive`) | `q4_drag_hl`, `q4_drag_hl_panel` |
| drag with the terminal open | works | pass (all of the above had the zsh panel open) | — | — |
| press on a border while a context menu is open | menu closes, drag | pass: the menu closed and the infoview border moved in the same gesture | — | `q4_ctx_drag` |
| click a tree row next to the border | tree row / border | col 26 and 25 of a 43-wide sidebar open the file (pass); the 2 cells left of the line belong to the border (by design: a click there does nothing) | — | `q4_hit26`, `q4_hit41` |
| Ctrl-Alt-Left/Right | ±2 | pass: `Infoview width 46` | — | `q4_kbd_resize` |
| zoom Cmd-= ×2 then Cmd-- ×2 | layout scales | pass (112 × 32 cells at +2), but `⚠` / `⤢` swap between glyph and box with the zoom (QA6-403) | — | `q4_zoom2`, `q4_zoom0b` |
| resize storm while holding a drag (4 window sizes while the button is down) | no crash, sane layout | no crash; two of the four System Events resizes were refused while the button was held, so only partly exercised | — | `q4_storm` |
| 40 × 12 | panes collapse, bar stays | pass (bar still on row 0; all glyphs grey); a click on a grey glyph turns the hidden pane off (QA6-405) | pass (no bar under 100 columns, as designed) | `q4_w40x12`, `q4_w40_click` |
| 60 × 30, 212 × 47 (largest window this display allows; 300 × 80 in the TUI) | fits | pass | pass at 300 × 80 | `q4_bar60`, `q4_bar_big` |

## 2. Persistence (U9 config, `IDEIL_CONFIG=/tmp/qa10/config`)

| step | expected | result | evidence |
|---|---|---|---|
| widths and pane state survive a restart | same layout | pass: sidebar 43, infoview 58, panel rows 15, sidebar/infoview on came back exactly (Light+ from `IDEIL_THEME` too). The panel's open/closed state is not part of the file (it reopens closed; noted, not filed) | `q4_before_quit`, `q4_restart1` |
| debounced save | ~2 s after the last change | pass: Ctrl-B written between 1 and 3 s later | — |
| save on quit | written before exit | pass (Cmd-Q right after a change) | — |
| bad values (`-5`, `99999`, `abc`, `maybe`, a garbage line) | clamped / ignored | `sidebarWidth = -5` → 28, `panelRows = abc` → auto, `sidebar = maybe` → on, garbage ignored; **`infoWidth = 99999` kept and re-saved** (QA6-406) | `q4_cfg_bad*` |
| empty file | defaults, then a full file | pass | — |
| a directory in its place / read-only file | message, nothing breaks | message shown, quit not blocked, but it names `~/.config/ideil/config` (QA6-407) | `q4_cfg_dir`, `q4_cfg_ro` |
| `IDEIL_CONFIG=off` | nothing read or written | pass (no file anywhere) | — |
| `chrome = off` in the file | stored, not applied (U9 deviation) | not exercised (the decision says it is not applied) | — |
| auto-shown infoview saved as `on` (noted open issue) | only explicit toggles saved | **still so** (QA6-408) | `q4_autoshow` |
| two instances, same file | no corruption | pass: whole-file writes, last writer wins (B's state); A quit without a pending change wrote nothing | — |

## 3. Command bar (U9)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| `◀ ▶` dimmed when empty | dim | pass | pass | `q4_bar_hist1` |
| jump then ◀ | back | pass: `:10` Enter, ◀ lit, ◀ → Ln 1. File switches are not recorded (QA6-418). 20-jump cap not exercised | — | `q4_bar_hist1`, `q4_bar_hist2`, `q4_bar_back` |
| click the centre box | quick open anchored in the bar | pass: `>` input in the box, items under it at the box width, hint right-aligned | — | `q4_bar_qo` |
| typing / Enter / Esc | filter, open, close | pass (`the` → `theme_sample.lean`, Enter opens it) | — | `q4_bar_qo_typed` |
| go-to-line preview, then click the bar | stays / no-op | pass: `:30` previews (clamped `Go to line 16`); a click on the bar while the pick is open does nothing (it is already there); Esc returns to Ln 1 | — | `q4_bar_goto`, `q4_bar_goto_click`, `q4_bar_esc` |
| 60-column window | fits | pass (hint dropped, items full width of the box) | — | `q4_bar60` |
| layout glyphs: toggle each, active colour | blue when shown | pass (`▯` sidebar, `▭` panel, `▯` infoview), see QA6-405 for collapsed panes | — | `q4_st_glyph_panel` |
| `IDEIL_COMMAND_BAR=off` | no bar | pass | — | `q4_theme_bad` |
| TUI chrome at 100 / 99 / 120 columns | bar at ≥ 100 | — | pass: 99 no bar, 100 and 120 bar, 300 bar | — |
| breadcrumbs row under the tab bar | below the tabs | pass | pass | — |

## 4. Theme editor and colour picker (U10b)

| step | expected | GUI | TUI | evidence |
|---|---|---|---|---|
| open: View > Color Theme Editor, palette, "Edit theme…" | tab | pass (all three) | pass (palette) | `q4_te_open` |
| default layout (sidebar + auto-shown infoview) | list + sample | **no sample** at 140 columns while the infoview is open (QA6-401) | — | `q4_te_open`, `q4_te_noiv` |
| select slots (click, Up/Down) | selection | pass | pass | `q4_te_sel` |
| Enter / click on swatch / double-click | picker | pass (Enter, swatch click); on `…Bg` slots it opens the wrong component (QA6-410) | pass | `q4_te_picker` |
| hex: `ff0000`, uppercase, `bbbbbb`, `d` digits | applied at 6 | pass; `b`/`d` go to the hex field inside the picker (noted issue resolved) | — | `q4_te_hex6`, `q4_te_hex_b` |
| hex: `#GGGGGG`, 7 digits, 5 digits | refused visibly | silent; 7th digit pending (QA6-411); 5 digits stay pending until the 6th | — | `q4_te_hex_bad`, `q4_te_hex7`, `q4_te_hexU` |
| grid drag past each edge | white / black / grey / saturated | pass: `#FFFFFF`, `#000000`, `#6D6D6D` (hue kept); no pure primary reachable (QA6-409) | — | `q4_pk_*` |
| hue strip drag to the end | 0° | pass | — | `q4_pk_r4` |
| Tab cycles parts | wrap | pass (6 × Tab back on the strip) | — | `q4_te_tab` |
| Esc restores, Enter applies | | pass (`#569CD6` back after Esc; `#FF8800` kept after Enter) | pass | `q4_te_esc`, `q4_te_flags` |
| flags `i` / `u` on the list | toggled | pass (`BIU·` on `token.hashCommand`) | — | `q4_te_flags` |
| live update in real tabs, terminal, panel | at once | pass: the open `theme_sample.lean` tab, the terminal and the panel follow every step; Light+ recoloured every pane | — | `q4_live_tab`, `q4_light_*` |
| `[Light+]`, `[Reset]` | preset | pass | — | `q4_light_te` |
| name after an edit vs the Color Theme pick | marked | keeps `Light+`, pick selects Dark+ (QA6-412) | — | `q4_ct_pick` |
| `[Save]` → `/tmp/qa10/theme.conf`, restart with it | same | pass: 76 lines, italic selection kept, the restart looks identical | — | `q4_te_saved`, `q4_restart1` |
| hand-edited theme with bad lines | ignored with a note | silent, `idx:999` near-invisible (QA6-413) | — | `q4_theme_bad` |
| `IDEIL_THEME=` a missing path, then Ctrl-S | Dark+, file created | pass (directory created), message says `theme.conf` (QA6-407) | — | `q4_theme_missing_save` |
| `IDEIL_THEME=light` / `off` | preset | `off` used for most launches (Dark+); `light` covered by `[Light+]` + restart from the saved file | — | — |
| tiny window / short list with the picker open (noted issue) | box fits | **cut** at the default size with the panel open; frame shorter than content near the bottom (QA6-402) | 44 × 16: only the title and markers visible | `q4_picker_frame2`, `q4_picker_frame_light` |
| 16-colour TUI rendering of a custom (Light+-based) theme | legible | — | text legible (`bg=7`, keywords `fg=4` bold, comments `fg=2` italic, numbers `fg=2`); pane borders invisible, greys weak (QA6-414); the picker's grid quantises to a few blocks (expected); breadcrumbs of the theme tab wrong (QA6-415) | PASS-4 §4 |
| picker closes when its tab closes (Cmd-W) | no stale box | pass | — | `q4_st_te_open`, `q4_st_te_closed` |

### Light+ legibility (GUI, real captures)

| pane | readable | shot |
|---|---|---|
| editor text, keywords, strings, comments, numbers | yes | `q4_light_editor` |
| selection (`#ADD6FF`), current line (`#F3F3F3`) | yes (current line faint but visible) | `q4_light_editor` |
| diagnostics: error underline, error/warning lens, `?` / `×` marks | yes | `q4_light_editor` |
| git marks (tree `M`, gutter `▎`) | yes | `q4_light_editor` |
| infoview (goals, `Expected type`, `[ Restart File ]`) | yes | `q4_light_ctx` |
| hover box | yes (but cut at the infoview border: QA6-417) | `q4_light_hover` |
| context menu | yes | `q4_light_ctx` |
| quick pick / Find in Files box in the bar | yes | `q4_light_search_box` |
| search panel (matches `#F8CDAA`, selected row) | yes | `q4_light_search` |
| diff view (red / green rows) | yes | `q4_light_diff` |
| terminal panel | yes (black on white) | `q4_light_editor` |
| command bar, layout glyphs | yes (inactive glyph `▭` very faint) | `q4_light_te` |
| status bar (white on `#007ACC`) | yes | `q4_light_editor` |
| pane borders | yes, faint (`#CECECE`) | `q4_light_te` |
| theme editor + picker | yes | `q4_light_te`, `q4_picker_frame2` |
| completion popup | not captured (my Ctrl-Space went to the Color Theme tab) | — |
| macOS title bar | stays dark above the white UI (QA6-112) | `q4_light_te` |

## 5. Rounded corners and decorations (U1/U9)

| check | result | evidence |
|---|---|---|
| tabs, bar box, quick pick, palette, context menu, hover, picker box at zoom 0 / +2 and 40×12 / 60×30 / 212×47 | rounded, no square corners seen | `q4_bar_qo`, `q4_r111_palette`, `q4_light_ctx`, `q4_zoom2` |
| stale lines after Ctrl-B, F9, the bar glyphs, Light+ / Reset, closing the theme tab with the picker open | none | `q4_st_*` |
| QA6-111 retry (overlays as ASCII boxes, decorations switched off) | **not reproduced**: palette and quick open are rounded and keep the pane lines and the tab lift (F1 now opens the palette; the key reference was not re-checked) | `q4_r111_palette` |

## 6. Infoview checklist (quick pass, custom theme `QA orange`: keyword `#FF8800`, `semantic.function #FF00FF`, `semantic.variable #00FF00`)

| item | GUI |
|---|---|
| auto-show on first goals | pass (`goalhover.lean` line 2) |
| span colours follow the slots | pass: `Nat` magenta, `n`, `m`, `h` green, keywords orange in the editor | 
| `n goals`, `Goals accomplished ✓` | pass |
| F9 toggle, width by drag and Ctrl-Alt-Left/Right | pass (see §1) |
| read-only tab `(read-only file; no engine)` | pass (theme tab, diff tab) |
| `[ Restart File ]` | shown; not clicked this pass |
| `Expected type` on a term | pass (`answer : Nat`) |

## 7. F-3 regression spot checks

| check | result |
|---|---|
| audit on `Challenge.lean` opened first (copy at `/tmp/qa10/rok`) | **blocked by QA6-102**: the macOS Documents prompt (new signature after the reinstall) froze `lake`'s git children; no worker, `supervised ○` for 3+ min; after the 60 s cap the audit said `Audit incomplete: engine answered nothing for Challenge.lean (still elaborating?)`: honest (no ✓), but no verdict. Cmd-R only printed `Restarting engine` |
| Cmd-V into Find in Files | pass: `ℝ` pasted, `Search (138)` (137 + my test file) |
| `𝓝` renders | pass (STIX glyph, smaller than the text) |
| Replace in Files shows the query step | pass (pre-filled with the last query), but the box's title still reads `Find in Files (Enter searches, Esc cancels)` |

## What felt wrong as a Lean user

1. **The theme editor does not show what it is for.** On my normal layout (tree + goals) the sample is gone and the
   slot names are cut (QA6-401); with the terminal open the picker's own fields are cut (QA6-402). I had to close the
   infoview and the panel to use it. The tab should take the room it needs.
2. **Dragging the goals pane wider makes the file tree disappear** (QA6-404), and a hand-edited `infoWidth` can make
   F9 claim it needs a 100 016-column window (QA6-406). Layout settings should be clamped where they are read and
   where they are dragged.
3. **Nothing tells me a hand-edited file was wrong** (QA6-406, QA6-413) or which file a message is about
   (QA6-407). With `IDEIL_CONFIG`/`IDEIL_THEME` pointing elsewhere, `~/.config/ideil/config` in an error message made
   me check (needlessly) that the real config was untouched.
4. The engine silently waiting on a hidden macOS prompt (QA6-102) still costs minutes on every reinstall; the status
   `supervised ○` with no message looks like a slow Mathlib load.
5. Back (◀) not returning to the previous file after a quick open (QA6-418) breaks the usual "peek and come back".
6. The picker's grid cannot give `#FF0000` (QA6-409), and the hex field neither shows nor refuses bad input
   (QA6-411); typing a hex value is the fastest path and should be the most forgiving.

## Bugs (priority order)

| ID | Pri | title |
|---|---|---|
| QA6-401 | P2 | theme editor sample hidden at the default size when the infoview is open |
| QA6-402 | P2 | colour picker box cut / frame mismatched when the slot list is short (panel open, small windows) |
| QA6-403 | P3 | `⤢` / `⚠` draw as filled squares depending on the zoom |
| QA6-404 | P3 | dragging the infoview border hides the file tree (both shells) |
| QA6-405 | P3 | a bar glyph on a size-collapsed pane turns the pane off |
| QA6-406 | P3 | UI config values not clamped on load (`infoWidth = 99999`) |
| QA6-407 | P3 | save/failure messages name the default file, not `IDEIL_CONFIG` / `IDEIL_THEME` |
| QA6-408 | P3 | auto-shown infoview saved as `infoview = on` (noted issue, still so) |
| QA6-409 | P3 | picker grid cannot reach a pure saturated colour |
| QA6-410 | P3 | Enter on a background-only slot opens the foreground picker |
| QA6-411 | P3 | hex field: silent on invalid input, 7th digit left pending |
| QA6-412 | P3 | edited theme keeps the preset name; Color Theme pick marks nothing |
| QA6-413 | P3 | bad theme lines accepted silently; `idx:999` near-invisible |
| QA6-414 | P3 | Light+ in 16 colours: invisible pane borders, weak greys |
| QA6-415 | P3 | TUI breadcrumbs of the Color Theme tab show the cwd |
| QA6-416 | P3 | THEMES.md names `token.function`/`token.variable` (slots are `semantic.*`) |
| QA6-417 | P3 | hover box cut at the infoview border, no wrap |
| QA6-418 | P3 | ◀ history does not record file switches |
| QA6-102 | P2 | (still open) Documents privacy prompt blocks the Mathlib worker after a reinstall, silently |
| QA6-112 | P3 | (half fixed) Light+ borders visible now; title bar still dark |
| QA6-120 | P3 | (still open) Ctrl-Cmd-F opens Find |
| QA6-111 | P3 | (not reproduced) overlays are rounded with decorations kept |
