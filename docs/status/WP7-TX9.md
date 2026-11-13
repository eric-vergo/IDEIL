# WP7-TX9 status: math preview in docstrings inside attributes (SCALE-PNT-5)

Branch `wt-tx9` in `../IDEIL-wt-tx9`, from `e5c2be6d`. Model: Opus.

## Plan

1. Lexer: the attribute scan (`Ideil/Lang/Lex.lean`) stops at a comment opener inside `@[…]`, emits a
   nested `docComment` / `comment` span (over several lines through the comment state, which remembers the
   attribute's bracket depth to return to), skips string literals for bracket counting; the rest of the
   attribute keeps its `attribute` spans.
2. Math scanner: treats a comment continued inside an attribute like any block comment.
3. Tests (failing on the parent): lexer spans of the repro, the math scanner on
   `docs/research/round7/s1/math_attr_repro.txt`, the stub GUI's math requests for theorems `d` and `e`, a
   lexer property test (spans in bounds, ordered, disjoint, every start state, random lines).
4. Count on a copy of `/tmp/pnt7`: docstrings inside attributes the math scanner sees vs 1,598.
5. Docs (Lang chapter, BUGS row, decision file), gates, `qa.sh --quick`, main merged.

## Steps

- [ ] 1. Lexer
- [ ] 2. Math scanner
- [ ] 3. Tests, parent run
- [ ] 4. PNT count
- [ ] 5. Docs, gates, quick QA, merge
