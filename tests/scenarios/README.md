# Scenarios: deterministic regression steps

Every `*.txt` file here runs as one test in `tests/pty/test_scenarios.py` (pexpect + pyte;
no browser). Run them all with `python3 -m unittest tests/pty/test_scenarios.py -v`, or one
with `... -k 03_big5k`. A failure prints `file:line: step failed` and the screen. The last
screen of every scenario is written to `tests/pty/shots/scenario-<name>.txt`.

Format: one step per line, `<command> <argument>`. The argument is the rest of the line
after the first space and is taken verbatim, so regexes need no quoting. Lines starting with
`#` and blank lines are ignored. In paths, `$TMP` (a fresh temp dir per scenario), `$FIXTURES`
and `$ROOT` are substituted. Escapes (`\n \t \r \e \s \\ \xNN \uNNNN`) are decoded only
where noted.

| step | argument |
|---|---|
| `env K=V` | environment for later `open` steps (e.g. `env IDEIL_FAULT=...`) |
| `timeout <s>` | timeout for later expect/assert steps (default 10) |
| `copy <src> <dst>` | copy a file (to edit a fixture without changing it) |
| `write <path> <content>` | create a file (and its directory); content escapes decoded |
| `open <path>... [COLSxROWS]` | start ideil (default 80x24) and wait for the status bar; closes the previous app; several paths open one tab each |
| `type <text>` | text with `<Name>` tokens: `type def a<Enter>b<C-s>` |
| `key <Name> [<Name>...]` | named keys without brackets: `key C-z C-z Up` |
| `raw <bytes>` | raw bytes, escapes decoded |
| `paste <text>` | bracketed paste, escapes decoded |
| `expect <regex>` / `expect_not <regex>` | wait until the whole screen matches / stops matching (Python `re`) |
| `expect_row <n> <regex>` | wait until row n (negative = from the bottom, -1 = status bar) matches; trailing blanks stripped, so `$` works |
| `resize <cols> <rows>` | resize, then wait 400 ms (one app tick, so the next resize is seen separately) |
| `expect_cell <row> <col> <attr>=<value>...` | wait until a cell's pyte attributes match; attrs `data fg bg bold underscore reverse` (row < 0 from the bottom): `expect_cell 0 6 fg=blue bold=True`; 16-colour names (`brown` is ANSI 33), hex for truecolour (`fg=569cd6`) |
| `shot <name>` | text dump to `tests/pty/shots/<name>.txt` (PNG screenshots: `tests/harness`) |
| `assert_file <path> <content>` | exact file bytes (UTF-8), escapes decoded, retried until `timeout` |
| `assert_no_file <path>` | the file does not exist |
| `assert_alive` | the app is still running |
| `wait_exit [code]` | wait for the app to exit, optionally check the status |
| `sleep <ms>` | use rarely; prefer `expect` |

Writing robust steps:
- After an action, wait for its effect, usually the status bar `Ln L, Col C` or the `*` dirty mark.
- pyte cuts rows at the new width and shifts them up when the terminal shrinks. After a
  `resize`, expect text only the app's repaint can produce (see `05_goals_pane.txt`).
- Regex metacharacters in screen text need escaping: `\| Goals`, `q\.lean\*`, `\(no goals\)`.
- Wide characters (CJK, emoji) take two cells in both the app and pyte, which joins the empty
  continuation cell away, so a row reads as the plain text: `expect_row 0 ^   1  -- 漢字$`.
  `Col` in the status bar counts codepoints, not cells (see `14_wide_chars.txt`).
