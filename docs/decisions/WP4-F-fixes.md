# WP4-F: final fix round of round 4 (QA7-401..407)

Fix agent F, solo in the main checkout, on `c72c158` (fixes + tests `b30ded6`, docs in the following commit; Q's `docs/qa/round5/FINDINGS.md`,
`docs/qa/BUGS.md` section "Round 4: final QA round (Q)"). Rule: no behaviour change beyond the
filed rows; every fix has a regression check (`LeanTests/PaletteEngineRegressions.lean`, lib `FR4Tests`, run by
`ideil-gui-test`; `tests/pty/test_fr4.py`; `tests/gui/qa7_403_modifiers.txt` run by
`gui-regress`; `tests/gui/input_picks_mouse.txt` run by `gui-smoke`).

## QA7-401 (P3): `≡` menu picks count as menu commands

`RunMenu.runMenuAction`'s `.command c => run c s` bypassed W3's `recordThen`. Fix:
`State.runMenuItem run s m a` (used by `menuKey`'s Enter and `menuMouse`'s left press) records a
`.command` row when the open menu has a parent level (`m.parent?.isSome`: only `MenuTree` menus
have one, i.e. the `≡` tree, also when opened from F-3's status-bar `Menu ▸`). Context-menu rows
stay unrecorded (W3: mouse shortcuts for keys); `recordCommand` itself skips `noMru` (palette,
quit, Clear Recently Used) and `hidden` commands.

## QA7-402 (P3): the Blueprint Summary card

The blueprint stylesheet lays `.bp_summary_card` out as `display: flex; flex-direction: column`,
so its three spans are separate boxes in a browser, though the HTML has no whitespace between
them. **Decision:** a class rule (`Html.atomClasses`: `bp_summary_label`, `bp_summary_value`,
`bp_summary_status`; `Node.isAtom` = F-2's `isAtomTag` or one of those classes), giving
`Total entries 58 completed: 58; …`. Not taken: a space between every pair of adjacent
elements (Verso splits code into glued `<span>` tokens: `Nat.succ` would become `Nat . succ`), or
reading the page's CSS. `dt`/`dd`/`li`/`td` were already block-level (their own paragraphs or
cells).

## QA7-403 (P2): modifier letters in the GUI

Measured (fontTools, this Mac): U+1D00–1DBF is in none of the fixed fonts (SF Mono, Apple
Symbols, Arial Unicode) nor the on-demand ones (SFNS has 27 of 192 but none of `ᵏ ᵢ ᵀ ᵒ ᵈ ᵐ ᵖ`;
STIX Two Math 12). Courier New (`/System/Library/Fonts/Supplemental/Courier New.ttf`, stock
macOS, monospace) has all 192. U+2070–209F: SF Mono 14, Apple Symbols 29, SFNS 41 (every
assigned one between them, `ₐ ₑ ₒ ₓ ₕ ₖ ₗ ₘ ₙ ₚ ₛ ₜ` from SFNS on demand; `ₔ` from Courier New);
U+1D400–1D7FF: STIX Two Math 996 (all assigned), F-3's math loader. Fix: Courier New is the last
on-demand file (`c/ideil_gui_glyphs.c` `FILES`, `g_dyn[5]`), so code points another font already
supplied keep their source; the editor and the reader draw through the same lookup. The fixed
range table (`c/ideil_gui_font.c`) is unchanged. `docs/PURITY.md` row: 79 lines (63 code), under
100.

## QA7-404 (P3): relative paths in the path prompt

`pathKick` only listed a typed directory part starting with `/`. Fix: `State.resolveTypedDir d
home dp` (absolute kept, `~/…` under `$HOME` — `State.homeDir`, set by `initialState` for both
shells — anything else under the listed folder `d`), and the query is rewritten to the
resolved absolute directory plus the typed name, so the rows, Tab and Enter follow it and the
next key does not resolve again against the new folder (`../` typed twice would otherwise climb
twice). A missing folder goes through QA7-103's `No such folder` as for an absolute path.

## QA7-405 (P3): Lean → Markdown → Lean keeps the worker

Cause (not F-1's shutdown: `anyEngineTab` is true while the Lean tab is open, and the pid was
kept on the `.md` tab): on the way back, `switchOp` re-pointed the engine with `openDoc`, and
`Supervised.openDoc` starts a new worker for every `openDoc` after the first (imports are never
freed in a process). Fix: `Shared.engineDoc` (the absolute path of the engine's last `openDoc`)
and `switchKeepsDoc`: back to the document the same-kind, same-workspace engine already has, the
switch sends `update 0 text` (incremental, no re-import) instead. **Decision:** no grace delay and
no change to the shutdown predicate: the open-tab rule was already in place and the extra
`openDoc` was the whole cause. A switch to *another* Lean document still starts a new worker
(QA6-514, deferred by design).

## QA7-406 (P2): untitled tabs get no engine until saved

The split placeholder was already `untitled := true`, but every untitled tab (File > New File too)
went to the engine as `untitled-N.lean` relative to the cwd, so `Project.find?` found the cwd's
Lake project and ran `lake setup-file` there. **Decision** (the orchestrator's brief): an untitled
tab (`EditorDoc.isUntitled`: New File's, the split's placeholder, the Close Tab placeholder) has
no engine until Save As names it (`noEngineFor`; status `engine: - (untitled)`, navigation
answers `No engine for this file (untitled: save it first)`); Save As's `.docSwitched` attaches
it. `anyEngineTab` ignores untitled tabs (only untitled tabs open: the engine is shut down as for
QA7-116). Behaviour change accepted: a New File buffer is no longer elaborated before its first
save (before, it was elaborated against whatever project the cwd happened to be in). With the
split, focusing the placeholder no longer re-points the shared engine, and focusing back reuses
the document (QA7-405).

## QA7-407 (P3): Rename Symbol on a keyword

`renameCmd` only checked that the word was made of identifier characters. Fix: it also requires
U2/F-1's `identAt` (no keyword or `sorry` from the lexer, no tactic with semantic tokens, no
leading digit, not in a comment or string), moved from `RunMenu.lean` to `RunNav.lean` (RunMenu
imports RunNav); otherwise `Nothing to rename here`. `tests/gui/input_picks_mouse.txt` itself was
wrong (its picture was a keyword rename): it now presses `t` (cell 42 2) first; F-3's part 7 pin
follows (query `t`).
