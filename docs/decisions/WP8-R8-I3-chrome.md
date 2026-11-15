# WP8-R8-I3: less chrome (the status bar hidden, the slim row of IDEiL's own sites)

Status: accepted (round 8, batch R8-I3). Inputs: the owner's words ("hide the information bar at the
bottom by default"; "hide the URL and anything unneeded at the top of the integrated blueprint"), his
answers of 14 November (status bar: hidden by default, with a toggle; blueprint row: slim, arrows
only), `docs/PLAN-8.md` lane 1, VS Code's documented behaviour (the pinned test copy is gone; nothing
was downloaded).

## A deviation from VS Code, on the owner's word

VS Code shows its status bar by default (`workbench.statusBar.visible` true). IDEiL hides it unless
the settings file says `statusBarVisible = on`. A settings file without the key, such as one an
earlier version wrote, hides it too: the owner asked for the hidden default, and an existing user's
file never chose the bar (it could not). The key is written only once the bar is toggled away from
what the launch began with.

## Choices between real alternatives

1. **Where the setting lives.** In the UI config (`~/.config/ideil/config`), named after the last
   two parts of VS Code's key as the file's other VS Code settings are (`smoothScrolling`,
   `autoDetectColorScheme`): `statusBarVisible`. Not in the session: VS Code's setting is global, not
   per folder. The layout reads it as `LayoutPrefs.statusBar`.
2. **The suites keep the bar.** The record's default is on (every stub test builds its state from it);
   a launch applies the product's default (hidden) unless the test build's hook
   `IDEIL_STATUS_BAR=on|off` says otherwise, and `scripts/home-isolate.sh`, its Python twin and the
   terminal harness set `on` (one switch). The hook is a test hook (`Ideil.Rt.TestHooks`), so the
   product cannot be steered by the environment (`LeanTests/ProductBuild.lean` checks it), and it
   does not mark the title as a test run (every suite sets it). Rejected: an environment override the
   product honours (as `IDEIL_COMMAND_BAR`): the product's default then depends on the environment.
3. **What replaces the bar.** Each Lean tab shows its file's check state while the bar is hidden
   (`TabCheck`): errors and warnings as VS Code's problem decorations (the label in the error or
   warning colour, the count after it), and one codicon for the states VS Code has no item for:
   `sync` checking, `check` checked, `circle-slash` stopped, `shield` restricted (VS Code's Restricted
   Mode item), `lock` read-only (VS Code's read-only indicator). A Lean tab reserves the room
   (26 points) whatever its state, so tabs do not move as a check goes on. The tab's hover carries
   the state in words and what the bar said of the active file: the engine item (engine, state,
   toolchain), the kernel and check items, the workers and their memory. Shown only while the bar is
   hidden: with the bar shown the tabs stay as they were (the bar says it), which also keeps every
   frame the suites record unchanged. Rejected: the decorations always on (VS Code's default
   `workbench.editor.decorations.*`): it would re-baseline every recorded frame with a Lean tab for a
   duplicate of the bar.
4. **The terminal.** The hidden bar's row goes to the editor; the message line takes the last row.
   The tab bar shows each Lean file's mark (`⊗2`, `⚠1`, `✓`, `⟳`, `✗`, `⊘`, `RO`); with one file (no
   tab bar) the message line shows the mark beside its `F1 commands` hint.
5. **View > Status Bar has no check mark.** VS Code's View ▸ Appearance ▸ Status Bar is a checked
   item; IDEiL's macOS menu bar has no checked items, and adding one needs new Objective-C (the
   menu is built in `c/ideil_gui_menu.m`), which the round's rule does not allow. The entry is
   "Status Bar" beside "Scrollbars", which toggles the same way; the toast says what changed.
6. **The toggle leaves the scroll** (clamped to the editor's rows), as VS Code's layout change does.
7. **The slim row applies to IDEiL's own sites only** (the documentation server with the manual and
   the bundled books, a blueprint, a generated site: `WebSource.of`, or the site the tab was opened
   on): `◀ ▶ ⟳` on the left, `Lean` on the right, no address, no breadcrumbs. Open in Browser and
   Detach are in the View menu (`View: Open Web Page in Browser`, new; `Move Web Page to New
   Window`), the palette and the tab's menu. An external page keeps the full toolbar with its address,
   so the user always sees where an outside page is; an own page that failed to load shows the full
   toolbar too, so the failure and its address are visible.

## Defaults taken, pending the owner's review

- The settings key `statusBarVisible`; a file without it hides the bar.
- The tab marks and colours above; the green `check` for a clean check (VS Code has no success
  decoration).
- No check mark on View > Status Bar (needs Objective-C).
- A failed own page shows the full toolbar.

## Found on the way: the hidden golden shots on a 2x display

The golden and `v2_dark2026` runs failed on hidden instances after the display changed to a 2x
backing: `c/ideil_gui_scale.c` used the 2x offscreen frame only on a 1x backing, so on a 2x display
the shot read the window's framebuffer, which a hidden window had not resized (the size change reached
the live-resize hook outside the event poll). The test hook now uses the offscreen frame on any
backing under `IDEIL_GUI_SCALE=2` (one condition removed, plain C), and `tests/gui/golden.sh` fails a
shot with a pure black corner, naming the cause. No golden was re-recorded for it.

## The owner's-list items of this batch (R8-I6b)

- **1.7 list sliders**: one model, `Ideil.UI.ListSlider` (VS Code's `ScrollbarState` arithmetic: the
  thumb at the view's share, at least 20 points, exact at both ends); the quick pick, the Library page
  and the theme designer's list use it, and the overlay point pass takes its drag arithmetic from it.
  A track press centres the thumb on the press (VS Code's default, `scrollByPage` off). The sliders show
  while the pointer is over the list and do not fade (the fade timers live in the frame loop, outside
  this batch). The colour pickers have no list to scroll. The tab strip's and the dialog's sliders keep
  their own arithmetic (other minimums; changing them would change their frames).
- **1.6 the OUTLINE section at any height**: a sash in points between the tree and the section
  (`LayoutPrefs.outlinePt`, the session's `outlinePt`); the tree keeps its whole rows above it, the
  section its whole rows under its header (the part of a row left over stays blank); each keeps a
  header and one row; a double click gives back the automatic height (VS Code's sash double click
  resets the panes' sizes); folding keeps the height. Without a drag the section is as before, so the
  recorded frames change only by the sash's named target.
- **1.15b banner keys**: two slots, `chrome.banner` (text and fill) and `chrome.bannerIcon` (the shield,
  3:1 or the text colour). VS Code's presets do not set the keys; the generator falls back to the keys
  VS Code defaults them to (`list.activeSelection*`), so the presets look as before. Not established:
  VS Code's light default for `banner.background` (possibly a darkened selection). IDEiL Dark and
  Light link `chrome.banner` to their list selection; their terminal banner now takes those colours
  instead of the panel header's.
- **1.15b panel overflow**: a `...` button after the last tab that fits, its menu listing the hidden
  tabs, as VS Code's panel; the active tab always keeps its pill.
