/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Manual.Figures.Legend
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Search and Replace" =>
%%%
tag := "search"
htmlSplit := .never
%%%

IDEiL searches in two places. The *find bar* searches the active file as you type. *Find in
Files* searches the whole folder and lists the results in the panel. Both use the same rules:

* a plain text or a regular expression
* smart case or exact case
* optionally, whole words only.

# Finding in the File
%%%
tag := "find-bar"
%%%

Press {kbd}[Cmd-F] to open the find bar at the top right of the editor. The bar starts with the
selected text if the selection is on one line. Otherwise it starts with your last search, selected
so that the text that you type replaces it. IDEiL highlights the matches as you type. The count
shows where you are (`2/7`). The editor scrolls to the nearest match after the cursor.

: Move between matches

  {kbd}[Enter], {kbd}[Down] or {kbd}[F3] goes to the next match. {kbd}[Up] or {kbd}[Shift-F3] goes
  to the previous match. The search continues at the other end of the file. {kbd}[F3] and
  {kbd}[Shift-F3] also work with the bar closed, on the last search. In the app, {kbd}[Cmd-G] and
  {kbd}[Cmd-Shift-G] also work in this way, as in VS Code for Mac.

: Close the bar

  {kbd}[Esc] closes the bar. If you only looked and did not move to a match, the cursor returns to
  where it was. After {kbd}[Enter], the cursor stays on the match.

: Replace

  {kbd}[Cmd-Option-F] shows the replace row. The other ways are {kbd}[Cmd-F] a second time and the
  chevron at the left of the bar. {kbd}[Tab] moves between the two fields. In the replace field,
  {kbd}[Enter] replaces the current match and moves to the next one. {kbd}[Option-Enter] replaces
  every match of the file, as one undo step, for any number of matches. The {menu}[Replace All]
  button and {kbd}[Cmd-Option-Enter] do the same.

: Very large files

  In a file of more than 20,000 lines, the find bar searches in the background. Thus input in the
  bar stays quick. The count reads `…` before the first match is found, and `12…` while matches
  arrive. During the search, {kbd}[Enter] and {kbd}[Up] go to a match that IDEiL already found, or
  wait for the next one. The highlight and the count stop at 10,000 matches (`10000+`). Replace All
  still replaces every match.

: In a narrow editor

  The bar gets narrower as the find widget of VS Code does. These rules apply:

  * If the editor is at most 447 points wide, the bar omits the match count.
  * If the editor is at most 378 points wide, the bar is 257 points wide.
  * If the editor is at most 328 points wide, the bar is 170 points wide. It omits the arrows, the
    toggles and the replace buttons. Their keys still work.

  In an editor group that is narrower than that, the bar goes past the left edge of the group. The
  group cuts it there, as in VS Code.

:::annotated IdeilManual.Figures.Shots.findWidget
The find bar with `.*` on. `oddSum\w*` finds `oddSum` and `oddSum_eq`, seven matches in all.
:::

The three toggles inside the search field change how the text matches. Each toggle is a button, a
key and a command in the {menu}[Edit] menu:

:::table +header
* * Toggle
  * App
  * Terminal
  * Effect
* * `Aa` Match Case
  * {kbd}[Cmd-Option-C]
  * {kbd}[Alt-C]
  * three states. *Smart* is the default: a query with a capital letter matches case exactly, and
    a query without a capital letter ignores case. *On* is always exact. *Off* always ignores
    case. A capital is a letter that has case for the search. It is a character that the simple
    case folding of Unicode changes, and that is not a lowercase letter. Capitals include ASCII,
    Latin, Greek, Cyrillic, Armenian, Georgian and fullwidth capitals, and others. Final sigma
    `ς`, long s `ſ` and the Greek symbol variants such as `ϕ` are lowercase. See below for the
    letters that have no case.
* * `ab` Whole Word
  * {kbd}[Cmd-Option-W]
  * {kbd}[Alt-W]
  * a match cannot be part of a longer Lean identifier. `add` finds `add`, but not the `add` of
    `Nat.add_comm`, because the `_` continues the identifier.
* * `.*` Regular Expression
  * {kbd}[Cmd-Option-R]
  * {kbd}[Alt-R]
  * the query is a regular expression (see {ref "regex"}[Regular Expressions] below)
:::

In the terminal, IDEiL draws the bar on the rows above the status bar, with the buttons
`[↑] [↓] [Aa] [ab] [.*] [×]`. The buttons work with the mouse too. The search is line by line, so
a match is never on more than one line.

# Regular Expressions
%%%
tag := "regex"
%%%

With `.*` on, the query is a regular expression in the syntax of JavaScript (the syntax that VS
Code uses). IDEiL matches it against each line.

The regular expression engine of IDEiL never backtracks. Thus a pattern such as `(a+)+b` cannot
take a very long time, as it does in a backtracking engine. One attempt at a match takes time in
proportion to the length of the line times the size of the pattern.

A line with many short matches can still cost one such attempt for each match. An example is `a*x|a`
on a line of twenty thousand `a`. Thus the search of each line has a budget of two million steps.
When the budget is used up, the search of that line stops. The count of the find bar then ends in
`+` and says *(stopped early)*. Find in Files marks its result as truncated, because matches later
in the line can be missing.

The matches are the same as in VS Code. IDEiL takes the leftmost match. Among the leftmost
matches, it takes the one that JavaScript picks (greedy or lazy quantifiers, the first alternative
first).

:::table +header
* * Pattern
  * Matches
* * `x`
  * the character `x` (any character except `\ . [ ] ( ) | * + ? { ^ $`)
* * `.`
  * any character
* * `[abc]`, `[a-z]`, `[^…]`
  * one of the characters, a range, any character not listed
* * `\d`, `\w`, `\s`
  * a digit, a word character `[A-Za-z0-9_]`, white space. `\D`, `\W` and `\S` are the opposites,
    also inside `[…]`.
* * `\b`, `\B`
  * a word boundary (between `\w` and non-`\w`), not a boundary
* * `^`, `$`
  * the start, the end of the line
* * `(…)`, `(?:…)`
  * a group that captures (for `$1` in the replacement), a group that does not
* * `a|b`
  * `a` or `b`
* * `*`, `+`, `?`
  * zero or more, one or more, zero or one, as many as possible. Add `?` (`*?`) for as few as
    possible.
* * `{m}`, `{m,}`, `{m,n}`
  * exactly `m`, at least `m`, between `m` and `n` times (`n` at most 1000). A `{` that does not
    start a repetition is a plain `{`.
* * `\t`, `\n`, `\r`, `\f`, `\v`, `\0`
  * the control characters
* * `\xHH`, `\uHHHH`, `\u{H…}`
  * a character by its code point in hexadecimal
* * `\.`, `\(`, `\\`, …
  * a backslash before a punctuation character makes it literal
:::

IDEiL does not support these, and reports them as an error:

* back-references (`\1`)
* look-ahead and look-behind (`(?=`, `(?!`, `(?<=`, `(?<!`)
* named groups
* `\p{…}`.

A pattern with an error shows `Error:` and the reason instead of the count. It matches nothing.

To ignore case, IDEiL uses the simple case folding of Unicode. For example, `α` matches `Α`, `д`
matches `Д`, and `ａ` matches `Ａ`. The Kelvin sign `K` matches `k`. Only characters that the
folding changes have case, and only their capitals make a smart-case query exact. A lowercase
letter that folds, such as `ς` or `ſ`, does not: `σίσυφος` finds `ΣΊΣΥΦΟΣ` and `Σίσυφος`, as in the
search of VS Code. This applies in the find bar, in Find in Files and in Replace in Files, with or
without `.*`.

Folding keeps one character for one character, as in VS Code. `ß` and `ẞ` match each other, but
`ss` does not match `ß`. `I` folds to `i`, and the Turkish `İ` and `ı` match only themselves. The
mathematical letters (`𝔸`, `ℝ`) have no case and always match exactly. Whole Word with a regular
expression applies the identifier rule to both ends of the match.

In the replacement, `$1` to `$99` insert what the groups captured. Two digits make a reference
when the pattern has that many groups. Otherwise the reference is one digit, and the second digit
is text. `$&` (or `$0`) inserts the whole match. `$$` inserts a dollar sign. For example, with
`theorem (\w+)_aux` and the replacement `lemma $1`, `theorem foo_aux` becomes `lemma foo`.

# Searching Files
%%%
tag := "find-in-files"
%%%

Press {kbd}[Cmd-Shift-F] ({cmd}[Search: Find in Files…], also the Search button of the activity
bar) to start Find in Files. IDEiL asks for the query. The box starts with the selected text or
the last search.

The search starts by itself 300 ms after the last key that you type in the box. This is the same as
the VS Code settings `search.searchOnType` and `search.searchOnTypeDebounce`. A newer query stops
the older search. If you empty the box, IDEiL clears the list. {kbd}[Enter] searches at once and
closes the box. Replace in Files never searches by itself.

The search covers every text file of the folder. It shows the results in the *Search* tab of the
panel, with one group for each file and the number of matches. Each match has its line. On a very
long line, the result shows about 30 characters before the match and 250 after it. Click a match, or
press {kbd}[Enter] on it, to open the file at that place. A click on a row of a list that you
scrolled with the wheel selects the row and does not move the list.

:::annotated IdeilManual.Figures.Shots.searchFiles
Find in Files shows the matches of `omega` in groups, one for each file.
:::

The search reads the files on disk. For a file that is open in a tab, it uses the text of the tab.
Thus it finds unsaved changes. It skips `.lake`, `.git` and `node_modules`, files larger than 2 MB,
binary files and files that are not UTF-8. It follows a symbolic link only if the target of the
link is inside the folder (see {ref "explorer-files"}[Explorer files]). It does not search
anything outside the folder.

IDEiL shows the results while the search runs. It shows the first result as soon as a file has one.
The count on the tab grows with the results. The search stops after 20,000 matches (the limit of VS
Code). A last row then says `Results cut at 20,000`. A more specific query finds the rest.

IDEiL searches for the query exactly as you type it. A backslash is a backslash, so `\chapter`
finds the TeX command in a LaTeX file. Unicode abbreviations such as `\alpha` expand only in the
editor, as in VS Code. They do not expand in the search box, the command palette, Go to File or
the other prompts. To search for `α`, select it in the editor first, or paste it. The query starts
with the selection.

The header of the Search tab has the same three toggles as the find bar (`Aa`, `ab`, `.*`). The
commands are {cmd}[Search: Toggle Match Case], {cmd}[Search: Toggle Whole Word] and
{cmd}[Search: Toggle Regular Expression]. If you change a toggle, IDEiL searches again.
{cmd}[Search: Run Last Search Again] repeats the search, for example after you edited files.

# Replacing in Files
%%%
tag := "replace-in-files"
%%%

{kbd}[Cmd-Shift-H] ({cmd}[Search: Replace in Files…]) asks for the query, if there is no search
yet. It then asks for the replacement. Then it asks for confirmation in a dialog:
`Replace 12 matches in 3 files?`. {kbd}[Enter] runs the selected button, which is *Replace* first.
*Cancel* (or {kbd}[Esc]) closes the dialog and changes no file. IDEiL changes open files in their
tabs, as one undo step each. They stay unsaved until you save them. IDEiL rewrites the other files
on disk directly, and keeps their line endings.

The message then counts the matches and the files that IDEiL changed:
`Replaced 12 matches in 3 files`. If IDEiL did not change a file on disk, the message names it with
the reason, for example `; not changed: Notes.lean (read-only)`. The reasons are `read-only`,
`changed since the search` (no matched line is as the search found it), `changed on disk` (a
different program wrote the file during the replace), `outside the workspace`, `not readable` and
`not written`. The message names at most three files and then gives the number of the others.

IDEiL writes a file only if its real path (every symbolic link resolved) is inside the folder. It
checks this again directly before the write. Thus a link that changed after the search cannot send
the replacement outside the folder. The search then runs again. The replacement can use `$1`, `$&`
and `$$` when `.*` is on.
