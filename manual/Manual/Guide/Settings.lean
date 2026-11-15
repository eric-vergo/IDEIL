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

Every file is written whole: IDEiL writes the new text beside the file and renames it over the
old one, so a crash or a power cut never leaves half a file (a file that is a symbolic link is
written through the link). Settings are written when they change, not only when IDEiL quits; a
`kill` (SIGTERM), a closed terminal (SIGHUP) or an interrupt (SIGINT) also makes it write them,
and the open tabs, before it ends.

# The Settings File
%%%
tag := "config-file"
%%%

`~/.config/ideil/config` holds the window's layout and a few switches, one `key = value` per
line. IDEiL writes it two seconds after the last change, when it quits and when it is told to
end (above); it reads it at start.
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
  * the panel's height in rows, or `auto` for its own rule (in the terminal a third of the
    window, at most ten rows; in the app a third of the window when it opened, kept when the
    window changes size)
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
* * `smoothScrolling`
  * `on` or `off`: {ref "smooth-scrolling"}[smooth scrolling] in the app (off unless set, as VS
    Code's `editor.smoothScrolling`)
* * `blueprintAutoRebuild`
  * `on` or `off`: {ref "blueprint-freshness"}[rebuilding the blueprint on save] (on unless set)
* * `askToSaveOnQuit`
  * `on` or `off`: whether quitting asks about files with unsaved changes
    ({ref "quitting"}[Quitting]; off unless set: they are kept as recovery copies and restored at
    the next start)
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
* * `~/.config/ideil/recover/`
  * the recovery copies of tabs with unsaved changes, one per tab, readable by you only
    ({ref "recovery"}[Recovery of Unsaved Changes])
:::

The folder itself moves with `IDEIL_HOME=<folder>`: every file of the table is then kept there, and
so is the blueprint cache (below); `IDEIL_HOME=off` keeps none of them, except that the
recovery copies then go to your temporary folder ({ref "recovery"}[Recovery of Unsaved Changes]).
`IDEIL_CONFIG=<folder>/config` moves the folder the same way: the other files go next to that config
file. Each file can still be moved or turned off on its own with an environment variable
({env}`IDEIL_RECENT`, {env}`IDEIL_SESSION`, {env}`IDEIL_SCRATCH_HISTORY`, {env}`IDEIL_THEME`, {env}`IDEIL_RECOVERY`); see
{ref "environment"}[Environment Variables]. With `IDEIL_THEME=off` the theme editor's {menu}[Save]
writes nothing and says so. Deleting a file resets what it held.

Each of these files is read only when it is a regular file (a symbolic link to one is followed),
holds UTF-8 text and is within its size: 1 MiB for `config`, `commands`, `scratch`, `recent`,
`projects` and `trust`, 4 MiB for a session and for `theme.conf`. Otherwise the message line says
once what was not read, why, and what is used instead (`theme.conf not read: it is larger than 4
MiB; the default theme is used`), and the default is used. IDEiL writes each file to a temporary
file beside it (`<file>.<pid>-<n>.tmp`), flushes it to the disk and renames it into place, so a
crash or a power cut leaves the old file or the new one, never a part; files it creates can be read
by you only (mode 0600). Temporary files left by an IDEiL that is gone are removed.

# Without a Settings Folder
%%%
tag := "no-settings-folder"
%%%

IDEiL has no settings folder when `IDEIL_HOME=off`, or when `HOME` is unset, empty or not an
absolute path (it never makes a `.config/ideil/` under the folder it was started in). It then
writes nothing outside the files you edit, and each feature that would keep something says so
once, with the reason (`HOME is not set`, `HOME is empty`, `HOME is not an absolute path` or
`IDEIL_HOME=off`):

* the first setting you switch: "Settings are kept only until IDEiL quits: no settings folder
  (…)";
* {menu}[Trust] in the workspace trust prompt trusts the folder for this run and says "Trust is
  kept only until IDEiL quits: no settings folder (…)";
* {cmd}[Preferences: Save Theme] says "Theme not saved: no settings folder (…)";
* the Library page says "Downloads are off (no settings folder: …): the links still open".

Recovery copies of unsaved changes still protect against a crash: they go to your own temporary
folder ({ref "recovery"}[Recovery of Unsaved Changes]).

# Caches
%%%
tag := "caches"
%%%

The blueprint's freshness records — the fingerprints the built sites came from — are kept in
`~/Library/Caches/ideil/blueprint/` on macOS (elsewhere under `$XDG_CACHE_HOME` or `~/.cache`).
They are only a cache: deleting them makes the next {cmd}[Blueprint: Open] check the site
against its sources again. {env}`IDEIL_BLUEPRINT_CACHE` moves them, and `off` keeps them in memory;
with {env}`IDEIL_HOME` or {env}`IDEIL_CONFIG` set they are kept in `blueprint-cache/` of that folder.

The declarations {cmd}[Blueprint: Extract from Code] reads are kept in
`~/Library/Caches/ideil/autobp/`, one folder per project; {env}`IDEIL_AUTOBP` moves them, `off` keeps
them in memory, and with {env}`IDEIL_HOME` or {env}`IDEIL_CONFIG` set they are kept in `autobp/` of that
folder.

What {cmd}[Help: Library] downloads is kept in `~/Library/Caches/ideil/library/`, one folder per
item ({ref "library"}[The Library]); {env}`IDEIL_LIBRARY` moves it, `off` turns downloads off, and with
{env}`IDEIL_HOME` or {env}`IDEIL_CONFIG` set it is `library/` of that folder. Unlike the other caches it
holds your copies of the books, with any changes you made in them: remove an item with its
*Remove* button.
