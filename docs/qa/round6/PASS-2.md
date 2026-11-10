# QA pass QA-2 of round 5 (QA8-2): blueprint freshness, sites in the viewer, theme

Build, method, isolation and projects: as in `PASS-1.md` (same build `716f7d7`, same `/tmp/qa/bin/q.sh` guard, same
`--env` list with `IDEIL_BLUEPRINT_CACHE=/tmp/qa/bpcache` and `IDEIL_BLUEPRINT_TRACE=/tmp/qa/bptrace.txt`). Process checks:
`/tmp/qa/bin/sample.sh` lists every `lake`/`vbp`/`lean --run` descendant of the instance every 0.2 s. CLI verdicts:
`ideil --blueprint-status <dir>` with `IDEIL_BLUEPRINT_CACHE=/tmp/qa/bpcache-cli` on a third clone, `/tmp/qa/Rokicki's
Constant` (`cp -c -Rp` of `/tmp/qa-rok`: mtimes kept, i.e. a *moved* project; its path also has the apostrophe + space).

## 1. Fingerprint verdicts (CLI, `/tmp/qa/Rokicki's Constant`; each edit undone with the original mtime restored)

| case | expected | verdict, cost | result |
|---|---|---|---|
| first status on the moved copy (no record for its path) | adopted, no rebuild | `fresh (adopted)`, 19 files, 64 stat, 19 read, 8 ms | pass |
| unchanged, second call | fresh, nothing read | `fresh`, 0 read, 0 ms | pass |
| chapter text (`blueprint/RokickiBlueprint/PartialSums.lean` prose) | that chapter | `stale [RokickiBlueprint.PartialSums] (1 chapter changed)`, 1 read, 1 ms | pass |
| proof body (`RokickiConstant/PartialSums.lean`, comment line inside `by`) | chapters importing it | `stale [PartialSums, EulerProduct, CharacterSums, MainTheorem] (4 chapters changed)` | pass |
| statement (`(n : ℕ)` → `(n : (ℕ))`) | same | same 4 chapters | pass |
| `lake-manifest.json` (whitespace) | all | `stale [all] (toolchain, packages, lakefile or flags changed)` | pass |
| `lean-toolchain` (trailing space) | all | same | pass |
| touch only | fresh | `fresh` (1 read) | pass |
| unrelated file (README, an unimported `QaOutline.lean`) | fresh | `fresh`, 0 read | pass |
| same-size edit with the old mtime restored (`touch -r`) | — (documented prefilter limit) | `fresh`: not detected | note (QA8-206) |
| corrupted record: truncated JSON / binary bytes / other format tag / mode 000 | ignored, rebuilt | `record none` → `fresh (adopted)`, record rewritten (mode 000: still `none`, no crash) | pass |
| moved project (`cp -c -Rp`) | no rebuild | `fresh (adopted)` | pass |

## 2. Freshness in the terminal `ideil` (pty harness, `IDEIL_VIEWER=off`, `IDEIL_OPEN_URL` logging to a file)

Project `/tmp/qa/Rokicki's Constant` (apostrophe + space), chapter `PartialSums` prose edited before the first open, so no
record and an input newer than the site.

| # | step | expected | actual | verdict |
|---|---|---|---|---|
| 2.1 | Blueprint: Open | site shown at once, stale, background rebuild | message `No window server for the viewer; opening in the browser` (wrong reason, QA8-105), browser opener got `http://127.0.0.1:43851/` at once; status `▤ blueprint :43851 · rebuilding: all`; trace `check stale [all] (no record of the last build) in 6 ms`, `build 1 start … --reproducible` | pass |
| 2.2 | background rebuild, apostrophe path | exit 0, record saved | `build 1 ended: exit 0, 3 pages changed, recorded` after **60.5 s**; message `Blueprint rebuilt: 3 pages changed`; status back to `▤ blueprint :43851` | pass |
| 2.3 | open the chapter, add `theorem qa_broken ( : := by` (syntax error), Ctrl-S | rebuild 2 s after the save | `check stale [RokickiBlueprint.PartialSums]` 2.0 s after `Saved`; `Rebuilding the blueprint (PartialSums) in the background`, status `· rebuilding: PartialSums` | pass |
| 2.4 | save again while that build runs | queued, one more build after | `build 2 ended: exit 1` (13.8 s) → the queued check → `build 3 start` 0.2 s later; never two builds at once | pass |
| 2.5 | build failure | last good site, failure shown | `Blueprint rebuild failed (exit 1): showing the last good build; see the Build panel`, status `rebuild failed: stale PartialSums`; the served chapter page still has the last good text (`curl`: `QA8 edit`) | pass |
| 2.6 | fix (undo), Ctrl-S | recovery | `check fresh in 1 ms` (back to the recorded inputs: no build), status clean | pass |
| 2.7 | Rebuild (force), Build: Cancel after 6 s | build and its children end | `build 4 ended: exit 130` 16.4 s, no `lake`/`vbp` left (`ps`); status `· stale: all` (pessimistic but safe) | pass |
| 2.8 | Rebuild (force), Ctrl-Q mid-build | no orphans | app exited at the first Ctrl-Q (no prompt about the running build); no `lake exe vbp` / `vbp build` process left | pass |
| 2.9 | `IDEIL_ENGINE=off` (TUI, folder `/tmp/qa-rok` or a file in it) | Blueprint commands work (the blueprint is a workspace property) | **`No Verso blueprint in this workspace`** for Blueprint: Open, no `▤ blueprint` status item, after 8 s; the same folder with the engine on: `▤ blueprint` at once, Open works | fail (QA8-106) |

## 3. Theme (V2)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 3.1 | first run, `IDEIL_THEME=off` / no theme.conf | Dark 2026 | editor `#121314`-ish background, keywords `#FF7B72`, comments `#8B949E` (every GUI capture of this pass) | pass | `o1_gui_oldtc_open` |
| 3.2 | View ▸ Light 2026 / Dark Modern / Dark+ / Light+ / Dark 16 / Dark 2026 | each applies, message names it | all six apply in the next frame (`Color theme: …`) | pass | `th_*` (`/tmp/qa/th6.png`, `th6b.png`) |
| 3.3 | View ▸ Color Theme Editor, wheel to the end, `[Save]` | 188 slots, saved | sections Editor … Terminal, scrolls to `terminal.brightWhite`; Save writes `/tmp/qa/theme.conf`: `name`, `radius` + 188 slot lines | pass | `th_editor`, `th_scroll_end` |
| 3.4 | edit `theme.conf` outside (`token.keyword = #00FF00 bold`), View ▸ Custom Theme (theme.conf) | the file is read again | **no change** (keywords stay red, no message); after a restart the file applies (green keywords) | fail (QA8-110) | `th_custom`, `th_custom2`, `th_restart` |
| 3.5 | old 74-key `theme.conf` (the round-4 keys only, `editor.text = #DDDDDD bg:#202040`) | loads, missing slots from the default | loads silently, editor/gutter take the file's colours, the V2 slots Dark 2026's | pass | `th_old74` |
| 3.6 | TUI truecolor / 256 / 16 (`IDEIL_COLORS`) | each mode drawn | truecolor: Dark 2026 tokens (`#8b949e` comments) with the terminal bars of Dark+ (by design, `dark2026Term`); 256: indexed 65/74 (Dark+ hues); 16: 2/4 | pass | `attrs` dumps |

## 4. Freshness in the GUI (Rokicki `/tmp/qa-rok`, Noperthedron `/tmp/qa-noper`; both sites rebuilt on the command line before, so the first IDEIL open adopts them)

| # | step | expected | actual | verdict | capture |
|---|---|---|---|---|---|
| 4.1 | Rokicki, Blueprint ▸ Open (first, site built outside IDEIL) | no `vbp`/`lake`, page at once | `check fresh (adopted) in 8 ms, 19 read`; `show` +16 ms, `done` +228 ms; 0 matching processes in 75 samples | pass | `f_rok_open1`, `/tmp/qa/sample_rok_open1.txt` |
| 4.2 | Rokicki, later opens (Open, Ready to Prove, relaunch) | fresh, nothing read | `check fresh in 0–1 ms: 19 files, 64 stat, 0 read` ×4 | pass | `bptrace.txt` |
| 4.3 | Noperthedron, first open | same | `check fresh (adopted) in 38 ms, 66 read`; `show` −14 ms (the tab shows the old site before the verdict), `done` +185 ms; 0 matching processes in 60 samples | pass | `n_open1`, `/tmp/qa/sample_noper_open1.txt` |
| 4.4 | Noperthedron: Cayley chapter page open and scrolled; open `Chapters/Cayley.lean`, prefix line 24 with `QA-two `, Cmd-S, back to the page | banner, background rebuild, only changed pages reload at the same place | message `Rebuilding the blueprint (Cayley) in the background`, status `▤ blueprint :44474 · rebuilding: Cayley`, page banner `⟳ Rebuilding the blueprint (Cayley): changed pages reload when it is done` (bottom right); `check stale [Chapters.Cayley]` → `build 1` **21.5 s** → `2 pages changed`; both open tabs were among the changed pages (home + Cayley): `keep-reload`, `restore-scroll`; the Cayley page came back within ≈ 17 pt of its position; banner removed; the new text is on the page | pass | `n_cayley_before`, `n_saved`, `n_building`, `n_after`, `n_wide` |
| 4.5 | while that build ends: 4 saves 0.4 s apart (net change none) | one check, 2 s after the last save | one `check fresh in 2 ms` 5.3 s after the build ended (no second build) | pass | trace |
| 4.6 | Blueprint: Toggle Rebuild on Save → off; edit + save | no check | message `Blueprint: rebuild on save is off (Blueprint: Open still checks the fingerprint)`; no trace line after the save; config gets `blueprintAutoRebuild = off` (written on quit) | pass | `n_toggle` |
| 4.7 | relaunch, toggle again | it was off; now on | message `… is on (2 s after a save …)` | pass | `n_toggle2` |
| 4.8 | Rebuild (force), Cmd-Q 5 s later | no orphans | quit at once, no `lake exe vbp` / `vbp build` / `lean …/Chapters` process afterwards | pass | `ps` |
| 4.9 | wide window (1900 × 1089 pt) | side-by-side columns | statement left, Lean source right, `open in editor` links | pass | `n_wide` |

### Timings (this machine, another agent's GUI suites running in parallel)

| measurement | Rokicki | Noperthedron |
|---|---|---|
| fingerprint, unchanged (`check fresh`) | 0–1 ms, 0 files read | 1–2 ms, 0–1 read |
| fingerprint, first adoption | 8 ms (19 read) | 38 ms (66 read) |
| Open → first `done` (fresh) | 228 ms after the check (`show` +16 ms) | 185 ms after `show` |
| `lake`/`vbp` children during an up-to-date open | 0 (75 samples) | 0 (60 samples) |
| save → check (debounce) | 2.0 s (TUI) | ≈ 2 s |
| chapter prose rebuild (background) | 60.5 s (apostrophe copy, first record) | 21.5 s |
| failing rebuild (syntax error in a chapter) | 13.8 s, 13.6 s | — |
| cancel → processes gone | < 2 s | — |

## 5. Not tested (and why)

- Upstream verso-blueprint project (`/tmp/qa-rok-upstream`, Rokicki PR branch without the fork requires): skipped — it has no built site and the first build (Lake + VersoBlueprint from scratch on top of Mathlib) plus the GUI lock waits did not fit the 30-minute budget the brief set. The code path for upstream sites (no `--reproducible`, manifest-based Reveal) was not exercised this pass.
- Banner click-to-hide and the stale chapters' status-item menu (menu captured in B9's status; not clicked here).
- `IDEIL_BLUEPRINT_CACHE=off` (memory only) and `IDEIL_CONFIG=<file>` → `<dir>/blueprint-cache/` default: only the explicit cache dirs `/tmp/qa/bpcache` (GUI/TUI) and `/tmp/qa/bpcache-cli` were used; both received exactly one record file per project path, nothing appeared under `~/Library/Caches/ideil`.
