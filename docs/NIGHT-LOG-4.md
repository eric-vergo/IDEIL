# Night log, round 4 (resume point)

Plan: `docs/PLAN-4.md` (== `~/.claude/plans/ticklish-tumbling-galaxy.md`), design notes `docs/plan4/*.md`.
Protocol as round 3: two Opus worktree agents, acceptance on the merged tree, push after every merge, decision
files `docs/decisions/WP4-*.md`, status files `docs/status/WP4-*.md`, manual QA passes and fix passes solo.
Rokicki copy for GUI runs: `/tmp/rok4` (full `cp -a`, no symlink into ~/Documents; never the real repo).
The user's `~/.config/ideil/{config,recent}` are theirs: agents launch with `IDEIL_CONFIG=/tmp/... IDEIL_RECENT=off
IDEIL_THEME=off IDEIL_SESSION=off` and never touch that directory.

- 2026-10-27 15:55  Round 4 approved (plan written from three exploration + three design agents + a mouse-parity
  inventory; user decisions: both blueprint routes, languages + Markdown preview + image viewer, session restore per
  project, split editor, docs lookup + scratchpad, work queue + sorry tracker; round-wide mouse-parity rule). Phase 0:
  PLAN-4.md + docs/plan4 committed, heartbeat armed, /tmp/rok4 copy started. Dispatched P1 (A) and C3 (B) at 16:05; C1 waits
  for P1 (pick mouse).
- 2026-10-27 16:45  P1 merged (a5a4e0e): quick pick mouse (PickGeo/geometry/rowAt/scrollBy, PickItem.closeAction drawn as ×, RunPick.quickPickMouse hooked after menuMouse: row press accepts, × runs closeAction keeping the pick open, wheel, right press → palette menu / bar menu, outside press = Esc state then continues), ContextMenu.forBar on a bar-box right press (both shells), MenuAction.dismiss, openMenuWith; script `menu <Menu> <Item>` step, gui-smoke `*_mouse.txt` lint + quickpick_mouse.txt, gui-drive GUI_DRIVE_NOFILE/GUI_DRIVE_WORK/dir pass-through, harness <C-Backslash> and `open -`; real mouse check on the bar menu + a palette row. Acceptance on a5a4e0e: unit 1071, stub 462, home-leak clean ×3, engine-unit 269, purity PASS, pty 175 OK, gui-smoke PASS (5 new shots), gui-regress PASS. Dispatched W1 (A) at 16:27. C3 (B) in its own acceptance.
- 2026-10-27 17:00  C3 merged (182a8d2; keep-both conflicts in LeanTests/Gui.lean and scripts/gui-smoke.sh): image tabs (Image.probe? PNG/GIF/BMP/JPEG headers, DocKind.image, Screen.images → c/ideil_gui_image.c 58 lines with an 8-entry texture cache replayed after the decos, toolbar [Fit] [1:1] [+] [−], Cmd-=/−/wheel zoom steps, tree shows images, SVG message, fixtures via scripts/gen-img-fixtures.py); finding: Homebrew raylib has no JPG decoder, so JPEG tabs show the status line only (decision file). Acceptance on 182a8d2: unit 1071, stub 505, home-leak clean ×3, engine-unit 269, purity PASS, pty 176 OK, gui-smoke PASS (image_mouse shots), gui-regress PASS, bundle --test OK. Dispatched C1 (B) at 16:45. Claude Code process restarted ~17:00 (API issue): W1 (A) and C1 (B) resumed from their transcripts at 17:12; heartbeat cron re-armed.
