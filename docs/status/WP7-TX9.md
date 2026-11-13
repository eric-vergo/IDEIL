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

- [x] 1. Lexer (`4366c368`): `scanAttr` stops at comment openers and steps over strings; `attrStep`;
      `State.blockComment`'s third field `attr` (default 0)
- [x] 2. Math scanner: no change needed (it matches `.blockComment ..`, so the continued docstring is
      a block comment to it)
- [x] 3. Tests: `LeanTests/AttrMath.lean` (in `ideil-gui-test`), 19 checks; branch 3267 passed 0
      failed. Parent run (throw-away worktree `../IDEIL-wt-tx9-base` at `e5c2be6d`, three-argument
      `.blockComment` written with two there): 16 of the module's checks fail, among them the
      property test (`.attribute 0` start state pushes an empty span)
- [ ] 4. PNT count
- [ ] 5. Docs, gates, quick QA, merge
