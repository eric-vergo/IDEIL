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
- [x] 3. Tests: `LeanTests/AttrMath.lean` (in `ideil-gui-test`), 20 checks; branch 3267 passed 0
      failed. Parent run (throw-away worktree `../IDEIL-wt-tx9-base` at `e5c2be6d`, three-argument
      `.blockComment` written with two there): 16 of the module's checks fail, among them the
      property test (`.attribute 0` start state pushes an empty span)
- [x] 4. PNT count on `/tmp/pnt7-tx9` (a throw-away Lean script outside the repository: `LexCache.build`,
      `scanLine`, `MathScan.scanLines` over every `.lean` file but `.lake`): **1,600 docstrings inside
      attributes in 54 files** reach the math scanner as `docComment` spans; 1,338 of them hold at least
      one formula, 5,687 formulas in all. The difference to the scale test's 1,598: that count matched
      `statement := /--` on one line (1,598), which misses the 5 docstrings that start on the line after
      `(statement :=` (`IEANTN/Li2Bounds.lean` 4, `IEANTN/BKLNW/BKLNW_a2_bounds.lean` 1) and includes 3
      in commented-out code (`GeneralMeromorphic.lean` lines 29, 68, 131, `-- (statement := /--`):
      1,598 + 5 − 3 = 1,600. Per file, the lexer's count equals the count of both forms everywhere but
      `GeneralMeromorphic.lean` (1 against 4, the 3 commented lines)
- [ ] 5. Docs, gates, quick QA, merge
