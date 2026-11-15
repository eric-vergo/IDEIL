/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import VersoManual
import Manual.Meta

open Verso.Genre Manual
open IdeilManual

#doc (Manual) "Search and Replace" =>
%%%
tag := "search"
htmlSplit := .never
%%%

IDEiL searches in two places: the *find bar* searches the active file as you type, and *Find in
Files* searches the whole folder and lists the results in the panel. Both use the same rules: a
plain text or a regular expression, smart case or exact case, and optionally whole words only.

# Finding in the File
%%%
tag := "find-bar"
%%%

{kbd}[Cmd-F] opens the find bar at the top right of the editor. It starts with the selected text
when the selection is on one line, else with your last search, selected so that typing replaces
it. The matches are highlighted as you type, the count shows where you are (`2/7`), and the
editor scrolls to the nearest match after the cursor.

: Moving between matches

  {kbd}[Enter], {kbd}[Down] or {kbd}[F3] goes to the next match; {kbd}[Up] or {kbd}[Shift-F3] to
  the previous one; the search wraps around the file. {kbd}[F3] and {kbd}[Shift-F3] (in the app
  also {kbd}[Cmd-G] and {kbd}[Cmd-Shift-G], as in VS Code for Mac) also work
  with the bar closed, on the last search.

: Closing

  {kbd}[Esc] closes the bar. If you only looked (without moving to a match), the cursor returns
  to where it was; after {kbd}[Enter] it stays on the match.

: Replacing

  {kbd}[Cmd-Option-F] (or {kbd}[Cmd-F] a second time, or the chevron at the bar's left) shows
  the replace row; {kbd}[Tab] moves between the two fields. In the replace field {kbd}[Enter]
  replaces the current match and moves to the next one; {kbd}[Option-Enter] (or the
  {menu}[Replace All] button, or {kbd}[Cmd-Option-Enter]) replaces every match of the file, as
  one undo step, however many there are.

: Very large files

  In a file of more than 20,000 lines the find bar searches in the background, so typing in it
  stays quick: the count reads `…` before the first match is found and `12…` while matches
  arrive. {kbd}[Enter] and {kbd}[Up] during the search go to a match already found, or wait for
  the next one. The highlight and the count stop at 10,000 matches (`10000+`); Replace All still
  replaces every match.

: In a narrow editor

  The bar narrows as VS Code's find widget does: the match count is left out when the editor is
  at most 447 points wide; the bar is 257 points wide when the editor is at most 378; at most 328
  it is 170 wide and leaves out the arrows, the toggles and the replace buttons (their keys still
  work). In an editor group narrower than that, the bar runs past the group's left edge and is cut
  there, as VS Code's.

:::shot "find" "The find bar with a regular expression, seven matches highlighted"
The find bar with `.*` on: `oddSum\w*` finds `oddSum` and `oddSum_eq`, seven matches in all.
:::

The three toggles inside the search field change how the text matches. Each is a button, a key
and a command in the {menu}[Edit] menu:

:::table +header
* * Toggle
  * App
  * Terminal
  * Effect
* * `Aa` Match Case
  * {kbd}[Cmd-Option-C]
  * {kbd}[Alt-C]
  * three states: *smart* (the default: a query with a capital letter matches case exactly, one
    without ignores case), *on* (always exact), *off* (always ignore case). A capital is a letter
    that has case for the search: a character Unicode's simple case folding changes that is not a
    lowercase letter (ASCII, Latin, Greek, Cyrillic, Armenian, Georgian and fullwidth capitals, and
    more; final sigma `ς`, long s `ſ` and the Greek symbol variants such as `ϕ` are lowercase); see
    below for the letters that have no case
* * `ab` Whole Word
  * {kbd}[Cmd-Option-W]
  * {kbd}[Alt-W]
  * a match may not be part of a longer Lean identifier: `add` finds `add` but not `Nat.add_comm`'s
    `add` (the `_` continues the identifier)
* * `.*` Regular Expression
  * {kbd}[Cmd-Option-R]
  * {kbd}[Alt-R]
  * the query is a regular expression (see {ref "regex"}[Regular Expressions] below)
:::

In the terminal the bar is drawn on the rows above the status bar, with the buttons
`[↑] [↓] [Aa] [ab] [.*] [×]`; they work with the mouse too. The search is line by line: a match
never spans two lines.

# Regular Expressions
%%%
tag := "regex"
%%%

With `.*` on, the query is a regular expression in the syntax of JavaScript (the one VS Code uses),
matched against each line. IDEiL's engine never backtracks, so a pattern such as `(a+)+b` cannot
blow up the way it does in a backtracking engine: one attempt at a match takes time in proportion
to the length of the line times the size of the pattern. A line with very many short matches can
still cost one such attempt per match (for example `a*x|a` on a line of twenty thousand `a`), so
each line's search has a budget of two million steps. When the budget runs out the search of that
line stops: the find bar's count then ends in `+` and says *(stopped early)*, and Find in Files
marks its result as truncated, because matches later in the line may be missing. Matches agree
with VS
Code's: leftmost, and among those the one JavaScript would pick (greedy or lazy quantifiers, the
first alternative first).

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
  * a digit, a word character `[A-Za-z0-9_]`, white space; `\D`, `\W`, `\S` the opposites (also
    inside `[…]`)
* * `\b`, `\B`
  * a word boundary (between `\w` and non-`\w`), not a boundary
* * `^`, `$`
  * the start, the end of the line
* * `(…)`, `(?:…)`
  * a group that captures (for `$1` in the replacement), a group that does not
* * `a|b`
  * `a` or `b`
* * `*`, `+`, `?`
  * zero or more, one or more, zero or one, as many as possible; add `?` (`*?`) for as few as
    possible
* * `{m}`, `{m,}`, `{m,n}`
  * exactly `m`, at least `m`, between `m` and `n` times (`n` at most 1000); a `{` that does not
    start a repetition is a plain `{`
* * `\t`, `\n`, `\r`, `\f`, `\v`, `\0`
  * the control characters
* * `\xHH`, `\uHHHH`, `\u{H…}`
  * a character by its code point in hexadecimal
* * `\.`, `\(`, `\\`, …
  * a backslash before a punctuation character makes it literal
:::

Not supported, and reported as an error: back-references (`\1`), look-ahead and look-behind
(`(?=`, `(?!`, `(?<=`, `(?<!`), named groups and `\p{…}`. A pattern with an error shows `Error:`
and the reason in place of the count, and matches nothing.

Ignoring case uses Unicode's simple case folding (`α` matches `Α`, `д` matches `Д`, `ａ` matches
`Ａ`; the Kelvin sign `K` matches `k`), and only characters it changes have case: only their
capitals make a smart-case query exact (a lowercase letter that folds, such as `ς` or `ſ`, does
not: `σίσυφος` finds `ΣΊΣΥΦΟΣ` and `Σίσυφος`, as in VS Code's search), in the find bar, Find in
Files and Replace in Files, with
or without `.*`. Folding keeps one character for one, as VS Code's does: `ß` and `ẞ` match each
other but `ss` does not match `ß`; `I` folds to `i` and the Turkish `İ` and `ı` match only
themselves; the mathematical letters (`𝔸`, `ℝ`) have no case and always match exactly. Whole
Word with a regular expression applies the identifier rule to both ends of the match.

In the replacement, `$1` to `$99` insert what the groups captured (two digits when the pattern
has that many groups, else one digit and the second is text), `$&` (or `$0`) the whole match,
and `$$` a dollar sign. For example, with `theorem (\w+)_aux` and the replacement `lemma $1`,
`theorem foo_aux` becomes `lemma foo`.

# Searching Files
%%%
tag := "find-in-files"
%%%

{kbd}[Cmd-Shift-F] ({cmd}[Search: Find in Files…], also the Search button of the activity bar)
asks for the query, starting with the selected text or the last search. The search starts by
itself 300 ms after the last key you type in the box (VS Code's `search.searchOnType` and
`search.searchOnTypeDebounce`): a newer query stops the older search, and emptying the box clears
the list. {kbd}[Enter] searches at once and closes the box; Replace in Files never searches by
itself. The search covers every text file of the folder and shows the results in the panel's
*Search* tab, one group per file with the number of matches, each match with its line (on a very
long line, about 30 characters before the match and 250 after it). A click on a match (or
{kbd}[Enter] on it) opens the file there; a click on a row of a list you scrolled with the wheel
selects it without moving the list.

:::shot "search-files" "The Search tab of the panel listing two matches of omega in Lemmas.lean"
Find in Files: the matches of `omega`, grouped by file.
:::

The search reads the files on disk, but for a file open in a tab it uses the tab's text, so
unsaved changes are found. It skips `.lake`, `.git` and `node_modules`, files larger than 2 MB,
binary files and files that are not UTF-8. It follows a symbolic link only when what the link
names lies inside the folder (see {ref "explorer-files"}[Explorer files]); nothing outside the
folder is searched. The results appear while the search runs, the first as
soon as a file has one, and the count on the tab grows with them. The search stops after 20,000
matches (VS Code's limit); a last row then says `Results cut at 20,000`, and a more specific query
finds the rest.

The query is searched for exactly as you type it: a backslash is a backslash, so `\chapter` finds
the TeX command in a LaTeX file. Unicode abbreviations such as `\alpha` expand only in the editor,
not in the search box, the command palette, Go to File or the other prompts, as in VS Code; to
search for `α`, select it in the editor first (the query starts with the selection) or paste it.

The Search tab's header has the same three toggles as the find bar (`Aa`, `ab`, `.*`, also
{cmd}[Search: Toggle Match Case], {cmd}[Search: Toggle Whole Word] and
{cmd}[Search: Toggle Regular Expression]); changing one searches again.
{cmd}[Search: Run Last Search Again] repeats the search, for instance after you edited files.

# Replacing in Files
%%%
tag := "replace-in-files"
%%%

{kbd}[Cmd-Shift-H] ({cmd}[Search: Replace in Files…]) asks for the query (when there is no search
yet), then for the replacement, then confirms in a dialog: `Replace 12 matches in 3 files?`. Open
files are changed in their tabs, as one undo step each, and stay unsaved until you save them;
the other files are rewritten on disk directly, keeping their line endings. A file is written only
when its real path (every symbolic link resolved) lies inside the folder, checked again just
before the write, so a link changed after the search cannot send the replacement outside the
folder. The search then runs again. The replacement may use `$1`, `$&` and `$$` when `.*` is on.
