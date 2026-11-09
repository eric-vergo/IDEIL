# WP4-B4 status: Mathlib docs lookup

Done (worktree branch `wt-b4`, on `b7a844c` = `claude/ideil-research-scope-az6yia`; main did not move
during the package, `git merge` said "Already up to date"). Decision file:
`docs/decisions/WP4-B4-docs-lookup.md`. Entry points: Go ▸ Open Documentation, Cmd-Shift-D (GUI),
palette `Go: Open Documentation`, the text context menu's `Open Documentation` over an identifier;
GUI → B3's web window titled `Documentation`, terminal → the browser (`Cmd.openUrl`); a project-local
name → `No hosted docs for <name> (project-local)`.

## Acceptance (tails, on the merged tree = `7729bf5` + this file)

| Check | Result |
|---|---|
| `lake build --wfail` | Build completed successfully (332 jobs) |
| `lake exe ideil-test` | unit: 1071 passed, 0 failed (4 U2 text-menu lists updated for the new row) |
| `lake exe ideil-gui-test` | gui stub: 921 passed, 0 failed (B4Docs: 27 checks) |
| `lake exe ideil-engine-test` | engine-unit: 269 passed, 0 failed |
| `bash scripts/purity-check.sh` | purity-check: PASS (no C change) |
| `bash scripts/home-leak-check.sh` ×3 | nothing written under HOME ×3 (exit 0 ×3) |
| pty (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`) | Ran 185 tests in 369.6 s, OK (skipped=3: the mathlib tests skip because `/tmp/ideil-preflight-mathlib/Check/Basic.lean` does not exist; `scripts/mathlib-check.sh` creates it) |
| `bash scripts/gui-smoke.sh` | PASS; r12 `tests/gui/open_docs_mouse.txt`: shots `open_docs_{menu,open,closed}.png`; the trace showed `open`/`nav`/`done file://…/docs/Init/Prelude.html#Nat` (342 ms open → done) and `closed x y w h` (the engine resolved `Nat` to the toolchain's `Init/Prelude.lean`; the site replaced by `IDEIL_DOCS_BASE`) |
| `bash scripts/gui-regress.sh` | PASS; idle CPU 20 ms in 10 s (0 %) |
| `bash scripts/bundle-app.sh --test` | OK (document, argv, worker PASS) |
| `bash scripts/mac-menu-check.sh` | **blocked**: every System Events call hangs / times out (`AppleEvent timed out (-1712)`, `Connection is invalid (-609)`) in both runs; macOS Automation permission pending on the new machine (deferred to QA-2). `quit: PASS` in both runs; the menu bar itself is unchanged by B4 (only a Go item), U3Menus green |

Live-site verification (`curl`, 2026-11-08): module pages 200 for Mathlib, Init, Std, Lean, Lake,
Batteries, Aesop, Qq, ProofWidgets, Plausible, LeanSearchClient (ImportGraph 404, not listed);
anchors present: `Nat.add_comm` on `Init/Data/Nat/Basic.html`, `Nat` on `Init/Prelude.html`,
`Std.HashMap.insert` on `Std/Data/HashMap/Basic.html`, `Function.const_injective` on
`Mathlib/Logic/Function/Basic.html`. The table lives in `DocsUrl.hostedRoots` (with the note).

## Real input (dist/IDEIL.app)

**Blocked: macOS Automation permission pending on the new machine (deferred to QA-2).**
`mac-drive.sh activate/menu/key` go through System Events, which hangs for every caller. Prepared
and not run: `/tmp/ideil-preflight-mathlib/B4Docs.lean` (removed again) with `Function.Injective`
(Mathlib), `Nat.add_comm` (Init) and a local `b4_local`; expected: Cmd-Shift-D on
`Function.Injective` → web window at
`https://leanprover-community.github.io/mathlib4_docs/Mathlib/Logic/Function/Defs.html#Function.Injective`
(wherever the engine's definition location puts it), the context-menu path the same, `b4_local` →
`No hosted docs for b4_local (project-local)`. What stands in for it: the gui-smoke r12 run above is
the real GUI binary with the real embedded engine and the real WKWebView window driven by the
script (right press → `Open Documentation` → window at `…/Init/Prelude.html#Nat` → Close Web View).

Leftover: pid 36800 (`IDEIL-wt-b4/dist/IDEIL.app`, launched by my `bundle-app --test`, parent
launchd, idle) did not exit; my `kill` was refused by the permission classifier — left for the user.

## Notes

* Hot spots touched, one `-- B4` block each: `State.lean` (NavKind, NavAnswer, EngineUpdate,
  `queueNavAnswers` line, `docsBase` field), `CodeActions.lean` (`NavAnswer.id` arm),
  `EngineBridge.lean` (import, tag 9, two `startNav` arms), `RunNav.lean` (import, `handleAnswer`
  arm), `Run.lean`, `Commands.lean`, `KeyMap.lean`, `ContextMenu.lean`, `IdeilGui/Menu.lean` (Go,
  after Go to Definition), `IdeilGui/Loop.lean` (`IDEIL_DOCS_BASE`), `LeanTests/Gui.lean`,
  `lakefile.lean` (`B4Tests`), `scripts/gui-smoke.sh` (r12 block before the PASS line),
  `LeanTests/Unit.lean` (U2 expected lists).
* `U3Menus` pins no Go list, so it is unchanged; the Go entry is checked in `B4Docs`.
  `docs/PURITY.md` unchanged (no C).
* Open for QA-2: the real-input check above; the hover signature's first token on the real site
  for declarations whose hover starts with modifiers the parser does not know (it skips
  `protected/private/noncomputable/unsafe/partial/nonrec/scoped/local` and the declaration
  keywords; anything else would be taken as the name); a `Lean`/`Lake` anchor was not checked on
  the live site (module pages are 200).
