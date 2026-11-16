# WP6-F1: the TeX guard for abbreviations (QA9-101)

**Problem.** M2's guard (`Reduce.typingTex`) counted unescaped `$` on the line before the caret and
required a lexer comment span (or Markdown). Every other delimiter (`$$`, `\(`, `\[`, Verso roles), the
inner lines of a multi-line display block, and Verso document text were unprotected: typing
`$$\int … \frac{1}{3}$$` gave `$$ℤ … ¼{1}{3}$$`.

**Decision.** The guard asks the math scanner. `MathScan.inMathAt kind lexSt st line text col typed`
scans the line's text up to the caret plus what is being typed, with the line's real start states (the
Lean lexer state and the math scanner's `MState`, which carries an open display block and the Verso
`#doc` switch), and answers whether that end is inside a formula: the earliest construct left unclosed is
a formula opener of any delimiter (`$`, `$$`, `\(`, `\[`, `` $` ``, `` $$` ``) or a display block carried
from an earlier line, not a code span; or the caret lies in a span closed later on the line. The regions
are exactly the scanner's (comment / docstring / module-doc regions of a Lean line; Markdown outside
code; Verso text outside code, fences and `%%%`), so the guard and the renderer agree by construction.

`Reduce.texAt` brings the highlight and math caches up to date for the caret's line before asking (both
are incremental), so keys faster than frames see the current text (the cost is paid only when a `\` is
typed).

**`\(` and `\[`.** `\(` and `\[` are prefixes of Lean abbreviations (`\((` → `⸨`, `\[[` → `⟦`), so a
typed `\` starts a pending abbreviation that `(` / `[` would extend. When the pending abbreviation is the
lone `\` and `\(` / `\[` opens a formula at that place (`texAt … "\\("`), the pending state is dropped and
the bracket typed as text. In code the abbreviation prefix behaves as before.

**Scope.** The guard is active when the math preview is (the same condition as the rendering:
`State.mathActive`). With the preview off, abbreviations behave as before everywhere (the preview off
means "no math semantics"; QA9-101 is about the preview on, and the default is now on).

**Tests.** `LeanTests/MathTypingRegressions.lean`: 46 scanner cases (each delimiter and context, closed / unclosed,
multi-line inner lines, code spans, fences, strings, escapes, Verso text) and 11 typed scenarios × (TUI,
GUI) × (a frame after every key, no frames), plus the negative cases (after a closed span, in code,
preview off, a plain `$` in Verso text, `\((` in code).
