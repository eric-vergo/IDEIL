/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Settings and Files" =>
%%%
tag := "settings"
htmlSplit := .never
%%%

IDEiL has no settings dialog: what you change in the window — the sizes of the panes, which of
them are shown, the math preview, rebuilding the blueprint on save — it remembers by itself, and
what you choose explicitly is a command. Everything it remembers lives in small text files under
`~/.config/ideil/` that you can read, edit, copy to another machine or delete. For a single run,
{ref "environment"}[environment variables] override them.

# The Settings File
%%%
tag := "config-file"
%%%

`~/.config/ideil/config` holds the window's layout and a few switches, one `key = value` per
line. IDEiL writes it two seconds after the last change and when it quits; it reads it at start.
Unknown keys and bad values are skipped, so an old or hand-edited file never stops IDEiL from
starting. A typical file:

```
version = 1
sidebarWidth = 28
infoWidth = 40
panelRows = auto
sidebar = on
infoview = off
mathPreview = on
sidebarWidthPt = 196
infoWidthPt = 280
```

:::table +header
* * Key
  * Value
* * `version`
  * the file's format, `1`
* * `sidebarWidth`, `infoWidth`
  * the side bar's and the infoview's width in columns (in the terminal; the app writes the same
    value for its default font)
* * `panelRows`
  * the panel's height in rows, or `auto` for its own rule (a third of the window, at most ten
    rows)
* * `sidebar`, `infoview`
  * `on` or `off`: whether the side bar and the infoview are shown
* * `chrome`
  * `on` or `off`: the VS Code style chrome (title row, activity bar, breadcrumbs, status items);
    on in the app and off in the terminal unless set
* * `splitWidth`
  * the right editor group's width in columns, when you moved the border
* * `sidebarWidthPt`, `infoWidthPt`, `panelHeightPt`, `splitWidthPt`
  * the same sizes in points, as the app keeps them across zoom levels
* * `mathPreview`
  * `on` or `off`: {ref "math"}[the math preview] (on unless set)
* * `blueprintAutoRebuild`
  * `on` or `off`: {ref "blueprint-freshness"}[rebuilding the blueprint on save] (on unless set)
* * `webFrame`
  * kept from older versions of IDEiL, which had a separate web window; no longer used
:::

`IDEIL_CONFIG=<path>` uses another file, and `IDEIL_CONFIG=off` neither reads nor writes one.

# Files IDEiL Keeps
%%%
tag := "config-dir"
%%%

:::table +header
* * File
  * What it holds
* * `~/.config/ideil/config`
  * the settings above
* * `~/.config/ideil/theme.conf`
  * your saved theme ({ref "theme-file"}[The Theme File])
* * `~/.config/ideil/recent`, `~/.config/ideil/projects`
  * the recent files and the recent folders of the Welcome tab and {menu}[Open Recent…]
* * `~/.config/ideil/sessions/`
  * one file per folder you opened: its open tabs, cursors and layout
    ({ref "sessions"}[Sessions])
* * `~/.config/ideil/commands`
  * the command palette's recently used commands (at most ten)
* * `~/.config/ideil/scratch`
  * the scratchpad's history, the last 200 commands
* * `<file>.ideil-recover`
  * next to a file with unsaved changes: its crash-recovery copy ({ref "recovery"}[Crash Recovery])
:::

Each of these can be moved or turned off with an environment variable (`IDEIL_RECENT`,
`IDEIL_SESSION`, `IDEIL_SCRATCH_HISTORY`, `IDEIL_THEME`, `IDEIL_RECOVERY`); see
{ref "environment"}[Environment Variables]. Deleting a file resets what it held.

# Caches
%%%
tag := "caches"
%%%

The blueprint's freshness records — the fingerprints the built sites came from — are kept in
`~/Library/Caches/ideil/blueprint/` on macOS (elsewhere under `$XDG_CACHE_HOME` or `~/.cache`).
They are only a cache: deleting them makes the next {cmd}[Blueprint: Open] check the site
against its sources again. `IDEIL_BLUEPRINT_CACHE` moves them, and `off` keeps them in memory.
