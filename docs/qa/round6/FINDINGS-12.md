# QA-1 + QA-2 findings (round 5, QA8-1xx / QA8-2xx)

Build `716f7d7` (`wt-qa1` = main), bundle `/tmp/qa/dist/IDEIL.app` (built with `bundle-app.sh --out`, not installed).
Real mouse/keyboard through `scripts/mac-drive.sh` behind a guard that refuses input unless the pinned IDEIL instance is
frontmost (`/tmp/qa/bin/q.sh`); terminal `ideil` through the pty harness. Wall clock 04:40–05:40 plus write-up; GUI input
only under `/tmp/ideil-gui.lock` (≈ 25 min of the hour went to waiting for V3's suites). Details, steps and captures:
`PASS-1.md`, `PASS-2.md`; bug rows: `docs/qa/BUGS.md` "Round 5: QA-1 + QA-2"; committed captures `qa12/`.

## Counts

| | run | pass | fail | partial | not tested |
|---|---|---|---|---|---|
| PASS-1 (outline, infoview, viewer, removal, terminal viewer, Reveal, window/session) | 66 | 54 | 10 | 2 | 3 |
| PASS-2 (fingerprint, TUI freshness, theme, GUI freshness) | 37 | 34 | 2 | 0 | 3 (+ 1 note) |
| **total** | **103** | **88** | **12** | **2** | **6** |

13 findings: 0 × P1, 2 × P2, 6 × P3, 5 × P4. No crash, no data loss, no orphan process, nothing written under
`~/.config/ideil` or `~/Library/Caches/ideil`.

## Findings, by priority

| ID | P | one line | fix hint |
|---|---|---|---|
| QA8-103 | P2 | In a split with the page in G2, any focus on the Lean file in G1 (incl. the page's own `open in editor`) auto-shows the infoview, the split no longer fits `splitMinCols`, and the page's group vanishes | don't auto-show the infoview when it would drop the split (or let the infoview yield first) |
| QA8-112 | P2 | Opening a file of a path package (Noperthedron's `Noperthedron/`) from the root workspace makes the engine run `lake setup-file` there: Mathlib starts cloning into `Noperthedron/.lake/packages` | choose the engine project from the open workspace root when the file is inside one of its path packages |
| QA8-101 | P3 | An undone/deleted declaration stays in the OUTLINE (highlighted current) for ≈ 3 s | in the O1b merge, drop engine rows from an older `editGen` that the current scan no longer has |
| QA8-104 | P3 | `open in editor` in a detached page window opens the file but leaves the main window behind | raise the main window on a jump from a detached view |
| QA8-106 | P3 | `IDEIL_ENGINE=off`: `No Verso blueprint in this workspace`; the blueprint is never detected | detect the blueprint from the workspace, independent of the engine |
| QA8-107 | P3 | Open URL in Web View with an unreachable URL: white page, `about:blank`, no error, URL lost | handle the failed provisional navigation: message + keep the URL |
| QA8-109 | P3 | Web views use WebKit's default persistent store for the bundle id: isolated runs (QA, tests) write `~/Library/WebKit/io.github.eric-vergo.ideil` and share localStorage with the user's app | non-persistent / per-config `WKWebsiteDataStore` when `IDEIL_CONFIG` is set; add to `home-leak-check.sh` |
| QA8-110 | P3 | View ▸ Custom Theme (theme.conf) does not re-read the file after an outside edit (restart needed) | re-read the file on that command |
| QA8-102 | P4 | OUTLINE shows `(symbols unavailable)` on web/Welcome/theme tabs (O1 retired that wording) | `(no symbols)` or hide the body |
| QA8-105 | P4 | `IDEIL_VIEWER=off` → message claims "No window server" | name the real reason |
| QA8-108 | P4 | A web tab's right-press menu offers Diff with HEAD / Compare With… | filter file-only rows for `DocKind.web`; add Detach / Open in Browser |
| QA8-111 | P4 | Reveal in Blueprint on a non-Lean tab looks up the word under the cursor (`New is not in the blueprint`) | refuse with "needs a Lean file" |
| QA8-206 | P4 | (note) same-size edit + restored mtime (`cp -p`, `touch -r`) is not seen by the fingerprint prefilter | document it next to the adoption caveat |

Rough edges without a row (wording/polish, not chrome): the message line keeps stale text after the action is done
(`Restarting engine` after the engine is back; `Looking for <decl> in the project…` after the file opened; `Opening
http://…` for the life of a web tab); `Blueprint ▸ Open` and `Open in Web View` are two rows doing the same thing; after
Build: Cancel the status says `stale: all` instead of the chapters it knew; Ctrl-Q during a background blueprint build
quits without saying the build is stopped (nothing is lost); Lean's server reports `section` as a namespace, so Ctrl-T
labels `Lemmas` as `namespace` once the engine answers.

## Fork defects (verso-blueprint `sbs` `bd847a90`, not IDEIL)

| page | element | defect |
|---|---|---|
| Rokicki `Partial-sums-and-summation-by-parts/Summation-by-parts/` (Lean column of any `bp_sbs` node) | hover tooltip (tippy box) on a constant, e.g. `Antitone` in Theorem 4.2.2 | at a 784 pt pane the tooltip extends past the card and widens the page (horizontal scrollbar while shown) — `f_rok_hover` |
| same page, Lemma 4.2.1 / Theorem 4.2.2 in the one-column (narrow) layout | folded informal proof (`Proof [show]`) above the Lean declaration | ≈ 60 px of empty space below `Proof [show]` before the declaration's rule (the folded body keeps its margin) — `w_detach_win`, `v_viewer3` |
| `Dependency-Graph/` (both sites) | graph SVG under `Legend` / `Graph options` | at a 784 pt pane the whole graph is fitted into ≈ 660 × 170 px: nodes ≈ 6 px tall, labels unreadable, a click hit no node; wheel zoom moves little — `s_rok_graph*` |
| `find/` (Verso's cross-reference page) | page title | without a query it is titled "No name provided" (the tab title) — `m_many` |

Checked and fine: the full-width card for nodes without Lean declarations (`bp_sbs_single` on Noperthedron's home,
Boxes and Introduction pages, and on Rokicki's), `data-lean-decls` on 8 / 13 pages, sidebar foot contrast in light,
style selector and light/dark switch (persists across restarts), Ready to Prove (Rokicki: "Nothing is ready to formalize.").

## Timings

| measurement | Rokicki | Noperthedron |
|---|---|---|
| fingerprint, unchanged | 0–1 ms, 0 read | 1–2 ms, 0–1 read |
| fingerprint, first adoption of a site built outside IDEIL | 8 ms (19 files read) | 38 ms (66 read) |
| up-to-date Open → page `done` | 228 ms | 185 ms |
| `lake`/`vbp` descendants during an up-to-date Open | 0 in 75 samples | 0 in 60 samples |
| save → freshness check | 2.0 s | ≈ 2 s |
| background rebuild after a chapter-prose edit | 60.5 s (first record, apostrophe path) | 21.5 s (2 pages reloaded, scroll kept) |
| failing rebuild | 13.6–13.8 s | — |
| 20 003-line file: window / outline | 0.9 s / first frame | — |

## Readiness

The round-5 features hold up under real input: the outline is right on every engine tried (external 4.34.1, supervised
Mathlib with `lemma`/`mutual`, engine off, a 20k-line file, an apostrophe path); the in-app viewer navigates, finds,
copies, detaches/docks, jumps and reveals correctly on both real sites; the terminal viewer jumps back; the reader/work
queue left no user-visible traces; freshness does what B9 promises (no `vbp` when fresh, per-chapter staleness,
background rebuild with in-place reload, debounce, queue, failure banner over the last good site, cancel and quit with no
orphans). Two P2s should be fixed before the viewer is called done: the split losing the page as soon as the code side is
used (QA8-103, it defeats "blueprint beside the code") and the second Lake workspace for files in Noperthedron's
submodule (QA8-112). Verdict: **ready after QA8-103 and QA8-112 are fixed**; the P3s can ride along.
