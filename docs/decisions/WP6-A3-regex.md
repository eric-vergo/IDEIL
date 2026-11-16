# WP6-A3: a regular-expression engine in pure Lean for find and project search

The find bar and Find in Files got VS Code's two missing toggles, whole word (`ab`) and regular
expression (`.*`). The tree had no regex engine (Lean's standard library has none; `Lean.*` is off
limits in the UI core, and shelling out per keystroke is not an option), so one was written:
`Ideil/Core/Regex.lean`.

## Choices

- **Pike VM over a Thompson NFA, no backtracking.** Every line is scanned once per live NFA state:
  `O(line length × pattern size)` for any pattern, so the patterns that hang backtracking engines
  (`(a*)*b`, `(a|aa)*b`, `(a+)+b` on 10 000 `a`s) finish in a few milliseconds
  (`LeanTests/RegexEngine.lean` checks each < 50 ms). Threads are kept in priority order, which gives
  leftmost-first (JavaScript / Perl) results, greedy and lazy quantifiers, and capture groups for
  `$1`. Backreferences and lookaround need backtracking or more machinery, so they are refused with
  an error rather than half supported.
- **Syntax = the JavaScript subset VS Code users type**: literals, `.`, classes with ranges and
  negation, `\d \w \s \D \W \S \b \B`, `^ $`, `( )`, `(?: )`, `|`, `* + ? {m} {m,} {m,n}` and their
  lazy forms, escapes (`\t \n \r \f \v \0 \xHH \uHHHH \u{…}`, `\` before punctuation). JavaScript's
  quirks are kept where users meet them: `[]` matches nothing, `[^]` anything, a `{` that is not a
  valid repetition is a literal. The table is the module docstring.
- **Errors are short messages** (`missing )`, `nothing to repeat`, `bad range z-a`, `unknown escape \p`,
  `backreferences are not supported`, …) because they are shown in the find bar's count area
  (`Error: missing )`) and on the message line; an invalid pattern matches nothing. Find in Files
  does not start a search for one (`Invalid regular expression: …`).
- **Limits**: `{m,n}` up to 1000, programs up to 50 000 instructions (`pattern too large`), and a
  step budget per line (2 000 000 VM steps). The budget only matters for patterns that rescan between
  many short matches (`a*x|a` on a 10 000-character line: quadratic in the number of match attempts);
  past it the line keeps the matches found so far. The find bar's 10 000-match cap still applies.
- **Speed on big files**: a run of literal characters that every match must contain (the longest one
  at the pattern's top level) is checked first, so lines without it skip the VM. A regex search of a
  50 000-line file takes well under a second (`R6A3Regex` checks < 3 s on 50k lines; it measured
  ~0.1 s in the stub run).
- **Case**: smart case as before (a capital letter in the query makes it case-sensitive; for a pattern,
  capitals inside escapes such as `\W` or `À` do not count); `Aa` forces it on or off. Folding
  covers ASCII, Latin-1 and basic Greek (`foldCase`), also for the literal path, which used ASCII-only
  `Char.toLower` before.
- **Whole word** is defined on Lean identifier characters (`Ideil.Core.isIdentChar`, now the one
  definition; `Search.isIdentChar` is an alias): `_`, `'`, `!`, `?`, subscripts and Greek letters
  continue a name, `.` does not, so `foo` matches in `x.foo` but not in `foo_bar` or `foo'`. As in VS
  Code, a match that itself starts (ends) with a non-identifier character needs no boundary on that
  side. For a regex it is two zero-width tests around the pattern; for a literal the same test on the
  match's edges.
- **Replace**: with `.*` on, `$1` … `$99`, `$&` / `$0` (the whole match) and `$$` are expanded per
  match (`Regex.expand`), in the find bar (Enter, Alt-Enter) and in Replace in Files (open buffers
  and files on disk); without `.*` the replacement is literal. `\n` in the replacement is not
  expanded: find is single-line and the buffer is a line array.
- **Abbreviations**: the Find in Files prompt applies Lean abbreviations (`\to` → `→`). With the
  Search tab's `.*` on they are off in that prompt, so `\d` stays `\d`. The find bar never had them.

## Not done

Multi-line patterns, Unicode property classes (`\p{L}`), case folding beyond the three scripts,
named groups, backreferences, lookaround.
