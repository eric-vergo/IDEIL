# QA pass QA-1 of round 5 (QA8-1): outline, in-app web viewer, reader removal, infoview

Build: `wt-qa1` at `716f7d7` (= main). `lake build --wfail` → `Build completed successfully (387 jobs)`; `lake build
ideil-gui ideil-engine` (426 jobs); `bash scripts/bundle-app.sh --out /tmp/qa/dist` → `bundle-app: OK /tmp/qa/dist/IDEIL.app`
(not installed; `/Applications/IDEIL.app` untouched; a foreign `/Applications/IDEIL.app` instance, pid 67454, was running the
whole time and was never touched). Apple M2 Ultra, macOS 26.6.2, 5K display (200 %), Lean 4.35.0 (+ 4.34.1 for the external
engine).

Method: real input through `scripts/mac-drive.sh` via `/tmp/qa/bin/q.sh` (pins `IDEIL_PID` to the instance it launched, and
refuses any key/click unless that pid is the frontmost process); every instance launched with `open -n --env
IDEIL_CONFIG=/tmp/qa/config --env IDEIL_RECENT=off --env IDEIL_THEME=off --env IDEIL_SESSION=off --env
IDEIL_SCRATCH_HISTORY=off --env IDEIL_BLUEPRINT_CACHE=/tmp/qa/bpcache --env IDEIL_WEB_TRACE=1 --env
IDEIL_BLUEPRINT_TRACE=/tmp/qa/bptrace.txt --env IDEIL_RECOVERY=off -a /tmp/qa/dist/IDEIL.app` (session / theme / recent
variants named where used). GUI input only under `/tmp/ideil-gui.lock`. TUI: `tests/harness/cli.mjs` (own port file
`/tmp/qa/harness.port`). Captures: `/tmp/qa/shots/<name>.png` (window captures read with the Read tool); a few
downscaled ones committed in `docs/qa/round6/qa12/`.

Projects: `/tmp/qa-noper`, `/tmp/qa-rok` (APFS clones of `/tmp/noper5`, `/tmp/rok5`; their manifests were at fork `sbs`
`2e8337b9`, so both were updated to `bd847a90` and rebuilt: `lake update VersoBlueprint verso subverso && lake exe vbp
build --output _out/site`); `/tmp/qa/oldtc` (copy of `tests/fixtures/oldtc`, Lean 4.34.1 → external engine);
`/tmp/qa/Eric's QA dir/old tc/` (same, path with an apostrophe and spaces); `/tmp/qa-rok/QaOutline.lean` (Mathlib
`lemma`s, `mutual`, nested namespaces/sections, instance, structure, class, `where`); `/tmp/qa/bigproj/Big.lean`
(20 003 lines, 20 sections, 20 000 declarations).

Verdicts: **pass**, **fail (QA8-1xx)**, **partial**, **blocked** (reason), **n.t.** (not tested).

## 1. Outline (O1, O1b)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 1.1 | TUI `ideil /tmp/qa/oldtc/Oldtc/Outline.lean` (4.34.1), Ctrl-B | external engine, OUTLINE filled | `external ✓ [v4.34.1]`; OUTLINE `{} Oldtc`, `ƒ Pair`, `{} Lemmas` › `pair_fst`, `helper`, `ƒ instance : Inhabite…`, `ƒ example`; comment/string decoys absent | pass | TUI dump |
| 1.2 | TUI Ctrl-T, type `help`, Enter | jump to `helper` | list shows the 7 symbols (`Lemmas` kind `namespace`: Lean's server reports `section` as a namespace); Enter → `Ln 14, Col 13` | pass | TUI dump |
| 1.3 | GUI open the same file (external) | OUTLINE in the sidebar | same rows as 1.1 | pass | `o1_gui_oldtc_open` |
| 1.4 | GUI click the OUTLINE row `helper` | cursor to the declaration | `Ln 14, Col 13`, breadcrumbs `Oldtc › Outline.lean › Oldtc › Lemmas › helper`, row highlighted, infoview shows `Expected type ⊢ Nat → String` | pass | `o1_gui_click_helper` |
| 1.5 | path with a space and an apostrophe (`/tmp/qa/Eric's QA dir/old tc/…`) | outline + diagnostics | worker URI `file:///private/tmp/qa/Eric%27s%20QA%20dir/old%20tc/Oldtc/Outline.lean`; warning on line 14 arrives, OUTLINE complete | pass | `o1_apos` |
| 1.6 | rapid edits: type `theorem quick_one …`, Enter, `namespace NewNs`, Enter, `def inner_new …` without pauses | outline follows at once, nesting right | `quick_one` top level, `{} NewNs` › `inner_new`, `example` (now inside the unclosed `NewNs`: correct) | pass | `o1_rapid0..2` |
| 1.7 | undo back to the original text (Cmd-Z), and again: add `def zzz_tmp`, wait 4 s, Cmd-Z, shots every ≈ 0.6 s | the removed declaration leaves the outline at once (the scan is instant) | **`ƒ zzz_tmp` stays in the OUTLINE, highlighted as the current symbol, for ≈ 3 s** after the text is gone (5 frames), then disappears; after the first multi-step undo, `quick_one`/`NewNs`/`inner_new` stayed ≥ 0.5 s and were gone at 5.5 s | fail (QA8-101) | `o1_undo`, `o1_u0..6` (strip `/tmp/qa/ustrip.png`) |
| 1.8 | GUI `/tmp/qa-rok/QaOutline.lean` (Mathlib, supervised), at once and after the engine | `lemma`s, `mutual` defs, nesting, `where` helper excluded | at once (engine `◦ L1`) and after `✓`: `{} QaOuter` › `Point`, `instance : Add Poin…`, `{} Inner` › `lemA`, `lemB`, `{} Sec` › `thmC`, `even`, `odd`, `helper`; `Shape`, `Color`, `MyNat`, `example`; top-level `top_level`; no `aux`, no `notADecl` (comment). O1b merge holds after the answer | pass | `o1_math_t0`, `o1_math_t15` |
| 1.9 | 20 003-line file (external engine: `20003 lines > IDEIL_EMBEDDED_MAX_LINES=10000`) | outline at once, Ctrl-T usable | window 0.9 s after `open`, OUTLINE complete in the first frame while the engine was at `L1497`; Ctrl-T `@t9979` → Enter jumps to line 20001; typing `x` there renames the row to `xt9979` in the next frame (621 ms incl. the capture) | pass | `big_t1`, `big_t11`, `big_ct`, `big_end` |
| 1.10 | `IDEIL_ENGINE=off` | the scan only | `engine: off`, OUTLINE complete | pass | `o1_engine_off` |
| 1.11 | OUTLINE on a web tab | empty / `(no symbols)` (O1 retired `(symbols unavailable)`) | `(symbols unavailable)` under OUTLINE whenever a web tab is active | fail (QA8-102) | `f_rok_open1` |
| 1.12 | read-only tab | scan | n.t. (time; covered by `F2Fixes` stub) | n.t. | — |

## 2. Infoview (PLAN-3 checklist, the items reachable in this pass)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 2.1 | click `[ Restart File ]` (external engine) | restart, outline kept | `Restarting engine`, `external ⟳ L14`, then `✓`; outline stays; the message `Restarting engine` stays on the message line after the engine is back (cosmetic) | pass | `o1_restart_file`, `o1_restart_file2` |
| 2.2 | right press on the infoview title | menu | `Pin / Unpin  Cmd-K Cmd-P`, `Toggle Infoview  Cmd-Shift-Enter` (the menu touches the window's right edge) | pass | `o1_info_rmenu` |
| 2.3 | `Pin / Unpin` from that menu, then click line 22 | goal stays at 14:13 | title keeps `Outline.lean:14:13`, pin glyph lit, message `Infoview pinned at Ln 14, Col 13 (Cmd-K Cmd-P unpins)` | pass | `o1_pin`, `o1_pin2` |
| 2.4 | `Goals accomplished ✓`, `No goals at cursor`, `Expected type` | shown | all three seen (PartialSums.lean, Outline.lean) | pass | `w_split_clickg1`, `o1_gui_click_helper` |
| 2.5 | infoview beside a web tab | hidden (B7) | hidden on the web tab; but see QA8-103 (it takes the other group's place) | partial | `w_split_clickg1` |

## 3. Web viewer (B8, B7 fixes) on the Rokicki site (`/tmp/qa-rok`, fork `sbs` `bd847a90`)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 3.1 | Blueprint menu rows | no reader / work-queue rows | `Build, Rebuild (force), Build and Serve, Stop Server, —, Open, Open in Web View, Open in Browser, Reveal in Blueprint, —, Ready to Prove, Sorry Tracker`; `Open` and `Open in Web View` do the same thing (two rows) | pass | AX menu dump |
| 3.2 | Blueprint ▸ Open (site built on the command line before) | page at once, no `vbp` | `check fresh (adopted) in 8 ms: 19 files, 64 stat, 19 read`; `show` +16 ms, `done` +228 ms; no `lake`/`vbp` child in 75 samples (15 s) | pass | `f_rok_open1`, `/tmp/qa/sample_rok_open1.txt` (empty) |
| 3.3 | real click on a sidebar chapter, then on a section link in the page | navigates, tab title follows | `nav`/`done` 38 ms; tab and window titled `Partial sums and summation by parts`, then `Summation by parts` | pass | `f_rok_ch4`, `f_rok_42` |
| 3.4 | node `open in editor` (`lean:decl/sum_range_succ_mul_eq_sum_mul_sub`) | the file at the declaration | `PartialSums.lean` Ln 98 Col 1, breadcrumbs to the theorem; the message `Looking for sum_range_… in the project…` stays after the file opened | pass | `f_rok_jump` |
| 3.5 | Reveal in Blueprint from `abs_sum_range_mul_le_of_abs_sum_le` (inside `section SummationByParts`) | the node, highlighted | `…/Summation-by-parts/#--informal-preview-by_parts_bound--statement`, Theorem 4.2.2 framed | pass | `f_rok_reveal1` |
| 3.6 | hover a constant in the Lean column | type + doc tooltip | `Antitone.{u, v} …: Prop` + docstring; the tooltip widens the page (a horizontal scrollbar appears while it is up; fork, see FINDINGS "Fork defects") | pass | `f_rok_hover` |
| 3.7 | click in the page, Cmd-F `partial`, Enter ×2, Shift-Enter, Esc | n of m, next/prev, Esc clears, no leak into the editor | `1 of 6` → `3 of 6` → `2 of 6`, current match yellow, others orange; folded proofs not counted; Esc closes and clears; the editor tab stays clean | pass | `f_find1..3`, `f_find_esc` |
| 3.8 | page focused: Cmd-P, Cmd-Shift-P, Cmd-B, F7 | IDEIL commands; page hidden under overlays | Quick Open / palette open (page hidden, its URL drawn as a placeholder), Cmd-B toggles the sidebar (page re-laid out), F7 runs `lake build --no-ansi` (Build panel, page shrinks above it) | pass | `k_cmdp`, `k_cmdsp`, `k_cmdb`, `k_f7` |
| 3.9 | View: Move Tab to Other Group | page in G2, editor in G1 | as expected; page collapses to one column with the hamburger sidebar | pass | `w_split` |
| 3.10 | in that split, the page's `open in editor` link, or any click into the G1 editor | the file opens/gets focus in G1 **and the page stays visible in G2** | **the whole G2 group (the page) disappears**: G1 takes the full width with the infoview on the right; `hide 1` in the trace. Focusing G2 again (palette) brings it back; clicking into G1 hides it again | fail (QA8-103) | `w_split_jump`, `w_split_g2`, `w_split_clickg1` |
| 3.11 | `⧉ Detach` (real click) | own window, same page | window `Summation by parts` (`◀ ▶ ⟳ Lean Dock`), same scroll; message `Summation by parts moved to its own window (Dock brings it back)` | pass | `w_detach`, `w_detach_win` |
| 3.12 | Dock / Move Web Page to New Window ×3 | each time the same page | `dock`/`detach` pairs in the trace, page and history kept | pass | trace |
| 3.13 | `open in editor` inside the detached window | file opens and the main window comes forward | file opens in the main window (`PartialSums.lean:98:1`) but **the main window stays behind the detached page** (nothing visible happens for the user) | fail (QA8-104) | `full_detjump` |
| 3.14 | Cmd-W in the detached window | page closed | `closed 1` / `close 1`, window gone | pass | trace |
| 3.15 | Blueprint ▸ Open again, Blueprint ▸ Ready to Prove | reuses the blueprint tab | new tab id 2, then the same tab loads `/Ready-to-Prove/` (`Nothing is ready to formalize.`: Rokicki is complete); `check fresh in 0–1 ms, 0 read` each time | pass | `w_ready` |
| 3.16 | toolbar ◀ ▶ ⟳ | history | `go back/forward/reload` with `nav`/`done` | pass | trace |
| 3.17 | Dependency Graph page, wheel, click | zoom/select | renders (dark), wheel zooms a little, nodes are ≈ 6 px tall at this width (unreadable without zooming); click on a node not hit | partial | `s_rok_graph*` |

## 4. Removal leftovers (B7) and the sorry tracker

| # | step | expected | actual | verdict |
|---|---|---|---|---|
| 4.1 | macOS Blueprint menu (AX dump), terminal palette `blueprint` | no reader / work queue | GUI as in 3.1; TUI palette: Open, Build, Stop Server, Ready to Prove, Build and Serve, Open in Browser, Rebuild (force), Reveal in Blueprint, Toggle Rebuild on Save | pass |
| 4.2 | `grep -i 'reader\|work.queue'` over `Ideil IdeilGui c` | only comments / internal names | only doc comments (round history) and the command id `.blueprintWorkQueue` behind the `Ready to Prove` title; no user-visible string | pass |
| 4.3 | Lean: Sorry Tracker (TUI, engine off) on the Rokicki copy with an added `sorry` and a comment mentioning sorry | the two real ones | `Sorries (2)`: `Comparator/Challenge.lean:26:3 rho_irrational`, `QaOutline.lean:57:3 qa_sorry_one`; the comment not counted; status `? 2 sorries` | pass |
| 3.18 | Cmd-A, Cmd-C in the page | page text on the clipboard | `pbpaste`: `Rokicki's constant is irrational / Blueprint Home / 1. / Introduction …` | pass | — |
| 3.19 | View: Open URL in Web View… `127.0.0.1:9/nothing` (refused port) | an error the user can see | prompt prefills `https://`; result: a white page, URL bar `about:blank`, title `Web View`, message still `Opening https://127.0.0.1:9/nothing`; no error, the URL typed is lost (⟳ reloads `about:blank`) | fail (QA8-107) | `u_prompt`, `u_bad1` |
| 3.20 | middle click on a web tab (Quartz button 2) | closes | `close 3` | pass | trace |
| 3.21 | Go ▸ Open Documentation on `smul_eq_mul` | doc tab | `mathlib4_docs/…/Defs.html#smul_eq_mul` in a web tab, `done` 0.9 s, message `Documentation: smul_eq_mul` | pass | `d_doc` |
| 3.22 | 5 more web tabs | strip overflow | `‹` overflow marker, tabs titled from the pages | pass | `m_many` |
| 3.23 | tab right press on a web tab | web-relevant rows | `Close, Close Others, Open to the Side, Move to Other Group, **Diff with HEAD, Compare With…**`; Diff with HEAD on a page says `No HEAD version of this file` | fail (QA8-108) | `m_ctx`, `m_ctx2`, `m_diffweb` |
| 3.24 | Close Others from that menu | the others close | 6 web tabs (`close 2,4..8`) and the text tab closed at once | pass | `m_closeothers` |
| 3.25 | tab `×` on a web tab | closes | `close 9` | pass | trace |
| 3.26 | page theme switch (sidebar foot ☀/☾) → light; Cmd-Q; relaunch; Blueprint ▸ Open | light kept (B7 fixed port) | light again, same port 41657 | pass | `t_sidebarfoot`, `t_light`, `t_light_restart` |
| 3.27 | where that choice lives | under the run's isolated dirs | WebKit's persistent store `~/Library/WebKit/io.github.eric-vergo.ideil/WebsiteData` (and `~/Library/Caches/io.github.eric-vergo.ideil`), shared with every other IDEIL instance incl. the user's own app; untouched by `IDEIL_CONFIG` and not covered by `home-leak-check.sh` | fail (QA8-109) | `find ~/Library/WebKit/io.github.eric-vergo.ideil -newer …` |
| 3.28 | quit with web tabs open → relaunch (`IDEIL_SESSION=off` here; web tabs are not saved by design) | no web tab, no error | relaunch shows the folder only; Blueprint ▸ Open brings the site back | pass | `t_light_restart` |

## 5. Terminal `ideil` viewer (pty harness)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 5.1 | `IDEIL_VIEWER=on`, `/tmp/qa-rok/…/PartialSums.lean`, Blueprint: Open | standalone viewer window | `Blueprint viewer open: http://127.0.0.1:41657/`; `ideil-gui --viewer http://127.0.0.1:41657/` (beside `ideil`) window `Blueprint` with `◀ ▶ ⟳ Lean`, dark page | pass | `v_viewer` |
| 5.2 | real clicks in the viewer: Contents ▸ 4, then 4.2 | navigates | chapter 4, then 4.2 Summation by parts | pass | `v_viewer2`, `v_viewer3` |
| 5.3 | `open in editor` on Lemma 4.2.1 in the viewer | the terminal jumps | terminal: `PartialSums.lean Ln 98, Col 1`, breadcrumbs to the theorem (message `Looking for … in the project…` stays) | pass | TUI dump |
| 5.4 | Ctrl-Q in the terminal | viewer closes too | app exit 0, viewer process gone | pass | `ps` |
| 5.5 | `IDEIL_VIEWER=off` | browser fallback | opener got the URL; message wording QA8-105 | pass | PASS-2 §2.1 |
| 5.6 | no window server (ssh) | browser | not simulated beyond `IDEIL_VIEWER=off` (the documented simulation) | n.t. | — |

## 6. Reveal in Blueprint on Noperthedron (anchors from the fork)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 6.1 | `Noperthedron/Cayley/Checker/KGap.lean` line 20 (`structure KBox`, inside `namespace Cayley.K`), Reveal in Blueprint | Definition 6.1.1 | `Boxes-and-leaf-certificates/#--informal-preview-_FLQQ_def___box_FLQQ_--statement`, the node framed, `structure KBox` in the Lean column | pass | `r_kbox` |
| 6.2 | cursor on the Welcome tab (line 3) → Reveal | a clear refusal | `New is not in the blueprint (no node names it)`: the word under the cursor of a non-Lean tab (`New File`) is taken as a declaration name | fail (QA8-111) | `r_kbox` (first capture, overwritten; message quoted) |
| 6.3 | side effect of 6.1: opening a file inside the `Noperthedron/` submodule | the root workspace's engine | the file's nearest `lakefile` (`Noperthedron/`) became the engine's project: `lake --no-build setup-file` started cloning Mathlib into `/tmp/qa-noper/Noperthedron/.lake/packages` (178 MB in a few seconds, `git fetch` from GitHub) while the root workspace already has every package built. Known since B7 ("Opening the root folder avoids it" — it does not: the root folder *was* open) | fail (QA8-112) | `ps` tree |

## 7. Window, zoom, session

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 7.1 | Cmd-= with a web tab | chrome zooms, page follows the pane | the cell grid and chrome zoom, the page is re-laid out in the new pane rect (the page's own text size is not zoomed: WebKit zoom is separate; acceptable) | pass | `z_zoom` |
| 7.2 | View ▸ Enter Full Screen with the page | page fills the pane | `show 1 … 196 72 2359 1314`; page laid out at full width | pass | `z_full` |
| 7.3 | Cmd-W in full screen with the page focused | the web tab closes | `close 1` | pass | trace |
| 7.4 | window resize by AX (1900 × 1089) | page follows | wide side-by-side layout | pass | `n_wide` |
| 7.5 | `IDEIL_SESSION=/tmp/qa/sessions`: Chi4 + blueprint tab, Cmd-Q, relaunch | text tabs back, no web tab (by design) | session file has only `tab = …/Chi4.lean`; relaunch shows Chi4; Blueprint ▸ Open restores the site | pass | `z_full`, session file |
| 7.6 | home: `~/.config/ideil/*`, `~/Library/Caches/ideil`, `~/.cache/ideil` after the pass | untouched / absent | mtimes from Nov 9, cache dirs absent; WebKit's store is the exception (QA8-109) | pass | `ls -la` |

## 8. Not tested in this pass (and why)

- Read-only tab outline (time; stub-covered), embedded engine outline (`IDEIL_ENGINE=embedded`) — only external, supervised and off were run.
- Infoview checklist items beyond 2.1–2.5 (F6 navigation, wheel in a 10-row pane, width drag, 40x12 / 300x80, `IDEIL_INFOVIEW_AUTO=off`, goal hover): not re-run this round (unchanged code since round 4's full pass).
- Search panel single press, the in-page find bar on a *folded* proof's hidden text beyond the "6 matches" count, dependency-graph node selection (clicks did not hit a node at default zoom).
- A real ssh session (no window server) for the terminal viewer: only `IDEIL_VIEWER=off`.
- Light mode in a narrow split on every page type; checked: home, Ready to Prove, chapter pages and the graph in dark at 980 pt, home in light, Cayley in dark at 1900 pt.
