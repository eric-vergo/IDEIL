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
- [x] 5. Docs: decision `docs/decisions/WP7-TX9-attribute-comments.md`, Lang chapter, BUGS rows
      QA10-TX901/902; `api-coverage --update`; style PASS
- [x] 6. Quick QA before the merge (load 60-70): every stage ok but `engine-unit` (B6 `evalScratch`
      times out at the 5 s scratch budget: "file still elaborating"); the same binary passed 354/0
      re-run alone later, and main's binary passed at the same load: load, not this change
- [x] 7. Main (`84f44692`) merged (no file of this package touched); `lake build --wfail` and the
      three test executables built; `ideil-gui-test` 20/20 of this module's checks pass
- [x] 8. Quick QA after the merge: at load 110-123 the run ended FAIL on timing checks and timeouts
      only (unit: 50k first frame, 2 MB paste; gui-test: R6M1/R6M2 keystroke frame; engine-unit,
      pty, docs: timeout 124). Each re-run alone on the merged head (load 67-85): `ideil-test` 1073/0,
      `ideil-gui-test` 3267/0, `ideil-engine-test` 354/0, pty 245 OK (4 skipped), `docs-build.sh`
      PASS; every other stage ok in the run itself. Not run: `accept.sh` (round batch), goldens (no
      golden fixture has a comment or string inside an attribute, so its spans are unchanged)
