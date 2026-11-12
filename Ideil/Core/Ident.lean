/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/
import Ideil.Core.Buffer

/-!
# Identifier characters

Round 6 B2: the home of `isIdentChar` (moved from `Regex.lean`) and of the identifier word under
the cursor. The tree has **six identifier predicates, on purpose different** (merging them would
change behaviour; owner decision Q3 keeps whole-word find on `isIdentChar`):

| Predicate | Rule | Used by |
|---|---|---|
| `Ideil.Core.isIdentChar` (here) | ASCII letters/digits, `_ ' ! ?`, Greek but `λ Π Σ`, polytonic Greek, sub/superscripts, letter-like symbols, script/double-struck letters — **no Latin-1 letters** | whole-word find and search (`Regex.wordEdgeL/R`, `Search`, `Sorries`), the Search panel's highlight |
| `Ideil.Lang.Lex.isIdRest` | Lean 4.35's own rule (`isLetterLike`, numeric and letter subscripts), **with Latin-1 and Latin Extended-A letters** | highlighting, the outline, the embedded engine |
| `Ideil.Core.Buffer.isWordChar` | any non-ASCII character outside a short symbol list (so `é`, `≔`) | word motions, `Buffer.wordAt`, completion prefixes, `identWordAt?` |
| `Ideil.Lang.ScanUtil.isIdRest` | ASCII letters, digits, `_` | the non-Lean scanners (TOML, YAML, JSON, shell, Python, Markdown) |
| `Regex` `\w` | `[A-Za-z0-9_]` | regular expressions (JavaScript semantics) |
| `OutlineLean.isAsciiIdRest` | the ASCII part of the Lean rule, on bytes | the outline's byte scanner fast path |
-/

namespace Ideil.Core

/-- A character that can be part of a Lean identifier (ASCII letters, digits, `_ ' ! ?`, Greek
letters other than `λ Π Σ`, sub/superscripts, letter-like symbols). -/
def isIdentChar (c : Char) : Bool :=
  c.isAlphanum || c == '_' || c == '\'' || c == '!' || c == '?' ||
  (c.val ≥ 0x370 && c.val ≤ 0x3FF && c != 'λ' && c != 'Π' && c != 'Σ') ||
  (c.val ≥ 0x1F00 && c.val ≤ 0x1FFE) || (c.val ≥ 0x2070 && c.val ≤ 0x209C) ||
  (c.val ≥ 0x2100 && c.val ≤ 0x214F) || (c.val ≥ 0x1D49C && c.val ≤ 0x1D59F)

/-- The identifier word around `p` (`Buffer.wordAt`'s run, codepoint columns `(start, stop)`):
`none` when that run is empty, holds a non-word character (`isWordChar`) or starts with a digit.
Docs lookup (`RunDocs.wordAt`) and Go to Definition (`State.identAt`) both use it. -/
def Buffer.identWordAt? (b : Buffer) (p : Pos) : Option (Nat × Nat) :=
  let (a, e) := b.wordAt p
  let cs := ((b.getLine p.line).toList.drop a).take (e - a)
  if a < e && cs.all Buffer.isWordChar && !(cs.headD '0').isDigit then some (a, e) else none

end Ideil.Core
