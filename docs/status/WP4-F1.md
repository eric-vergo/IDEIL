# WP4-F1 status: fix pass for QA-1 of round 4

Done (worktree branch `worktree-agent-ab9e276ec867b0dd9`, on `69c4596`). Decision file:
`docs/decisions/WP4-F1-fixes.md`. Rows: `docs/qa/BUGS.md` "Round 4: QA pass 1", all 16 updated.

## Rows

| Row | Result |
|---|---|
| QA7-101 (P1) | fixed: own `kAEOpenDocuments` handler (`c/ideil_gui_open.m`) → `Backend.pollOpen` → `AppMsg.openPaths`; freeze = AppKit's `NSDocumentController` error `NSAlert runModal` nested in the idle peek job |
| QA7-102 (P2) | fixed: the editor window made key + first responder after the panel |
| QA7-103 (P2) | fixed: `typedPath`, `AppJob.checkPath` / `AppMsg.pathMissing` |
| QA7-104 (P2) | not reproduced as an IDEIL bug: 1Password 7's global Cmd-\ hotkey takes the key and then the keyboard; Ctrl-\ splits |
| QA7-105 | fixed: `/` refused by `setWorkspace` |
| QA7-106 | fixed: `<file>.bad`, `session file ignored: <reason>` once |
| QA7-107 | fixed: no zero-size `ensureVisible` in `initialState` |
| QA7-108 | fixed: autolinks |
| QA7-109 | fixed: `specAtOpen?` |
| QA7-110 | fixed: wheel up raises values |
| QA7-111 | fixed: no text items on special tabs |
| QA7-112 | fixed: the tag kept (`recent` fallback) |
| QA7-113 | fixed: Open File with no folder roots at the file's project; temp dirs themselves |
| QA7-114 | fixed: `Layout.autoInfoWidth` |
| QA7-115 | not reproduced (stub replay passes) |
| QA7-116 | fixed: `pollNoEngine` shuts the engine when no tab needs it |
| W1 open issue | `[Open Folder…]` in the empty sidebar (press → folder dialog / prompt) |

Tests: `LeanTests/PathPromptRegressions.lean` (lib `F1R4Tests`, run by `ideil-gui-test`, 26 checks),
`tests/pty/test_f1r4.py` (2), W1 / W5 checks adjusted to the new behaviour. Shim ledger:
`docs/PURITY.md` rows for `c/ideil_gui_main.c` (73), `c/ideil_gui_idle.m` (35),
`c/ideil_gui_open.m` (82). `docs/MAC-APP.md`: the open-into-running flow.

## Acceptance

- `lake build --wfail`: Build completed successfully (326 jobs)
- `lake exe ideil-test`: unit: 1071 passed, 0 failed
- `lake exe ideil-gui-test`: gui stub: 869 passed, 0 failed
- `lake exe ideil-engine-test`: engine-unit: 269 passed, 0 failed
- `bash scripts/purity-check.sh`: PASS
- `home-leak-check.sh` ideil-test / ideil-gui-test / ideil-engine-test: nothing written under HOME (exit 0)
- pty suite (`IDEIL_MATHLIB_DIR=/tmp/ideil-preflight-mathlib`): Ran 183 tests, OK; new
  `tests/pty/test_f1r4.py`: Ran 2 tests, OK
- `bash scripts/gui-smoke.sh`: PASS (shots read: `tm_picker` status bar without text items)
- `bash scripts/gui-regress.sh`: PASS (idle CPU 0 % with the wake in place)
- `bash scripts/bundle-app.sh --test`: document PASS, argv PASS, worker PASS
- `bash scripts/mac-menu-check.sh`: PASS
- Final bundle: 20 more `open -a` into one instance, all opened, then Cmd-Q quit it at once.

## Real-input checks (dist/IDEIL.app, `open -n`, pid pinned, `IDEIL_CONFIG=/tmp/f1/config IDEIL_RECENT=/tmp/f1/recent IDEIL_THEME=off IDEIL_SESSION=/tmp/f1/sessions`, `/tmp/rok4` and `/tmp/f1/fx`)

- QA7-101: reproduced first (sample: `NSAlert runModal` under `__ideil_gui_idle_block_invoke`).
  After the fix: 20 `open -a` (files and folders) into one instance, each opened (window title
  after each), no `runModal` in a later `sample`; `docs/qa/round5/shots/f1_open_a_folder.png`.
- QA7-102: Welcome `Open Folder…` → panel (Cmd-Shift-G `/tmp/rok4`, Open) → two `Down` moved the
  cursor Ln 1 → 3 without a click; `docs/qa/round5/shots/f1_after_panel_keys.png`.
- QA7-104: Cmd-\ key-down never delivered (1Password); after a click Ctrl-\ split;
  `docs/qa/round5/shots/f1_cmdbs_1password.png` (no split), `f1_ctrlbs_split.png` (split).
- Every app instance F-1 started was killed; the frozen QA instance (pid 30568) and its engine
  child were left alone; nothing under `~/Documents` was opened, `~/.config/ideil/` untouched.
