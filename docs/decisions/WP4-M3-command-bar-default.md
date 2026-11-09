# WP4-M3: `IDEIL_COMMAND_BAR` on by default in the terminal at 100+ columns (product decision)

## Before

`State.barPrefs` (`Ideil/UI/RunBounds.lean`): `IDEIL_COMMAND_BAR=on|off` wins; else the bar is on
in the GUI, and in the terminal only with `IDEIL_CHROME=on` and at 100+ columns
(`docs/decisions/WP3-U9-boundaries-commandbar.md`). A terminal user at the defaults had no bar, so
no mouse path to the palette, the menus, quick open, back / forward or the pane toggles.

## After (round 4 M3, the plan's "decision for the user")

- Terminal: the bar is on at 100 columns or more (and 8 rows or more, `Layout.barShown`) whatever
  `IDEIL_CHROME` says; `IDEIL_COMMAND_BAR=off` still removes it, `on` forces it at any width.
  Below 100 columns the terminal stays as it was (the plain layout; the status bar's right-press
  panel menu is the mouse path to the panel there).
- GUI: unchanged (on; `off` removes it).
- `IDEIL_CHROME`'s default is unchanged (GUI on, terminal off): breadcrumbs, tab `×`, status items,
  scrollbars etc. stay off in the terminal unless asked for.

Why: with M3 the bar carries `≡` (the whole menu tree by mouse), so it is the terminal's menu bar;
the plan's round-wide rule ("every interaction reachable with the mouse") needs it on by default.
100 columns is where the bar's three parts fit beside a 60-column centre box; the GUI's 140-column
default window has it anyway.

## What moved with it

- `tests/pty/harness_py.py`: 44 of the 48 scenarios that open at 100+ columns pin row numbers
  without the bar (the layout shifts down one row with it). Rather than renumbering them, the
  harness keeps the pre-M3 rule as its default (`IDEIL_COMMAND_BAR` = `on` iff `IDEIL_CHROME=on`,
  else `off`; computed after the scenario's `env` lines, so `64_boundaries` with
  `IDEIL_COMMAND_BAR=on` and `73_chrome_tui` / `93_mouse_targets` with `IDEIL_CHROME=on` keep
  their bar); `unenv IDEIL_COMMAND_BAR` sees the real default (`94_tui_menus`, 120×40, the `≡`
  menu and the status-bar menu). `tests/harness/cli.mjs` (the manual harness) sets nothing: a
  `cli.mjs start --cols 120` shows the bar, as a user's terminal does.
- `docs/MAC-APP.md`, `tests/scenarios/README.md`: the default stated. `docs/NIGHT-REPORT-3.md`'s
  tables describe round 3 and are left as history (its "next steps" column already proposed
  "on in the TUI at 120+ columns").
- `scripts/gui-drive.sh` / `gui-smoke.sh` / `gui-regress.sh`: GUI, unchanged.

## For the user

A terminal at 100+ columns now starts with row 0 ` ◀ ▶  ≡ ┃ file — workspace ┃ ▯ ▭ ▯`. To get the
old layout back: `IDEIL_COMMAND_BAR=off` in the environment (there is no UI-config key for it;
one could join `~/.config/ideil/config` later if asked).
