# WP7-TX9: comments inside attributes

2026-11-12, TX9. Finding SCALE-PNT-5 of `docs/research/round7/SCALE-PNT.md`: the Lean lexer made a
whole `@[…]` one `attribute` span, so a docstring inside it (LeanArchitect's
`@[blueprint (statement := /-- … -/)]`, 1,598 of them in PrimeNumberTheoremAnd) was neither coloured
as a comment nor seen by the math preview, which reads the lexer's `comment` and `docComment` spans.

## Where the comment state lives

A docstring inside an attribute often runs over several lines, so the line state must say both "in
a block comment at depth d" and "in an attribute at bracket depth b, to go back to when the comment
closes".

- **Chosen: a third field on `State.blockComment`, `attr : Nat := 0`**, the attribute's bracket
  depth (0 for a comment in code). Every reader of the state that asks "is this line inside a block
  comment?" matches `.blockComment ..` (the math scanner's continuation, the typing check), so they
  treat a docstring inside an attribute exactly like any other with no change; the default keeps
  the two-argument form for code that builds a comment in code.
- *A new constructor `attrComment (bracketDepth depth : Nat) (doc : Bool)`*: every `.blockComment ..`
  match would need a second arm, in the math scanner and in whatever is written later (the fuzz
  stage's generators). Rejected as the larger change with the same meaning.
- *An optional comment inside `State.attribute`*: the same objection, and the attribute arm of the
  lexer would have to scan comment text. Rejected.

## What else inside the brackets

- **Block comments** (`/- … -/`) get a `comment` span and **doc comments** (`/-- … -/`, `/-! … -/`) a
  `docComment` span, by the same rule as in code (nesting included). The plan names the docstring;
  a plain block comment is the same syntax to Lean, and colouring one but not the other would be odd.
- **Line comments** (`--` to the end of the line) get a `comment` span and the attribute goes on on
  the next line: Lean reads them as whitespace inside attribute syntax too.
- **String literals** are stepped over when counting brackets and looking for comment openers, so
  `@[deprecated "use [x]"]` or a title holding `/-` does not end the attribute or open a comment.
  They keep the `attribute` colour (the plan keeps the rest of the attribute's highlighting as it
  was). A string not closed on its line runs to the line's end; the next line starts in the
  attribute again (multi-line strings inside attributes are not tracked, as before).
- Brackets inside a comment no longer count for the attribute's depth: `$[a, b]$` in a docstring
  used to unbalance the scan.

## Robustness

Start states that the lexer never produces itself (`.attribute 0`, `.blockComment 0 …`) no longer
push an empty span: the line goes on in code (or in the attribute) instead. The property test in
`LeanTests/AttrMath.lean` lexes random lines from every kind of start state and checks that the spans
are in bounds, non-empty, ordered and disjoint.

## Defaults taken, pending the owner's review

1. Plain block comments and line comments inside an attribute are coloured as comments, not only
   docstrings (Lean reads all three as comments there; colouring one kind only would be
   inconsistent).
2. A docstring inside an attribute is previewed with the same rules as any docstring (inline and
   display formulas, fences), with no setting of its own.
